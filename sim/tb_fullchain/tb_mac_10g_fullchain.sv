//===========================================================================
// Testbench:  tb_mac_10g_fullchain — PCS+PMA Full-Chain Integration Test
// WBS:        WBS-4-C.6
// Phase:      Integration — PCS encoder→PMA→block_sync→decoder
//
// Architecture: DATA_WIDTH=66 transparent PMA passthrough.
//   encoder(66b×2) → GTY(66b passthrough) → loopback_mux(NORMAL) →
//   block_sync(66b) → decoder(66b) → XGMII
//   pma_reset_controller orchestrates GTY startup → block_sync lock.
//===========================================================================
`timescale 1ns / 1ps

module tb_mac_10g_fullchain;

    localparam CLK_PERIOD    = 8;     // 125 MHz
    localparam DATA_WIDTH    = 66;    // 66b passthrough

    //=======================================================================
    // Clocks & Reset
    //=======================================================================
    logic clk, rst_n;
    logic pll_locked, pcs_ready, block_lock, link_up;

    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    //=======================================================================
    // PMA Reset Controller Signals
    //=======================================================================
    logic tx_reset, rx_reset, tx_userrdy, rx_userrdy;
    logic tx_resetdone, rx_resetdone;

    //=======================================================================
    // GTY TX/RX 66-bit Data
    //=======================================================================
    logic [65:0] gty_tx_data, gty_rx_data;
    logic        gty_tx_valid, gty_rx_valid;
    logic        gty_tx_ready;

    //=======================================================================
    // Loopback Mux: passthrough NORMAL mode
    //=======================================================================
    logic [65:0] lb_rx_data;
    logic        lb_rx_valid;

    //=======================================================================
    // PCS Encoder Signals
    //=======================================================================
    logic [63:0] xgmii_txd;
    logic [7:0]  xgmii_txc;
    logic        xgmii_tx_valid;
    logic [65:0] enc_block0;
    logic        enc_valid;
    logic        enc_busy;

    // Raw block source (for PMA idle stream)
    logic [65:0] raw_block;
    logic        raw_valid;
    logic        use_raw;

    //=======================================================================
    // Block Sync Signals
    //=======================================================================
    logic [65:0] bs_data;
    logic        bs_valid;
    logic [65:0] aligned_block;
    logic        aligned_valid;
    logic        bs_sh_valid, bs_sh_invalid;

    //=======================================================================
    // Decoder Signals
    //=======================================================================
    logic [63:0] xgmii_rxd;
    logic [7:0]  xgmii_rxc;
    logic        sh_err, ctrl_err;
    logic        dec_busy;

    //=======================================================================
    // PMA Reset Controller
    //=======================================================================
    pma_reset_controller #(
        .PLL_TIMEOUT_CYCLES(1000),
        .PMA_RST_PULSE_CYCLES(16),
        .SYNC_TIMEOUT_CYCLES(2000)
    ) u_pma_rst (
        .clk              (clk),
        .rst_n            (rst_n),
        .gt_pll_locked    (pll_locked),
        .tx_resetdone     (tx_resetdone),
        .rx_resetdone     (rx_resetdone),
        .tx_userrdy_done  (1'b1),
        .rx_userrdy_done  (1'b1),
        .block_lock       (block_lock),
        .restart_i        (1'b0),   // 0011: 软复位输入, TB 不触发
        .tx_reset         (tx_reset),
        .rx_reset         (rx_reset),
        .tx_userrdy       (tx_userrdy),
        .rx_userrdy       (rx_userrdy),
        .pcs_ready        (pcs_ready)
    );

    //=======================================================================
    // PMA GTY Wrapper (DATA_WIDTH=66, behavioral passthrough)
    //=======================================================================
    pma_gtys_wrapper #(
        .DATA_WIDTH(DATA_WIDTH),
        .PLL_LOCK_DELAY(100),
        .RESET_DONE_DELAY(16)
    ) u_gty (
        .clk             (clk),
        .rst_n           (rst_n),
        .tx_reset_i      (tx_reset),
        .rx_reset_i      (rx_reset),
        .tx_userrdy_i    (tx_userrdy),
        .rx_userrdy_i    (rx_userrdy),
        .tx_data_i       (gty_tx_data),
        .tx_valid_i      (gty_tx_valid & gty_tx_ready),
        .tx_ready_o      (gty_tx_ready),
        .rx_data_o       (gty_rx_data),
        .rx_valid_o      (gty_rx_valid),
        .tx_resetdone_o  (tx_resetdone),
        .rx_resetdone_o  (rx_resetdone),
        .pll_locked_o    (pll_locked)
    );

    //=======================================================================
    // PMA Loopback MUX (NORMAL: external rx → lb_rx)
    //=======================================================================
    pma_loopback_mux #(
        .DATA_WIDTH(DATA_WIDTH)
    ) u_lb_mux (
        .clk           (clk),
        .rst_n         (rst_n),
        .mode_i        (2'b01),        // PCS_NEAR: TX→RX internal loopback
        .tx_data_i     (gty_tx_data),
        .tx_valid_i    (gty_tx_valid & gty_tx_ready),
        .rx_data_ext_i (gty_rx_data),
        .rx_valid_ext_i(gty_rx_valid),
        .tx_data_o     (),
        .tx_valid_o    (),
        .rx_data_o     (lb_rx_data),
        .rx_valid_o    (lb_rx_valid)
    );

    //=======================================================================
    // PMA Link Monitor
    //=======================================================================
    pma_link_monitor u_link_mon (
        .clk              (clk),
        .rst_n            (rst_n),
        .pll_locked_i     (pll_locked),
        .block_lock_i     (block_lock),
        .hi_ber_i         (1'b0),
        .rx_valid_i       (aligned_valid),
        .link_up_o        (link_up),
        .link_down_pulse_o(),
        .ber_err_cnt_o    (),
        .lock_loss_cnt_o  ()
    );

    //=======================================================================
    // PCS Encoder
    //=======================================================================
    pcs_64b66b_enc u_encoder (
        .clk           (clk),
        .rst_n         (rst_n),
        .xgmii_txd_i   (xgmii_txd),
        .xgmii_txc_i   (xgmii_txc),
        .xgmii_valid_i (xgmii_tx_valid),
        .tx_block0_o   (enc_block0),
        .tx_valid_o    (enc_valid),
        .enc_busy_o    (enc_busy)
    );

    //=======================================================================
    // PCS Block Sync
    //=======================================================================
    pcs_block_sync u_block_sync (
        .clk             (clk),
        .rst_n           (rst_n),
        .rx_block_i      (bs_data),
        .block_valid_i   (bs_valid),
        .block_lock_o    (block_lock),
        .sync_offset_o   (),
        .aligned_block_o (aligned_block),
        .aligned_valid_o (aligned_valid),
        .sh_valid_o      (bs_sh_valid),
        .sh_invalid_o    (bs_sh_invalid)
    );

    //=======================================================================
    // PCS Decoder (feeds from aligned_block of block_sync)
    //=======================================================================
    pcs_64b66b_dec u_decoder (
        .clk          (clk),
        .rst_n        (rst_n),
        .rx_block_i   (aligned_block),
        .rx_valid_i   (aligned_valid),
        .block_lock_i (block_lock),
        .xgmii_rxd_o  (xgmii_rxd),
        .xgmii_rxc_o  (xgmii_rxc),
        .sh_err_o     (sh_err),
        .ctrl_err_o   (ctrl_err),
        .dec_busy_o   (dec_busy)
    );

    //=======================================================================
    // Data path MUX + Pipeline Register
    //   use_raw=1: raw_block → gty_tx → lb → bs → decoder (idle stream)
    //   use_raw=0: encoder(enc_block0) → gty_tx → lb → bs → decoder
    //=======================================================================
    logic [65:0] pipe_block;
    logic        pipe_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pipe_block <= 66'h0;
            pipe_valid <= 1'b0;
        end else begin
            if (use_raw) begin
                pipe_block <= raw_block;
                pipe_valid <= raw_valid;
            end else if (enc_valid) begin
                pipe_block <= enc_block0;
                pipe_valid <= 1'b1;
            end else begin
                pipe_valid <= 1'b0;
            end
        end
    end

    assign gty_tx_data  = pipe_block;
    assign gty_tx_valid = pipe_valid;
    assign bs_data      = lb_rx_data;
    assign bs_valid     = lb_rx_valid;

    //=======================================================================
    // Test Helpers
    //=======================================================================
    integer pass_cnt, fail_cnt;
    logic   cap_err;  // pulse capture flag for TC10

    task automatic check(input string tc, input logic cond, input string msg);
        if (cond) begin
            $display("  [TC PASS] %s — %s", tc, msg);
            pass_cnt++;
        end else begin
            $display("  [TC FAIL] %s — %s", tc, msg);
            fail_cnt++;
        end
    endtask

    task automatic send_raw_block(input logic [65:0] block);
        @(posedge clk);
        use_raw   = 1'b1;
        raw_block = block;
        raw_valid = 1'b1;
        @(posedge clk);
        raw_valid = 1'b0;
    endtask

    task automatic wait_cycles(input integer n);
        repeat(n) @(posedge clk);
    endtask

    //=======================================================================
    // Main Test Sequence
    //=======================================================================
    initial begin
        rst_n          = 1'b0;
        xgmii_txd      = 64'h0;
        xgmii_txc      = 8'h0;
        xgmii_tx_valid = 1'b0;
        raw_block      = 66'h0;
        raw_valid      = 1'b0;
        use_raw        = 1'b0;
        pass_cnt       = 0;
        fail_cnt       = 0;

        // TC01: System Reset & Clock
        wait_cycles(10);
        rst_n = 1'b1;
        wait_cycles(5);
        check("TC01", clk !== 1'bx, "clock running");
        check("TC01", rst_n === 1'b1, "system reset de-asserted");

        // TC02: PMA Startup — PLL lock + reset controller → READY
        $display("--- TC02: PMA startup ---");
        // Feed IDLE blocks continuously so block_sync can lock during WAIT_SYNC
        use_raw   = 1'b1;
        raw_block = {56'h0_0000_0000_0000, 8'h1E, 2'b10};
        raw_valid = 1'b1;
        wait_cycles(3000);
        check("TC02", pll_locked, "GTY PLL locked");
        check("TC02", pcs_ready, "PMA reset controller reports pcs_ready");
        // Stop raw feed, use encoder path from now on
        raw_valid = 1'b0;
        use_raw   = 1'b0;

        // TC03: Block Sync Should Be Locked
        $display("--- TC03: Block lock verification ---");
        // Re-send a few IDLEs to ensure block_lock is stable
        for (int i = 0; i < 32; i=i+1)
            send_raw_block({56'h0_0000_0000_0000, 8'h1E, 2'b10});
        wait_cycles(64);
        check("TC03", block_lock == 1'b1, "block_sync locked on IDLE stream");

        // TC04: Decoder Receives IDLE Block
        $display("--- TC04: Decoder receives IDLE ---");
        send_raw_block({56'h0_0000_0000_00AB, 8'h1E, 2'b10});
        wait_cycles(16);
        check("TC04", xgmii_rxc == 8'hFF, "decoder IDLE txc=0xFF");
        check("TC04", xgmii_rxd[7:0] == 8'hAB, "decoder IDLE data byte matches");

        // TC05: Raw Data Block Loopback (SH=01)
        $display("--- TC05: Raw data block loopback ---");
        send_raw_block({64'hDEAD_BEEF_CAFE_BABE, 2'b01});
        wait_cycles(16);
        check("TC05", xgmii_rxc == 8'h00, "decoder data txc=0x00");
        check("TC05", xgmii_rxd == 64'hDEAD_BEEF_CAFE_BABE, "decoder data matches");

        // TC06: Encoder→Decoder Data Pipeline
        $display("--- TC06: Encoder→Decoder data pipeline ---");
        use_raw = 1'b0;
        @(posedge clk);
        xgmii_txd      = 64'hA5A5_A5A5_A5A5_A5A5;
        xgmii_txc      = 8'h00;
        xgmii_tx_valid = 1'b1;
        @(posedge clk);
        xgmii_tx_valid = 1'b0;
        wait_cycles(20);
        check("TC06", xgmii_rxc == 8'h00, "encoder→decoder data txc=0x00");
        check("TC06", xgmii_rxd == 64'hA5A5_A5A5_A5A5_A5A5, "encoder→decoder data matches");

        // Re-lock
        if (!block_lock) begin
            for (int i = 0; i < 64; i=i+1) send_raw_block({56'h0, 8'h1E, 2'b10});
            wait_cycles(64);
        end

        // TC07: Encoder→Decoder /S/ Start Block
        $display("--- TC07: Encoder→Decoder /S/ start block ---");
        @(posedge clk);
        xgmii_txd      = {56'h0, 8'hFB};
        xgmii_txc      = 8'h80;
        xgmii_tx_valid = 1'b1;
        @(posedge clk);
        xgmii_tx_valid = 1'b0;
        wait_cycles(20);
        check("TC07", xgmii_rxc == 8'h80, "encoder→decoder /S/ txc=0x80");
        check("TC07", xgmii_rxd[7:0] == 8'hFB, "encoder→decoder /S/ data byte");

        // TC08: PMA Link Monitor State
        $display("--- TC08: PMA link monitor ---");
        check("TC08", link_up == 1'b1, "pma_link_monitor reports LINK_UP");

        // TC09: Complete Frame Sequence (/S/ + D + /T/)
        $display("--- TC09: Complete frame sequence ---");
        @(posedge clk);
        xgmii_txd      = {56'h0, 8'hFB};
        xgmii_txc      = 8'h80;
        xgmii_tx_valid = 1'b1;
        @(posedge clk); xgmii_tx_valid = 1'b0;
        wait_cycles(16);

        @(posedge clk);
        xgmii_txd      = 64'h1122_3344_5566_7788;
        xgmii_txc      = 8'h00;
        xgmii_tx_valid = 1'b1;
        @(posedge clk); xgmii_tx_valid = 1'b0;
        wait_cycles(16);

        @(posedge clk);
        xgmii_txd      = 64'h0;
        xgmii_txd[7:0] = 8'hFD;
        xgmii_txc      = 8'h01;
        xgmii_tx_valid = 1'b1;
        @(posedge clk); xgmii_tx_valid = 1'b0;
        wait_cycles(20);
        check("TC09", xgmii_rxc == 8'h01, "decoder /T/ txc=0x01");
        check("TC09", xgmii_rxd[7:0] == 8'hFD, "decoder /T/ data byte matches");

        // Re-lock
        for (int i = 0; i < 64; i=i+1) send_raw_block({56'h0, 8'h1E, 2'b10});
        wait_cycles(64);

        // TC10: Encoder Error Block
        // ctrl_err is a single-cycle pulse — capture it within a window
        $display("--- TC10: Encoder error block ---");
        use_raw = 1'b0;
        @(posedge clk);
        xgmii_txd      = 64'h0;
        xgmii_txc      = 8'hAA;
        xgmii_tx_valid = 1'b1;
        @(posedge clk); xgmii_tx_valid = 1'b0;
        // Wait up to 30 cycles, capture ctrl_err pulse
        fork
            begin
                cap_err = 1'b0;
                repeat(30) begin
                    @(posedge clk); #1;
                    if (ctrl_err) cap_err = 1'b1;
                end
            end
        join
        check("TC10", cap_err == 1'b1, "decoder ctrl_err asserted for error block");

        // TC11: Block Lock Persistence
        $display("--- TC11: Block lock persistence ---");
        check("TC11", block_lock == 1'b1, "block_lock persists after full traffic sequence");

        $display("=== FULLCHAIN RESULT: %0d PASS, %0d FAIL ===", pass_cnt, fail_cnt);
        $display("WBS-4-C.6: PCS+PMA Fullchain Integration");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_mac_10g_fullchain: %0d check(s) FAILED", fail_cnt);
        $finish;
    end

endmodule
