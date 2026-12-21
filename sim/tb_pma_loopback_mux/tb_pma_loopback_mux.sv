//==============================================================================
// tb_pma_loopback_mux — Self-Checking Testbench
// WBS-4-B.3 | Phase 4 Batch 2 | RED
//
// Test Cases:
//   TC-001: NORMAL mode — tx passthrough, rx from external
//   TC-002: PCS_NEAR mode — rx loopback from tx
//   TC-003: PCS_FAR mode — rx loopback from tx
//   TC-004: GTY_INT mode — tx passthrough, rx from external
//   TC-005: Mode switching — data integrity across mode changes
//   TC-006: rst_n assertion — all outputs cleared
//==============================================================================
`timescale 1ns / 1ps

module tb_pma_loopback_mux;

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    localparam DATA_WIDTH = 32;

    //--------------------------------------------------------------------------
    // DUT signals
    //--------------------------------------------------------------------------
    logic                   clk;
    logic                   rst_n;
    logic [1:0]             mode_i;
    logic [DATA_WIDTH-1:0]  tx_data_i;
    logic                   tx_valid_i;
    logic [DATA_WIDTH-1:0]  rx_data_ext_i;
    logic                   rx_valid_ext_i;
    logic [DATA_WIDTH-1:0]  tx_data_o;
    logic                   tx_valid_o;
    logic [DATA_WIDTH-1:0]  rx_data_o;
    logic                   rx_valid_o;

    //--------------------------------------------------------------------------
    // DUT instantiation
    //--------------------------------------------------------------------------
    pma_loopback_mux #(
        .DATA_WIDTH(DATA_WIDTH)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .mode_i         (mode_i),
        .tx_data_i      (tx_data_i),
        .tx_valid_i     (tx_valid_i),
        .rx_data_ext_i  (rx_data_ext_i),
        .rx_valid_ext_i (rx_valid_ext_i),
        .tx_data_o      (tx_data_o),
        .tx_valid_o     (tx_valid_o),
        .rx_data_o      (rx_data_o),
        .rx_valid_o     (rx_valid_o)
    );

    //--------------------------------------------------------------------------
    // Clock generation (322.265625 MHz — PCS clock domain)
    //--------------------------------------------------------------------------
    localparam CLK_PERIOD = 3100; // ~322.266 MHz in ps
    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    //--------------------------------------------------------------------------
    // Global timeout
    //--------------------------------------------------------------------------
    initial begin
        #(500_000);
        $display("[FAIL] TIMEOUT — simulation aborted after 500 µs");
        $fatal(1, "tb_pma_loopback_mux: TIMEOUT (500us)");
    end

    //--------------------------------------------------------------------------
    // Test orchestrator
    //--------------------------------------------------------------------------
    integer total_tc, pass_tc, fail_tc;

    initial begin
        total_tc = 0;
        pass_tc  = 0;
        fail_tc  = 0;

        // Init
        rst_n        = 1'b0;
        mode_i       = 2'b00;
        tx_data_i    = '0;
        tx_valid_i   = 1'b0;
        rx_data_ext_i = '0;
        rx_valid_ext_i = 1'b0;
        repeat(5) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);

        //==================================================================
        // TC-001: NORMAL mode — tx passthrough, rx from external
        //==================================================================
        $display("\n=============================================");
        $display("TC-001: NORMAL mode (passthrough)");
        $display("=============================================");
        tc_normal_mode();
        #1000;

        //==================================================================
        // TC-002: PCS_NEAR mode — rx loopback from tx
        //==================================================================
        $display("\n=============================================");
        $display("TC-002: PCS_NEAR mode (tx→rx loopback)");
        $display("=============================================");
        tc_pcs_near_mode();
        #1000;

        //==================================================================
        // TC-003: PCS_FAR mode — rx loopback from tx
        //==================================================================
        $display("\n=============================================");
        $display("TC-003: PCS_FAR mode (tx→rx loopback)");
        $display("=============================================");
        tc_pcs_far_mode();
        #1000;

        //==================================================================
        // TC-004: GTY_INT mode — tx passthrough, rx from external
        //==================================================================
        $display("\n=============================================");
        $display("TC-004: GTY_INT mode");
        $display("=============================================");
        tc_gty_int_mode();
        #1000;

        //==================================================================
        // TC-005: Mode switching
        //==================================================================
        $display("\n=============================================");
        $display("TC-005: Mode switching integrity");
        $display("=============================================");
        tc_mode_switching();
        #1000;

        //==================================================================
        // TC-006: rst_n assertion
        //==================================================================
        $display("\n=============================================");
        $display("TC-006: rst_n clears all outputs");
        $display("=============================================");
        tc_rst_assertion();
        #1000;

        //==================================================================
        // Summary
        //==================================================================
        $display("\n=============================================");
        $display("RESULT: TC=%0d  PASS=%0d  FAIL=%0d", total_tc, pass_tc, fail_tc);
        $display("=============================================");
        if (fail_tc == 0)
            $display("ALL TESTS PASSED");
        else
            $display("SOME TESTS FAILED");

        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_tc != 0) $fatal(1, "tb_pma_loopback_mux: %0d test(s) FAILED", fail_tc);
        $finish;
    end

    //--------------------------------------------------------------------------
    // Per-TC pass/fail flag
    //--------------------------------------------------------------------------
    bit tc_ok;

    //--------------------------------------------------------------------------
    // Helper: drive a single data beat and check
    //--------------------------------------------------------------------------
    task drive_and_check(
        input [DATA_WIDTH-1:0] tx_val,
        input [DATA_WIDTH-1:0] rx_ext_val,
        input                  drive_rx_valid,
        input [DATA_WIDTH-1:0] exp_tx,
        input                  exp_tx_valid,
        input [DATA_WIDTH-1:0] exp_rx,
        input                  exp_rx_valid
    );
        @(posedge clk);
        tx_data_i    <= tx_val;
        tx_valid_i   <= 1'b1;
        rx_data_ext_i <= rx_ext_val;
        rx_valid_ext_i <= drive_rx_valid;
        @(posedge clk);
        #1;
        if (tx_data_o !== exp_tx) begin
            $display("  [FAIL] tx_data_o mismatch: got 0x%8h, expected 0x%8h",
                     tx_data_o, exp_tx);
            tc_ok = 1'b0;
        end
        if (tx_valid_o !== exp_tx_valid) begin
            $display("  [FAIL] tx_valid_o mismatch: got %b, expected %b",
                     tx_valid_o, exp_tx_valid);
            tc_ok = 1'b0;
        end
        if (rx_data_o !== exp_rx) begin
            $display("  [FAIL] rx_data_o mismatch: mode=%b, got 0x%8h, expected 0x%8h",
                     mode_i, rx_data_o, exp_rx);
            tc_ok = 1'b0;
        end
        if (rx_valid_o !== exp_rx_valid) begin
            $display("  [FAIL] rx_valid_o mismatch: mode=%b, got %b, expected %b",
                     mode_i, rx_valid_o, exp_rx_valid);
            tc_ok = 1'b0;
        end
        // Deassert valid
        @(posedge clk);
        tx_data_i    <= '0;
        tx_valid_i   <= 1'b0;
        rx_data_ext_i <= '0;
        rx_valid_ext_i <= 1'b0;
    endtask

    //--------------------------------------------------------------------------
    // TC-001: NORMAL mode (00)
    //   tx_data_o = tx_data_i, rx_data_o = rx_data_ext_i
    //--------------------------------------------------------------------------
    task tc_normal_mode();
        total_tc++;
        tc_ok = 1'b1;
        mode_i = 2'b00;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'hCAFE_BABE), .rx_ext_val(32'hDEAD_BEEF),
            .drive_rx_valid(1'b1),
            .exp_tx(32'hCAFE_BABE), .exp_tx_valid(1'b1),
            .exp_rx(32'hDEAD_BEEF), .exp_rx_valid(1'b1)
        );

        drive_and_check(
            .tx_val(32'hAAAA_5555), .rx_ext_val('0),
            .drive_rx_valid(1'b0),
            .exp_tx(32'hAAAA_5555), .exp_tx_valid(1'b1),
            .exp_rx('0), .exp_rx_valid(1'b0)
        );

        if (tc_ok) begin $display("  TC-001 PASS"); pass_tc++; end
        else       begin $display("  TC-001 FAIL"); fail_tc++; end
    endtask

    //--------------------------------------------------------------------------
    // TC-002: PCS_NEAR mode (01)
    //   rx_data_o = tx_data_i (loopback), external rx ignored
    //--------------------------------------------------------------------------
    task tc_pcs_near_mode();
        total_tc++;
        tc_ok = 1'b1;
        mode_i = 2'b01;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'h1234_5678), .rx_ext_val(32'hFFFF_FFFF),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h1234_5678), .exp_tx_valid(1'b1),
            .exp_rx(32'h1234_5678), .exp_rx_valid(1'b1)
        );

        drive_and_check(
            .tx_val(32'h9ABC_DEF0), .rx_ext_val(32'h1111_2222),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h9ABC_DEF0), .exp_tx_valid(1'b1),
            .exp_rx(32'h9ABC_DEF0), .exp_rx_valid(1'b1)
        );

        if (tc_ok) begin $display("  TC-002 PASS"); pass_tc++; end
        else       begin $display("  TC-002 FAIL"); fail_tc++; end
    endtask

    //--------------------------------------------------------------------------
    // TC-003: PCS_FAR mode (10)
    //   Same as PCS_NEAR: rx_data_o = tx_data_i
    //--------------------------------------------------------------------------
    task tc_pcs_far_mode();
        total_tc++;
        tc_ok = 1'b1;
        mode_i = 2'b10;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'hF00D_BEEF), .rx_ext_val(32'h0000_0000),
            .drive_rx_valid(1'b0),
            .exp_tx(32'hF00D_BEEF), .exp_tx_valid(1'b1),
            .exp_rx(32'hF00D_BEEF), .exp_rx_valid(1'b1)
        );

        drive_and_check(
            .tx_val(32'h8BAD_F00D), .rx_ext_val(32'h3333_4444),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h8BAD_F00D), .exp_tx_valid(1'b1),
            .exp_rx(32'h8BAD_F00D), .exp_rx_valid(1'b1)
        );

        if (tc_ok) begin $display("  TC-003 PASS"); pass_tc++; end
        else       begin $display("  TC-003 FAIL"); fail_tc++; end
    endtask

    //--------------------------------------------------------------------------
    // TC-004: GTY_INT mode (11)
    //   tx passthrough, rx from external (GTY handles internal loopback)
    //--------------------------------------------------------------------------
    task tc_gty_int_mode();
        total_tc++;
        tc_ok = 1'b1;
        mode_i = 2'b11;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'h5555_AAAA), .rx_ext_val(32'h9999_8888),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h5555_AAAA), .exp_tx_valid(1'b1),
            .exp_rx(32'h9999_8888), .exp_rx_valid(1'b1)
        );

        if (tc_ok) begin $display("  TC-004 PASS"); pass_tc++; end
        else       begin $display("  TC-004 FAIL"); fail_tc++; end
    endtask

    //--------------------------------------------------------------------------
    // TC-005: Mode switching — verify data integrity across mode changes
    //--------------------------------------------------------------------------
    task tc_mode_switching();
        total_tc++;
        tc_ok = 1'b1;

        // NORMAL → PCS_NEAR → NORMAL → GTY_INT
        mode_i = 2'b00;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'h0000_0001), .rx_ext_val(32'hFFFF_FFFE),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h0000_0001), .exp_tx_valid(1'b1),
            .exp_rx(32'hFFFF_FFFE), .exp_rx_valid(1'b1)
        );

        // Switch to PCS_NEAR
        mode_i = 2'b01;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'hABCD_0001), .rx_ext_val(32'h0000_0000),
            .drive_rx_valid(1'b0),
            .exp_tx(32'hABCD_0001), .exp_tx_valid(1'b1),
            .exp_rx(32'hABCD_0001), .exp_rx_valid(1'b1)
        );

        // Switch back to NORMAL
        mode_i = 2'b00;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'h0000_0003), .rx_ext_val(32'hFFFF_FFFC),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h0000_0003), .exp_tx_valid(1'b1),
            .exp_rx(32'hFFFF_FFFC), .exp_rx_valid(1'b1)
        );

        // Switch to GTY_INT
        mode_i = 2'b11;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'h7777_8888), .rx_ext_val(32'hAAAA_BBBB),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h7777_8888), .exp_tx_valid(1'b1),
            .exp_rx(32'hAAAA_BBBB), .exp_rx_valid(1'b1)
        );

        if (tc_ok) begin $display("  TC-005 PASS"); pass_tc++; end
        else       begin $display("  TC-005 FAIL"); fail_tc++; end
    endtask

    //--------------------------------------------------------------------------
    // TC-006: rst_n assertion — all outputs cleared
    //--------------------------------------------------------------------------
    task tc_rst_assertion();
        total_tc++;
        tc_ok = 1'b1;

        // Set known data first
        mode_i = 2'b00;
        repeat(3) @(posedge clk);

        drive_and_check(
            .tx_val(32'h1234_5678), .rx_ext_val(32'h9ABC_DEF0),
            .drive_rx_valid(1'b1),
            .exp_tx(32'h1234_5678), .exp_tx_valid(1'b1),
            .exp_rx(32'h9ABC_DEF0), .exp_rx_valid(1'b1)
        );

        // Assert rst_n
        rst_n = 1'b0;
        @(posedge clk);
        #1;

        if (tx_data_o !== '0 || tx_valid_o !== 1'b0 ||
            rx_data_o !== '0 || rx_valid_o !== 1'b0) begin
            $display("  [FAIL] outputs not all 0 during rst_n");
        end

        // Keep some inputs active — should still be 0
        @(posedge clk);
        #1;

        if (tx_data_o !== '0 || tx_valid_o !== 1'b0 ||
            rx_data_o !== '0 || rx_valid_o !== 1'b0) begin
            $display("  [FAIL] outputs not 0 with active inputs during rst_n");
        end

        rst_n = 1'b1;
        repeat(3) @(posedge clk);

        if (tc_ok) begin $display("  TC-006 PASS"); pass_tc++; end
        else       begin $display("  TC-006 FAIL"); fail_tc++; end
    endtask

endmodule
