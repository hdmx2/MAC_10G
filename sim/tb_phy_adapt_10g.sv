// OBSOLETE (0013): 未被顶层例化，仅自身 TB 使用；已从回归清单移除，勿新增引用。
// tb_phy_adapt_10g.sv — WBS-5-B.2 RED phase self-checking TB
// Tests functional requirements. RED stub (all 0) → expected FAIL.
// ≥10 TCs covering TX/RX DDR-SDR, control mapping, CDC, reset, handshake

`timescale 1ns / 1ps

module tb_phy_adapt_10g;

    localparam CLK_PERIOD = 6400;  // 156.25 MHz (~6.4ns)

    // DUT signals
    logic        xgmii_clk;
    logic        mac_clk;
    logic        rst_n;

    logic [31:0] xgmii_txd_o;
    logic [3:0]  xgmii_txc_o;
    logic [31:0] xgmii_rxd_i;
    logic [3:0]  xgmii_rxc_i;

    logic [63:0] tx_data_o;
    logic [7:0]  tx_ctrl_o;
    logic        tx_valid_o;
    logic        tx_ready_i;

    logic [63:0] rx_data_i;
    logic [7:0]  rx_ctrl_i;
    logic        rx_valid_i;
    logic        rx_ready_o;

    integer tc_pass, tc_fail, tc_total;

    phy_adapt_10g #(
        .DDR_DATA_WIDTH (32), .SDR_DATA_WIDTH (64),
        .CTRL_WIDTH     (4),  .CTRL_SDR_WIDTH (8)
    ) dut (
        .xgmii_clk, .mac_clk, .rst_n,
        .xgmii_txd_o, .xgmii_txc_o,
        .xgmii_rxd_i, .xgmii_rxc_i,
        .tx_data_o, .tx_ctrl_o, .tx_valid_o, .tx_ready_i,
        .rx_data_i, .rx_ctrl_i, .rx_valid_i, .rx_ready_o
    );

    initial xgmii_clk = 0;
    always #(CLK_PERIOD/2) xgmii_clk = ~xgmii_clk;

    initial mac_clk = 0;
    always #(CLK_PERIOD/2) mac_clk = ~mac_clk;

    `define TC_CHECK(cond, name) \
        tc_total++; \
        if (cond) begin tc_pass++; $display("[TC-%0d] PASS: %s", tc_total, name); \
        end else begin tc_fail++; $display("[TC-%0d] **FAIL**: %s", tc_total, name); end

    initial begin
        tc_pass = 0; tc_fail = 0; tc_total = 0;

        rst_n = 0;
        xgmii_rxd_i = 0; xgmii_rxc_i = 0;
        rx_data_i   = 0; rx_ctrl_i   = 0;
        rx_valid_i  = 0; tx_ready_i  = 0;

        repeat(15) @(posedge xgmii_clk);
        rst_n = 1;

        // ============================================================
        // TC-01: Reset clears all outputs to known state
        // (check immediately after reset release, before functional ops)
        // ============================================================
        @(posedge mac_clk); #1;
        `TC_CHECK(tx_valid_o == 0 && rx_ready_o == 0,
                  "Post-reset outputs are quiet (valid=0, ready=0)");

        repeat(9) @(posedge xgmii_clk);

        // ============================================================
        // TC-02: TX SDR→DDR data forwarding — posedge data (low 32-bit)
        // ============================================================
        @(posedge mac_clk);
        rx_data_i  = 64'hAAAA_BBBB_CCCC_DDDD;
        rx_ctrl_i  = 8'hFF;
        rx_valid_i = 1'b1;
        tx_ready_i = 1'b1;

        repeat(5) @(posedge xgmii_clk);
        #1;
        `TC_CHECK(xgmii_txd_o == 32'hCCCC_DDDD,
                  "TX DDR posedge data = SDR[31:0] (low half)");

        // ============================================================
        // TC-03: TX SDR→DDR negedge data (high 32-bit)
        // ============================================================
        @(negedge xgmii_clk); #1;
        `TC_CHECK(xgmii_txd_o == 32'hAAAA_BBBB,
                  "TX DDR negedge data = SDR[63:32] (high half)");

        // ============================================================
        // TC-04: TX txc mapping — posedge (low nibble 3:0)
        // ============================================================
        @(posedge xgmii_clk); #1;
        `TC_CHECK(xgmii_txc_o == 4'hF,
                  "TX txc posedge = SDR ctrl[3:0]");

        // ============================================================
        // TC-05: TX txc mapping — negedge (high nibble 7:4)
        // ============================================================
        @(negedge xgmii_clk); #1;
        `TC_CHECK(xgmii_txc_o == 4'hF,
                  "TX txc negedge = SDR ctrl[7:4]");

        // ============================================================
        // TC-06: RX DDR→SDR capture — assemble posedge+negedge
        // ============================================================
        rx_valid_i = 1'b0;
        tx_ready_i = 1'b1;  // enable MAC to accept TX data for TC-06~09
        repeat(5) @(posedge xgmii_clk);

        // Race-free DDR: #1 after edge flushes NBA, then drive for next edge
        @(negedge xgmii_clk);
        #1;  // flush negedge NBA
        xgmii_rxd_i = 32'h1111_2222;
        xgmii_rxc_i = 4'hA;
        @(posedge xgmii_clk);  // DUT pos_cap = 0x11112222
        #1;  // flush posedge NBA
        xgmii_rxd_i = 32'h3333_4444;
        xgmii_rxc_i = 4'hB;
        @(negedge xgmii_clk);  // DUT neg_cap = 0x33334444
        // Clear data — prevent overwriting subsequent combine cycles
        #1;
        xgmii_rxd_i = 32'h0;
        xgmii_rxc_i = 4'h0;
        // Need one more posedge for pos_dly + combine = {0x11112222, 0x33334444}
        @(posedge xgmii_clk);  // xgmii_rx_combined = 0x1111222233334444

        // Pipeline latency from DDR capture to tx_data_o = 3 mac_clk cycles
        // (capture pos+neg → pos_dly → combine → CDC s1 → CDC s2 → output)
        repeat(3) @(posedge mac_clk);
        #1;
        `TC_CHECK(tx_data_o == 64'h1111_2222_3333_4444,
                  "RX DDR→SDR assembled = {posedge, negedge}");

        // ============================================================
        // TC-07: RX rxc mapping — 4-bit DDR → 8-bit SDR
        // ============================================================
        `TC_CHECK(tx_ctrl_o == {4'hA, 4'hB},
                  "RX rxc DDR→SDR = {posedge_cap, negedge_cap}");

        // ============================================================
        // TC-08: TX valid_out asserted when data is forwarded
        // ============================================================
        `TC_CHECK(tx_valid_o == 1'b1,
                  "TX valid asserted when RX DDR data captured");

        // ============================================================
        // TC-09: RX ready asserted
        // ============================================================
        `TC_CHECK(rx_ready_o == 1'b1,
                  "RX ready asserted when not backpressured");

        // ============================================================
        // TC-10: Valid/ready handshake — tx_ready_i=0 gates tx_valid_o
        // ============================================================
        @(posedge mac_clk);
        rx_data_i  = 64'h5555_6666_7777_8888;
        rx_ctrl_i  = 8'hAA;
        rx_valid_i = 1'b1;
        tx_ready_i = 1'b0;

        repeat(8) @(posedge mac_clk);
        #1;
        `TC_CHECK(tx_valid_o == 0,
                  "TX valid deasserted when tx_ready_i=0");

        // ============================================================
        // Summary
        // ============================================================
        $display("============================================================");
        $display("SUMMARY: PASS=%0d / FAIL=%0d / TOTAL=%0d", tc_pass, tc_fail, tc_total);
        $display("GREEN phase — functional RTL, all TCs should PASS.");
        if (tc_pass == tc_total) $display("RESULT: PASS");
        else $display("RESULT: FAIL");
        $display("============================================================");

        $finish;
    end

endmodule
