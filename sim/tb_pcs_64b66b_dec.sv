// ============================================================================
// tb_pcs_64b66b_dec — 64B/66B 解码器单元测试
// WBS-3.2 | TDD: RED → GREEN → REFACTOR
// 参考: IEEE 802.3 Clause 49.2.5, DD §2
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
            $display("  [FAIL] %s", name);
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

        // ── TC1: 纯数据块解码 (SH=01) ──
        tc_begin("Pure Data Block (SH=01)");
        drive_block({64'hDEADBEEFCAFEBABE, 2'b01});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x00", xgmii_rxc == 8'h00);
        tc_check("txd = payload", xgmii_rxd == 64'hDEADBEEFCAFEBABE);
        tc_check("sh_err = 0", sh_err == 0);

        // ── TC2: /S/ 起始块解码 (BTF=0x78) ──
        tc_begin("/S/ Start Block (BTF=0x78)");
        drive_block({48'hAA_BB_CC_DD_EE_FF, 8'hFB, 8'h78, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x80", xgmii_rxc == 8'h80);
        tc_check("C0 = 0xFB", xgmii_rxd[7:0] == 8'hFB);

        // ── TC3: IDLE 块解码 (BTF=0x1E) ──
        tc_begin("IDLE Block (BTF=0x1E)");
        drive_block({56'h0, 8'h07, 8'h1E, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xFF", xgmii_rxc == 8'hFF);

        // ── TC4: /T/ Lane0 解码 (BTF=0x87) ──
        tc_begin("/T/ Lane0 (BTF=0x87)");
        drive_block({56'h0, 8'hFD, 8'h87, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x01", xgmii_rxc == 8'h01);
        tc_check("T0 = 0xFD", xgmii_rxd[7:0] == 8'hFD);

        // ── TC5: /T/ Lane3 解码 (BTF=0xB4) ──
        tc_begin("/T/ Lane3 (BTF=0xB4)");
        drive_block({32'h0, 8'h33, 8'h22, 8'h11, 8'hFD, 8'hB4, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x0F", xgmii_rxc == 8'h0F);

        // ── TC6: Error BTF 解码 (BTF=0xFF) ──
        tc_begin("Error Block (BTF=0xFF)");
        drive_block({56'h0, 8'hFF, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("ctrl_err = 1", ctrl_err == 1);

        // ── TC7: /O/ Ordered Set (BTF=0x4B) ──
        tc_begin("/O/ Ordered Set (BTF=0x4B)");
        drive_block({48'h0, 8'h9C, 8'h4B, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0x80", xgmii_rxc == 8'h80);
        tc_check("C0 = 0x9C", xgmii_rxd[7:0] == 8'h9C);

        // ── TC8: 4C+4D 解码 (BTF=0x55) ──
        tc_begin("4C+4D (BTF=0x55)");
        // 66-bit block: {D2, D1, D0, C3, C2, C1, C0, BTF, SH}
        drive_block({8'hEF, 8'hDE, 8'hAD, 8'h07, 8'h07, 8'h07, 8'h07, 8'h55, 2'b10});
        repeat(3) @(posedge clk);
        tc_check("txc = 0xF0", xgmii_rxc == 8'hF0);
        tc_check("data lanes", xgmii_rxd[55:32] == 24'hEFDEAD);

        // ── TC9: SH Error (SH=11) ──
        tc_begin("Sync Header Error (SH=11)");
        drive_block({64'h0, 2'b11});
        repeat(3) @(posedge clk);
        tc_check("sh_err = 1", sh_err == 1);

        // ── TC10: MIN-DEC-02 xgmii_valid 有效握手检查 ──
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
        // 再等 1 周期: xgmii_valid_o = valid_q = 1
        @(posedge clk);
        tc_check("xgmii_valid=1 (pipeline delay 2)", xgmii_valid == 1'b1);
        @(posedge clk);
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
