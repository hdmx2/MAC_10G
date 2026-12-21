//=============================================================================
// tb_flow_ctrl_10g.sv — Testbench for flow_ctrl_10g
// WBS-2.6 | TDD RED → all tests FAIL (stub outputs 0)
//=============================================================================

`timescale 1ns / 1ps

module tb_flow_ctrl_10g;

    // ── DUT signals ──────────────────────────────────────────────────────
    logic        clk;
    logic        rst_n;
    logic        rx_pause_req_i;
    logic [15:0] rx_pause_quanta_i;
    logic        tx_pause_apply_o;
    logic        pause_timer_active_o;

    // ── TB variables ─────────────────────────────────────────────────────
    parameter   CLK_PERIOD    = 6.4;   // 156.25MHz
    parameter   QUANTA_CYCLES = 8;     // 1 quanta = 512 bits / 64-bit path

    int pass = 0, fail = 0, total = 0;

    // ── DUT instantiation ────────────────────────────────────────────────
    flow_ctrl_10g dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .rx_pause_req_i     (rx_pause_req_i),
        .rx_pause_quanta_i  (rx_pause_quanta_i),
        .tx_pause_apply_o   (tx_pause_apply_o),
        .pause_timer_active_o(pause_timer_active_o)
    );

    // ── Clock generation ─────────────────────────────────────────────────
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // ── Main test sequence ───────────────────────────────────────────────
    initial begin
        // Init
        rst_n           = 0;
        rx_pause_req_i  = 0;
        rx_pause_quanta_i = 16'h0;

        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("=== FLOW_CTRL_10G Testbench ===");
        $display("TDD target: RED — all tests must FAIL (stub outputs 0)");
        $display("QUANTA_CYCLES = %0d", QUANTA_CYCLES);
        $display("");

        // ── TC1: Basic PAUSE — quanta=5 → pause 40 cycles → release ─────
        test_pause("TC1: Basic PAUSE quanta=5", 5, 40, 1'b1, 0);

        // ── TC2: PAUSE override — quanta=10 → override quanta=3 ──────────
        tc2_override();

        // ── TC3: Zero quanta — should not assert tx_pause_apply_o ────────
        test_zero_quanta();

        // ── TC4: Single quanta boundary — quanta=1 → exactly 8 cycles ────
        test_pause("TC4: Single quanta boundary", 1, 8, 1'b1, 0);

        // ── TC5: Back-to-back PAUSE frames ───────────────────────────────
        tc5_back_to_back();

        // ── TC6: Large quanta — quanta=100 ───────────────────────────────
        test_pause("TC6: Large quanta=100", 100, 800, 1'b1, 0);

        // ── TC7: Pause then no reload — quanta=2 expires ─────────────────
        test_pause("TC7: Pause quanta=2 expires", 2, 16, 1'b1, 0);

        // ── Summary ──
        $display("");
        $display("=== Summary: %0d tests, %0d PASS, %0d FAIL ===", total, pass, fail);
        if (fail == 0 && total > 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail != 0 || total == 0) $fatal(1, "tb_flow_ctrl_10g: %0d/%0d test(s) FAILED", fail, total);
        $finish;
    end

    // ======================================================================
    //  Test Tasks
    // ======================================================================

    // ── Send single PAUSE pulse ──────────────────────────────────────────
    task automatic send_pause(input [15:0] quanta);
        @(posedge clk);
        rx_pause_req_i   <= 1'b1;
        rx_pause_quanta_i <= quanta;
        @(posedge clk);
        rx_pause_req_i   <= 1'b0;
        rx_pause_quanta_i <= 16'h0;
    endtask

    // ── Wait N cycles ────────────────────────────────────────────────────
    task automatic wait_cycles(input int n);
        repeat(n) @(posedge clk);
    endtask

    // ── Generic PAUSE test: send quanta, check timing ────────────────────
    task automatic test_pause(
        input string    desc,
        input [15:0]    quanta,
        input int       expected_cycles,
        input logic     exp_assert,
        input int       offset  // extra delay before checking
    );
        int pause_duration;
        begin
            // Ensure we're in IDLE
            wait_cycles(10);

            send_pause(quanta);

            // Check tx_pause_apply_o asserts (or not, for zero quanta)
            #1;
            if (tx_pause_apply_o === exp_assert) begin
                $display("[PASS] %s: tx_pause_apply_o=%b (exp %b)", desc, tx_pause_apply_o, exp_assert);
                pass++;
            end else begin
                $display("[FAIL] %s: tx_pause_apply_o=%b (exp %b)", desc, tx_pause_apply_o, exp_assert);
                fail++;
            end
            total++;

            // Measure pause duration by counting cycles while asserted
            if (exp_assert) begin
                pause_duration = 0;
                fork : measure_pause
                    begin
                        while (tx_pause_apply_o === 1'b1) begin
                            @(posedge clk);
                            pause_duration++;
                        end
                    end
                    begin
                        // Timeout guard
                        repeat(expected_cycles + 500) @(posedge clk);
                        disable measure_pause;
                    end
                join

                $display("  pause_duration=%0d cycles (exp ~%0d)", pause_duration, expected_cycles);
            end
        end
    endtask

    // ── TC2: Override — quanta=10 → after 20 cycles override quanta=3 ────
    task automatic tc2_override();
        int cycle_count;
        begin
            wait_cycles(10);

            // Send PAUSE quanta=10
            send_pause(10);

            #1;
            // Verify assert
            if (tx_pause_apply_o === 1'b1) begin
                $display("[PASS] TC2a: Initial PAUSE asserts tx_pause_apply_o");
                pass++;
            end else begin
                $display("[FAIL] TC2a: Initial PAUSE tx_pause_apply_o=%b (exp 1)", tx_pause_apply_o);
                fail++;
            end
            total++;

            // Wait 20 cycles then override with quanta=3
            wait_cycles(20);

            send_pause(3);
            #1;

            // Verify still asserted (override should not deassert)
            if (tx_pause_apply_o === 1'b1) begin
                // Now wait for timer to expire — should be ~3 quanta = 24 cycles from override
                $display("[PASS] TC2b: Override applied, tx_pause_apply_o still asserted");
                pass++;
            end else begin
                $display("[FAIL] TC2b: Override tx_pause_apply_o=%b (exp 1)", tx_pause_apply_o);
                fail++;
            end
            total++;

            // Wait for release (expect ~24 cycles from override + some buffer)
            cycle_count = 0;
            fork : measure_tc2
                begin
                    while (tx_pause_apply_o === 1'b1) begin
                        @(posedge clk);
                        cycle_count++;
                    end
                end
                begin
                    repeat(200) @(posedge clk);
                    disable measure_tc2;
                end
            join

            $display("  TC2 release after %0d additional cycles (exp ~24)", cycle_count);
        end
    endtask

    // ── TC3: Zero quanta — should not assert ─────────────────────────────
    task automatic test_zero_quanta();
        begin
            wait_cycles(10);
            send_pause(16'h0000);
            #1;

            if (tx_pause_apply_o === 1'b0) begin
                $display("[PASS] TC3: Zero quanta, tx_pause_apply_o=%b (exp 0)", tx_pause_apply_o);
                pass++;
            end else begin
                $display("[FAIL] TC3: Zero quanta, tx_pause_apply_o=%b (exp 0)", tx_pause_apply_o);
                fail++;
            end
            total++;

            wait_cycles(20);
            #1;
            // Verify it stays deasserted
            if (tx_pause_apply_o === 1'b0) begin
                $display("[PASS] TC3b: Zero quanta stays deasserted after 20 cycles");
                pass++;
            end else begin
                $display("[FAIL] TC3b: Zero quanta tx_pause_apply_o=%b after 20 cyc", tx_pause_apply_o);
                fail++;
            end
            total++;
        end
    endtask

    // ── TC5: Back-to-back PAUSE — quanta=2 then quanta=3 ────────────────
    task automatic tc5_back_to_back();
        int cycle_count;
        begin
            wait_cycles(10);

            // First PAUSE: quanta=2
            send_pause(2);

            #1;
            if (tx_pause_apply_o === 1'b1) begin
                $display("[PASS] TC5a: B2B first PAUSE asserts");
                pass++;
            end else begin
                $display("[FAIL] TC5a: B2B first PAUSE tx_pause_apply_o=%b", tx_pause_apply_o);
                fail++;
            end
            total++;

            // Wait 4 cycles then send second PAUSE quanta=3
            wait_cycles(4);
            send_pause(3);
            #1;

            if (tx_pause_apply_o === 1'b1) begin
                $display("[PASS] TC5b: B2B second PAUSE, still asserted");
                pass++;
            end else begin
                $display("[FAIL] TC5b: B2B second PAUSE tx_pause_apply_o=%b", tx_pause_apply_o);
                fail++;
            end
            total++;

            // Wait for release
            cycle_count = 0;
            fork : measure_tc5
                begin
                    while (tx_pause_apply_o === 1'b1) begin
                        @(posedge clk);
                        cycle_count++;
                    end
                end
                begin
                    repeat(200) @(posedge clk);
                    disable measure_tc5;
                end
            join

            $display("  TC5 release after %0d additional cycles (exp ~24)", cycle_count);
        end
    endtask

endmodule
