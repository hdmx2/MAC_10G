`timescale 1ns / 1ps
//=============================================================================
// tb_thermal_protect_mi062.sv - MI-062-F (TR-2026-006 P1-02) 过温保护 TB
//   DUT: thermal_protect
//   场景: SC-1 正常 / SC-2 告警(85C) / SC-3 关断(95C) / SC-4 恢复 / SC-5 复位
//   规范: GJB 546A failsafe / 三级过温保护
//=============================================================================
module tb_thermal_protect_mi062;

    localparam CLK_PERIOD = 10.0;

    logic clk;
    logic rst_n;
    logic [15:0] temp_i;
    logic [15:0] thresh_high_i;
    logic [15:0] thresh_low_i;
    logic [15:0] thresh_crit_i;
    logic [3:0] ctrl_i;
    logic alarm_o;
    logic throttle_o;
    logic shutdown_o;

    int pass_cnt = 0;
    int fail_cnt = 0;

    thermal_protect #(
        .TEMP_ALARM   (16'd850),
        .TEMP_CRIT     (16'd950),
        .TEMP_RECOVER  (16'd750),
        .HYSTERESIS    (16'd100)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .temp_i        (temp_i),
        .thresh_high_i (thresh_high_i),
        .thresh_low_i  (thresh_low_i),
        .thresh_crit_i (thresh_crit_i),
        .ctrl_i        (ctrl_i),
        .alarm_o        (alarm_o),
        .throttle_o     (throttle_o),
        .shutdown_o     (shutdown_o)
    );

    initial clk = 0;
    always #(CLK_PERIOD/2.0) clk = ~clk;

    task check(input cond, input string msg);
        begin
            if (cond) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %s", msg);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %s", msg);
            end
        end
    endtask

    initial begin
        temp_i = 16'd250;
        thresh_high_i = 16'd850;
        thresh_low_i = 16'd750;
        thresh_crit_i = 16'd950;
        ctrl_i = 4'b111;
        rst_n = 1'b0;
        repeat(20) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);

        $display("\n=== SC-1: Normal temp (25C) ===");
        temp_i <= #1 16'd250;
        repeat(10) @(posedge clk);
        check(alarm_o === 1'b0, "SC-1: no alarm at 25C");
        check(shutdown_o === 1'b0, "SC-1: no shutdown at 25C");

        $display("\n=== SC-2: Alarm threshold (86C) ===");
        temp_i <= #1 16'd860;
        repeat(10) @(posedge clk);
        check(alarm_o === 1'b1, "SC-2: alarm triggered at 86C");

        $display("\n=== SC-3: Shutdown threshold (96C) ===");
        temp_i <= #1 16'd960;
        repeat(10) @(posedge clk);
        check(shutdown_o === 1'b1, "SC-3: shutdown triggered at 96C");

        $display("\n=== SC-4: Temp recovery ===");
        temp_i <= #1 16'd250;
        repeat(20) @(posedge clk);
        check(alarm_o === 1'b0, "SC-4: alarm cleared after temp drop");
        $display("  shutdown_o=%b (latched, needs reset)", shutdown_o);

        $display("\n=== SC-5: Reset clears shutdown latch ===");
        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);
        check(shutdown_o === 1'b0, "SC-5: shutdown cleared after reset");

        $display("\n========================================");
        $display("  MI-062-F tb_thermal_protect SUMMARY");
        $display("  PASS: %0d / FAIL: %0d", pass_cnt, fail_cnt);
        $display("========================================");
        if (fail_cnt == 0) $display("  RESULT: PASS");
        else $display("  RESULT: FAIL");
        $display("========================================");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_thermal_protect_mi062: %0d check(s) FAILED", fail_cnt);
        $finish;
    end

    initial begin
        #100000;
        $display("[FAIL] TIMEOUT: TB timeout");
        $fatal(1, "tb_thermal_protect_mi062: TIMEOUT");
    end

endmodule
