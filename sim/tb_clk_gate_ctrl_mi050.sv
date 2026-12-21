`timescale 1ns / 1ps
//=============================================================================
// tb_clk_gate_ctrl_mi050.sv — Clock Gating Controller Testbench
// MI-050-C / MAJ-013
//
// Test Cases:
//   TC-1: 复位时所有门控使能为 1 (安全默认)
//   TC-2: link down → mac_core_clk_en = 0
//   TC-3: link up → mac_core_clk_en = 1
//   TC-4: mdio_busy → mdio_clk_en = 1
//   TC-5: mdio idle → mdio_clk_en = 0
//   TC-6: thermal throttle → stats_clk_en 降频 (1/4 占空比)
//   TC-7: intr_clk_en 始终为 1
//   TC-8: gate_status_o 正确反映所有使能状态
//=============================================================================

module tb_clk_gate_ctrl_mi050;

    localparam CLK_PERIOD = 10.0;  // 100 MHz
    localparam TC = CLK_PERIOD / 2;

    logic clk, rst_n;
    logic thermal_throttle_i;
    logic link_up_i;
    logic mdio_busy_i;
    logic csr_access_i;
    logic mac_core_clk_en, stats_clk_en, mdio_clk_en, intr_clk_en;
    logic [3:0] gate_status_o;

    clk_gate_ctrl dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .thermal_throttle_i (thermal_throttle_i),
        .link_up_i          (link_up_i),
        .mdio_busy_i        (mdio_busy_i),
        .csr_access_i       (csr_access_i),
        .mac_core_clk_en    (mac_core_clk_en),
        .stats_clk_en       (stats_clk_en),
        .mdio_clk_en        (mdio_clk_en),
        .intr_clk_en        (intr_clk_en),
        .gate_status_o      (gate_status_o)
    );

    // Clock
    initial clk = 0;
    always #(TC) clk = ~clk;

    // Test tracking
    int pass_cnt, fail_cnt;
    string test_name;

    initial begin
        pass_cnt = 0; fail_cnt = 0;

        // Init
        thermal_throttle_i = 0;
        link_up_i = 0;
        mdio_busy_i = 0;
        csr_access_i = 0;
        rst_n = 0;

        repeat(5) @(posedge clk);
        @(negedge clk);

        //===============================================================
        // TC-1: 复位时所有门控使能为 1 (安全默认)
        //===============================================================
        test_name = "TC-1 Reset all gate_en = 1";
        $display("\n=== %s ===", test_name);

        if (mac_core_clk_en && stats_clk_en && mdio_clk_en && intr_clk_en) begin
            pass_cnt++; $display("  PASS: all gate_en = 1 during reset");
        end else begin
            fail_cnt++; $display("  FAIL: mac=%b stats=%b mdio=%b intr=%b",
                                 mac_core_clk_en, stats_clk_en, mdio_clk_en, intr_clk_en);
        end

        // Release reset
        @(negedge clk);
        rst_n = 1;
        @(posedge clk);

        //===============================================================
        // TC-2: link down → mac_core_clk_en = 0 (after 1 cycle)
        //===============================================================
        test_name = "TC-2 link down gates MAC core";
        $display("\n=== %s ===", test_name);

        link_up_i = 0;
        @(posedge clk);
        @(posedge clk);

        if (!mac_core_clk_en) begin
            pass_cnt++; $display("  PASS: mac_core_clk_en = 0 when link down");
        end else begin
            fail_cnt++; $display("  FAIL: mac_core_clk_en = %b (expected 0)", mac_core_clk_en);
        end

        //===============================================================
        // TC-3: link up → mac_core_clk_en = 1
        //===============================================================
        test_name = "TC-3 link up enables MAC core";
        $display("\n=== %s ===", test_name);

        @(negedge clk);
        link_up_i = 1;
        @(posedge clk);
        @(posedge clk);

        if (mac_core_clk_en) begin
            pass_cnt++; $display("  PASS: mac_core_clk_en = 1 when link up");
        end else begin
            fail_cnt++; $display("  FAIL: mac_core_clk_en = %b (expected 1)", mac_core_clk_en);
        end

        //===============================================================
        // TC-4: mdio_busy → mdio_clk_en = 1
        //===============================================================
        test_name = "TC-4 mdio_busy enables MDIO";
        $display("\n=== %s ===", test_name);

        @(negedge clk);
        mdio_busy_i = 1;
        @(posedge clk);
        @(posedge clk);

        if (mdio_clk_en) begin
            pass_cnt++; $display("  PASS: mdio_clk_en = 1 when mdio_busy");
        end else begin
            fail_cnt++; $display("  FAIL: mdio_clk_en = %b (expected 1)", mdio_clk_en);
        end

        //===============================================================
        // TC-5: mdio idle → mdio_clk_en = 0
        //===============================================================
        test_name = "TC-5 mdio idle gates MDIO";
        $display("\n=== %s ===", test_name);

        @(negedge clk);
        mdio_busy_i = 0;
        @(posedge clk);
        @(posedge clk);

        if (!mdio_clk_en) begin
            pass_cnt++; $display("  PASS: mdio_clk_en = 0 when mdio idle");
        end else begin
            fail_cnt++; $display("  FAIL: mdio_clk_en = %b (expected 0)", mdio_clk_en);
        end

        //===============================================================
        // TC-6: thermal throttle → stats_clk_en 降频 (1/4 占空比)
        //===============================================================
        test_name = "TC-6 thermal throttle reduces stats clock";
        $display("\n=== %s ===", test_name);

        @(negedge clk);
        link_up_i = 1;
        csr_access_i = 0;
        thermal_throttle_i = 1;

        // 观察 8 个周期, stats_clk_en 应有 1/4 占空比 (2个周期为1)
        begin
            int on_cnt, off_cnt;
            on_cnt = 0; off_cnt = 0;
            repeat(8) begin
                @(posedge clk);
                if (stats_clk_en) on_cnt++;
                else off_cnt++;
            end
            $display("  stats_clk_en: on=%0d off=%0d (expect ~2 on, ~6 off)", on_cnt, off_cnt);
            if (on_cnt >= 1 && on_cnt <= 4) begin
                pass_cnt++; $display("  PASS: stats_clk_en duty cycle reduced during throttle");
            end else begin
                fail_cnt++; $display("  FAIL: stats_clk_en on_cnt=%0d (expected 1-4)", on_cnt);
            end
        end

        //===============================================================
        // TC-7: intr_clk_en 始终为 1
        //===============================================================
        test_name = "TC-7 intr_clk_en always 1";
        $display("\n=== %s ===", test_name);

        // 测试多个场景
        @(negedge clk);
        thermal_throttle_i = 0;
        link_up_i = 0;
        mdio_busy_i = 0;
        csr_access_i = 0;
        repeat(10) @(posedge clk);

        if (intr_clk_en) begin
            pass_cnt++; $display("  PASS: intr_clk_en = 1 (always on)");
        end else begin
            fail_cnt++; $display("  FAIL: intr_clk_en = %b (expected 1)", intr_clk_en);
        end

        //===============================================================
        // TC-8: gate_status_o 正确反映所有使能状态
        //===============================================================
        test_name = "TC-8 gate_status_o correct";
        $display("\n=== %s ===", test_name);

        @(negedge clk);
        link_up_i = 1;
        mdio_busy_i = 1;
        thermal_throttle_i = 0;
        csr_access_i = 1;
        @(posedge clk);
        @(posedge clk);

        if (gate_status_o == {mac_core_clk_en, stats_clk_en, mdio_clk_en, intr_clk_en}) begin
            pass_cnt++; $display("  PASS: gate_status_o = %b matches individual signals", gate_status_o);
        end else begin
            fail_cnt++; $display("  FAIL: gate_status_o = %b, expected %b",
                                 gate_status_o, {mac_core_clk_en, stats_clk_en, mdio_clk_en, intr_clk_en});
        end

        //===============================================================
        // Summary
        //===============================================================
        $display("\n============================================================");
        $display("  MI-050-C Clock Gating Controller TB Summary:");
        $display("    PASS: %0d", pass_cnt);
        $display("    FAIL: %0d", fail_cnt);
        if (fail_cnt == 0)
            $display("    Result: ALL TESTS PASSED");
        else
            $display("    Result: SOME TESTS FAILED");
        $display("============================================================\n");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_clk_gate_ctrl_mi050: %0d test(s) FAILED", fail_cnt);
        $finish;
    end

    // Timeout watchdog
    initial begin
        repeat(100000) @(posedge clk);
        $display("[FAIL] TIMEOUT");
        $fatal(1, "tb_clk_gate_ctrl_mi050: TIMEOUT");
    end

endmodule
