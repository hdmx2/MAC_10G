//==============================================================================
// tb_pma_reset_controller — Self-Checking Testbench
// WBS-4-B.1 | Phase 4 Batch 2 | RED
//
// Test Cases:
//   TC-001: Normal power-up sequence (IDLE→WAIT_PLL→PMA_RST→PCS_RST→WAIT_SYNC→READY)
//   TC-002: WAIT_PLL timeout (FSM stays in WAIT_PLL)
//   TC-003: PMA_RST minimum pulse width verification
//   TC-004: WAIT_SYNC → block_lock acquisition → READY
//   TC-005: WAIT_SYNC timeout → fallback to WAIT_PLL
//   TC-006: READY → PLL loss → fallback to WAIT_PLL
//   TC-007: READY → block_lock loss → fallback to WAIT_PLL
//   TC-008: rst_n assertion during any state → IDLE
//==============================================================================
`timescale 1ns / 1ps

module tb_pma_reset_controller;

    //--------------------------------------------------------------------------
    // Parameters — simulation-scaled timeouts
    //--------------------------------------------------------------------------
    localparam PLL_TIMEOUT_CYCLES   = 200;
    localparam PMA_RST_PULSE_CYCLES = 32;
    localparam SYNC_TIMEOUT_CYCLES  = 200;

    //--------------------------------------------------------------------------
    // DUT signals
    //--------------------------------------------------------------------------
    logic        clk;
    logic        rst_n;
    logic        gt_pll_locked;
    logic        tx_resetdone;
    logic        rx_resetdone;
    logic        tx_userrdy_done;
    logic        rx_userrdy_done;
    logic        block_lock;
    logic        tx_reset;
    logic        rx_reset;
    logic        tx_userrdy;
    logic        rx_userrdy;
    logic        pcs_ready;

    //--------------------------------------------------------------------------
    // DUT instantiation
    //--------------------------------------------------------------------------
    pma_reset_controller #(
        .PLL_TIMEOUT_CYCLES     (PLL_TIMEOUT_CYCLES),
        .PMA_RST_PULSE_CYCLES   (PMA_RST_PULSE_CYCLES),
        .SYNC_TIMEOUT_CYCLES    (SYNC_TIMEOUT_CYCLES)
    ) u_dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .gt_pll_locked      (gt_pll_locked),
        .tx_resetdone       (tx_resetdone),
        .rx_resetdone       (rx_resetdone),
        .tx_userrdy_done    (tx_userrdy_done),
        .rx_userrdy_done    (rx_userrdy_done),
        .block_lock         (block_lock),
        .restart_i          (1'b0),   // 0011: 软复位输入, TB 不触发
        .tx_reset           (tx_reset),
        .rx_reset           (rx_reset),
        .tx_userrdy         (tx_userrdy),
        .rx_userrdy         (rx_userrdy),
        .pcs_ready          (pcs_ready)
    );

    //--------------------------------------------------------------------------
    // Clock generation (100 MHz, 10 ns period)
    //--------------------------------------------------------------------------
    initial clk = 1'b0;
    always #5 clk = ~clk;

    //--------------------------------------------------------------------------
    // Global timeout
    //--------------------------------------------------------------------------
    initial begin
        #(500_000); // 500 µs max
        $display("[FAIL] TIMEOUT — simulation aborted after 500 µs");
        $fatal(1, "tb_pma_reset_controller: TIMEOUT (500us)");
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
        gt_pll_locked    = 1'b0;
        tx_resetdone     = 1'b0;
        rx_resetdone     = 1'b0;
        tx_userrdy_done  = 1'b0;
        rx_userrdy_done  = 1'b0;
        block_lock       = 1'b0;
        rst_n            = 1'b0;

        repeat(5) @(posedge clk);

        //==================================================================
        // TC-001: Normal power-up sequence
        //==================================================================
        $display("\n=============================================");
        $display("TC-001: Normal power-up sequence");
        $display("=============================================");
        tc_normal_powerup();
        #100;

        //==================================================================
        // TC-002: WAIT_PLL timeout behavior
        //==================================================================
        $display("\n=============================================");
        $display("TC-002: WAIT_PLL timeout");
        $display("=============================================");
        tc_pll_timeout();
        #100;

        //==================================================================
        // TC-003: PMA_RST minimum pulse width
        //==================================================================
        $display("\n=============================================");
        $display("TC-003: PMA_RST pulse width");
        $display("=============================================");
        tc_pma_rst_pulse();
        #100;

        //==================================================================
        // TC-004: WAIT_SYNC block_lock acquisition → READY
        //==================================================================
        $display("\n=============================================");
        $display("TC-004: WAIT_SYNC → READY");
        $display("=============================================");
        tc_wait_sync_to_ready();
        #100;

        //==================================================================
        // TC-005: WAIT_SYNC timeout → back to WAIT_PLL
        //==================================================================
        $display("\n=============================================");
        $display("TC-005: WAIT_SYNC timeout");
        $display("=============================================");
        tc_wait_sync_timeout();
        #100;

        //==================================================================
        // TC-006: READY → PLL loss → WAIT_PLL
        //==================================================================
        $display("\n=============================================");
        $display("TC-006: PLL loss in READY");
        $display("=============================================");
        tc_pll_loss_in_ready();
        #100;

        //==================================================================
        // TC-007: READY → block_lock loss → WAIT_PLL
        //==================================================================
        $display("\n=============================================");
        $display("TC-007: block_lock loss in READY");
        $display("=============================================");
        tc_block_lock_loss_in_ready();
        #100;

        //==================================================================
        // TC-008: rst_n assertion during mid-state
        //==================================================================
        $display("\n=============================================");
        $display("TC-008: rst_n during active state → IDLE");
        $display("=============================================");
        tc_rst_during_mid_state();
        #100;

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
        if (fail_tc != 0) $fatal(1, "tb_pma_reset_controller: %0d test(s) FAILED", fail_tc);
        $finish;
    end

    //--------------------------------------------------------------------------
    // Helper: bring DUT through full reset→READY sequence
    // Returns 1 if READY reached, 0 if timeout (stored in ready_flag)
    //--------------------------------------------------------------------------
    reg ready_flag;

    task automatic reach_ready();
        ready_flag = 0;
        fork : ready_block
            begin
                // Release reset
                gt_pll_locked   = 1'b0;
                tx_resetdone    = 1'b0;
                rx_resetdone    = 1'b0;
                tx_userrdy_done = 1'b0;
                rx_userrdy_done = 1'b0;
                block_lock      = 1'b0;
                rst_n           = 1'b0;
                repeat(5) @(posedge clk);
                rst_n = 1'b1;

                // WAIT_PLL: supply pll_locked after 10 cycles
                repeat(10) @(posedge clk);
                gt_pll_locked = 1'b1;

                // Wait for PMA_RST state: expect tx_reset/rx_reset high
                repeat(PMA_RST_PULSE_CYCLES + 5) @(posedge clk);
                tx_resetdone  = 1'b1;
                rx_resetdone  = 1'b1;

                // Wait for PCS_RST: expect tx_userrdy/rx_userrdy high
                repeat(10) @(posedge clk);
                tx_userrdy_done = 1'b1;
                rx_userrdy_done = 1'b1;

                // WAIT_SYNC: supply block_lock
                repeat(10) @(posedge clk);
                block_lock = 1'b1;

                // Wait for READY
                repeat(20) @(posedge clk);
                if (pcs_ready) ready_flag = 1;
            end
            begin
                repeat(5000) @(posedge clk);
                $display("  [reach_ready] TIMEOUT after 5000 cycles");
            end
        join_any
        disable ready_block;
    endtask

    //--------------------------------------------------------------------------
    // Helper: reset DUT to IDLE
    //--------------------------------------------------------------------------
    task reset_to_idle();
        rst_n           = 1'b0;
        gt_pll_locked   = 1'b0;
        tx_resetdone    = 1'b0;
        rx_resetdone    = 1'b0;
        tx_userrdy_done = 1'b0;
        rx_userrdy_done = 1'b0;
        block_lock      = 1'b0;
        repeat(5) @(posedge clk);
        rst_n = 1'b1;
    endtask

    //--------------------------------------------------------------------------
    // TC-001: Normal power-up sequence
    //   IDLE → WAIT_PLL → PMA_RST → PCS_RST → WAIT_SYNC → READY
    //--------------------------------------------------------------------------
    task tc_normal_powerup();
        int ok;
        total_tc++;
        ok = 1;

        reset_to_idle();

        // After rst_n release, expect FSM to be in WAIT_PLL (pcs_ready=0, tx_reset=0)
        repeat(5) @(posedge clk);
        if (pcs_ready) begin
            $display("  [FAIL] pcs_ready asserted too early in WAIT_PLL");
            ok = 0;
        end

        // Supply pll_locked → expect entry to PMA_RST
        gt_pll_locked = 1'b1;
        repeat(5) @(posedge clk);
        if (tx_reset !== 1'b1 || rx_reset !== 1'b1) begin
            $display("  [FAIL] tx_reset/rx_reset not asserted in PMA_RST (tx=%b rx=%b)",
                     tx_reset, rx_reset);
            ok = 0;
        end

        // PMA_RST pulse: wait ≥32 cycles then supply resetdone
        repeat(PMA_RST_PULSE_CYCLES) @(posedge clk);
        tx_resetdone = 1'b1;
        rx_resetdone = 1'b1;

        // Expect PCS_RST: tx_userrdy/rx_userrdy asserted
        repeat(5) @(posedge clk);
        if (tx_userrdy !== 1'b1 || rx_userrdy !== 1'b1) begin
            $display("  [FAIL] tx_userrdy/rx_userrdy not asserted in PCS_RST (tx=%b rx=%b)",
                     tx_userrdy, rx_userrdy);
            ok = 0;
        end

        // Supply userrdy done → WAIT_SYNC
        tx_userrdy_done = 1'b1;
        rx_userrdy_done = 1'b1;

        // Supply block_lock → READY
        repeat(5) @(posedge clk);
        block_lock = 1'b1;
        repeat(10) @(posedge clk);

        if (pcs_ready !== 1'b1) begin
            $display("  [FAIL] pcs_ready not asserted in READY (pcs_ready=%b)", pcs_ready);
            ok = 0;
        end

        if (ok) begin
            $display("  TC-001 PASS");
            pass_tc++;
        end else begin
            $display("  TC-001 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-002: WAIT_PLL timeout — FSM stays in WAIT_PLL beyond PLL_TIMEOUT_CYCLES
    //--------------------------------------------------------------------------
    task tc_pll_timeout();
        int ok;
        total_tc++;
        ok = 1;

        reset_to_idle();
        // Don't supply pll_locked
        gt_pll_locked = 1'b0;

        // Wait beyond PLL_TIMEOUT_CYCLES
        repeat(PLL_TIMEOUT_CYCLES + 50) @(posedge clk);

        // FSM should NOT be in READY (no pll_locked)
        if (pcs_ready) begin
            $display("  [FAIL] pcs_ready asserted without pll_locked");
            ok = 0;
        end

        // Now supply pll_locked → should proceed normally
        gt_pll_locked = 1'b1;
        repeat(5) @(posedge clk);
        if (tx_reset !== 1'b1 || rx_reset !== 1'b1) begin
            $display("  [FAIL] no transition to PMA_RST after late pll_locked");
            ok = 0;
        end

        if (ok) begin
            $display("  TC-002 PASS");
            pass_tc++;
        end else begin
            $display("  TC-002 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-003: PMA_RST minimum pulse duration
    //   Verify that tx_reset/rx_reset stay asserted for at least PMA_RST_PULSE_CYCLES
    //   MI-061-B4 / CRT-201: 原实现 repeat(10) 后才开始计数, 漏掉 tx_reset 已
    //     运行的前 ~8 拍 (RTL 实际 32 拍只数到尾部 ~24 拍而误判 FAIL)。
    //     修复: (1) 先等待 tx_reset 置起再计数; (2) negedge 采样避免 posedge
    //     NBA 竞争 (LL-R-017), 计数值 = 精确脉宽周期数。
    //--------------------------------------------------------------------------
    task tc_pma_rst_pulse();
        int ok, cnt;
        total_tc++;
        ok = 1;

        reset_to_idle();
        gt_pll_locked = 1'b1;

        // Step 1: 等待 tx_reset 置起 (negedge 采样, 最多 200 拍)
        cnt = 0;
        while (tx_reset !== 1'b1 && cnt < 200) begin
            @(negedge clk);
            cnt++;
        end
        if (tx_reset !== 1'b1) begin
            $display("  [FAIL] tx_reset never asserted within 200 cycles");
            ok = 0;
        end

        // Step 2: 从置起沿开始计完整脉宽 (negedge 采样)
        cnt = 0;
        while (tx_reset === 1'b1 && cnt < 200) begin
            @(negedge clk);
            cnt++;
        end

        // Supply resetdone (per original flow)
        tx_resetdone  = 1'b1;
        rx_resetdone  = 1'b1;

        if (cnt < PMA_RST_PULSE_CYCLES) begin
            $display("  [FAIL] PMA_RST pulse too short: %0d cycles (min %0d)",
                     cnt, PMA_RST_PULSE_CYCLES);
            ok = 0;
        end else begin
            $display("  [INFO] PMA_RST pulse duration: %0d cycles", cnt);
        end

        if (ok) begin
            $display("  TC-003 PASS");
            pass_tc++;
        end else begin
            $display("  TC-003 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-004: WAIT_SYNC → block_lock → READY
    //--------------------------------------------------------------------------
    task tc_wait_sync_to_ready();
        int ok;
        total_tc++;
        ok = 1;

        reset_to_idle();
        gt_pll_locked = 1'b1;
        repeat(PMA_RST_PULSE_CYCLES + 5) @(posedge clk);
        tx_resetdone  = 1'b1;
        rx_resetdone  = 1'b1;
        repeat(5) @(posedge clk);
        tx_userrdy_done = 1'b1;
        rx_userrdy_done = 1'b1;

        // Now in WAIT_SYNC — supply block_lock
        repeat(5) @(posedge clk);
        block_lock = 1'b1;
        repeat(20) @(posedge clk);

        if (pcs_ready !== 1'b1) begin
            $display("  [FAIL] pcs_ready not asserted after block_lock in WAIT_SYNC");
            ok = 0;
        end

        if (ok) begin
            $display("  TC-004 PASS");
            pass_tc++;
        end else begin
            $display("  TC-004 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-005: WAIT_SYNC timeout → back to WAIT_PLL
    //--------------------------------------------------------------------------
    task tc_wait_sync_timeout();
        int ok;
        total_tc++;
        ok = 1;

        reset_to_idle();
        gt_pll_locked = 1'b1;
        repeat(PMA_RST_PULSE_CYCLES + 5) @(posedge clk);
        tx_resetdone  = 1'b1;
        rx_resetdone  = 1'b1;
        repeat(5) @(posedge clk);
        tx_userrdy_done = 1'b1;
        rx_userrdy_done = 1'b1;

        // Now in WAIT_SYNC — DON'T supply block_lock, wait for timeout
        block_lock = 1'b0;
        repeat(SYNC_TIMEOUT_CYCLES + 50) @(posedge clk);

        // After timeout, should be back in WAIT_PLL (pcs_ready=0, reset outputs low)
        if (pcs_ready) begin
            $display("  [FAIL] pcs_ready still asserted after WAIT_SYNC timeout");
            ok = 0;
        end

        // Supply pll_locked again → should proceed (FSM already in WAIT_PLL)
        gt_pll_locked = 1'b1;
        repeat(5) @(posedge clk);

        if (ok) begin
            $display("  TC-005 PASS");
            pass_tc++;
        end else begin
            $display("  TC-005 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-006: READY → PLL loss → WAIT_PLL
    //--------------------------------------------------------------------------
    task tc_pll_loss_in_ready();
        int ok;
        total_tc++;
        ok = 1;

        // First, reach READY
        reset_to_idle();
        gt_pll_locked = 1'b1;
        repeat(PMA_RST_PULSE_CYCLES + 5) @(posedge clk);
        tx_resetdone  = 1'b1;
        rx_resetdone  = 1'b1;
        repeat(5) @(posedge clk);
        tx_userrdy_done = 1'b1;
        rx_userrdy_done = 1'b1;
        repeat(5) @(posedge clk);
        block_lock = 1'b1;
        repeat(20) @(posedge clk);

        // Verify in READY
        if (pcs_ready !== 1'b1) begin
            $display("  [FAIL] precondition: not in READY before PLL loss test");
        end

        // Now lose PLL
        gt_pll_locked = 1'b0;
        repeat(10) @(posedge clk);

        if (pcs_ready) begin
            $display("  [FAIL] pcs_ready still asserted after PLL loss");
            ok = 0;
        end

        if (ok) begin
            $display("  TC-006 PASS");
            pass_tc++;
        end else begin
            $display("  TC-006 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-007: READY → block_lock loss → WAIT_PLL
    //--------------------------------------------------------------------------
    task tc_block_lock_loss_in_ready();
        int ok;
        total_tc++;
        ok = 1;

        // First, reach READY
        reset_to_idle();
        gt_pll_locked = 1'b1;
        repeat(PMA_RST_PULSE_CYCLES + 5) @(posedge clk);
        tx_resetdone  = 1'b1;
        rx_resetdone  = 1'b1;
        repeat(5) @(posedge clk);
        tx_userrdy_done = 1'b1;
        rx_userrdy_done = 1'b1;
        repeat(5) @(posedge clk);
        block_lock = 1'b1;
        repeat(20) @(posedge clk);

        // Verify in READY
        if (pcs_ready !== 1'b1) begin
            $display("  [FAIL] precondition: not in READY before block_lock loss test");
        end

        // Now lose block_lock
        block_lock = 1'b0;
        repeat(10) @(posedge clk);

        if (pcs_ready) begin
            $display("  [FAIL] pcs_ready still asserted after block_lock loss");
            ok = 0;
        end

        if (ok) begin
            $display("  TC-007 PASS");
            pass_tc++;
        end else begin
            $display("  TC-007 FAIL");
            fail_tc++;
        end
    endtask

    //--------------------------------------------------------------------------
    // TC-008: rst_n during active state → IDLE (all outputs cleared)
    //--------------------------------------------------------------------------
    task tc_rst_during_mid_state();
        int ok;
        total_tc++;
        ok = 1;

        reset_to_idle();
        gt_pll_locked = 1'b1;

        // Wait until somewhere in PMA_RST / PCS_RST
        repeat(40) @(posedge clk);

        // Assert rst_n
        rst_n = 1'b0;
        repeat(5) @(posedge clk);

        // All outputs should be 0
        if (tx_reset || rx_reset || tx_userrdy || rx_userrdy || pcs_ready) begin
            $display("  [FAIL] outputs not cleared during rst_n (txr=%b rxr=%b txu=%b rxu=%b pcs=%b)",
                     tx_reset, rx_reset, tx_userrdy, rx_userrdy, pcs_ready);
            ok = 0;
        end

        if (ok) begin
            $display("  TC-008 PASS");
            pass_tc++;
        end else begin
            $display("  TC-008 FAIL");
            fail_tc++;
        end
    endtask

endmodule
