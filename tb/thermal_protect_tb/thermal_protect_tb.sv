//=========================================================================
// thermal_protect_tb — Self-checking testbench (WBS-5-C.2 RED phase)
//=========================================================================
`timescale 1ns/1ps

module thermal_protect_tb;

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam [15:0] TEMP_ALARM    = 16'd850;
    localparam [15:0] TEMP_CRIT     = 16'd950;
    localparam [15:0] TEMP_RECOVER  = 16'd750;
    localparam [15:0] HYSTERESIS    = 16'd100;

    //=========================================================================
    // Signals
    //=========================================================================
    reg         clk;
    reg         rst_n;
    reg  [15:0] temp_i;
    reg  [15:0] thresh_high_i;
    reg  [15:0] thresh_low_i;
    reg  [15:0] thresh_crit_i;
    reg  [ 3:0] ctrl_i;
    wire        alarm_o;
    wire        throttle_o;
    wire        shutdown_o;

    integer tc;
    integer err_cnt;

    //=========================================================================
    // DUT
    //=========================================================================
    thermal_protect #(
        .TEMP_ALARM   (TEMP_ALARM),
        .TEMP_CRIT    (TEMP_CRIT),
        .TEMP_RECOVER (TEMP_RECOVER),
        .HYSTERESIS   (HYSTERESIS)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .temp_i        (temp_i),
        .thresh_high_i (thresh_high_i),
        .thresh_low_i  (thresh_low_i),
        .thresh_crit_i (thresh_crit_i),
        .ctrl_i        (ctrl_i),
        .alarm_o       (alarm_o),
        .throttle_o    (throttle_o),
        .shutdown_o    (shutdown_o)
    );

    //=========================================================================
    // Clock generation (100 MHz)
    //=========================================================================
    initial clk = 1'b0;
    always #5 clk = ~clk;

    //=========================================================================
    // Main test sequence
    //=========================================================================
    initial begin
        $display("============================================================");
        $display("WBS-5-C.2 thermal_protect TB (RED phase)");
        $display("============================================================");

        // TC01: Reset state check
        tc = 1; err_cnt = 0;
        $display("[TC%0d] Reset state check", tc);
        temp_i        = 16'd200;
        thresh_high_i = TEMP_ALARM;
        thresh_low_i  = TEMP_CRIT - 16'd50;
        thresh_crit_i = TEMP_CRIT;
        ctrl_i        = 4'b0111;  // all enables on
        rst_n = 1'b0;
        repeat(5) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0 || throttle_o !== 1'b0 || shutdown_o !== 1'b0) begin
            $error("[TC%0d FAIL] outputs non-zero during reset", tc);
            err_cnt = err_cnt + 1;
        end
        rst_n = 1'b1;
        repeat(2) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0 || throttle_o !== 1'b0 || shutdown_o !== 1'b0) begin
            $error("[TC%0d FAIL] outputs non-zero right after reset release", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC02: Normal temperature — no alarm/throttle/shutdown
        tc = 2; err_cnt = 0;
        $display("[TC%0d] Normal temperature — no alarm", tc);
        @(negedge clk); temp_i = 16'd600;  // 60.0°C, well below alarm
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0) begin
            $error("[TC%0d FAIL] alarm_o asserted at normal temp", tc);
            err_cnt = err_cnt + 1;
        end
        if (throttle_o !== 1'b0) begin
            $error("[TC%0d FAIL] throttle_o asserted at normal temp", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC03: Temperature crosses alarm threshold
        tc = 3; err_cnt = 0;
        $display("[TC%0d] Temperature crosses alarm threshold", tc);
        @(negedge clk); temp_i = TEMP_ALARM + 16'd10;  // 86.0°C, above alarm
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b1) begin
            $error("[TC%0d FAIL] alarm_o not asserted when temp > TH", tc);
            err_cnt = err_cnt + 1;
        end
        if (throttle_o !== 1'b0) begin
            $error("[TC%0d FAIL] throttle_o asserted below throttle threshold", tc);
            err_cnt = err_cnt + 1;
        end
        // Return to normal
        @(negedge clk); temp_i = 16'd600;
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0) begin
            $error("[TC%0d FAIL] alarm_o not cleared after temp returns to normal", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC04: Temperature crosses throttle threshold
        tc = 4; err_cnt = 0;
        $display("[TC%0d] Temperature crosses throttle threshold", tc);
        @(negedge clk); temp_i = thresh_low_i + 16'd20;  // above throttle
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b1) begin
            $error("[TC%0d FAIL] alarm_o not asserted above throttle threshold", tc);
            err_cnt = err_cnt + 1;
        end
        if (throttle_o !== 1'b1) begin
            $error("[TC%0d FAIL] throttle_o not asserted above throttle threshold", tc);
            err_cnt = err_cnt + 1;
        end
        // Return to normal (should clear all)
        @(negedge clk); temp_i = 16'd600;
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0 || throttle_o !== 1'b0) begin
            $error("[TC%0d FAIL] alarm/throttle not cleared after recovery", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC05: Temperature crosses shutdown threshold → latch
        tc = 5; err_cnt = 0;
        $display("[TC%0d] Temperature crosses shutdown threshold → latch", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;  // fresh start
        repeat(2) @(posedge clk);
        @(negedge clk); temp_i = TEMP_CRIT + 16'd30;  // 98.0°C, above critical
        repeat(20) @(posedge clk);
        #1;
        if (shutdown_o !== 1'b1) begin
            $error("[TC%0d FAIL] shutdown_o not asserted above critical temp", tc);
            err_cnt = err_cnt + 1;
        end
        // Drop temperature below recover — shutdown MUST stay latched
        @(negedge clk); temp_i = 16'd400;  // 40.0°C
        repeat(30) @(posedge clk);
        #1;
        if (shutdown_o !== 1'b1) begin
            $error("[TC%0d FAIL] shutdown_o not latched (cleared when temp dropped)", tc);
            err_cnt = err_cnt + 1;
        end
        // alarm/throttle should recover
        if (alarm_o !== 1'b0) begin
            $error("[TC%0d FAIL] alarm_o not cleared after temp dropped below recover", tc);
            err_cnt = err_cnt + 1;
        end
        if (throttle_o !== 1'b0) begin
            $error("[TC%0d FAIL] throttle_o not cleared after temp dropped below recover", tc);
            err_cnt = err_cnt + 1;
        end
        // Reset clears shutdown
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);
        #1;
        if (shutdown_o !== 1'b0) begin
            $error("[TC%0d FAIL] shutdown_o not cleared by reset", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC06: Hysteresis — temp oscillates around alarm threshold
        tc = 6; err_cnt = 0;
        $display("[TC%0d] Hysteresis — temp oscillates near alarm threshold", tc);
        // Go above alarm
        @(negedge clk); temp_i = TEMP_ALARM + 16'd20;
        repeat(20) @(posedge clk);
        // Drop to just below alarm but above recover
        @(negedge clk); temp_i = TEMP_ALARM - 16'd20;  // 83.0°C (still above TEMP_RECOVER=75°C)
        repeat(20) @(posedge clk);
        #1;
        // Should still be in alarm due to hysteresis
        if (alarm_o !== 1'b1) begin
            $error("[TC%0d FAIL] alarm_o cleared without hysteresis (temp %0d still above recover %0d)",
                   tc, temp_i, TEMP_RECOVER);
            err_cnt = err_cnt + 1;
        end
        // Now drop below recover
        @(negedge clk); temp_i = TEMP_RECOVER - 16'd10;  // 74.0°C
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0) begin
            $error("[TC%0d FAIL] alarm_o not cleared when temp below recover", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC07: ctrl_i disable — alarm_en=0 suppresses alarm
        tc = 7; err_cnt = 0;
        $display("[TC%0d] ctrl_i disable — alarm_en=0 suppresses alarm", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);
        ctrl_i = 4'b0000;  // all disables
        @(negedge clk); temp_i = TEMP_CRIT + 16'd50;  // well above critical
        repeat(20) @(posedge clk);
        #1;
        if (alarm_o !== 1'b0) begin
            $error("[TC%0d FAIL] alarm_o asserted when alarm_en=0", tc);
            err_cnt = err_cnt + 1;
        end
        if (throttle_o !== 1'b0) begin
            $error("[TC%0d FAIL] throttle_o asserted when throttle_en=0", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        // TC08: Temperature ramp — sequential threshold crossing
        tc = 8; err_cnt = 0;
        $display("[TC%0d] Temperature ramp — sequential threshold crossing", tc);
        rst_n = 1'b0; repeat(5) @(posedge clk); rst_n = 1'b1;
        repeat(2) @(posedge clk);
        ctrl_i = 4'b0111;  // re-enable all
        // Ramp temperature: normal → alarm → throttle → critical
        @(negedge clk); temp_i = 16'd600;  repeat(10) @(posedge clk);  // normal
        @(negedge clk); temp_i = TEMP_ALARM + 16'd20;  repeat(10) @(posedge clk);  // alarm
        #1;
        if (alarm_o !== 1'b1) begin
            $error("[TC%0d FAIL] alarm_o not asserted during ramp (alarm stage)", tc);
            err_cnt = err_cnt + 1;
        end
        @(negedge clk); temp_i = thresh_low_i + 16'd20;  repeat(10) @(posedge clk);  // throttle
        #1;
        if (throttle_o !== 1'b1) begin
            $error("[TC%0d FAIL] throttle_o not asserted during ramp (throttle stage)", tc);
            err_cnt = err_cnt + 1;
        end
        @(negedge clk); temp_i = TEMP_CRIT + 16'd20;  repeat(15) @(posedge clk);  // critical
        #1;
        if (shutdown_o !== 1'b1) begin
            $error("[TC%0d FAIL] shutdown_o not asserted during ramp (critical stage)", tc);
            err_cnt = err_cnt + 1;
        end
        // alarm and throttle should also be active at critical
        if (alarm_o !== 1'b1) begin
            $error("[TC%0d FAIL] alarm_o not active at critical stage", tc);
            err_cnt = err_cnt + 1;
        end
        if (throttle_o !== 1'b1) begin
            $error("[TC%0d FAIL] throttle_o not active at critical stage", tc);
            err_cnt = err_cnt + 1;
        end
        if (err_cnt == 0) $display("[TC%0d PASS]", tc);
        else $display("[TC%0d FAIL: %0d errors]", tc, err_cnt);

        //=========================================================================
        // Summary
        //=========================================================================
        $display("============================================================");
        $display(" RED phase: stub expected to FAIL");
        $display("============================================================");
        $finish;
    end

endmodule
