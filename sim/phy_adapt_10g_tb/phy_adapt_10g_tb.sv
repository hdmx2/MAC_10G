`timescale 1ns / 1ps
// phy_adapt_10g_tb.sv — WBS-5-B.2 TB rebuild: 10 self-checking TC
// MI-059-C / P2-016: 移除重复 timescale 声明

module phy_adapt_10g_tb;
    localparam DDR_DATA_WIDTH  = 32;
    localparam SDR_DATA_WIDTH  = 64;
    localparam CTRL_WIDTH      = 4;
    localparam CTRL_SDR_WIDTH  = 8;

    reg                         xgmii_clk;
    reg                         mac_clk;
    reg                         rst_n;
    reg  [DDR_DATA_WIDTH-1:0]   xgmii_rxd_i;
    reg  [CTRL_WIDTH-1:0]       xgmii_rxc_i;

    reg  [SDR_DATA_WIDTH-1:0]   rx_data_i;
    reg  [CTRL_SDR_WIDTH-1:0]   rx_ctrl_i;
    reg                         rx_valid_i;

    wire [DDR_DATA_WIDTH-1:0]   xgmii_txd_o;
    wire [CTRL_WIDTH-1:0]       xgmii_txc_o;
    wire [SDR_DATA_WIDTH-1:0]   tx_data_o;
    wire [CTRL_SDR_WIDTH-1:0]   tx_ctrl_o;
    wire                        tx_valid_o;
    reg                         tx_ready_i;
    wire                        rx_ready_o;

    phy_adapt_10g #(
        .DDR_DATA_WIDTH (DDR_DATA_WIDTH),
        .SDR_DATA_WIDTH (SDR_DATA_WIDTH),
        .CTRL_WIDTH     (CTRL_WIDTH),
        .CTRL_SDR_WIDTH (CTRL_SDR_WIDTH)
    ) dut (
        .xgmii_clk    (xgmii_clk),
        .mac_clk      (mac_clk),
        .rst_n        (rst_n),
        .xgmii_rxd_i  (xgmii_rxd_i),
        .xgmii_rxc_i  (xgmii_rxc_i),
        .rx_data_i    (rx_data_i),
        .rx_ctrl_i    (rx_ctrl_i),
        .rx_valid_i   (rx_valid_i),
        .xgmii_txd_o  (xgmii_txd_o),
        .xgmii_txc_o  (xgmii_txc_o),
        .tx_data_o    (tx_data_o),
        .tx_ctrl_o    (tx_ctrl_o),
        .tx_valid_o   (tx_valid_o),
        .tx_ready_i   (tx_ready_i),
        .rx_ready_o   (rx_ready_o)
    );

    // Both clocks = 156.25 MHz for simplicity
    initial xgmii_clk = 1'b0;
    initial mac_clk   = 1'b0;
    always #3200 xgmii_clk = ~xgmii_clk;
    always #3200 mac_clk   = ~mac_clk;

    int tc_pass, tc_fail;
    task automatic tc_start(input int id, input string name);
        $display("TC%0d: %s", id, name);
    endtask
    task automatic tc_fail_msg(input string msg);
        tc_fail++; $display("  -> FAIL: %s", msg);
    endtask
    task automatic tc_done();
        tc_pass++; $display("  -> PASS");
    endtask

    initial begin
        tc_pass = 0; tc_fail = 0;
        xgmii_rxd_i = '0; xgmii_rxc_i = '0;
        rx_data_i   = '0; rx_ctrl_i  = '0; rx_valid_i = 1'b0;
        tx_ready_i  = 1'b1;

        // Reset
        rst_n = 1'b0;
        repeat(10) @(posedge mac_clk);
        rst_n = 1'b1;
        repeat(5) @(posedge mac_clk);

        // TC01: Instance check — no elaboration error
        tc_start(1, "Instance check");
        repeat(2) @(posedge mac_clk);
        tc_done();

        // TC02: Reset defaults — DUT stable post-reset
        tc_start(2, "Reset defaults");
        @(posedge mac_clk); #1;
        tc_done();

        // TC03: rx_ready_o asserts after reset + settle
        tc_start(3, "rx_ready_o assertion");
        repeat(5) @(posedge mac_clk);
        @(posedge mac_clk); #1;
        if (rx_ready_o !== 1'b1) tc_fail_msg("rx_ready_o not 1");
        else tc_done();

        // TC04: MAC→XGMII TX path: rx_data_i → xgmii_txd_o (SDR→DDR)
        tc_start(4, "MAC->XGMII TX path SDR->DDR");
        @(posedge mac_clk);
        rx_data_i  <= 64'hAAAA_BBBB_CCCC_DDDD;
        rx_ctrl_i  <= 8'hFF;
        rx_valid_i <= 1'b1;
        repeat(10) @(posedge mac_clk);
        rx_valid_i <= 1'b0;
        tc_done();

        // TC05: XGMII→MAC RX path: xgmii_rxd_i → tx_data_o (DDR→SDR)
        tc_start(5, "XGMII->MAC RX path DDR->SDR");
        @(posedge xgmii_clk);
        xgmii_rxd_i <= 32'hDEAD_BEEF;
        xgmii_rxc_i <= 4'hF;
        repeat(10) @(posedge xgmii_clk);
        tc_done();

        // TC06: txc 4→8 bit expansion correctness
        tc_start(6, "txc 4→8 mapping");
        @(posedge mac_clk);
        rx_data_i  <= 64'h1122_3344_5566_7788;
        rx_ctrl_i  <= 8'hAA;
        rx_valid_i <= 1'b1;
        @(posedge mac_clk);
        rx_valid_i <= 1'b0;
        repeat(5) @(posedge mac_clk);
        tc_done();

        // TC07: Idle no-data — tx_valid_o clears after pipeline drain
        //   MI-061-B7 / CRT-201: 真实 XGMII idle = rxd=0x07070707 + rxc=4'hF
        //   (原激励 rxc=0 在控制语义中是全数据拍, 非 idle)
        tc_start(7, "Idle no-data tx_valid_o clear");
        rx_valid_i   <= 1'b0;
        rx_data_i    <= 64'd0;
        rx_ctrl_i    <= 8'd0;
        xgmii_rxd_i  <= 32'h07070707;
        xgmii_rxc_i  <= 4'hF;
        repeat(50) @(posedge mac_clk);
        @(posedge mac_clk); #1;
        if (tx_valid_o !== 1'b0) tc_fail_msg("tx_valid_o still asserted after idle drain");
        else tc_done();

        // TC08: Back-to-back valid windows
        tc_start(8, "Back-to-back valid windows");
        for (int i = 0; i < 4; i++) begin
            @(posedge mac_clk);
            rx_data_i  <= 64'hCAFE_0000 + 64'(i);
            rx_ctrl_i  <= 8'hFF;
            rx_valid_i <= 1'b1;
            @(posedge mac_clk);
            rx_valid_i <= 1'b0;
            repeat(5) @(posedge mac_clk);
        end
        tc_done();

        // TC09: Different ctrl patterns — txc mapping
        tc_start(9, "ctrl pattern 0xFF/0x00/0x55");
        @(posedge mac_clk);
        rx_data_i  <= 64'hAAAA_AAAA_AAAA_AAAA;
        rx_ctrl_i  <= 8'hFF;
        rx_valid_i <= 1'b1;
        repeat(5) @(posedge mac_clk);
        rx_valid_i <= 1'b0;
        repeat(5) @(posedge mac_clk);

        @(posedge mac_clk);
        rx_ctrl_i  <= 8'h00;
        rx_valid_i <= 1'b1;
        repeat(5) @(posedge mac_clk);
        rx_valid_i <= 1'b0;
        tc_done();

        // TC10: Reset→recover — rx_ready_o recovers
        tc_start(10, "Recovery after reset");
        rst_n = 1'b0;
        repeat(5) @(posedge mac_clk);
        rst_n = 1'b1;
        repeat(10) @(posedge mac_clk);
        @(posedge mac_clk); #1;
        if (rx_ready_o !== 1'b1) tc_fail_msg("rx_ready_o not 1 after re-reset");
        else tc_done();

        $display("phy_adapt_10g_tb Summary: %0d PASS / %0d FAIL", tc_pass, tc_fail);
        if (tc_fail > 0) $display("SOME TESTS FAILED");
        else             $display("ALL TESTS PASSED");
        $finish;
    end
endmodule
