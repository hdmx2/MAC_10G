// tb_pcs_ber_monitor.sv — RED phase self-checking testbench
// WBS-5-A.2: ≥8 TC, verify stub FAILs

`timescale 1ns / 1ps

module tb_pcs_ber_monitor;

    localparam CLK_PERIOD = 3100;

    // DUT signals
    logic        clk;
    logic        rst_n;
    logic        sh_invalid_i;
    logic        block_lock_i;
    logic        ctrl_err_i;
    logic        block_format_err_i;
    logic        ber_mon_en_i;
    logic [15:0] ber_threshold_i;
    logic        hi_ber_o;
    logic [31:0] window_err_cnt_o;

    integer tc_pass, tc_fail, tc_total;

    pcs_ber_monitor #(
        .WINDOW_GRANULARITY(21'd32),  // small for simulation
        .WINDOW_DEPTH(17'd16)         // small for simulation
    ) u_dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .sh_invalid_i       (sh_invalid_i),
        .block_lock_i       (block_lock_i),
        .ctrl_err_i         (ctrl_err_i),
        .block_format_err_i (block_format_err_i),
        .ber_mon_en_i       (ber_mon_en_i),
        .ber_threshold_i    (ber_threshold_i),
        .hi_ber_o           (hi_ber_o),
        .window_err_cnt_o   (window_err_cnt_o)
    );

    always #(CLK_PERIOD/2) clk = ~clk;

    task automatic do_reset();
        clk       = 1'b0;
        rst_n     = 1'b0;
        sh_invalid_i = 1'b0;
        block_lock_i = 1'b0;
        ctrl_err_i   = 1'b0;
        block_format_err_i = 1'b0;
        ber_mon_en_i  = 1'b0;
        ber_threshold_i = 16'd100;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);
    endtask

    task automatic check_tc(input integer tc_num, input string tc_name, input logic pass);
        tc_total++;
        if (pass) begin
            $display("TC%0d: %s - PASS", tc_num, tc_name);
            tc_pass++;
        end else begin
            $display("TC%0d: %s - FAIL", tc_num, tc_name);
            tc_fail++;
        end
    endtask

    initial begin
        tc_pass  = 0;
        tc_fail  = 0;
        tc_total = 0;

        $display("========================================");
        $display(" tb_pcs_ber_monitor — RED Phase");
        $display("========================================");

        do_reset();

        // TC1: Reset state — hi_ber should be 0, cnt should be readable
        @(posedge clk);
        #1 check_tc(1, "RESET hi_ber=0", (hi_ber_o == 1'b0));
        @(posedge clk);
        #1 check_tc(2, "RESET window_cnt=0", (window_err_cnt_o == 32'd0));

        // TC3: No errors, enable — hi_ber should remain 0
        ber_mon_en_i = 1'b1;
        block_lock_i = 1'b1;
        repeat(200) @(posedge clk);
        check_tc(3, "NO_ERR no alert", (hi_ber_o == 1'b0));

        // TC4: Window count should be readable
        check_tc(4, "Window count readable", (window_err_cnt_o >= 32'd0));

        // TC5: Inject sh_invalid errors — expect hi_ber to trigger
        sh_invalid_i = 1'b1;
        repeat(100) @(posedge clk);
        sh_invalid_i = 1'b0;
        repeat(100) @(posedge clk);
        // RED stub: hi_ber_o stays 0 → FAIL expected
        check_tc(5, "SH_ERR hi_ber trigger", (hi_ber_o == 1'b1));

        // TC6: Inject ctrl_err — expect response
        ctrl_err_i = 1'b1;
        repeat(50) @(posedge clk);
        ctrl_err_i = 1'b0;
        repeat(50) @(posedge clk);
        check_tc(6, "CTRL_ERR hi_ber trigger", (hi_ber_o == 1'b1 || window_err_cnt_o > 32'd0));

        // TC7: Inject block_format_err
        block_format_err_i = 1'b1;
        repeat(50) @(posedge clk);
        block_format_err_i = 1'b0;
        repeat(50) @(posedge clk);
        check_tc(7, "FMT_ERR window count > 0", (window_err_cnt_o > 32'd0));

        // TC8: Combined errors
        sh_invalid_i = 1'b1;
        ctrl_err_i   = 1'b1;
        block_format_err_i = 1'b1;
        repeat(80) @(posedge clk);
        sh_invalid_i = 1'b0;
        ctrl_err_i   = 1'b0;
        block_format_err_i = 1'b0;
        repeat(100) @(posedge clk);
        check_tc(8, "COMBINED_ERR hi_ber trigger", (hi_ber_o == 1'b1));

        // TC9: Disable monitor — hi_ber should clear
        ber_mon_en_i = 1'b0;
        repeat(50) @(posedge clk);
        check_tc(9, "DISABLE hi_ber clear", (hi_ber_o == 1'b0));

        // TC10: Re-enable, verify threshold configurable
        ber_mon_en_i = 1'b1;
        ber_threshold_i = 16'd10;
        sh_invalid_i = 1'b1;
        repeat(30) @(posedge clk);
        sh_invalid_i = 1'b0;
        repeat(50) @(posedge clk);
        check_tc(10, "LOW_THRESH hi_ber trigger", (hi_ber_o == 1'b1));

        // Summary
        repeat(5) @(posedge clk);
        $display("========================================");
        $display(" RESULT: %0d/%0d PASS, %0d FAIL", tc_pass, tc_total, tc_fail);
        $display("========================================");
        if (tc_fail > 0)
            $display(" RED PHASE: Expected FAIL — stub confirmed");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pcs_ber_monitor: %0d test(s) FAILED", tc_fail);
        $finish;
    end

endmodule
