// ============================================================================
// tb_pcs_64b66b_enc — 64B/66B 编码器单元测试
// WBS-3.1 | TDD: RED → GREEN → REFACTOR
// 参考: IEEE 802.3 Clause 49.2.4 / Table 49-1 / Figure 49-7
// 说明: P0-02 整改 — 期望值按标准码表重写, 覆盖数据/起始/IDLE/有序集/
//        T lane0..7 / C…C D…D 以及非法 txc; 禁止固化历史错误表。
// ============================================================================

`timescale 1ns/1ps

module tb_pcs_64b66b_enc;
    // 时钟生成
    reg clk;
    always #(1.5515) clk = ~clk;  // 322.265625MHz → T=3.103ns

    reg rst_n;

    // DUT 接口
    reg  [63:0] xgmii_txd;
    reg  [7:0]  xgmii_txc;
    reg         xgmii_valid;
    wire [65:0] tx_block0;
    wire        tx_valid;
    wire        enc_busy;

    // DUT 例化
    pcs_64b66b_enc dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .xgmii_txd_i   (xgmii_txd),
        .xgmii_txc_i   (xgmii_txc),
        .xgmii_valid_i (xgmii_valid),
        .tx_block0_o   (tx_block0),
        .tx_valid_o    (tx_valid),
        .enc_busy_o    (enc_busy)
    );

    // ── 测试辅助 ──
    integer tc_pass, tc_fail;
    integer tc_num;

    localparam [55:0] IDLE56 = 56'h0707_0707_0707_07;

    task automatic tc_begin(input string desc);
        tc_num = tc_num + 1;
        $display("\n=== TC-%0d: %s ===", tc_num, desc);
    endtask

    task automatic tc_check(input string name, input integer cond);
        if (cond) begin
            tc_pass = tc_pass + 1;
            $display("  [PASS] %s", name);
        end else begin
            tc_fail = tc_fail + 1;
            $display("  [FAIL] %s (block=0x%h)", name, tx_block0);
        end
    endtask

    // 输入驱动
    task automatic drive_xgmii(input [63:0] txd, input [7:0] txc);
        @(posedge clk);
        xgmii_txd   <= txd;
        xgmii_txc   <= txc;
        xgmii_valid <= 1'b1;
        @(posedge clk);
        xgmii_valid <= 1'b0;
    endtask

    // ── 测试流程 ──
    initial begin
        clk = 0;
        rst_n = 0;
        tc_pass = 0;
        tc_fail = 0;
        tc_num = 0;
        xgmii_txd = 64'h0;
        xgmii_txc = 8'h0;
        xgmii_valid = 1'b0;

        // 复位
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        // ── TC1: 纯数据块 (txc=0x00) → SH=01, 无 BTF, 8 字节数据 ──
        tc_begin("Data Block (txc=0x00): SH=01, 64bit payload");
        drive_xgmii(64'hDEAD_BEEF_CAFE_BABE, 8'h00);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 01", tx_block0[1:0] == 2'b01);
        tc_check("Payload[65:2] = txd", tx_block0[65:2] == 64'hDEAD_BEEF_CAFE_BABE);

        // ── TC2: /S/ 起始块 (0x01, lane0=/S/) → BTF=0x78, lane1-7 数据 ──
        tc_begin("/S/ Start Block (txc=0x01, txd[7:0]=0xFB) -> BTF 0x78");
        drive_xgmii(64'hAABB_CCDD_EEFF_11FB, 8'h01);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x78", tx_block0[9:2] == 8'h78);
        tc_check("D1 = 0x11 at block byte1", tx_block0[17:10] == 8'h11);
        tc_check("D7 = 0xAA at block byte7", tx_block0[65:58] == 8'hAA);

        // ── TC3: 全 IDLE (0xFF, 全 0x07) → BTF=0x1E, 7 控制码 0x07 ──
        tc_begin("Full IDLE (txc=0xFF, all 0x07) -> BTF 0x1E");
        drive_xgmii(64'h0707_0707_0707_0707, 8'hFF);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x1E", tx_block0[9:2] == 8'h1E);
        tc_check("Payload = 7x0x07", tx_block0[65:10] == IDLE56);

        // ── TC4: /O/ 有序集 (0x01, lane0=/O/) → BTF=0x4B ──
        //   0x4B 是 Table 49-1 的标准有序集 BTF; 本设计 XGMII 访问用 0x01+/O/
        tc_begin("/O/ Ordered Set (txc=0x01, txd[7:0]=0x9C) -> BTF 0x4B");
        drive_xgmii(64'h1122_3344_5566_779C, 8'h01);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x4B", tx_block0[9:2] == 8'h4B);
        tc_check("D1 = 0x77 at block byte1", tx_block0[17:10] == 8'h77);

        // ── TC5: /T/ lane0 (0xFF, lane0=0xFD, 其余 0x07) → BTF=0x87 ──
        tc_begin("/T/ lane0 (txc=0xFF, lane0=0xFD) -> BTF 0x87");
        drive_xgmii(64'h0707_0707_0707_07FD, 8'hFF);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x87", tx_block0[9:2] == 8'h87);
        tc_check("Payload = 7x0x07", tx_block0[65:10] == IDLE56);

        // ── TC6: /T/ lane1 (0xFE) → BTF=0x99, D0 at block byte1 ──
        tc_begin("/T/ lane1 (txc=0xFE) -> BTF 0x99");
        drive_xgmii(64'h0707_0707_0707_FDA1, 8'hFE);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x99", tx_block0[9:2] == 8'h99);
        tc_check("D0 = 0xA1 at block byte1", tx_block0[17:10] == 8'hA1);
        tc_check("C2 fill = 0x07", tx_block0[25:18] == 8'h07);

        // ── TC7: /T/ lane2 (0xFC) → BTF=0xAA, D0/D1 at block byte1/2 ──
        tc_begin("/T/ lane2 (txc=0xFC) -> BTF 0xAA");
        drive_xgmii(64'h0707_0707_07FD_B2B1, 8'hFC);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0xAA", tx_block0[9:2] == 8'hAA);
        tc_check("D0 = 0xB1 at block byte1", tx_block0[17:10] == 8'hB1);
        tc_check("D1 = 0xB2 at block byte2", tx_block0[25:18] == 8'hB2);
        tc_check("C3 fill = 0x07", tx_block0[33:26] == 8'h07);

        // ── TC8: /T/ lane3 (0xF8) → BTF=0xB4 ──
        tc_begin("/T/ lane3 (txc=0xF8) -> BTF 0xB4");
        drive_xgmii(64'h0707_0707_FDC3_C2C1, 8'hF8);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0xB4", tx_block0[9:2] == 8'hB4);
        tc_check("D0..D2 at block byte1-3",
                 tx_block0[17:10] == 8'hC1 && tx_block0[25:18] == 8'hC2 &&
                 tx_block0[33:26] == 8'hC3);
        tc_check("C4 fill = 0x07", tx_block0[41:34] == 8'h07);

        // ── TC9: /T/ lane4 (0xF0) → BTF=0xCC ──
        tc_begin("/T/ lane4 (txc=0xF0) -> BTF 0xCC");
        drive_xgmii(64'h0707_07FD_D4D3_D2D1, 8'hF0);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0xCC", tx_block0[9:2] == 8'hCC);
        tc_check("D0..D3 at block byte1-4",
                 tx_block0[17:10] == 8'hD1 && tx_block0[25:18] == 8'hD2 &&
                 tx_block0[33:26] == 8'hD3 && tx_block0[41:34] == 8'hD4);
        tc_check("C5 fill = 0x07", tx_block0[49:42] == 8'h07);

        // ── TC10: /T/ lane5 (0xE0) → BTF=0xD2 ──
        tc_begin("/T/ lane5 (txc=0xE0) -> BTF 0xD2");
        drive_xgmii(64'h0707_FDE5_E4E3_E2E1, 8'hE0);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0xD2", tx_block0[9:2] == 8'hD2);
        tc_check("D0..D4 at block byte1-5",
                 tx_block0[17:10] == 8'hE1 && tx_block0[25:18] == 8'hE2 &&
                 tx_block0[33:26] == 8'hE3 && tx_block0[41:34] == 8'hE4 &&
                 tx_block0[49:42] == 8'hE5);
        tc_check("C6 fill = 0x07", tx_block0[57:50] == 8'h07);

        // ── TC11: /T/ lane6 (0xC0) → BTF=0xE1 ──
        tc_begin("/T/ lane6 (txc=0xC0) -> BTF 0xE1");
        drive_xgmii(64'h07FD_F6F5_F4F3_F2F1, 8'hC0);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0xE1", tx_block0[9:2] == 8'hE1);
        tc_check("D0..D5 at block byte1-6",
                 tx_block0[17:10] == 8'hF1 && tx_block0[25:18] == 8'hF2 &&
                 tx_block0[33:26] == 8'hF3 && tx_block0[41:34] == 8'hF4 &&
                 tx_block0[49:42] == 8'hF5 && tx_block0[57:50] == 8'hF6);
        tc_check("C7 fill = 0x07", tx_block0[65:58] == 8'h07);

        // ── TC12: /T/ lane7 (0x80) → BTF=0xFF ──
        tc_begin("/T/ lane7 (txc=0x80) -> BTF 0xFF");
        drive_xgmii(64'hFD77_7675_7473_7271, 8'h80);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0xFF", tx_block0[9:2] == 8'hFF);
        tc_check("D0..D6 at block byte1-7",
                 tx_block0[17:10] == 8'h71 && tx_block0[65:58] == 8'h77);

        // ── TC13: 4C+4D (txc=0x0F) → BTF=0x66, 数据 lane4-7 ──
        tc_begin("4C+4D (txc=0x0F) -> BTF 0x66");
        drive_xgmii(64'hEFBE_ADDE_0707_0707, 8'h0F);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x66", tx_block0[9:2] == 8'h66);
        tc_check("D4..D7 at block byte4-7", tx_block0[65:34] == 32'hEFBE_ADDE);

        // ── TC14: 2C+6D (txc=0x03) → BTF=0x55, 数据 lane2-7, byte1 填 /I/ ──
        tc_begin("2C+6D (txc=0x03) -> BTF 0x55");
        drive_xgmii(64'hB7B6_B5B4_B3B2_0707, 8'h03);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x55", tx_block0[9:2] == 8'h55);
        tc_check("byte1 = 0x07 (/I/)", tx_block0[17:10] == 8'h07);
        tc_check("D2..D7 at block byte2-7", tx_block0[65:18] == 48'hB7B6_B5B4_B3B2);

        // ── TC15: 6C+2D (txc=0x3F) → BTF=0x33, 数据 lane6-7 ──
        tc_begin("6C+2D (txc=0x3F) -> BTF 0x33");
        drive_xgmii(64'hB7B6_0707_0707_0707, 8'h3F);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x33", tx_block0[9:2] == 8'h33);
        tc_check("D6..D7 at block byte6-7", tx_block0[65:50] == 16'hB7B6);

        // ── TC16: 7C+1D (txc=0x7F) → BTF=0x2D, 数据 lane7 ──
        tc_begin("7C+1D (txc=0x7F) -> BTF 0x2D");
        drive_xgmii(64'hC707_0707_0707_0707, 8'h7F);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x2D", tx_block0[9:2] == 8'h2D);
        tc_check("D7 = 0xC7 at block byte7", tx_block0[65:58] == 8'hC7);

        // ── TC17: 5C+3D (txc=0x1F) 非标准格式 → 错误块 BTF=0x00 ──
        tc_begin("5C+3D (txc=0x1F) is not a valid format -> BTF 0x00");
        drive_xgmii(64'hA7A6_A507_0707_0707, 8'h1F);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x00 (invalid)", tx_block0[9:2] == 8'h00);

        // ── TC18: 非法 txc=0x02 → 错误块 BTF=0x00 ──
        tc_begin("Illegal txc=0x02 -> Error Block BTF 0x00");
        drive_xgmii(64'h0, 8'h02);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("BTF = 0x00 (invalid)", tx_block0[9:2] == 8'h00);

        // ── TC19: 非法 txc=0x04 → 错误块 BTF=0x00 ──
        tc_begin("Illegal txc=0x04 -> Error Block BTF 0x00");
        drive_xgmii(64'h0, 8'h04);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x00 (invalid)", tx_block0[9:2] == 8'h00);

        // ── TC20: 0xFF 但含 /E/ (0xFE) → 错误块 BTF=0x00 ──
        tc_begin("txc=0xFF with /E/ characters -> Error Block BTF 0x00");
        drive_xgmii(64'hFEFE_FEFE_FEFE_FEFE, 8'hFF);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x00 (invalid)", tx_block0[9:2] == 8'h00);

        // ── TC21: 0x01 但 lane0=/T/ (非法组合) → 错误块 BTF=0x00 ──
        tc_begin("txc=0x01 with /T/ at lane0 (illegal) -> Error Block BTF 0x00");
        drive_xgmii(64'h1122_3344_5566_77FD, 8'h01);
        repeat(3) @(posedge clk);
        tc_check("BTF = 0x00 (invalid)", tx_block0[9:2] == 8'h00);

        // ── 汇总 ──
        $display("\n===========================================");
        $display("  RESULT: PASS=%0d  FAIL=%0d", tc_pass, tc_fail);
        $display("===========================================");
        if (tc_fail == 0)
            $display("RESULT: PASS — ALL TESTS PASSED");
        else
            $display("RESULT: FAIL — %0d TESTS FAILED", tc_fail);
        if (tc_fail != 0) $fatal(1, "tb_pcs_64b66b_enc: %0d test(s) FAILED", tc_fail);

        $finish;
    end

    // 波形输出 (VCD)
    initial begin
        $dumpfile("tb_pcs_64b66b_enc.vcd");
        $dumpvars(0, tb_pcs_64b66b_enc);
    end

endmodule
