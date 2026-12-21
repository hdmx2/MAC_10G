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
    logic sec_relock_i;       // MI-068-SEC (P1-06): 0xFF4 显式 re-lock
    logic sec_mgmt_wr_i;      // MI-068-SEC (P1-06): 受保护管理区写活动
    logic boot_locked_o;
    logic boot_fail_o;
    logic pcs_lock_o;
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
        .sec_relock_i     (sec_relock_i),
        .sec_mgmt_wr_i    (sec_mgmt_wr_i),
        .boot_locked_o    (boot_locked_o),
        .boot_fail_o      (boot_fail_o),
        .pcs_lock_o       (pcs_lock_o),
        .tamper_alarm_o   (tamper_alarm_o),
        .glitch_alarm_o   (glitch_alarm_o),
        .sec_fault_o      (sec_fault_o),
        .sec_status_o     (sec_status_o)
    );

    //=========================================================================
    // SC-7 专用实例: 缩短启动超时, 验证 BOOT_FAIL (fail-closed) 语义
    //=========================================================================
    logic fail_rst_n = 1'b0;
    logic fail_boot_locked, fail_boot_fail, fail_pcs_lock, fail_sec_fault;

    sec_boot_protect #(
        .UNLOCK_CODE         (SEC_UNLOCK_CODE),
        .BOOT_TIMEOUT_CYCLES (32'd60)
    ) dut_fail (
        .clk              (clk),
        .rst_n            (fail_rst_n),
        .cfg_done_i       (1'b0),
        .sec_boot_ok_i    (1'b0),
        .tamper_detect_i  (1'b0),
        .vccint_alarm_i   (1'b0),
        .vccaux_alarm_i   (1'b0),
        .sec_unlock_wr_i  (1'b0),
        .sec_unlock_data_i(32'd0),
        .sec_relock_i     (1'b0),
        .sec_mgmt_wr_i    (1'b0),
        .boot_locked_o    (fail_boot_locked),
        .boot_fail_o      (fail_boot_fail),
        .pcs_lock_o       (fail_pcs_lock),
        .tamper_alarm_o   (),
        .glitch_alarm_o   (),
        .sec_fault_o      (fail_sec_fault),
        .sec_status_o     ()
    );

    initial clk = 0;
    always #(CLK_PERIOD/2.0) clk = ~clk;

    //=========================================================================
    // MI-068-SEC 专用实例: 缩短解锁窗口/锁定超时, 验证 re-lock 与尝试限次
    //=========================================================================
    logic        pol_rst_n = 1'b0;
    logic        pol_cfg = 1'b0;
    logic        pol_sb_ok = 1'b0;
    logic        pol_unlock_wr = 1'b0;
    logic [31:0] pol_unlock_data = 32'd0;
    logic        pol_relock = 1'b0;
    logic        pol_boot_locked;
    logic [31:0] pol_status;

    sec_boot_protect #(
        .UNLOCK_CODE           (SEC_UNLOCK_CODE),
        .BOOT_TIMEOUT_CYCLES   (32'd50_000_000),
        .UNLOCK_FAIL_MAX       (3),
        .UNLOCK_LOCKOUT_CYCLES (32'd40),
        .UNLOCK_HOLD_CYCLES    (32'd20),
        .TRUST_LOSS_N          (4)
    ) dut_pol (
        .clk              (clk),
        .rst_n            (pol_rst_n),
        .cfg_done_i       (pol_cfg),
        .sec_boot_ok_i    (pol_sb_ok),
        .tamper_detect_i  (1'b0),
        .vccint_alarm_i   (1'b0),
        .vccaux_alarm_i   (1'b0),
        .sec_unlock_wr_i  (pol_unlock_wr),
        .sec_unlock_data_i(pol_unlock_data),
        .sec_relock_i     (pol_relock),
        .sec_mgmt_wr_i    (1'b0),
        .boot_locked_o    (pol_boot_locked),
        .boot_fail_o      (),
        .pcs_lock_o       (),
        .tamper_alarm_o   (),
        .glitch_alarm_o   (),
        .sec_fault_o      (),
        .sec_status_o     (pol_status)
    );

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

    // MI-065-SEC: 写一次正确解锁码 (单拍) — 运行时解锁 / 清除取证位
    task automatic do_unlock();
        @(posedge clk); #1;
        sec_unlock_wr_i   = 1'b1;
        sec_unlock_data_i = SEC_UNLOCK_CODE;
        @(posedge clk); #1;
        sec_unlock_wr_i   = 1'b0;
        sec_unlock_data_i = 32'd0;
    endtask

    // MI-068-SEC: 策略实例 — 正确 / 错误解锁码单拍写
    task automatic do_pol_unlock();
        @(posedge clk); #1;
        pol_unlock_wr   = 1'b1;
        pol_unlock_data = SEC_UNLOCK_CODE;
        @(posedge clk); #1;
        pol_unlock_wr   = 1'b0;
        pol_unlock_data = 32'd0;
    endtask

    task automatic do_pol_wrong();
        @(posedge clk); #1;
        pol_unlock_wr   = 1'b1;
        pol_unlock_data = ~SEC_UNLOCK_CODE;
        @(posedge clk); #1;
        pol_unlock_wr   = 1'b0;
        pol_unlock_data = 32'd0;
    endtask

    initial begin
        cfg_done_i = 1'b0;
        sec_boot_ok_i = 1'b0;
        tamper_detect_i = 1'b0;
        vccint_alarm_i = 1'b0;
        vccaux_alarm_i = 1'b0;
        sec_unlock_wr_i = 1'b0;
        sec_unlock_data_i = 32'd0;
        sec_relock_i = 1'b0;
        sec_mgmt_wr_i = 1'b0;
        rst_n = 1'b0;
        repeat(20) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);

        $display("\n=== SC-1: Initial boot locked ===");
        check(boot_locked_o === 1'b1, "SC-1: boot_locked initially HIGH");
        check(pcs_lock_o === 1'b0, "SC-1: BOOT_WAIT 期间不锁 PCS/PMA");
        check(boot_fail_o === 1'b0, "SC-1: 未超时前 boot_fail=0");

        $display("\n=== SC-2: 连续 8 拍稳定才放行 (MI-065-SEC) ===");
        cfg_done_i <= #1 1'b1;
        sec_boot_ok_i <= #1 1'b1;
        repeat(5) @(posedge clk);
        check(sec_status_o[13] === 1'b0, "SC-2a: 5 拍 (<8) 未达 boot_ready");
        check(sec_status_o[1] === 1'b0, "SC-2a: 5 拍内不得进入 BOOT_OK");
        // 中途掉一拍 → 稳定计数清零, 需重新连续 8 拍
        sec_boot_ok_i <= #1 1'b0;
        repeat(1) @(posedge clk);
        sec_boot_ok_i <= #1 1'b1;
        repeat(3) @(posedge clk);
        check(sec_status_o[1] === 1'b0, "SC-2b: 输入中断后重新计数, 3 拍内未 BOOT_OK");
        repeat(15) @(posedge clk);
        check(sec_status_o[1] === 1'b1, "SC-2c: 连续 8 拍稳定后进入 BOOT_OK");
        check(boot_locked_o === 1'b1, "SC-2d: BOOT_OK 但未写解锁码 → 安全寄存器仍锁定");
        do_unlock();
        repeat(2) @(posedge clk);
        check(boot_locked_o === 1'b0, "SC-2e: 写正确解锁码后解除锁定");

        $display("\n=== SC-3: Tamper detection ===");
        tamper_detect_i <= #1 1'b1;
        repeat(10) @(posedge clk);
        check(tamper_alarm_o === 1'b1, "SC-3: tamper alarm triggered");
        check(boot_locked_o === 1'b1, "SC-3: boot_locked re-asserted (TAMPER_LOCK)");
        check(sec_fault_o === 1'b1, "SC-3: sec_fault triggered");
        check(pcs_lock_o === 1'b1, "SC-3: TAMPER_LOCK 锁 PCS/PMA");

        $display("\n=== SC-4: Tamper lock sticky ===");
        tamper_detect_i <= #1 1'b0;
        repeat(20) @(posedge clk);
        check(boot_locked_o === 1'b1, "SC-4: boot_locked remains (sticky lock)");
        check(tamper_alarm_o === 1'b1, "SC-4: tamper alarm remains (sticky)");
        check(pcs_lock_o === 1'b1, "SC-4: PCS 锁定保持 (sticky)");

        $display("\n=== SC-5: 复位不清取证位, 仅解锁码可清除 (MI-065-SEC) ===");
        cfg_done_i <= #1 1'b0;
        sec_boot_ok_i <= #1 1'b0;
        repeat(5) @(posedge clk);
        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);
        check(tamper_alarm_o === 1'b1, "SC-5a: 系统复位不清篡改取证位");
        check(pcs_lock_o === 1'b1, "SC-5a: 复位后仍 TAMPER_LOCK, PCS 保持锁定");
        check(boot_locked_o === 1'b1, "SC-5a: boot_locked 保持");
        // 写正确解锁码 → 清取证位, 回 BOOT_WAIT 重新校验
        cfg_done_i <= #1 1'b1;
        sec_boot_ok_i <= #1 1'b1;
        do_unlock();
        repeat(2) @(posedge clk);
        check(tamper_alarm_o === 1'b0, "SC-5b: 写解锁码后取证位清除");
        check(pcs_lock_o === 1'b0, "SC-5b: 解锁后 PCS 锁定释放");
        repeat(15) @(posedge clk);
        check(sec_status_o[1] === 1'b1, "SC-5c: 重新完成安全启动 (BOOT_OK)");
        do_unlock();
        repeat(2) @(posedge clk);

        $display("\n=== SC-6: Voltage glitch detection ===");
        vccint_alarm_i <= #1 1'b1;
        repeat(10) @(posedge clk);
        check(glitch_alarm_o === 1'b1, "SC-6: glitch alarm on vccint alarm");
        check(pcs_lock_o === 1'b1, "SC-6: 电压 Glitch 锁 PCS/PMA");
        vccint_alarm_i <= #1 1'b0;
        repeat(10) @(posedge clk);

        $display("\n=== SC-7: 启动超时 → BOOT_FAIL (fail-closed) ===");
        fail_rst_n = 1'b1;
        repeat(120) @(posedge clk);
        check(fail_boot_fail === 1'b1, "SC-7: 超时后 boot_fail_o=1");
        check(fail_pcs_lock === 1'b1, "SC-7: BOOT_FAIL 锁 PCS/PMA");
        check(fail_sec_fault === 1'b1, "SC-7: BOOT_FAIL 拉失效保护");
        check(fail_boot_locked === 1'b1, "SC-7: BOOT_FAIL 保持启动锁定");

        //---------------------------------------------------------------------
        // MI-068-SEC (TR-2026-009 P1-06/P1-07/P1-08): 解锁窗口 / re-lock / 限次
        //   注: 本环境无 Vivado/XSim, 以下用例仅静态提交, 执行状态 NOT RUN
        //---------------------------------------------------------------------
        $display("\n=== SC-8: 解锁窗口超时自动 re-lock (P1-06) ===");
        pol_cfg   = 1'b1;
        pol_sb_ok = 1'b1;
        pol_rst_n = 1'b1;
        repeat(20) @(posedge clk);
        check(pol_status[1] === 1'b1, "SC-8a: 进入 BOOT_OK");
        do_pol_unlock();
        repeat(2) @(posedge clk);
        check(pol_boot_locked === 1'b0, "SC-8b: 正确码解锁成功");
        repeat(30) @(posedge clk);   // > UNLOCK_HOLD_CYCLES (20)
        check(pol_boot_locked === 1'b1, "SC-8c: 空闲窗口超时自动 re-lock");
        do_pol_unlock();
        repeat(2) @(posedge clk);
        check(pol_boot_locked === 1'b0, "SC-8d: 重新解锁成功");

        $display("\n=== SC-9: 显式 re-lock (0xFF4) (P1-06) ===");
        @(posedge clk); #1;
        pol_relock = 1'b1;
        @(posedge clk); #1;
        pol_relock = 1'b0;
        repeat(2) @(posedge clk);
        check(pol_boot_locked === 1'b1, "SC-9: 显式 re-lock 生效");

        $display("\n=== SC-10: 解锁码错误限次 + 锁定超时 (P1-07) ===");
        do_pol_unlock();
        repeat(2) @(posedge clk);
        check(pol_boot_locked === 1'b0, "SC-10a: 解锁成功");
        do_pol_wrong();
        do_pol_wrong();
        do_pol_wrong();
        repeat(2) @(posedge clk);
        check(pol_status[19] === 1'b1, "SC-10b: 错误 3 次后进入锁定超时");
        do_pol_unlock();
        repeat(2) @(posedge clk);
        check(pol_boot_locked === 1'b1, "SC-10c: 锁定超时期间正确码被拒");
        repeat(50) @(posedge clk);   // > UNLOCK_LOCKOUT_CYCLES (40)
        do_pol_unlock();
        repeat(2) @(posedge clk);
        check(pol_boot_locked === 1'b0, "SC-10d: 锁定超时结束后可重新解锁");

        $display("\n=== SC-11: 信任根丢失 → fail-closed (P1-08) ===");
        pol_sb_ok = 1'b0;
        repeat(10) @(posedge clk);
        check(pol_status[20] === 1'b1, "SC-11a: 信任根丢失取证位置位");
        check(pol_boot_locked === 1'b1, "SC-11b: 信任根丢失后保持锁定");
        check(pol_status[4] === 1'b1, "SC-11c: sec_fault 拉高 (fail-closed)");

        $display("\n========================================");
        $display("  MI-062-F tb_sec_boot_protect SUMMARY");
        $display("  PASS: %0d / FAIL: %0d", pass_cnt, fail_cnt);
        $display("========================================");
        if (fail_cnt == 0) $display("  RESULT: PASS");
        else begin
            $display("  RESULT: FAIL");
            $fatal(1, "tb_sec_boot_protect_mi062: %0d failure(s)", fail_cnt);
        end
        $display("========================================");
        $finish;
    end

    initial begin
        #100000;
        $display("[FAIL] TIMEOUT: TB timeout");
        $fatal(1, "tb_sec_boot_protect_mi062: TIMEOUT");
    end

endmodule
