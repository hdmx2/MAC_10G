//=============================================================================
// tb_pma_link_monitor — Self-Checking Testbench for pma_link_monitor
// TDD RED: expects FAIL on most tests (stub outputs all 0)
//=============================================================================

`timescale 1ns/1ps

module tb_pma_link_monitor;

    localparam int CLK_PERIOD = 3100;  // ~322.265 MHz in ps
    localparam int LINK_STABLE = 8;    // reduced for simulation
    localparam int LINK_DOWN   = 4;

    logic        clk;
    logic        rst_n;
    logic        pll_locked_i;
    logic        block_lock_i;
    logic        hi_ber_i;
    logic        rx_valid_i;
    logic        link_up_o;
    logic        link_down_pulse_o;
    logic [31:0] ber_err_cnt_o;
    logic [15:0] lock_loss_cnt_o;

    int tc_pass = 0;
    int tc_fail = 0;

    // Module-level temp storage for tasks (XSim 2020.2: no automatic in task)
    logic [15:0] saved_lock_loss;
    logic [31:0] saved_ber;
    logic        pulse_seen;

    pma_link_monitor #(
        .LINK_STABLE_CYCLES(LINK_STABLE),
        .LINK_DOWN_CYCLES(LINK_DOWN)
    ) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .pll_locked_i     (pll_locked_i),
        .block_lock_i     (block_lock_i),
        .hi_ber_i         (hi_ber_i),
        .rx_valid_i       (rx_valid_i),
        .link_up_o        (link_up_o),
        .link_down_pulse_o(link_down_pulse_o),
        .ber_err_cnt_o    (ber_err_cnt_o),
        .lock_loss_cnt_o  (lock_loss_cnt_o)
    );

    // Clock generation
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // Global timeout
    initial begin
        #500000000; // 500 us
        $display("[FAIL] TIMEOUT — forcing finish");
        $display("[RESULT] TC=%0d PASS=%0d FAIL=%0d", 8, tc_pass, tc_fail);
        // P0-03: 同批 12 条看护的同类缺陷 (打印 TIMEOUT 后 $finish 仍 exit 0)
        $fatal(1, "tb_pma_link_monitor: TIMEOUT (500us)");
    end

    task automatic wait_cycles(input int n);
        repeat (n) @(posedge clk) #1;
    endtask

    task automatic tc_header(input string name);
        $display("---");
        $display("[TC] %s", name);
    endtask

    task automatic tc_result(input string name, input logic pass);
        if (pass) begin
            $display("[PASS] %s — OK", name);
            tc_pass++;
        end else begin
            $display("[FAIL] %s — FAILED", name);
            tc_fail++;
        end
    endtask

    //=========================================================================
    // TC-001: After reset, outputs should be 0 and stay 0 without link inputs
    //=========================================================================
    task automatic tc_001_reset_default();
        tc_header("TC-001 reset default outputs");
        pll_locked_i  = 1'b0;
        block_lock_i  = 1'b0;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b0;
        rst_n = 1'b0;
        wait_cycles(5);
        #1;
        if (link_up_o !== 1'b0 || link_down_pulse_o !== 1'b0 ||
            ber_err_cnt_o !== 32'h0 || lock_loss_cnt_o !== 16'h0) begin
            tc_result("TC-001 reset default", 1'b0);
            return;
        end
        rst_n = 1'b1;
        wait_cycles(10);
        #1;
        // Still 0 since no link inputs
        if (link_up_o !== 1'b0 || link_down_pulse_o !== 1'b0) begin
            tc_result("TC-001 reset default", 1'b0);
            return;
        end
        tc_result("TC-001 reset default", 1'b1);
    endtask

    //=========================================================================
    // TC-002: link_up after stable good conditions
    //=========================================================================
    task automatic tc_002_link_up();
        integer i;
        tc_header("TC-002 link_up after stable conditions");
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;

        // Wait enough cycles for link to stabilize
        for (i = 0; i < LINK_STABLE + 4; i++) begin
            @(posedge clk) #1;
        end
        if (link_up_o !== 1'b1) begin
            tc_result("TC-002 link_up", 1'b0);
            return;
        end
        tc_result("TC-002 link_up", 1'b1);
    endtask

    //=========================================================================
    // TC-003: link_down_pulse on PLL loss
    //=========================================================================
    task automatic tc_003_pll_loss();
        integer i;
        tc_header("TC-003 link_down_pulse on PLL loss");
        // Ensure link is up first
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;
        for (i = 0; i < LINK_STABLE + 2; i++) @(posedge clk) #1;

        // Drop PLL, latch link_down_pulse_o during wait
        pll_locked_i = 1'b0;
        pulse_seen = 1'b0;
        for (i = 0; i < LINK_DOWN + 4; i++) begin
            @(posedge clk) #1;
            if (link_down_pulse_o) pulse_seen = 1'b1;
        end

        if (!pulse_seen || link_up_o !== 1'b0) begin
            $display("  pulse_seen=%b link_up=%b", pulse_seen, link_up_o);
            tc_result("TC-003 pll_loss", 1'b0);
            return;
        end
        tc_result("TC-003 pll_loss", 1'b1);
    endtask

    //=========================================================================
    // TC-004: link_down on hi_ber
    //=========================================================================
    task automatic tc_004_hi_ber();
        integer i;
        tc_header("TC-004 link_down on hi_ber");

        // Re-establish link
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;
        for (i = 0; i < LINK_STABLE + 4; i++) @(posedge clk) #1;
        wait_cycles(4); // allow link_down_pulse to clear

        // Assert hi_ber, latch pulse
        hi_ber_i = 1'b1;
        pulse_seen = 1'b0;
        for (i = 0; i < LINK_DOWN + 4; i++) begin
            @(posedge clk) #1;
            if (link_down_pulse_o) pulse_seen = 1'b1;
        end

        if (!pulse_seen || link_up_o !== 1'b0) begin
            $display("  pulse_seen=%b link_up=%b", pulse_seen, link_up_o);
            tc_result("TC-004 hi_ber", 1'b0);
            return;
        end
        tc_result("TC-004 hi_ber", 1'b1);
    endtask

    //=========================================================================
    // TC-005: link_down on block_lock loss
    //=========================================================================
    task automatic tc_005_lock_loss();
        integer i;
        tc_header("TC-005 link_down + lock_loss_cnt on block_lock loss");

        // Re-establish link
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;
        for (i = 0; i < LINK_STABLE + 4; i++) @(posedge clk) #1;
        wait_cycles(4);

        // Save lock_loss count before event
        saved_lock_loss = lock_loss_cnt_o;

        // Drop block_lock, latch pulse
        block_lock_i = 1'b0;
        pulse_seen = 1'b0;
        for (i = 0; i < LINK_DOWN + 4; i++) begin
            @(posedge clk) #1;
            if (link_down_pulse_o) pulse_seen = 1'b1;
        end

        if (!pulse_seen || link_up_o !== 1'b0 ||
            lock_loss_cnt_o <= saved_lock_loss) begin
            $display("  pulse_seen=%b link_up=%b lock_loss=%0d prev=%0d",
                     pulse_seen, link_up_o, lock_loss_cnt_o, saved_lock_loss);
            tc_result("TC-005 lock_loss", 1'b0);
            return;
        end
        tc_result("TC-005 lock_loss", 1'b1);
    endtask

    //=========================================================================
    // TC-006: BER counter increments while link is up
    //=========================================================================
    task automatic tc_006_ber_cnt();
        integer i;
        tc_header("TC-006 BER error counter");

        // Establish link
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;
        for (i = 0; i < LINK_STABLE + 4; i++) @(posedge clk) #1;

        saved_ber = ber_err_cnt_o;

        // Pulse hi_ber 3 times while link is up
        repeat (3) begin
            hi_ber_i = 1'b1;
            wait_cycles(2);
            #1;
            hi_ber_i = 1'b0;
            wait_cycles(2);
        end
        wait_cycles(4);
        #1;

        if (ber_err_cnt_o <= saved_ber) begin
            $display("  ber_err_cnt=%0d prev=%0d", ber_err_cnt_o, saved_ber);
            tc_result("TC-006 ber_cnt", 1'b0);
            return;
        end
        tc_result("TC-006 ber_cnt", 1'b1);
    endtask

    //=========================================================================
    // TC-007: rx_valid_i deassert does NOT cause link_down
    //=========================================================================
    task automatic tc_007_rx_valid();
        integer i;
        tc_header("TC-007 rx_valid deassert (no link_down)");

        // Establish link
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;
        for (i = 0; i < LINK_STABLE + 4; i++) @(posedge clk) #1;

        // Deassert rx_valid briefly
        rx_valid_i = 1'b0;
        wait_cycles(10);
        #1;

        if (link_up_o !== 1'b1) begin
            $display("  link_up=%b (should stay up)", link_up_o);
            tc_result("TC-007 rx_valid", 1'b0);
            return;
        end

        rx_valid_i = 1'b1;
        wait_cycles(4);
        if (link_up_o !== 1'b1) begin
            tc_result("TC-007 rx_valid", 1'b0);
            return;
        end
        tc_result("TC-007 rx_valid", 1'b1);
    endtask

    //=========================================================================
    // TC-008: link re-established after down
    //=========================================================================
    task automatic tc_008_re_link();
        integer i;
        tc_header("TC-008 re-establish link after down");

        // Ensure link is up
        pll_locked_i  = 1'b1;
        block_lock_i  = 1'b1;
        hi_ber_i      = 1'b0;
        rx_valid_i    = 1'b1;
        for (i = 0; i < LINK_STABLE + 4; i++) @(posedge clk) #1;
        wait_cycles(4);

        // Cause link down via hi_ber
        hi_ber_i = 1'b1;
        for (i = 0; i < LINK_DOWN + 4; i++) @(posedge clk) #1;
        if (link_up_o !== 1'b0) begin
            $display("  link_up should be 0 after hi_ber");
            tc_result("TC-008 re-link", 1'b0);
            return;
        end

        // Clear hi_ber and wait for re-link
        hi_ber_i = 1'b0;
        for (i = 0; i < LINK_STABLE + 8; i++) @(posedge clk) #1;

        if (link_up_o !== 1'b1) begin
            $display("  link_up=%b (should be 1 after re-stabilize)", link_up_o);
            tc_result("TC-008 re-link", 1'b0);
            return;
        end
        tc_result("TC-008 re-link", 1'b1);
    endtask

    //=========================================================================
    // Main test sequence
    //=========================================================================
    initial begin
        $display("[TB] pma_link_monitor Testbench — TDD RED (stub)");
        $display("[TB] LINK_STABLE=%0d LINK_DOWN=%0d", LINK_STABLE, LINK_DOWN);

        tc_001_reset_default();
        tc_002_link_up();
        tc_003_pll_loss();
        tc_004_hi_ber();
        tc_005_lock_loss();
        tc_006_ber_cnt();
        tc_007_rx_valid();
        tc_008_re_link();

        $display("===");
        $display("[RESULT] TC=%0d PASS=%0d FAIL=%0d", 8, tc_pass, tc_fail);
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pma_link_monitor: %0d test(s) FAILED", tc_fail);
        $finish;
    end

endmodule : tb_pma_link_monitor
