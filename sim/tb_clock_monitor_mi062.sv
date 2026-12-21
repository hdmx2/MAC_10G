`timescale 1ns / 1ps
//=============================================================================
// tb_clock_monitor_mi062.sv - MI-062-F (TR-2026-006 P1-02) 时钟丢失检测 TB
//   DUT: clock_monitor
//   场景: SC-1 正常 / SC-2 xgmii_clk丢失 / SC-3 pcs_clk丢失 / SC-4 恢复
//   规范: GJB 546A failsafe 验证充分性
//=============================================================================
module tb_clock_monitor_mi062;

    localparam CLK_PERIOD = 10.0;

    logic clk_i;
    logic xgmii_clk_i;
    logic pcs_clk_i;
    logic rst_n;
    logic enable_i;
    logic [2:0] clk_lost_o;
    logic failsafe_o;

    int pass_cnt = 0;
    int fail_cnt = 0;

    clock_monitor #(
        .CLK_LOST_THRESH(10),
        .MONITOR_PERIOD(100)
    ) dut (
        .clk_i        (clk_i),
        .xgmii_clk_i  (xgmii_clk_i),
        .pcs_clk_i    (pcs_clk_i),
        .rst_n        (rst_n),
        .enable_i     (enable_i),
        .clk_lost_o   (clk_lost_o),
        .failsafe_o   (failsafe_o)
    );

    initial clk_i = 0;
    always #(CLK_PERIOD/2.0) clk_i = ~clk_i;

    initial xgmii_clk_i = 0;
    always #(3.2) xgmii_clk_i = ~xgmii_clk_i;

    initial pcs_clk_i = 0;
    always #(1.55) pcs_clk_i = ~pcs_clk_i;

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
        enable_i = 1'b0;
        rst_n = 1'b0;
        repeat(20) @(posedge clk_i);
        #1 rst_n = 1'b1;
        enable_i = 1'b1;
        repeat(20) @(posedge clk_i);

        $display("\n=== SC-1: Normal operation ===");
        repeat(50) @(posedge clk_i);
        check(clk_lost_o[0] === 1'b0, "SC-1: xgmii_clk not lost");
        check(clk_lost_o[1] === 1'b0, "SC-1: pcs_clk not lost");

        $display("\n=== SC-2: xgmii_clk loss ===");
        force xgmii_clk_i = 1'b0;
        repeat(1200) @(posedge clk_i);
        check(clk_lost_o[0] === 1'b1, "SC-2: xgmii_clk lost detected");
        check(failsafe_o === 1'b1, "SC-2: failsafe triggered");
        release xgmii_clk_i;

        $display("\n=== SC-3: pcs_clk loss ===");
        force pcs_clk_i = 1'b0;
        repeat(1200) @(posedge clk_i);
        check(clk_lost_o[1] === 1'b1, "SC-3: pcs_clk lost detected");
        check(failsafe_o === 1'b1, "SC-3: failsafe triggered");
        release pcs_clk_i;

        $display("\n=== SC-4: Clock recovery ===");
        repeat(1200) @(posedge clk_i);
        $display("  clk_lost_o=%b failsafe_o=%b", clk_lost_o, failsafe_o);

        $display("\n========================================");
        $display("  MI-062-F tb_clock_monitor SUMMARY");
        $display("  PASS: %0d / FAIL: %0d", pass_cnt, fail_cnt);
        $display("========================================");
        if (fail_cnt == 0) $display("  RESULT: PASS");
        else $display("  RESULT: FAIL");
        $display("========================================");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_clock_monitor_mi062: %0d check(s) FAILED", fail_cnt);
        $finish;
    end

    initial begin
        #100000;
        $display("[FAIL] TIMEOUT: TB timeout");
        $fatal(1, "tb_clock_monitor_mi062: TIMEOUT");
    end

endmodule
