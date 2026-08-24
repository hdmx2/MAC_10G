`timescale 1ns / 1ps
//=============================================================================
// tb_sec_boot_protect_mi062.sv - MI-062-F (TR-2026-006 P1-02) 安全启动 TB
//   DUT: sec_boot_protect
//   场景: SC-1 初始锁定 / SC-2 正常启动 / SC-3 篡改检测 / SC-4 sticky / SC-5 复位 / SC-6 电压故障
//   规范: GJB 5435 信息安全 / GJB 546A failsafe
//=============================================================================
import mac_10g_pkg::*;

module tb_sec_boot_protect_mi062;

    localparam CLK_PERIOD = 10.0;

    logic clk;
    logic rst_n;
    logic cfg_done_i;
    logic sec_boot_ok_i;
    logic tamper_detect_i;
    logic vccint_alarm_i;
    logic vccaux_alarm_i;
    logic sec_unlock_wr_i;
    logic [31:0] sec_unlock_data_i;
    logic boot_locked_o;
    logic tamper_alarm_o;
    logic glitch_alarm_o;
    logic sec_fault_o;
    logic [31:0] sec_status_o;

    int pass_cnt = 0;
    int fail_cnt = 0;

    sec_boot_protect #(
        .UNLOCK_CODE(SEC_UNLOCK_CODE)
    ) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .cfg_done_i       (cfg_done_i),
        .sec_boot_ok_i    (sec_boot_ok_i),
        .tamper_detect_i  (tamper_detect_i),
        .vccint_alarm_i   (vccint_alarm_i),
        .vccaux_alarm_i   (vccaux_alarm_i),
        .sec_unlock_wr_i  (sec_unlock_wr_i),
        .sec_unlock_data_i(sec_unlock_data_i),
        .boot_locked_o    (boot_locked_o),
        .tamper_alarm_o   (tamper_alarm_o),
        .glitch_alarm_o   (glitch_alarm_o),
        .sec_fault_o      (sec_fault_o),
        .sec_status_o     (sec_status_o)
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
        cfg_done_i = 1'b0;
        sec_boot_ok_i = 1'b0;
        tamper_detect_i = 1'b0;
        vccint_alarm_i = 1'b0;
        vccaux_alarm_i = 1'b0;
        sec_unlock_wr_i = 1'b0;
        sec_unlock_data_i = 32'd0;
        rst_n = 1'b0;
        repeat(20) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);

        $display("\n=== SC-1: Initial boot locked ===");
        check(boot_locked_o === 1'b1, "SC-1: boot_locked initially HIGH");

        $display("\n=== SC-2: Normal boot sequence ===");
        cfg_done_i <= #1 1'b1;
        repeat(5) @(posedge clk);
        sec_boot_ok_i <= #1 1'b1;
        repeat(10) @(posedge clk);
        check(boot_locked_o === 1'b0, "SC-2: boot_locked released after cfg_done + sec_boot_ok");

        $display("\n=== SC-3: Tamper detection ===");
        tamper_detect_i <= #1 1'b1;
        repeat(10) @(posedge clk);
        check(tamper_alarm_o === 1'b1, "SC-3: tamper alarm triggered");
        check(boot_locked_o === 1'b1, "SC-3: boot_locked re-asserted (TAMPER_LOCK)");
        check(sec_fault_o === 1'b1, "SC-3: sec_fault triggered");

        $display("\n=== SC-4: Tamper lock sticky ===");
        tamper_detect_i <= #1 1'b0;
        repeat(20) @(posedge clk);
        check(boot_locked_o === 1'b1, "SC-4: boot_locked remains (sticky lock)");
        check(tamper_alarm_o === 1'b1, "SC-4: tamper alarm remains (sticky)");

        $display("\n=== SC-5: Reset clears tamper lock ===");
        // Clear boot inputs to simulate fresh power-on (else boot_state rushes to BOOT_OK)
        cfg_done_i <= #1 1'b0;
        sec_boot_ok_i <= #1 1'b0;
        repeat(5) @(posedge clk);
        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);
        check(tamper_alarm_o === 1'b0, "SC-5: tamper alarm cleared after reset");
        check(boot_locked_o === 1'b1, "SC-5: boot_locked re-initialized (BOOT_LOCK)");

        $display("\n=== SC-6: Voltage glitch detection ===");
        cfg_done_i <= #1 1'b1;
        sec_boot_ok_i <= #1 1'b1;
        repeat(10) @(posedge clk);
        vccint_alarm_i <= #1 1'b1;
        repeat(10) @(posedge clk);
        check(glitch_alarm_o === 1'b1, "SC-6: glitch alarm on vccint alarm");
        vccint_alarm_i <= #1 1'b0;
        repeat(10) @(posedge clk);

        $display("\n========================================");
        $display("  MI-062-F tb_sec_boot_protect SUMMARY");
        $display("  PASS: %0d / FAIL: %0d", pass_cnt, fail_cnt);
        $display("========================================");
        if (fail_cnt == 0) $display("  RESULT: PASS");
        else $display("  RESULT: FAIL");
        $display("========================================");
        $finish;
    end

    initial begin
        #100000;
        $display("[FAIL] TB timeout");
        $finish;
    end

endmodule
