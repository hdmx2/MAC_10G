//=============================================================================
// tb_tx_engine_10g.sv — TX Engine Self-Checking Testbench
// WBS-2.1 | 第七批整改: 判定从"只数 tx_frame_cnt_o"改为 XGMII 侧逐字节比对
//
// 判定强度说明:
//   旧版 6 个 TC 只检查 tx_frame_cnt_o 自增, DUT 输出全 0 也能 PASS。
//   现版本在 XGMII 侧挂黄金模型监视器:
//     - 前导拍: txc=0x01, lane0=/S/(0xFB), lane1..6=0x55, lane7=SFD(0xD5)
//     - 数据字节: 与 AXI-S 侧发送的 payload 逐字节相等 (不重复/不跳字)
//     - FCS: 4 字节等于 ~CRC32(payload), 小端序 (lane0=LSB)
//     - 尾拍: txc = ~tkeep (部分拍用 /T/ 结束), 不允许静默补零
//     - IFG: 背靠背帧之间的空闲字节数 >= 12
//   任一不符即 FAIL 计数 +1, 结尾 fail_cnt!=0 用 $fatal 结束仿真。
//
// 注: 本文件只做静态可编译性验证 (云端无 XSim), 实际 PASS/FAIL 需回
//     Windows + Vivado 2020.2 运行: cd sim && make test_tx
//=============================================================================

`timescale 1ns / 1ps

module tb_tx_engine_10g;

    localparam CLK_PERIOD = 6.4; // 156.25 MHz
    localparam TC = CLK_PERIOD / 2;
    localparam DW = 64;
    localparam MAX_BYTES = 4096;

    logic clk;
    logic rst_n;
    logic [DW-1:0] axis_tdata_i;
    logic [7:0]    axis_tkeep_i;
    logic          axis_tvalid_i;
    logic          axis_tready_o;
    logic          axis_tlast_i;
    logic          axis_tuser_i;
    logic [DW-1:0] xgmii_txd_o;
    logic [7:0]    xgmii_txc_o;
    logic          xgmii_tx_valid_o;
    logic          tx_enable_i;
    logic          fcs_insert_i;
    logic          pad_enable_i;
    logic [15:0]   max_frame_len_i;
    logic          tx_busy_o;
    logic          tx_frame_done_o;
    logic [31:0]   tx_frame_cnt_o;
    logic [7:0]    ifg_delay_i;
    logic [7:0]    ifg_deficit_i;
    logic          jumbo_enable_i;
    wire           tx_underrun_o;
    wire [15:0]    tx_frame_len_o;

    int pass_cnt, fail_cnt;
    string test_name;

    tx_engine_10g #(.DATA_WIDTH(DW)) dut (.*);

    // Clock
    initial begin clk=0; forever #TC clk=~clk; end

    //=========================================================================
    // 黄金模型: 发送侧期望字节 + 参考 CRC32 (独立实现, 不调用 DUT/pkg 函数)
    //=========================================================================
    logic [7:0] exp_b [0:MAX_BYTES-1];
    int         exp_len;

    function automatic logic [31:0] crc8_ref(input logic [31:0] c, input logic [7:0] d);
        logic [31:0] r;
        int i;
        begin
            r = c;
            for (i = 0; i < 8; i++)
                r = (r[0] ^ d[i]) ? ((r >> 1) ^ 32'hEDB8_8320) : (r >> 1);
            crc8_ref = r;
        end
    endfunction

    function automatic logic [31:0] crc_frame_ref(input int n);
        logic [31:0] c;
        int i;
        begin
            c = 32'hFFFF_FFFF;
            for (i = 0; i < n; i++)
                c = crc8_ref(c, exp_b[i]);
            crc_frame_ref = ~c;   // IEEE 802.3: 发送前取反
        end
    endfunction

    //=========================================================================
    // XGMII 侧监视器 (negdege 采样, 避开 NBA 竞争)
    //   捕获一帧的: 数据字节 / FCS 字节 / 尾拍 txc / 帧前 IFG 字节数
    //=========================================================================
    logic [7:0] cap_b [0:MAX_BYTES-1];
    int         cap_len;          // 本帧数据字节数 (不含 FCS)
    int         cap_fcs;          // 0 或 4
    logic [7:0] cap_fcs_b [0:3];
    logic [7:0] cap_tail_txc;     // 最后一个数据拍的 txc
    int         cap_ifg;          // 本帧前导拍之前的空闲字节数
    int         cur_len, cur_fcs;
    logic [7:0] cur_tail_txc;
    logic       capturing;
    int         idle_bytes;
    int         frame_done_cnt;
    int         min_ifg;
    int         xgmii_err_cnt;

    always @(negedge clk) begin
        if (!rst_n) begin
            cap_len       = 0;
            cap_fcs       = 0;
            cap_ifg       = 0;
            cap_tail_txc  = 8'h00;
            cur_len       = 0;
            cur_fcs       = 0;
            cur_tail_txc  = 8'h00;
            capturing     = 1'b0;
            idle_bytes    = 0;
            frame_done_cnt = 0;
            min_ifg       = 32'h7FFF_FFFF;
        end else if (xgmii_txc_o == 8'h01) begin
            // 前导拍: 校验 /S/ + 前导码 + SFD
            if (xgmii_txd_o[7:0] !== 8'hFB) begin
                $display("  [XGMII-ERR] %0t: lane0 不是 /S/ (0x%02x)", $time, xgmii_txd_o[7:0]);
                xgmii_err_cnt = xgmii_err_cnt + 1;
            end
            if (xgmii_txd_o[55:8] !== 48'h5555_5555_5555) begin
                $display("  [XGMII-ERR] %0t: 前导码不是 6x0x55 (0x%012x)", $time, xgmii_txd_o[55:8]);
                xgmii_err_cnt = xgmii_err_cnt + 1;
            end
            if (xgmii_txd_o[63:56] !== 8'hD5) begin
                $display("  [XGMII-ERR] %0t: SFD 不是 0xD5 (0x%02x)", $time, xgmii_txd_o[63:56]);
                xgmii_err_cnt = xgmii_err_cnt + 1;
            end
            cap_ifg      = idle_bytes;
            if (idle_bytes < min_ifg) min_ifg = idle_bytes;
            idle_bytes   = 0;
            cur_len      = 0;
            cur_fcs      = 0;
            cur_tail_txc = 8'h00;
            capturing    = 1'b1;
        end else if (!capturing) begin
            if (xgmii_txc_o == 8'hFF)
                idle_bytes = idle_bytes + 8;
        end else if (xgmii_txc_o == 8'h00) begin
            for (int l = 0; l < 8; l++)
                if (cur_len < MAX_BYTES) begin
                    cap_b[cur_len] = xgmii_txd_o[l*8 +: 8];
                    cur_len = cur_len + 1;
                end
            cur_tail_txc = xgmii_txc_o;
        end else if (xgmii_txc_o == 8'hF0) begin
            // FCS 拍: lanes0-3 = FCS, lane4 = /T/, lanes5-7 = /I/
            //   注意: FCS 字节单独存 cap_fcs_b[], 不计入 cap_b/cap_len (数据字节数)
            for (int l = 0; l < 4; l++)
                cap_fcs_b[l] = xgmii_txd_o[l*8 +: 8];
            if (xgmii_txd_o[39:32] !== 8'hFD) begin
                $display("  [XGMII-ERR] %0t: FCS 拍 lane4 不是 /T/ (0x%02x)", $time, xgmii_txd_o[39:32]);
                xgmii_err_cnt = xgmii_err_cnt + 1;
            end
            cur_fcs   = 4;
            capturing = 1'b0;
            cap_len   = cur_len;
            cap_fcs   = cur_fcs;
            cap_tail_txc = cur_tail_txc;
            frame_done_cnt = frame_done_cnt + 1;
        end else begin
            // 其它终止拍 (1~7 字节尾拍): 数据字节数 = countones(~txc)
            int n;
            n = 0;
            for (int l = 0; l < 8; l++)
                if (!xgmii_txc_o[l]) n = n + 1;
            for (int l = 0; l < n; l++) begin
                cap_b[cur_len] = xgmii_txd_o[l*8 +: 8];
                cur_len = cur_len + 1;
            end
            cur_tail_txc = xgmii_txc_o;
            capturing = 1'b0;
            cap_len   = cur_len;
            cap_fcs   = 0;
            cap_tail_txc = cur_tail_txc;
            frame_done_cnt = frame_done_cnt + 1;
        end
    end

    task automatic wait_frame(input int target, output bit ok);
        int to;
        ok = 0; to = 0;
        while (to < 4000 && frame_done_cnt < target) begin
            @(posedge clk); to = to + 1;
        end
        ok = (frame_done_cnt >= target);
    endtask

    //=========================================================================
    // 帧级判定: 长度 / 逐字节 payload / FCS / 尾拍 / IFG
    //=========================================================================
    task automatic check_frame(input string tc,
                               input int exp_data_len,
                               input bit expect_fcs,
                               input logic [7:0] exp_tail_txc,
                               input int exp_frame_idx);
        bit ok;
        int i, mism;
        logic [31:0] fcs;
        logic [7:0]  fcs_b [0:3];
        wait_frame(exp_frame_idx, ok);
        if (!ok) begin
            fail_cnt++;
            $display("  FAIL %s: 超时未捕获到第 %0d 帧 (DUT 未在 XGMII 上发出)", tc, exp_frame_idx);
            return;
        end

        // 1) 数据长度
        if (cap_len !== exp_data_len) begin
            fail_cnt++;
            $display("  FAIL %s: 帧字节数 %0d, 期望 %0d", tc, cap_len, exp_data_len);
        end else pass_cnt++;

        // 2) 逐字节 payload (重复/跳字/静默补零都会在这里暴露)
        mism = 0;
        for (i = 0; i < exp_data_len && i < cap_len; i++) begin
            if (cap_b[i] !== exp_b[i]) begin
                if (mism < 4)
                    $display("  [BYTE-MISMATCH] %s byte[%0d]: got 0x%02x exp 0x%02x",
                             tc, i, cap_b[i], exp_b[i]);
                mism++;
            end
        end
        if (mism == 0) pass_cnt++;
        else begin
            fail_cnt++;
            $display("  FAIL %s: payload 有 %0d 字节不符", tc, mism);
        end

        // 3) FCS 字节
        if (expect_fcs) begin
            fcs = crc_frame_ref(exp_data_len);
            fcs_b[0] = fcs[7:0];   fcs_b[1] = fcs[15:8];
            fcs_b[2] = fcs[23:16]; fcs_b[3] = fcs[31:24];
            if (cap_fcs !== 4) begin
                fail_cnt++;
                $display("  FAIL %s: 未发出 FCS 拍 (fcs_insert=1 应有 4 字节 FCS)", tc);
            end else if ({cap_fcs_b[3],cap_fcs_b[2],cap_fcs_b[1],cap_fcs_b[0]} !== fcs) begin
                fail_cnt++;
                $display("  FAIL %s: FCS=0x%02x%02x%02x%02x 期望 0x%02x%02x%02x%02x (~CRC32 小端)",
                         tc, cap_fcs_b[3], cap_fcs_b[2], cap_fcs_b[1], cap_fcs_b[0],
                         fcs_b[3], fcs_b[2], fcs_b[1], fcs_b[0]);
            end else pass_cnt++;
        end else begin
            if (cap_fcs !== 0) begin
                fail_cnt++;
                $display("  FAIL %s: fcs_insert=0 仍发出 %0d 字节 FCS 拍", tc, cap_fcs);
            end else pass_cnt++;
        end

        // 4) 尾拍 txc: 必须是 ~tkeep (/T/ 结束), 不能整拍零填充后继续
        if (cap_tail_txc !== exp_tail_txc) begin
            fail_cnt++;
            $display("  FAIL %s: 尾拍 txc=0x%02x 期望 0x%02x (应为 ~tkeep 的 /T/ 终止拍)",
                     tc, cap_tail_txc, exp_tail_txc);
        end else pass_cnt++;

        $display("  实测: 数据 %0d B, FCS %0d B, 尾拍 txc=0x%02x, 帧前 IFG %0d B",
                 cap_len, cap_fcs, cap_tail_txc, cap_ifg);
    endtask

    //=========================================================================
    // Test runner
    //=========================================================================
    initial begin
        pass_cnt=0; fail_cnt=0;
        frame_done_cnt = 0;
        xgmii_err_cnt = 0;

        rst_n=0; tx_enable_i=0; fcs_insert_i=1; pad_enable_i=1;
        axis_tvalid_i=0; axis_tdata_i=0; axis_tkeep_i=0; axis_tlast_i=0; axis_tuser_i=0;
        max_frame_len_i=1518;
        ifg_delay_i=8'd12; ifg_deficit_i=8'd0; jumbo_enable_i=1'b0;
        #(50); rst_n=1; #(20);

        tc1_normal_frame();
        tc2_min_frame_64b();
        tc3_long_frame_1518b();
        tc4_pad_insert();
        tc5_no_fcs();
        tc6_back_to_back();

        #(400);
        report();
        $finish;
    end

    //=========================================================================
    // TC-1: Normal 128-byte frame (DA+SA+Type+120B Data + 4B FCS)
    //=========================================================================
    task tc1_normal_frame();
        logic [31:0] exp_cnt;
        test_name="TC-1 Normal 128B frame";
        $display("\n=== %s ===", test_name);

        tx_enable_i=1;
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(128, 16'h0800);
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS: tx_frame_cnt_o 自增");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
        check_frame("TC-1", exp_len, 1'b1, 8'h00, frame_done_cnt + 1);
    endtask

    //=========================================================================
    // TC-2: Minimum valid frame 60B payload + 4B FCS = 64B
    //=========================================================================
    task tc2_min_frame_64b();
        logic [31:0] exp_cnt;
        test_name="TC-2 Min 64B frame";
        $display("\n=== %s ===", test_name);

        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(60, 16'h0800); // 60B payload + 4B FCS = 64B
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS: tx_frame_cnt_o 自增");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
        // 60 = 7*8+4 → 尾拍 4 字节有效, txc 应为 0xF0 (lanes0-3 数据, lane4=/T/)
        check_frame("TC-2", exp_len, 1'b1, 8'hF0, frame_done_cnt + 1);
    endtask

    //=========================================================================
    // TC-3: Long frame 1518 bytes (1514B payload + 4B FCS)
    //=========================================================================
    task tc3_long_frame_1518b();
        logic [31:0] exp_cnt;
        test_name="TC-3 1518B frame";
        $display("\n=== %s ===", test_name);

        if (tx_frame_cnt_o >= 32'hFFFF_FFFF) begin
            fail_cnt++; $display("  FAIL: tx_frame_cnt_o 溢出, 无法判定");
            return;
        end
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(1514, 16'h0800);
        #(300);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS: tx_frame_cnt_o 自增");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
        // 1514 = 189*8+2 → 尾拍 2 字节有效, txc 应为 0xFC (lanes0-1 数据, lane2=/T/)
        check_frame("TC-3", exp_len, 1'b1, 8'hFC, frame_done_cnt + 1);
    endtask

    //=========================================================================
    // TC-4: Pad insertion (14B payload → 补零到 60B, 再 4B FCS)
    //=========================================================================
    task tc4_pad_insert();
        logic [31:0] exp_cnt;
        test_name="TC-4 Pad insertion 14B→60B";
        $display("\n=== %s ===", test_name);

        pad_enable_i=1;
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(14, 16'h0800);
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS: tx_frame_cnt_o 自增");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
        // 14 = 1*8+6 → 尾拍 6 字节有效 (txc=0xC0); 之后补零至 60 字节
        check_frame("TC-4", exp_len, 1'b1, 8'hC0, frame_done_cnt + 1);
    endtask

    //=========================================================================
    // TC-5: FCS disabled — 不应发出 FCS 拍
    //=========================================================================
    task tc5_no_fcs();
        logic [31:0] exp_cnt;
        test_name="TC-5 FCS insert=0";
        $display("\n=== %s ===", test_name);

        fcs_insert_i=0;
        exp_cnt = tx_frame_cnt_o + 1;
        send_frame(120, 16'h0800);
        #(200);
        fcs_insert_i=1;

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS: tx_frame_cnt_o 自增");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
        // 120 = 15*8 → 尾拍满 8 字节 (txc=0x00), 且不得有 FCS 拍
        check_frame("TC-5", exp_len, 1'b0, 8'h00, frame_done_cnt + 1);
    endtask

    //=========================================================================
    // TC-6: Back-to-back frames (IFG ≥ 12 bytes)
    //=========================================================================
    task tc6_back_to_back();
        logic [31:0] exp_cnt;
        int f0, f1;
        test_name="TC-6 Back-to-back";
        $display("\n=== %s ===", test_name);

        exp_cnt = tx_frame_cnt_o + 2;
        send_frame(100, 16'h0800);
        // 100 = 12*8+4 → 尾拍 txc=0xF0
        check_frame("TC-6a", exp_len, 1'b1, 8'hF0, frame_done_cnt + 1);
        f1 = frame_done_cnt;

        send_frame(80, 16'h86DD);
        // 80 = 10*8 → 满拍, txc=0x00
        check_frame("TC-6b", exp_len, 1'b1, 8'h00, f1 + 1);
        #(200);

        if (tx_frame_cnt_o == exp_cnt) begin
            pass_cnt++; $display("  PASS: 两帧 tx_frame_cnt_o 均自增");
        end else begin
            fail_cnt++; $display("  FAIL (frame_cnt=%0d exp=%0d)", tx_frame_cnt_o, exp_cnt);
        end
        // 背靠背 IFG: FCS 拍 lanes5-7 的 3 个 /I/ + IFG 拍
        if (cap_ifg < 12) begin
            fail_cnt++;
            $display("  FAIL: 背靠背 IFG=%0d 字节 < 12 (IEEE 802.3 最小帧间隙)", cap_ifg);
        end else pass_cnt++;
    endtask

    //=========================================================================
    // AXI-Stream frame sender: 同步填黄金模型 exp_b[], 只推进被握手接受的拍
    //=========================================================================
    task send_frame(input int len_bytes, input [15:0] eth_type);
        int i, words, l;
        logic [63:0] w;
        logic [7:0]  k;
        words = (len_bytes+7)/8;
        exp_len = 0;

        for (i = 0; i < words; i++) begin
            w = gen_word(i, eth_type);
            k = (i==words-1 && (len_bytes%8)!=0)
                ? (8'hFF >> (8-(len_bytes%8)))
                : 8'hFF;
            @(negedge clk);
            axis_tdata_i  = w;
            axis_tkeep_i  = k;
            axis_tlast_i  = (i == words-1);
            axis_tvalid_i = 1'b1;
            // tready 在 negedge 采样 (组合稳定), 下一次 posedge 完成握手
            while (!axis_tready_o) @(negedge clk);
            for (l = 0; l < 8; l++)
                if (k[l]) begin
                    exp_b[exp_len] = w[l*8 +: 8];
                    exp_len = exp_len + 1;
                end
        end
        @(negedge clk);
        axis_tvalid_i = 0; axis_tlast_i = 0;
        axis_tdata_i  = 0; axis_tkeep_i = 0;

        // pad_enable: 短帧补零到 60 字节 (黄金模型, 不含静默整拍补零)
        if (pad_enable_i && exp_len < 60) begin
            while (exp_len < 60) begin
                exp_b[exp_len] = 8'h00;
                exp_len = exp_len + 1;
            end
        end
    endtask

    function automatic logic [DW-1:0] gen_word(input int idx, input [15:0] etype);
        logic [DW-1:0] w;
        if (idx==0)      w = {48'h000102030405, etype}; // DA + Type
        else if (idx==1) w = 64'h060708090A0B0C0D;
        else             w = {32'h0, idx[15:0], idx[15:0]};
        return w;
    endfunction

    //=========================================================================
    task report();
        $display("\n========================================");
        $display("  TX ENGINE TB: %0d PASS / %0d FAIL", pass_cnt, fail_cnt);
        if (xgmii_err_cnt != 0)
            $display("  XGMII 协议错误: %0d", xgmii_err_cnt);
        $display("========================================");
        if (fail_cnt == 0 && xgmii_err_cnt == 0) begin
            $display("  RESULT: PASS");
        end else begin
            $display("  RESULT: FAIL");
            $fatal(1, "tb_tx_engine_10g: %0d failure(s), %0d XGMII error(s)",
                   fail_cnt, xgmii_err_cnt);
        end
    endtask

endmodule
