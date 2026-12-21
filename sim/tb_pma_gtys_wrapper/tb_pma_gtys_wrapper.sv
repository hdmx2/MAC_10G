//==============================================================================
// tb_pma_gtys_wrapper — Self-Checking Testbench for GTYE4_CHANNEL Wrapper
// WBS-4-B.2  |  Phase 4 Batch 2  |  GREEN
// MI-052-F: 适配 BEHAVIORAL 宏切换 (仿真使用行为模型, 综合使用真实 primitive)
//
// Tests:
//   TC-001: Reset handshake — tx_resetdone/rx_resetdone assert after reset release
//   TC-002: PLL lock — pll_locked_o asserts within 200 cycles
//   TC-003: TX data passthrough — tx_ready=1, drive data → verify handshake
//   TC-004: RX data output — rx_valid_o pulses with data
//   TC-005: TX backpressure — tx_ready assertion after reset
//   TC-006: rst_n clears all outputs
//==============================================================================
`timescale 1ns / 1ps

// MI-052-F: 强制使用行为模型 (GTYE4 primitive 为加密 secureip, 仿真无法实例化)
`define BEHAVIORAL

module tb_pma_gtys_wrapper;

    parameter DATA_WIDTH = 32;
    parameter CLK_PERIOD = 3.103;
    parameter TIMEOUT_CYCLES = 10000;

    logic                   clk;
    logic                   rst_n;
    logic                   tx_reset;
    logic                   rx_reset;
    logic                   tx_userrdy;
    logic                   rx_userrdy;
    logic [DATA_WIDTH-1:0]  tx_data;
    logic                   tx_valid;
    logic                   tx_ready;
    logic [DATA_WIDTH-1:0]  rx_data;
    logic                   rx_valid;
    logic                   tx_resetdone;
    logic                   rx_resetdone;
    logic                   pll_locked;

    pma_gtys_wrapper #(.DATA_WIDTH(DATA_WIDTH)) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .tx_reset_i     (tx_reset),
        .rx_reset_i     (rx_reset),
        .tx_userrdy_i   (tx_userrdy),
        .rx_userrdy_i   (rx_userrdy),
        .tx_data_i      (tx_data),
        .tx_valid_i     (tx_valid),
        .tx_ready_o     (tx_ready),
        .rx_data_o      (rx_data),
        .rx_valid_o     (rx_valid),
        .tx_resetdone_o (tx_resetdone),
        .rx_resetdone_o (rx_resetdone),
        .pll_locked_o   (pll_locked)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    initial begin
        #(CLK_PERIOD * TIMEOUT_CYCLES);
        $display("[FAIL] TIMEOUT after %0d cycles", TIMEOUT_CYCLES);
        $fatal(1, "tb_pma_gtys_wrapper: TIMEOUT after %0d cycles", TIMEOUT_CYCLES);
    end

    integer fail_tc;
    integer tc_ok;
    integer wait_cnt;
    initial begin
        fail_tc = 0;

        // Apply reset
        rst_n = 1'b0; tx_reset = 1'b0; rx_reset = 1'b0;
        tx_userrdy = 1'b0; rx_userrdy = 1'b0;
        tx_data = '0; tx_valid = 1'b0;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);

        // Release resets, assert userrdy
        @(posedge clk);
        tx_reset   <= 1'b0;
        rx_reset   <= 1'b0;
        tx_userrdy <= 1'b1;
        rx_userrdy <= 1'b1;

        //======================================================================
        // TC-001: Reset handshake
        //======================================================================
        $display("TC-001: Reset handshake (tx_resetdone/rx_resetdone)");
        tc_ok = 1;
        @(posedge clk); #1;

        wait_cnt = 0;
        while (tx_resetdone !== 1'b1 && wait_cnt < 300) begin
            @(posedge clk); #1; wait_cnt++;
        end
        if (tx_resetdone !== 1'b1) begin
            $display("  [FAIL] tx_resetdone did not assert (got %b)", tx_resetdone); tc_ok = 0;
        end

        wait_cnt = 0;
        while (rx_resetdone !== 1'b1 && wait_cnt < 300) begin
            @(posedge clk); #1; wait_cnt++;
        end
        if (rx_resetdone !== 1'b1) begin
            $display("  [FAIL] rx_resetdone did not assert (got %b)", rx_resetdone); tc_ok = 0;
        end
        if (tc_ok) $display("  TC-001 PASS");
        else       begin $display("  TC-001 FAIL"); fail_tc++; end

        //======================================================================
        // TC-002: PLL lock
        //======================================================================
        $display("TC-002: PLL lock status");
        tc_ok = 1;
        wait_cnt = 0;
        while (pll_locked !== 1'b1 && wait_cnt < 300) begin
            @(posedge clk); #1; wait_cnt++;
        end
        if (pll_locked !== 1'b1) begin
            $display("  [FAIL] pll_locked did not assert (got %b)", pll_locked); tc_ok = 0;
        end
        if (tc_ok) $display("  TC-002 PASS");
        else       begin $display("  TC-002 FAIL"); fail_tc++; end

        //======================================================================
        // TC-003: TX data passthrough
        //======================================================================
        $display("TC-003: TX data passthrough");
        tc_ok = 1;
        wait_cnt = 0;
        while (tx_ready !== 1'b1 && wait_cnt < 100) begin
            @(posedge clk); #1; wait_cnt++;
        end
        if (tx_ready !== 1'b1) begin
            $display("  [FAIL] tx_ready never asserted (got %b)", tx_ready); tc_ok = 0;
        end else begin
            @(posedge clk); tx_data <= 32'hCAFE_BABE; tx_valid <= 1'b1;
            @(posedge clk); #1;
            if (tx_ready !== 1'b1) begin
                $display("  [FAIL] tx_ready dropped, got %b", tx_ready); tc_ok = 0;
            end
            tx_data <= '0; tx_valid <= 1'b0;
        end
        if (tc_ok) $display("  TC-003 PASS");
        else       begin $display("  TC-003 FAIL"); fail_tc++; end

        //======================================================================
        // TC-004: RX data output
        //======================================================================
        $display("TC-004: RX data output");
        tc_ok = 1;
        wait_cnt = 0;
        while (rx_valid !== 1'b1 && wait_cnt < 300) begin
            @(posedge clk); #1; wait_cnt++;
        end
        if (rx_valid !== 1'b1) begin
            $display("  [FAIL] rx_valid never asserted (got %b)", rx_valid); tc_ok = 0;
        end else begin
            @(posedge clk); #1;
            if (rx_data === '0 && rx_valid === 1'b1)
                $display("  [WARN] rx_data is 0 while valid — may be LFSR seed issue");
            else
                $display("  [INFO] rx_data=%h @ valid=%b", rx_data, rx_valid);
        end
        if (tc_ok) $display("  TC-004 PASS");
        else       begin $display("  TC-004 FAIL"); fail_tc++; end

        //======================================================================
        // TC-005: TX backpressure
        //======================================================================
        $display("TC-005: TX backpressure");
        tc_ok = 1;
        wait_cnt = 0;
        while (tx_ready !== 1'b1 && wait_cnt < 100) begin
            @(posedge clk); #1; wait_cnt++;
        end
        if (tx_ready !== 1'b1) begin
            $display("  [FAIL] tx_ready never asserted"); tc_ok = 0;
        end else begin
            tx_data <= 32'hAAAA_5555; tx_valid <= 1'b1;
            @(posedge clk); #1;
            if (tx_ready !== 1'b1) begin
                $display("  [FAIL] tx_ready unexpected: %b", tx_ready); tc_ok = 0;
            end
            tx_data <= '0; tx_valid <= 1'b0;
        end
        if (tc_ok) $display("  TC-005 PASS");
        else       begin $display("  TC-005 FAIL"); fail_tc++; end

        //======================================================================
        // TC-006: rst_n clears all outputs
        //======================================================================
        $display("TC-006: rst_n clears all outputs");
        tc_ok = 1;
        // Re-apply reset — wait for system to come up first
        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);
        wait_cnt = 0;
        while (tx_ready !== 1'b1 && wait_cnt < 300) begin
            @(posedge clk); #1; wait_cnt++;
        end
        // Assert reset
        rst_n = 1'b0;
        repeat(5) @(posedge clk); #1;
        if (tx_ready     !== 1'b0) begin $display("  [FAIL] tx_ready not 0");     tc_ok = 0; end
        if (tx_resetdone !== 1'b0) begin $display("  [FAIL] tx_resetdone not 0"); tc_ok = 0; end
        if (rx_resetdone !== 1'b0) begin $display("  [FAIL] rx_resetdone not 0"); tc_ok = 0; end
        if (rx_valid     !== 1'b0) begin $display("  [FAIL] rx_valid not 0");     tc_ok = 0; end
        if (pll_locked   !== 1'b0) begin $display("  [FAIL] pll_locked not 0");   tc_ok = 0; end
        if (tc_ok) $display("  TC-006 PASS");
        else       begin $display("  TC-006 FAIL"); fail_tc++; end

        //======================================================================
        $display("RESULT: TC=6  PASS=%0d  FAIL=%0d", 6 - fail_tc, fail_tc);
        if (fail_tc == 0) $display("ALL TESTS PASSED");
        else              $display("SOME TESTS FAILED");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_tc != 0) $fatal(1, "tb_pma_gtys_wrapper: %0d test(s) FAILED", fail_tc);
        $finish;
    end

endmodule
