// ============================================================================
// tb_pcs_64b66b_dec — 64B/66B 解码器单元测试
// WBS-3.2 | TDD: RED → GREEN → REFACTOR
// 参考: IEEE 802.3 Clause 49.2.5 / Table 49-1 / Figure 49-7
// 说明: P0-02 整改 — 反向映射期望值按标准码表重写:
//       0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF 对应 /T/ lane0..7;
//       0x2D/0x33/0x66/0x55 的数据分别位于 lane7 / lane6-7 / lane5-7 / lane4-7。
// ============================================================================

`timescale 1ns/1ps

module tb_pcs_64b66b_dec;
    reg clk;
    always #(1.5515) clk = ~clk;

    reg rst_n;

    // DUT 接口
    reg  [65:0] rx_block;
    reg         rx_valid;
    reg         block_lock;
    wire [63:0] xgmii_rxd;
    wire [7:0]  xgmii_rxc;
    wire        xgmii_valid;     // MIN-DEC-02: 输出数据有效标志
    wire        sh_err;
    wire        ctrl_err;
    wire        dec_busy;

    pcs_64b66b_dec dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .rx_block_i    (rx_block),
        .rx_valid_i    (rx_valid),
        .block_lock_i  (block_lock),
        .xgmii_rxd_o   (xgmii_rxd),
        .xgmii_rxc_o   (xgmii_rxc),
        .xgmii_valid_o (xgmii_valid),
        .sh_err_o      (sh_err),
        .ctrl_err_o    (ctrl_err),
        .dec_busy_o    (dec_busy)
    );

    // 测试辅助
    integer tc_pass, tc_fail, tc_num;

    localparam [55:0] IDLE56 = 56'h0707_0707_0707_07;

    task tc_begin(input string desc);
        tc_num = tc_num + 1;
        $display("\n=== TC-%0d: %s ===", tc_num, desc);
    endtask

    task tc_check(input string name, input integer cond);
        if (cond) begin
            tc_pass = tc_pass + 1;
            $display("  [PASS] %s", name);
        end else begin
            tc_fail = tc_fail + 1;
            $display("  [FAIL] %s (rxd=0x%h rxc=0x%02x)", name, xgmii_rxd, xgmii_rxc);
        end
    endtask

    // 驱动 66-bit 编码块
    task drive_block(input [65:0] blk);
        @(posedge clk);
        rx_block  <= blk;
        rx_valid  <= 1'b1;
        @(posedge clk);
        rx_valid  <= 1'b0;
    endtask

    initial begin
        clk = 0; rst_n = 0; tc_pass = 0; tc_fail = 0; tc_num = 0;
        rx_block = 66'h0; rx_valid = 0; block_lock = 0;

        // 复位
        repeat(5) @(posedge clk);
        rst_n = 1;
        block_lock = 1;
        repeat(5) @(posedge clk);

        // ── TC1: 纯数据块 (SH=01) ──
        tc_begin("Data Block (SH=01)");
        drive_block({64'hDEAD_BEEF_CAFE_BABE, 2'b01});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x00", xgmii_rxc == 8'h00);
        tc_check("txd = payload", xgmii_rxd == 64'hDEAD_BEEF_CAFE_BABE);
        tc_check("sh_err = 0", sh_err == 0);

        // ── TC2: /S/ 起始块 (BTF=0x78) ──
        tc_begin("/S/ Start Block (BTF=0x78) -> txc 0x01");
        drive_block({56'hAA_BB_CC_DD_EE_FF_11, 8'h78, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x01", xgmii_rxc == 8'h01);
        tc_check("S = 0xFB at lane0", xgmii_rxd[7:0] == 8'hFB);
        tc_check("D1..D7 = payload", xgmii_rxd[63:8] == 56'hAA_BB_CC_DD_EE_FF_11);

        // ── TC3: IDLE 块 (BTF=0x1E) ──
        tc_begin("IDLE Block (BTF=0x1E) -> txc 0xFF");
        drive_block({IDLE56, 8'h1E, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xFF", xgmii_rxc == 8'hFF);
        tc_check("txd = 8x0x07", xgmii_rxd == 64'h0707_0707_0707_0707);

        // ── TC4: /O/ 有序集 (BTF=0x4B) ──
        tc_begin("/O/ Ordered Set (BTF=0x4B) -> txc 0x01");
        drive_block({56'h11_22_33_44_55_66_77, 8'h4B, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x01", xgmii_rxc == 8'h01);
        tc_check("O = 0x9C at lane0", xgmii_rxd[7:0] == 8'h9C);
        tc_check("D1..D7 = payload", xgmii_rxd[63:8] == 56'h11_22_33_44_55_66_77);

        // ── TC5: /T/ lane0 (BTF=0x87) ──
        tc_begin("/T/ lane0 (BTF=0x87) -> txc 0xFF");
        drive_block({IDLE56, 8'h87, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xFF", xgmii_rxc == 8'hFF);
        tc_check("T = 0xFD at lane0", xgmii_rxd[7:0] == 8'hFD);
        tc_check("lane1-7 = 0x07", xgmii_rxd[63:8] == IDLE56);

        // ── TC6: /T/ lane1 (BTF=0x99) ──
        tc_begin("/T/ lane1 (BTF=0x99) -> txc 0xFE");
        drive_block({48'h0707_0707_0707, 8'hA1, 8'h99, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xFE", xgmii_rxc == 8'hFE);
        tc_check("D0 = 0xA1 at lane0", xgmii_rxd[7:0] == 8'hA1);
        tc_check("T = 0xFD at lane1", xgmii_rxd[15:8] == 8'hFD);
        tc_check("lane2-7 = 0x07", xgmii_rxd[63:16] == 48'h0707_0707_0707);

        // ── TC7: /T/ lane2 (BTF=0xAA) ──
        tc_begin("/T/ lane2 (BTF=0xAA) -> txc 0xFC");
        drive_block({40'h07_0707_0707, 16'hB2B1, 8'hAA, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xFC", xgmii_rxc == 8'hFC);
        tc_check("D0/D1 at lane0-1", xgmii_rxd[15:0] == 16'hB2B1);
        tc_check("T = 0xFD at lane2", xgmii_rxd[23:16] == 8'hFD);

        // ── TC8: /T/ lane3 (BTF=0xB4) ──
        tc_begin("/T/ lane3 (BTF=0xB4) -> txc 0xF8");
        drive_block({32'h0707_0707, 24'hC3C2C1, 8'hB4, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xF8", xgmii_rxc == 8'hF8);
        tc_check("D0..D2 at lane0-2", xgmii_rxd[23:0] == 24'hC3C2C1);
        tc_check("T = 0xFD at lane3", xgmii_rxd[31:24] == 8'hFD);

        // ── TC9: /T/ lane4 (BTF=0xCC) ──
        tc_begin("/T/ lane4 (BTF=0xCC) -> txc 0xF0");
        drive_block({24'h07_0707, 32'hD4D3_D2D1, 8'hCC, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xF0", xgmii_rxc == 8'hF0);
        tc_check("D0..D3 at lane0-3", xgmii_rxd[31:0] == 32'hD4D3_D2D1);
        tc_check("T = 0xFD at lane4", xgmii_rxd[39:32] == 8'hFD);

        // ── TC10: /T/ lane5 (BTF=0xD2) ──
        tc_begin("/T/ lane5 (BTF=0xD2) -> txc 0xE0");
        drive_block({16'h0707, 40'hE5_E4E3_E2E1, 8'hD2, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xE0", xgmii_rxc == 8'hE0);
        tc_check("D0..D4 at lane0-4", xgmii_rxd[39:0] == 40'hE5_E4E3_E2E1);
        tc_check("T = 0xFD at lane5", xgmii_rxd[47:40] == 8'hFD);

        // ── TC11: /T/ lane6 (BTF=0xE1) ──
        tc_begin("/T/ lane6 (BTF=0xE1) -> txc 0xC0");
        drive_block({8'h07, 48'hF6_F5F4_F3F2_F1, 8'hE1, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xC0", xgmii_rxc == 8'hC0);
        tc_check("D0..D5 at lane0-5", xgmii_rxd[47:0] == 48'hF6_F5F4_F3F2_F1);
        tc_check("T = 0xFD at lane6", xgmii_rxd[55:48] == 8'hFD);

        // ── TC12: /T/ lane7 (BTF=0xFF) ──
        tc_begin("/T/ lane7 (BTF=0xFF) -> txc 0x80");
        drive_block({56'h77_7675_7473_7271, 8'hFF, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x80", xgmii_rxc == 8'h80);
        tc_check("D0..D6 at lane0-6", xgmii_rxd[55:0] == 56'h77_7675_7473_7271);
        tc_check("T = 0xFD at lane7", xgmii_rxd[63:56] == 8'hFD);

        // ── TC13: 4C+4D (BTF=0x66) ──
        tc_begin("4C+4D (BTF=0x66) -> txc 0x0F");
        drive_block({32'hEFBE_ADDE, 24'h0707_07, 8'h66, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x0F", xgmii_rxc == 8'h0F);
        tc_check("lane0-3 = 0x07", xgmii_rxd[31:0] == 32'h0707_0707);
        tc_check("D4..D7 at lane4-7", xgmii_rxd[63:32] == 32'hEFBE_ADDE);

        // ── TC14: 2C+6D (BTF=0x55) ──
        tc_begin("2C+6D (BTF=0x55) -> txc 0x03");
        drive_block({48'hB7B6_B5B4_B3B2, 8'h07, 8'h55, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x03", xgmii_rxc == 8'h03);
        tc_check("lane0-1 = 0x07", xgmii_rxd[15:0] == 16'h0707);
        tc_check("D2..D7 at lane2-7", xgmii_rxd[63:16] == 48'hB7B6_B5B4_B3B2);

        // ── TC15: 6C+2D (BTF=0x33) ──
        tc_begin("6C+2D (BTF=0x33) -> txc 0x3F");
        drive_block({16'hB7B6, 40'h0707_0707_0707, 8'h33, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x3F", xgmii_rxc == 8'h3F);
        tc_check("lane0-5 = 0x07", xgmii_rxd[47:0] == 48'h0707_0707_0707);
        tc_check("D6..D7 at lane6-7", xgmii_rxd[63:48] == 16'hB7B6);

        // ── TC16: 7C+1D (BTF=0x2D) ──
        tc_begin("7C+1D (BTF=0x2D) -> txc 0x7F");
        drive_block({8'hC7, 48'h0707_0707_0707, 8'h2D, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x7F", xgmii_rxc == 8'h7F);
        tc_check("lane0-6 = 0x07", xgmii_rxd[55:0] == 56'h0707_0707_0707_07);
        tc_check("D7 = 0xC7 at lane7", xgmii_rxd[63:56] == 8'hC7);

        // ── TC17: 非法 BTF=0x00 → ctrl_err ──
        tc_begin("Invalid BTF=0x00 -> ctrl_err");
        drive_block({56'h0, 8'h00, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("ctrl_err = 1", ctrl_err == 1);
        tc_check("txc = 0xFF", xgmii_rxc == 8'hFF);

        // ── TC18: SH Error (SH=11) ──
        tc_begin("Sync Header Error (SH=11)");
        drive_block({64'h0, 2'b11});
        repeat(3) @(posedge clk);
        tc_check("sh_err = 1", sh_err == 1);

        // ── TC19: MIN-DEC-02 xgmii_valid 有效握手检查 ──
        tc_begin("MIN-DEC-02 xgmii_valid valid handshake");
        // 空跑 5 周期清空流水线
        repeat(5) @(posedge clk);
        // 驱动数据块: rx_valid 脉冲 1 周期
        rx_block <= {64'hAAAA_BBBB_CCCC_DDDD, 2'b01};
        rx_valid <= 1'b1;
        @(posedge clk);
        rx_valid <= 1'b0;
        // 等 1 周期: valid_q 捕获 rx_valid=1
        @(posedge clk);
        // 再等 1 周期: xgmii_valid_o = valid_q = 1 (NBA 之后采样)
        @(posedge clk);
        #0.5;
        tc_check("xgmii_valid=1 (pipeline delay 2)", xgmii_valid == 1'b1);
        @(posedge clk);
        #0.5;
        tc_check("xgmii_valid=0 (next cycle)",      xgmii_valid == 1'b0);

        // ── 汇总 ──
        $display("\n===========================================");
        $display("  RESULT: PASS=%0d  FAIL=%0d", tc_pass, tc_fail);
        $display("===========================================");
        if (tc_fail == 0) $display("RESULT: PASS");
        else              $display("RESULT: FAIL — %0d TESTS FAILED", tc_fail);
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pcs_64b66b_dec: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    initial begin
        $dumpfile("tb_pcs_64b66b_dec.vcd");
        $dumpvars(0, tb_pcs_64b66b_dec);
    end
endmodule
