// ============================================================================
// tb_pcs_64b66b_enc — 64B/66B 编码器单元测试
// WBS-3.1 | TDD: RED → GREEN → REFACTOR
// 参考: IEEE 802.3 Clause 49.2.4, DD §1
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
    wire [65:0] tx_block1;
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
        .tx_block1_o   (tx_block1),
        .tx_valid_o    (tx_valid),
        .enc_busy_o    (enc_busy)
    );

    // ── 测试辅助 ──
    integer tc_pass, tc_fail;
    integer tc_num;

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
            $display("  [FAIL] %s", name);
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

        // ── TC1: 纯数据块编码 (txc=0x00) ──
        tc_begin("Pure Data Block (txc=8'h00)");
        drive_xgmii(64'hDEADBEEFCAFEBABE, 8'h00);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 01", tx_block0[1:0] == 2'b01);
        tc_check("Payload = txd",   tx_block0[65:2] == 64'hDEADBEEFCAFEBABE);

        // ── TC2: /S/ 起始块 (txc=8'h80, txd[7:0]=8'hFB) ──
        tc_begin("/S/ Start Block (txc=8'h80, txd[7:0]=0xFB)");
        drive_xgmii({56'hAA_BB_CC_DD_EE_FF_00, 8'hFB}, 8'h80);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("Block Type = 0x78", tx_block0[9:2] == 8'h78);
        tc_check("C0 = 0xFB", tx_block0[17:10] == 8'hFB);

        // ── TC3: 全IDLE帧间隙 (txc=8'hFF) ──
        tc_begin("Full IDLE IFG (txc=8'hFF, txd all 0x07)");
        drive_xgmii(64'h0707_0707_0707_0707, 8'hFF);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("Block Type = 0x1E", tx_block0[9:2] == 8'h1E);

        // ── TC4: /T/ 终止块 Lane0 (txc=8'h01) ──
        tc_begin("/T/ Terminate Lane 0 (txc=8'h01)");
        drive_xgmii({56'h11_22_33_44_55_66_77, 8'hFD}, 8'h01);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("Block Type = 0x87", tx_block0[9:2] == 8'h87);
        tc_check("T0 = 0xFD, at Lane0", tx_block0[17:10] == 8'hFD);

        // ── TC5: /T/ 终止块 Lane3 (txc=8'h0F) ──
        tc_begin("/T/ Terminate Lane 3 (txc=8'h0F)");
        drive_xgmii({32'hAA_BB_CC_DD, 8'hFD, 8'h11, 8'h22, 8'h33}, 8'h0F);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("Block Type = 0xB4", tx_block0[9:2] == 8'hB4);

        // ── TC6: 无效tcx模式 → 错误块 (txc=8'hAA) ──
        tc_begin("Invalid txc Pattern → Error Block (txc=8'hAA)");
        drive_xgmii(64'h0, 8'hAA);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("Block Type = 0xFF (ERROR)", tx_block0[9:2] == 8'hFF);

        // ── TC7: 4C+4D (txc=8'hF0) ──
        tc_begin("4C+4D Block (txc=8'hF0)");
        drive_xgmii({32'h0707_0707, 32'hDEAD_BEEF}, 8'hF0);
        repeat(3) @(posedge clk);
        tc_check("Block Type = 0x55", tx_block0[9:2] == 8'h55);

        // ── TC8: 1C+7D (txc=8'h80, /O/ Ordered Set) ──
        tc_begin("/O/ Ordered Set (txc=8'h80, txd[7:0]=0x9C)");
        drive_xgmii({56'hAA_BB_CC_DD_EE_FF_11, 8'h9C}, 8'h80);
        repeat(3) @(posedge clk);
        tc_check("Sync Header = 10", tx_block0[1:0] == 2'b10);
        tc_check("C0 = 0x9C", tx_block0[17:10] == 8'h9C);

        // ── 汇总 ──
        $display("\n===========================================");
        $display("  RESULT: PASS=%0d  FAIL=%0d", tc_pass, tc_fail);
        $display("===========================================");
        if (tc_fail == 0)
            $display("RESULT: PASS — ALL TESTS PASSED");
        else
            $display("RESULT: FAIL — %0d TESTS FAILED", tc_fail);

        $finish;
    end

    // 波形输出 (VCD)
    initial begin
        $dumpfile("tb_pcs_64b66b_enc.vcd");
        $dumpvars(0, tb_pcs_64b66b_enc);
    end

endmodule
