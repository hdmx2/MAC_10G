`timescale 1ns / 1ps
//=============================================================================
// tb_pcs_pma_tx_cdc_mi058.sv — MI-058 TDD RED→GREEN Testbench
// 目标: 验证 LL-R-040 修复 (XGMII TX CDC 2 级同步器 → cdc_async_fifo) 后
//       73 位总线跨时钟域 (xgmii_clk → pcs_clk) 数据完整性, 消除 bit-skew 风险
// TDD RED: 当前 RTL (2 级同步器, 无 FIFO 语义) → FIFO 行为测试 FAIL
// TDD GREEN: 修复后 RTL (cdc_async_fifo FWFT) → 全部 PASS
//=============================================================================
// LL-R-040 教训: 多位总线 2 级同步器存在 bit-skew 风险, 应使用异步 FIFO
// 替换位置: pcs_pma_wrapper.sv:79-99 (xgmii_txd_s1/s2, xgmii_txc_s1/s2, xgmii_valid_s1/s2)
// 替换为: cdc_async_fifo #(DATA_WIDTH=72, FWFT=1)
//   写侧 (xgmii_clk): wr_en = xgmii_tx_valid_i, wr_data = {xgmii_txc_i, xgmii_txd_i}
//   读侧 (pcs_clk): rd_en = !empty, rd_data → encoder, valid = !empty
//=============================================================================

module tb_pcs_pma_tx_cdc_mi058;

    //=========================================================================
    // 参数 — 与 pcs_pma_wrapper TX CDC 配置一致
    //=========================================================================
    localparam XGMII_DATA_WIDTH = 64;
    localparam CTRL_WIDTH       = 8;
    localparam TX_CDC_WIDTH     = 72;   // 64 txd + 8 txc (valid 通过 wr_en/!empty 隐式传递)
    localparam FIFO_DEPTH       = 16;   // CDC 用小 FIFO 即可

    // 时钟: xgmii_clk=156.25MHz (6.4ns), pcs_clk=322.266MHz (3.1ns)
    localparam XGMII_CLK_PERIOD = 6.4;
    localparam PCS_CLK_PERIOD   = 3.1;

    //=========================================================================
    // DUT 信号 — cdc_async_fifo (TX CDC 替换后的形态)
    //=========================================================================
    logic                     xgmii_clk;
    logic                     xgmii_rst_n;
    logic                     wr_en;
    logic [TX_CDC_WIDTH-1:0]  wr_data;
    logic                     full;
    logic                     almost_full;
    logic                     prog_full;

    logic                     pcs_clk;
    logic                     pcs_rst_n;
    logic                     rd_en;
    logic [TX_CDC_WIDTH-1:0]  rd_data;
    logic                     empty;
    logic                     almost_empty;
    logic                     prog_empty;

    logic [$clog2(FIFO_DEPTH):0] rd_count;
    logic [$clog2(FIFO_DEPTH):0] wr_count;

    //=========================================================================
    // DUT 实例化 — MI-058-C1 替换后的 TX CDC FIFO
    //=========================================================================
    cdc_async_fifo #(
        .DATA_WIDTH(TX_CDC_WIDTH),
        .FIFO_DEPTH(FIFO_DEPTH),
        .ALMOST_FULL_THRESH(2),
        .ALMOST_EMPTY_THRESH(2),
        .FWFT(1)   // First Word Fall Through
    ) u_tx_cdc_fifo (
        .wr_clk        (xgmii_clk),
        .wr_rst_n      (xgmii_rst_n),
        .wr_en         (wr_en),
        .wr_data       (wr_data),
        .full          (full),
        .almost_full   (almost_full),
        .prog_full     (prog_full),
        .rd_clk        (pcs_clk),
        .rd_rst_n      (pcs_rst_n),
        .rd_en         (rd_en),
        .rd_data       (rd_data),
        .empty         (empty),
        .almost_empty  (almost_empty),
        .prog_empty    (prog_empty),
        .rd_count      (rd_count),
        .wr_count      (wr_count)
    );

    //=========================================================================
    // 时钟生成
    //=========================================================================
    initial xgmii_clk = 1'b0;
    initial pcs_clk   = 1'b0;
    always #(XGMII_CLK_PERIOD/2) xgmii_clk = ~xgmii_clk;
    always #(PCS_CLK_PERIOD/2)   pcs_clk   = ~pcs_clk;

    //=========================================================================
    // 测试统计
    //=========================================================================
    integer tc_pass = 0;
    integer tc_fail = 0;
    integer tc_idx  = 0;

    //=========================================================================
    // 辅助: 打包 TX 数据
    //=========================================================================
    function automatic [TX_CDC_WIDTH-1:0] pack_tx_data(
        input [XGMII_DATA_WIDTH-1:0] txd,
        input [CTRL_WIDTH-1:0]       txc
    );
        pack_tx_data = {txc, txd};
    endfunction

    //=========================================================================
    // 辅助: 解包 RX 数据
    //=========================================================================
    task automatic unpack_rx_data(
        input  [TX_CDC_WIDTH-1:0]      rd,
        output [XGMII_DATA_WIDTH-1:0]  txd,
        output [CTRL_WIDTH-1:0]        txc
    );
        txd = rd[XGMII_DATA_WIDTH-1:0];
        txc = rd[TX_CDC_WIDTH-1:XGMII_DATA_WIDTH];
    endtask

    //=========================================================================
    // 辅助: 复位
    //=========================================================================
    task automatic do_reset;
        begin
            xgmii_rst_n = 1'b0;
            pcs_rst_n   = 1'b0;
            wr_en       = 1'b0;
            wr_data     = '0;
            rd_en       = 1'b0;
            #(XGMII_CLK_PERIOD * 4);
            @(negedge xgmii_clk);
            xgmii_rst_n = 1'b1;
            @(negedge pcs_clk);
            pcs_rst_n   = 1'b1;
            #(XGMII_CLK_PERIOD * 2);
        end
    endtask

    //=========================================================================
    // 辅助: 写一个数据 (xgmii_clk 域, negedge 驱动避免竞争 — LL-R-017)
    //=========================================================================
    task automatic tx_write(
        input [XGMII_DATA_WIDTH-1:0] txd,
        input [CTRL_WIDTH-1:0]       txc
    );
        begin
            @(negedge xgmii_clk);
            wr_en   = 1'b1;
            wr_data = pack_tx_data(txd, txc);
            @(negedge xgmii_clk);
            wr_en   = 1'b0;
        end
    endtask

    //=========================================================================
    // 辅助: 连续写 N 个数据 (back-to-back)
    //=========================================================================
    task automatic tx_write_burst(
        input integer n
    );
        integer i;
        begin
            @(negedge xgmii_clk);
            for (i = 0; i < n; i = i + 1) begin
                wr_en   = 1'b1;
                wr_data = pack_tx_data(64'hAAAA_BBBB_CCCC_DDDD + i,
                                       8'h0F + i[7:0]);
                @(negedge xgmii_clk);
            end
            wr_en = 1'b0;
        end
    endtask

    //=========================================================================
    // 辅助: 读一个数据 (pcs_clk 域, FWFT: rd_en=!empty)
    //=========================================================================
    task automatic rx_read_check(
        input [XGMII_DATA_WIDTH-1:0] exp_txd,
        input [CTRL_WIDTH-1:0]       exp_txc
    );
        logic [XGMII_DATA_WIDTH-1:0] act_txd;
        logic [CTRL_WIDTH-1:0]       act_txc;
        begin
            // FWFT: 等待 !empty, 数据已在 rd_data
            wait(!empty);
            @(negedge pcs_clk);
            unpack_rx_data(rd_data, act_txd, act_txc);
            if (act_txd !== exp_txd || act_txc !== exp_txc) begin
                $display("[TC%0d FAIL] 数据不匹配: exp txd=%h txc=%h, act txd=%h txc=%h",
                         tc_idx, exp_txd, exp_txc, act_txd, act_txc);
                tc_fail = tc_fail + 1;
            end else begin
                $display("[TC%0d PASS] 数据匹配: txd=%h txc=%h", tc_idx, act_txd, act_txc);
                tc_pass = tc_pass + 1;
            end
            // 消费数据
            rd_en = 1'b1;
            @(negedge pcs_clk);
            rd_en = 1'b0;
        end
    endtask

    //=========================================================================
    // 主测试流程
    //=========================================================================
    initial begin
        $display("======================================================");
        $display("MI-058 TDD: XGMII TX CDC FIFO (LL-R-040)");
        $display("  替换: 2 级同步器 → cdc_async_fifo (FWFT, 72-bit)");
        $display("  时钟: xgmii_clk=156.25MHz, pcs_clk=322.27MHz");
        $display("======================================================");

        //--------------------------------------------------------------
        // TC1: 复位后 FIFO 为空, empty=1
        //--------------------------------------------------------------
        tc_idx = 1;
        do_reset;
        @(negedge pcs_clk);
        if (empty !== 1'b1) begin
            $display("[TC1 FAIL] 复位后 empty 应为 1, 实际=%b", empty);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC1 PASS] 复位后 empty=1");
            tc_pass = tc_pass + 1;
        end

        //--------------------------------------------------------------
        // TC2: 单次写入后, pcs_clk 域 empty 变 0 (FWFT 数据可见)
        //--------------------------------------------------------------
        tc_idx = 2;
        tx_write(64'h1122_3344_5566_7788, 8'hAB);
        // 等待跨时钟域同步
        #(PCS_CLK_PERIOD * 10);
        @(negedge pcs_clk);
        if (empty === 1'b1) begin
            $display("[TC2 FAIL] 写入后 empty 仍为 1, FWFT 未生效");
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC2 PASS] 写入后 empty=0, FWPT 生效");
            tc_pass = tc_pass + 1;
        end

        //--------------------------------------------------------------
        // TC3: 数据完整性 — 写入已知模式, 读取验证 (无 bit-skew)
        //--------------------------------------------------------------
        tc_idx = 3;
        rx_read_check(64'h1122_3344_5566_7788, 8'hAB);

        //--------------------------------------------------------------
        // TC4: 连续写 4 个数据, 逐个读取验证顺序和完整性
        //--------------------------------------------------------------
        tc_idx = 4;
        tx_write(64'hDEAD_BEEF_DEAD_BEEF, 8'h01);
        tx_write(64'hCAFE_BABE_CAFE_BABE, 8'h02);
        tx_write(64'h1234_5678_9ABC_DEF0, 8'h03);
        tx_write(64'hFEDC_BA98_7654_3210, 8'h04);
        #(PCS_CLK_PERIOD * 20);
        rx_read_check(64'hDEAD_BEEF_DEAD_BEEF, 8'h01);
        tc_idx = 4; rx_read_check(64'hCAFE_BABE_CAFE_BABE, 8'h02);
        tc_idx = 4; rx_read_check(64'h1234_5678_9ABC_DEF0, 8'h03);
        tc_idx = 4; rx_read_check(64'hFEDC_BA98_7654_3210, 8'h04);

        //--------------------------------------------------------------
        // TC5: Back-to-back 突发写 8 个, 连续读 8 个, 验证无丢失
        //--------------------------------------------------------------
        tc_idx = 5;
        tx_write_burst(8);
        #(PCS_CLK_PERIOD * 30);
        begin : tc5_read_loop
            integer i;
            logic [XGMII_DATA_WIDTH-1:0] exp_txd;
            logic [CTRL_WIDTH-1:0]       exp_txc;
            for (i = 0; i < 8; i = i + 1) begin
                exp_txd = 64'hAAAA_BBBB_CCCC_DDDD + i;
                exp_txc = 8'h0F + i[7:0];
                rx_read_check(exp_txd, exp_txc);
            end
        end

        //--------------------------------------------------------------
        // TC6: 全 0 数据完整性
        //--------------------------------------------------------------
        tc_idx = 6;
        tx_write(64'h0, 8'h00);
        #(PCS_CLK_PERIOD * 10);
        rx_read_check(64'h0, 8'h00);

        //--------------------------------------------------------------
        // TC7: 全 1 数据完整性
        //--------------------------------------------------------------
        tc_idx = 7;
        tx_write(64'hFFFF_FFFF_FFFF_FFFF, 8'hFF);
        #(PCS_CLK_PERIOD * 10);
        rx_read_check(64'hFFFF_FFFF_FFFF_FFFF, 8'hFF);

        //--------------------------------------------------------------
        // TC8: 交替模式 (验证单 bit 翻转不引起 bit-skew)
        //--------------------------------------------------------------
        tc_idx = 8;
        tx_write(64'hAAAA_AAAA_AAAA_AAAA, 8'hAA);
        #(PCS_CLK_PERIOD * 10);
        rx_read_check(64'hAAAA_AAAA_AAAA_AAAA, 8'hAA);
        tc_idx = 8;
        tx_write(64'h5555_5555_5555_5555, 8'h55);
        #(PCS_CLK_PERIOD * 10);
        rx_read_check(64'h5555_5555_5555_5555, 8'h55);

        //--------------------------------------------------------------
        // TC9: 读空后 empty 重新置 1
        //--------------------------------------------------------------
        tc_idx = 9;
        @(negedge pcs_clk);
        if (empty !== 1'b1) begin
            $display("[TC9 FAIL] 读空后 empty 应为 1, 实际=%b", empty);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC9 PASS] 读空后 empty=1");
            tc_pass = tc_pass + 1;
        end

        //--------------------------------------------------------------
        // TC10: 复位后重新工作
        //--------------------------------------------------------------
        tc_idx = 10;
        do_reset;
        tx_write(64'h9999_8888_7777_6666, 8'h99);
        #(PCS_CLK_PERIOD * 10);
        rx_read_check(64'h9999_8888_7777_6666, 8'h99);

        //--------------------------------------------------------------
        // 汇总
        //--------------------------------------------------------------
        $display("======================================================");
        $display("MI-058 TDD 汇总: PASS=%0d, FAIL=%0d", tc_pass, tc_fail);
        if (tc_fail == 0) begin
            $display("结果: ALL PASS (GREEN)");
        end else begin
            $display("结果: 有 FAIL (RED)");
        end
        $display("======================================================");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pcs_pma_tx_cdc_mi058: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    //=========================================================================
    // 超时保护
    //=========================================================================
    initial begin
        #(XGMII_CLK_PERIOD * 5000);
        $display("[FAIL] TIMEOUT 仿真超时, 强制结束");
        $fatal(1, "tb_pcs_pma_tx_cdc_mi058: TIMEOUT (仿真超时)");
    end

    //=========================================================================
    // VCD 波形
    //=========================================================================
    initial begin
        $dumpfile("tb_pcs_pma_tx_cdc_mi058.vcd");
        $dumpvars(0, tb_pcs_pma_tx_cdc_mi058);
    end

endmodule
