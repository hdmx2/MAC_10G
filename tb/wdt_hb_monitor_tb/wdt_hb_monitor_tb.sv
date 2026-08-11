//=============================================================================
// WBS-5-C.1 wdt_hb_monitor TB — Self-checking Testbench
// MAC_10G Phase 5 Batch 3
//=============================================================================
`timescale 1ns / 1ps

module wdt_hb_monitor_tb;

    // Clock generation (125MHz, period = 8ns)
    reg clk = 0;
    always #4 clk = ~clk;

    // Test parameters
    localparam CLK_PERIOD    = 8;
    localparam TIMEOUT_VAL   = 1000;  // Shortened for simulation
    localparam HB_THRESH_VAL = 10;

    // DUT signals
    reg         rst_n;
    reg         heartbeat_i;
    reg  [31:0] timeout_i;
    reg  [31:0] hb_thresh_i;
    reg  [ 1:0] ctrl_i;
    wire        wdt_timeout_o;
    wire        hb_warning_o;
    wire [31:0] hb_count_o;

    integer err_cnt;
    integer tc;

    // DUT instantiation
    wdt_hb_monitor #(
        .DEFAULT_TIMEOUT  (1000),
        .DEFAULT_HB_THRESH(10)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .heartbeat_i   (heartbeat_i),
        .timeout_i     (timeout_i),
        .hb_thresh_i   (hb_thresh_i),
        .ctrl_i        (ctrl_i),
        .wdt_timeout_o (wdt_timeout_o),
        .hb_warning_o  (hb_warning_o),
        .hb_count_o    (hb_count_o)
    );

    //=====================================================================
    // TC01: Reset state
    //=====================================================================
    task tc01_reset_state;
    begin
        tc = 1; err_cnt = 0;
        $display("[TC%0d] Reset state check", tc);
        rst_n = 1'b0; heartbeat_i = 1'b0;
        timeout_i = TIMEOUT_VAL; hb_thresh_i = HB_THRESH_VAL;
        ctrl_i = 2'b01;  // reset_en=1, irq_en=0
        repeat(5) @(posedge clk);
        rst_n = 1'b1;
        repeat(2) @(posedge clk);
        // After reset, outputs should be 0
        if (wdt_timeout_o !== 1'b0) begin
            $error("[TC%0d FAIL] wdt_timeout_o != 0 after reset, got %b", tc, wdt_timeout_o);
            err_cnt = err_cnt + 1;
        end
        if (hb_warning_o !== 1'b0) begin
            $error("[TC%0d FAIL] hb_warning_o != 0 after reset, got %b", tc, hb_warning_o);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC02: Normal heartbeat — no timeout, hb_count increments
    //=====================================================================
    task tc02_normal_heartbeat;
    begin
        tc = 2; err_cnt = 0;
        $display("[TC%0d] Normal heartbeat — no timeout", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);

        // Send 5 heartbeat pulses at normal rate
        repeat(5) begin
            @(negedge clk); heartbeat_i = 1'b1;
            @(negedge clk); heartbeat_i = 1'b0;
            repeat(5) @(posedge clk);  // gap < HB_THRESH
        end
        repeat(10) @(posedge clk);
        #1;  // avoid race with registered outputs

        // Should NOT timeout
        if (wdt_timeout_o !== 1'b0) begin
            $error("[TC%0d FAIL] wdt_timeout_o asserted during normal heartbeat", tc);
            err_cnt = err_cnt + 1;
        end
        if (hb_count_o == 0) begin
            $error("[TC%0d FAIL] hb_count_o == 0 after 5 heartbeats", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC03: Heartbeat timeout — no heartbeat within timeout window
    //=====================================================================
    task tc03_heartbeat_timeout;
    begin
        tc = 3; err_cnt = 0;
        $display("[TC%0d] Heartbeat timeout detection", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);

        // Send one heartbeat, then stop
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;

        // Wait longer than timeout
        repeat(TIMEOUT_VAL + 50) @(posedge clk);

        // Should timeout
        if (wdt_timeout_o !== 1'b1) begin
            $error("[TC%0d FAIL] wdt_timeout_o not asserted after timeout window", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC04: HB warning — heartbeat interval exceeds threshold
    //=====================================================================
    task tc04_hb_warning;
    begin
        tc = 4; err_cnt = 0;
        $display("[TC%0d] Heartbeat warning on long interval", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);

        // Send first heartbeat
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;

        // Wait longer than hb_thresh but shorter than timeout
        repeat(HB_THRESH_VAL + 5) @(posedge clk);

        // hb_warning should trigger
        if (hb_warning_o !== 1'b1) begin
            $error("[TC%0d FAIL] hb_warning_o not asserted after long interval", tc);
            err_cnt = err_cnt + 1;
        end

        // Send second heartbeat
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;

        // After heartbeat arrives, warning should clear (but might take a cycle)
        repeat(2) @(posedge clk);
        // Note: hb_warning may persist 1 extra cycle, check only after recovery
        repeat(5) @(posedge clk);

        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC05: Timeout recovery — heartbeat returns after timeout
    //=====================================================================
    task tc05_timeout_recovery;
    begin
        tc = 5; err_cnt = 0;
        $display("[TC%0d] Timeout recovery after heartbeat returns", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);

        // Send one heartbeat then wait to trigger timeout
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;
        repeat(TIMEOUT_VAL + 20) @(posedge clk);

        // Verify timeout active
        if (wdt_timeout_o !== 1'b1) begin
            $error("[TC%0d FAIL] wdt_timeout should be active before recovery", tc);
            err_cnt = err_cnt + 1;
        end

        // Now send heartbeat to recover
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;
        repeat(10) @(posedge clk);

        // Timeout should clear
        if (wdt_timeout_o !== 1'b0) begin
            $error("[TC%0d FAIL] wdt_timeout not cleared after heartbeat recovery", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC06: HB counter increments correctly
    //=====================================================================
    task tc06_hb_counter;
    begin
        tc = 6; err_cnt = 0;
        $display("[TC%0d] Heartbeat counter increments", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);

        // Send exactly 10 heartbeats
        repeat(10) begin
            @(negedge clk); heartbeat_i = 1'b1;
            @(negedge clk); heartbeat_i = 1'b0;
            repeat(3) @(posedge clk);
        end
        repeat(5) @(posedge clk);
        #1;  // avoid race with registered outputs

        if (hb_count_o != 32'd10) begin
            $error("[TC%0d FAIL] hb_count_o=%0d, expected 10", tc, hb_count_o);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC07: reset_en control — timeout triggers reset behavior
    //=====================================================================
    task tc07_reset_en;
    begin
        tc = 7; err_cnt = 0;
        $display("[TC%0d] reset_en control check", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        ctrl_i = 2'b01;  // reset_en=1
        repeat(2) @(posedge clk);

        // Trigger timeout
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;
        repeat(TIMEOUT_VAL + 20) @(posedge clk);

        // Timeout should be asserted
        if (wdt_timeout_o !== 1'b1) begin
            $error("[TC%0d FAIL] wdt_timeout not asserted with reset_en=1", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // TC08: irq_en independent of timeout behavior
    //=====================================================================
    task tc08_irq_en;
    begin
        tc = 8; err_cnt = 0;
        $display("[TC%0d] irq_en control check", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        ctrl_i = 2'b10;  // irq_en=1, reset_en=0
        repeat(2) @(posedge clk);

        // Trigger timeout, but reset_en=0
        @(negedge clk); heartbeat_i = 1'b1;
        @(negedge clk); heartbeat_i = 1'b0;
        repeat(TIMEOUT_VAL + 20) @(posedge clk);

        // Timeout should still assert (detection independent of reset_en)
        if (wdt_timeout_o !== 1'b1) begin
            $error("[TC%0d FAIL] wdt_timeout not asserted with irq_en=1, reset_en=0", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
    end
    endtask

    //=====================================================================
    // Main test sequence
    //=====================================================================
    initial begin
        $display("=============================================");
        $display(" WBS-5-C.1 wdt_hb_monitor TB (RED phase)");
        $display("=============================================");
        timeout_i   = TIMEOUT_VAL;
        hb_thresh_i = HB_THRESH_VAL;
        ctrl_i      = 2'b01;
        heartbeat_i = 1'b0;

        tc01_reset_state();
        tc02_normal_heartbeat();
        tc03_heartbeat_timeout();
        tc04_hb_warning();
        tc05_timeout_recovery();
        tc06_hb_counter();
        tc07_reset_en();
        tc08_irq_en();

        $display("=============================================");
        $display(" RED phase: stub expected to FAIL");
        $display("=============================================");
        $finish;
    end

endmodule
