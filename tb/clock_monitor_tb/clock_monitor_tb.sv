// clock_monitor_tb - self-checking testbench for WBS-5-C.3
// Tests: reset, normal toggling, xgmii loss, pcs loss, recovery, failsafe, enable gate, dual loss

`timescale 1ns/1ps

module clock_monitor_tb;

    localparam CLK_HALF = 5;  // 100 MHz clk_i
    localparam CLK_LOST_THRESH = 5;
    localparam MONITOR_PERIOD  = 10;

    logic        clk_i;
    logic        xgmii_clk_i;
    logic        pcs_clk_i;
    logic        rst_n;
    logic        enable_i;
    logic [2:0]  clk_lost_o;
    logic        failsafe_o;

    clock_monitor #(
        .CLK_LOST_THRESH(CLK_LOST_THRESH),
        .MONITOR_PERIOD(MONITOR_PERIOD)
    ) dut (
        .clk_i       (clk_i),
        .xgmii_clk_i (xgmii_clk_i),
        .pcs_clk_i   (pcs_clk_i),
        .rst_n       (rst_n),
        .enable_i    (enable_i),
        .clk_lost_o  (clk_lost_o),
        .failsafe_o  (failsafe_o)
    );

    // main clock
    always #CLK_HALF clk_i = ~clk_i;

    // test globals
    int tc_pass = 0, tc_fail = 0;

    // ============================================================
    // wait_clks: wait N clk_i cycles with #1 post-edge
    // ============================================================
    task automatic wait_clks(input int n);
        repeat (n) @(posedge clk_i);
        #1;
    endtask

    // ============================================================
    // check: assert condition, report PASS/FAIL
    // ============================================================
    task automatic check(input string tc, input logic cond, input string msg);
        if (cond) begin
            $display("[%s] PASS: %s", tc, msg);
            tc_pass++;
        end else begin
            $display("[%s] FAIL: %s", tc, msg);
            tc_fail++;
        end
    endtask

    // ============================================================
    // toggle_clks: drive xgmii and pcs clocks toggling
    // ============================================================
    task automatic toggle_clks(input int n);
        for (int i = 0; i < n; i++) begin
            @(posedge clk_i); #1;
            xgmii_clk_i <= ~xgmii_clk_i;
            pcs_clk_i   <= ~pcs_clk_i;
        end
    endtask

    // ============================================================
    // MAIN TEST SEQUENCE
    // ============================================================
    initial begin
        // init
        clk_i        = 0;
        xgmii_clk_i  = 0;
        pcs_clk_i    = 0;
        rst_n        = 0;
        enable_i     = 1;

        wait_clks(5);
        rst_n = 1;
        wait_clks(5);

        // TC01: Reset - all clocks not lost
        check("TC01", clk_lost_o == 3'b000 && failsafe_o == 1'b0,
              "after reset: clk_lost=0, failsafe=0");

        // TC02: Normal toggling - no loss
        toggle_clks(50);
        wait_clks(MONITOR_PERIOD * CLK_LOST_THRESH + 20);
        check("TC02", clk_lost_o[1:0] == 2'b00 && failsafe_o == 1'b0,
              "normal toggling: no clock lost");

        // TC03: Stop xgmii_clk - expect clk_lost_o[0]=1
        // drive only pcs for long enough to trigger xgmii loss
        for (int i = 0; i < MONITOR_PERIOD * CLK_LOST_THRESH + 20; i++) begin
            @(posedge clk_i); #1;
            pcs_clk_i <= ~pcs_clk_i;
            // xgmii_clk_i frozen
        end
        wait_clks(5);
        check("TC03", clk_lost_o[0] == 1'b1,
              "xgmii_clk stopped: clk_lost[0]=1");

        // TC04: Stop pcs_clk - expect clk_lost_o[1]=1
        // resume xgmii, stop pcs
        for (int i = 0; i < MONITOR_PERIOD * CLK_LOST_THRESH + 20; i++) begin
            @(posedge clk_i); #1;
            xgmii_clk_i <= ~xgmii_clk_i;
            // pcs_clk_i frozen
        end
        wait_clks(5);
        check("TC04", clk_lost_o[1] == 1'b1,
              "pcs_clk stopped: clk_lost[1]=1");

        // TC05: Recovery - both resume toggling, loss clears
        toggle_clks(MONITOR_PERIOD * CLK_LOST_THRESH + 30);
        wait_clks(5);
        check("TC05", clk_lost_o[1:0] == 2'b00 && failsafe_o == 1'b0,
              "clock recovery: loss cleared");

        // TC06: failsafe_o = OR of clk_lost_o
        // stop both clocks to verify failsafe
        wait_clks(MONITOR_PERIOD * CLK_LOST_THRESH + 20);  // both frozen
        wait_clks(5);
        check("TC06", failsafe_o == (|clk_lost_o),
              "failsafe_o == OR(clk_lost_o)");

        // TC07: enable_i = 0 gates monitoring
        // resume clocks, then disable
        toggle_clks(MONITOR_PERIOD * CLK_LOST_THRESH + 30);
        wait_clks(5);
        enable_i = 0;
        // stop xgmii - should NOT report loss when disabled
        for (int i = 0; i < MONITOR_PERIOD * CLK_LOST_THRESH + 20; i++) begin
            @(posedge clk_i); #1;
            pcs_clk_i <= ~pcs_clk_i;
            // xgmii frozen
        end
        wait_clks(5);
        check("TC07", clk_lost_o[0] == 1'b0,
              "enable_i=0: clock loss not reported");

        // TC08: Both clocks lost simultaneously
        enable_i = 1;
        toggle_clks(MONITOR_PERIOD * CLK_LOST_THRESH + 10);
        // stop both
        wait_clks(MONITOR_PERIOD * CLK_LOST_THRESH + 30);
        wait_clks(5);
        check("TC08", clk_lost_o[1:0] == 2'b11,
              "both clocks lost: clk_lost[1:0]=2'b11");

        // summary
        $display("============================================");
        $display("RESULT: %0d/%0d PASS", tc_pass, tc_pass + tc_fail);
        $display("============================================");
        $stop;
    end

endmodule
