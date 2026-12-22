`timescale 1ns / 1ps
//=============================================================================
// tb_axis_if_rx.sv — axis_if_rx AXI-Stream 从接口单元 TB (PERF-RX-LAT-64NS)
//
// 背景
//   本轮把 axis_if_rx 的 1 拍输出寄存去掉, 改为 FIFO show-ahead 头字直驱
//   (m_axis_tvalid=!fifo_empty, fifo_rd_en=!fifo_empty && m_axis_tready)。
//   延迟少 1 个 s_axi 周期, 但握手/背压语义必须逐条守住, 因此单独建单元 TB。
//
// DUT
//   cdc_async_fifo (DATA_WIDTH=73, FWFT=1) + axis_if_rx   ← 顶层真实配对
//
// 用例
//   TC-1 顺序/内容: 写侧随机间隔写入 N 个字, 读侧随机 tready, 输出序列必须与
//        写入序列逐字相同 (tdata/tkeep/tlast 三元组), 无重复/无跳字/无丢字
//   TC-2 背压稳定性: tready 连续拉低期间 tvalid 保持、tdata/tkeep/tlast 不变
//   TC-3 单拍帧: tlast=1 且 tkeep 非零的单拍帧必须原样输出
//   TC-4 最大帧: 长度 = FIFO 深度 的连续帧 (tlast 只在该帧最后一拍)
//   TC-5 tkeep/tlast 一致性: 每拍 tkeep 与写入值一致; 帧末 tlast 计数 = 帧数
//   TC-6 复位中途: 写侧复位释放后空 FIFO 不得输出假拍 (tvalid 必须为 0)
//
// 判定
//   任一用例失败 → 打印 RESULT: FAIL 并 $fatal(1) (回归脚本据此判 FAIL)
//
// 沙箱说明: 云端无 XSim, 本文件只做静态解析; PASS/FAIL 需回 Windows + Vivado 2020.2:
//   xvlog --sv -d XSIM -d BEHAVIORAL ..\rtl\cdc\cdc_sync_2ff.sv ..\rtl\cdc\cdc_async_fifo.sv ^
//         ..\rtl\interface\axis_if_rx.sv tb_axis_if_rx.sv
//   xelab -snapshot tb_axis_if_rx xil_defaultlib.tb_axis_if_rx
//   xsim tb_axis_if_rx --runall
//=============================================================================

module tb_axis_if_rx;

    localparam int DW        = 73;     // {tlast, tkeep[7:0], tdata[63:0]}
    localparam int KEEP_W    = 8;
    localparam int DATA_W    = 64;
    localparam int DEPTH     = 16;
    localparam int N_WORDS   = 4096;
    localparam real WR_PERIOD = 6.4;   // 写侧 (xgmii 域, 156.25 MHz)
    localparam real RD_PERIOD = 10.0;  // 读侧 (s_axi 域, 100 MHz)

    logic wr_clk, rd_clk, wr_rst_n, rd_rst_n;
    initial wr_clk = 1'b0;
    always #(WR_PERIOD/2.0) wr_clk = ~wr_clk;
    initial rd_clk = 1'b0;
    always #(RD_PERIOD/2.0) rd_clk = ~rd_clk;

    // FIFO 接口
    logic [DW-1:0] fifo_rd_data;
    logic          fifo_empty, fifo_rd_en;
    logic          wr_en, full, almost_full, prog_full;
    logic [DW-1:0] wr_data;

    // AXI-Stream 从接口
    logic [DATA_W-1:0] m_tdata;
    logic [KEEP_W-1:0] m_tkeep;
    logic              m_tvalid, m_tlast, m_tready;

    int  pass_cnt = 0;
    int  fail_cnt = 0;

    task automatic check(input bit cond, input string msg);
        if (cond) begin
            pass_cnt = pass_cnt + 1;
            $display("[PASS] %s", msg);
        end else begin
            fail_cnt = fail_cnt + 1;
            $display("[FAIL] %s", msg);
        end
    endtask

    //=========================================================================
    // DUT: 异步 FIFO (FWFT) + axis_if_rx
    //=========================================================================
    cdc_async_fifo #(
        .DATA_WIDTH (DW),
        .FIFO_DEPTH (DEPTH),
        .FWFT       (1)
    ) u_fifo (
        .wr_clk       (wr_clk),
        .wr_rst_n     (wr_rst_n),
        .wr_en        (wr_en),
        .wr_data      (wr_data),
        .full         (full),
        .almost_full  (almost_full),
        .prog_full    (prog_full),
        .rd_clk       (rd_clk),
        .rd_rst_n     (rd_rst_n),
        .rd_en        (fifo_rd_en),
        .rd_data      (fifo_rd_data),
        .empty        (fifo_empty),
        .almost_empty (),
        .prog_empty   (),
        .rd_count     (),
        .wr_count     ()
    );

    axis_if_rx #(
        .DATA_WIDTH (DATA_W),
        .KEEP_WIDTH (KEEP_W),
        .FIFO_WIDTH (DW)
    ) u_axis_rx (
        .clk           (rd_clk),
        .rst_n         (rd_rst_n),
        .fifo_rd_data  (fifo_rd_data),
        .fifo_empty    (fifo_empty),
        .fifo_rd_en    (fifo_rd_en),
        .m_axis_tdata  (m_tdata),
        .m_axis_tkeep  (m_tkeep),
        .m_axis_tvalid (m_tvalid),
        .m_axis_tlast  (m_tlast),
        .m_axis_tready (m_tready)
    );

    //=========================================================================
    // 参考队列: 写入的字 (用于逐字比对)
    //=========================================================================
    logic [DW-1:0] exp_q [0:N_WORDS-1];
    int            n_written = 0;
    int            n_read    = 0;
    int            n_mismatch = 0;
    int            n_exp_last = 0;
    int            n_got_last = 0;
    int            n_exp_keep_err = 0;

    // 背压稳定性检查
    logic [DW-1:0] hold_snap;
    int            hold_err = 0;
    logic          hold_active = 1'b0;

    always @(posedge rd_clk) begin
        if (!rd_rst_n) begin
            hold_active <= 1'b0;
            hold_err    = 0;
            n_mismatch  = 0;
            n_read      = 0;
            n_got_last  = 0;
            n_exp_keep_err = 0;
        end else begin
            // TC-2: tvalid 且 !tready → 下一拍必须保持不变
            if (hold_active) begin
                if (!(m_tvalid && (m_tdata === hold_snap[63:0]) &&
                      (m_tkeep === hold_snap[71:64]) &&
                      (m_tlast === hold_snap[72])))
                    hold_err = hold_err + 1;
            end
            hold_active <= m_tvalid && !m_tready;
            hold_snap   <= {m_tlast, m_tkeep, m_tdata};

            // 逐字比对
            if (m_tvalid && m_tready) begin
                if (n_read < n_written) begin
                    if ((m_tdata !== exp_q[n_read][63:0]) ||
                        (m_tkeep !== exp_q[n_read][71:64]) ||
                        (m_tlast !== exp_q[n_read][72]))
                        n_mismatch = n_mismatch + 1;
                    if (exp_q[n_read][71:64] != m_tkeep) n_exp_keep_err = n_exp_keep_err + 1;
                end else begin
                    n_mismatch = n_mismatch + 1;   // 多出的拍 (重复)
                end
                if (m_tlast) n_got_last = n_got_last + 1;
                n_read = n_read + 1;
            end
        end
    end

    //=========================================================================
    // 激励
    //=========================================================================
    int    i, k, nframes;
    logic [63:0] payload;
    real   r;

    initial begin
        $display("================================================================");
        $display(" tb_axis_if_rx — show-ahead 直驱 + AXI-Stream 背压语义");
        $display("================================================================");

        wr_rst_n = 1'b0; rd_rst_n = 1'b0;
        wr_en = 1'b0; wr_data = '0; m_tready = 1'b1;

        repeat (10) @(posedge wr_clk);
        repeat (10) @(posedge rd_clk);
        wr_rst_n = 1'b1;
        rd_rst_n = 1'b1;
        repeat (10) @(posedge rd_clk);

        //---------------------------------------------------------------------
        // TC-6: 复位刚释放、FIFO 空 → 不得有假拍
        //---------------------------------------------------------------------
        k = 0;
        repeat (20) begin
            @(posedge rd_clk);
            if (m_tvalid) k = k + 1;
        end
        check(k == 0, $sformatf("TC-6: 空 FIFO 无假拍 (tvalid 出现 %0d 次)", k));

        //---------------------------------------------------------------------
        // TC-3/TC-4/TC-5: 先是单拍帧 (1 拍, tlast=1), 再是 16 拍最大帧
        //---------------------------------------------------------------------
        nframes = 0;
        // 单拍帧 ×8
        for (i = 0; i < 8; i = i + 1) begin
            @(negedge wr_clk);
            wr_en   = 1'b1;
            wr_data = {1'b1, 8'hFF, 64'h5100_0000 + i};
            exp_q[n_written] = wr_data;
            n_written = n_written + 1; n_exp_last = n_exp_last + 1; nframes = nframes + 1;
            @(negedge wr_clk);
            wr_en = 1'b0;
        end
        // 最大帧 (DEPTH 拍) ×4
        for (i = 0; i < 4; i = i + 1) begin
            for (k = 0; k < DEPTH; k = k + 1) begin
                @(negedge wr_clk);
                wr_en   = 1'b1;
                wr_data = {(k == DEPTH-1), (k == DEPTH-1) ? 8'h0F : 8'hFF,
                           64'hBEEF_0000 + i*256 + k};
                exp_q[n_written] = wr_data;
                n_written = n_written + 1;
                if (k == DEPTH-1) begin n_exp_last = n_exp_last + 1; nframes = nframes + 1; end
            end
            @(negedge wr_clk);
            wr_en = 1'b0;
            repeat (40) @(negedge wr_clk);
        end
        repeat (200) @(posedge rd_clk);

        //---------------------------------------------------------------------
        // TC-1/TC-2: 随机间隔写 + 随机 tready 背压, N_WORDS 个字
        //---------------------------------------------------------------------
        fork
            begin : wr_gen
                while (n_written < N_WORDS) begin
                    @(negedge wr_clk);
                    r = $urandom % 100;
                    if (r < 55.0) begin
                        wr_en   = 1'b1;
                        wr_data = {$urandom,   // tlast 随机, tkeep 随机非零
                                   (($urandom % 255) + 1),
                                   $urandom};
                        exp_q[n_written] = wr_data;
                        if (wr_data[72]) n_exp_last = n_exp_last + 1;
                        n_written = n_written + 1;
                    end else begin
                        wr_en = 1'b0;
                    end
                end
                @(negedge wr_clk);
                wr_en = 1'b0;
            end
            begin : rd_gen
                while (n_read < N_WORDS + 8) begin
                    @(negedge rd_clk);
                    r = $urandom % 100;
                    m_tready = (r < 45.0) ? 1'b0 : 1'b1;   // 55% 反压
                    if (n_read >= n_written) m_tready = 1'b1;  // 收尾排空
                end
            end
        join

        repeat (200) @(posedge rd_clk);

        //---------------------------------------------------------------------
        // 判定
        //---------------------------------------------------------------------
        $display("----------------------------------------------------------------");
        $display(" 写入 %0d 字 / 读出 %0d 拍 / 期望 tlast %0d / 实得 tlast %0d",
                 n_written, n_read, n_exp_last, n_got_last);
        check(n_mismatch == 0,
              $sformatf("TC-1: 输出序列与写入序列逐字一致 (mismatch=%0d)", n_mismatch));
        check(hold_err == 0,
              $sformatf("TC-2: 反压期间 tvalid/tdata/tkeep/tlast 保持 (违规=%0d)", hold_err));
        check(n_got_last == n_exp_last,
              $sformatf("TC-5: tlast 计数一致 (期望 %0d, 实得 %0d)", n_exp_last, n_got_last));
        check(n_exp_keep_err == 0,
              $sformatf("TC-5: tkeep 与写入值一致 (失配=%0d)", n_exp_keep_err));
        check(n_read >= n_written,
              $sformatf("TC-1: 无丢字 (读 %0d >= 写 %0d)", n_read, n_written));

        $display("================================================================");
        if (fail_cnt == 0) begin
            $display(" RESULT: PASS (PASS=%0d FAIL=%0d)", pass_cnt, fail_cnt);
            $display("================================================================");
            $finish;
        end else begin
            $display(" RESULT: FAIL (PASS=%0d FAIL=%0d)", pass_cnt, fail_cnt);
            $display("================================================================");
            $fatal(1, "tb_axis_if_rx FAIL");
        end
    end

    initial begin
        #(50_000_000);
        $display(" RESULT: FAIL (全局超时 50ms)");
        $fatal(1, "tb_axis_if_rx timeout");
    end

endmodule
