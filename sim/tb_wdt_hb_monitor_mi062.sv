`timescale 1ns / 1ps
//=============================================================================
// tb_wdt_hb_monitor_mi062.sv - MI-062-F (TR-2026-006 P1-02) 心跳/WDT 监控 TB
//   DUT: wdt_hb_monitor
//   场景: SC-1 正常心跳 / SC-2 心跳丢失 / SC-3 心跳恢复
//   规范: GJB 546A failsafe / WDT 验证充分性
//=============================================================================
module tb_wdt_hb_monitor_mi062;

    localparam CLK_PERIOD = 10.0;

    logic clk;
    logic rst_n;
    logic heartbeat_i;
    logic [31:0] timeout_i;
    logic [31:0] hb_thresh_i;
    logic [1:0] ctrl_i;
    logic wdt_timeout_o;
    // MI-065-SEC: 看门狗复位请求 (ctrl_i[0] 使能)
    logic wdt_reset_o;
    logic hb_warning_o;
    logic [31:0] hb_count_o;

    int pass_cnt = 0;
    int fail_cnt = 0;

    wdt_hb_monitor #(
        .DEFAULT_TIMEOUT  (100),
        .DEFAULT_HB_THRESH(10)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .heartbeat_i    (heartbeat_i),
        .timeout_i      (timeout_i),
        .hb_thresh_i    (hb_thresh_i),
        .ctrl_i         (ctrl_i),
        .wdt_timeout_o  (wdt_timeout_o),
        .wdt_reset_o    (wdt_reset_o),
        .hb_warning_o   (hb_warning_o),
        .hb_count_o     (hb_count_o)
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

    task send_heartbeats(input int n, input int period);
        int i;
        begin
            for (i = 0; i < n; i++) begin
                @(posedge clk);
                #1 heartbeat_i = 1'b1;
                @(posedge clk);
                #1 heartbeat_i = 1'b0;
                repeat(period-2) @(posedge clk);
            end
        end
    endtask

    initial begin
        heartbeat_i = 1'b0;
        timeout_i = 32'd100;
        hb_thresh_i = 32'd10;
        ctrl_i = 2'b11;
        rst_n = 1'b0;
        repeat(20) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat(10) @(posedge clk);

        $display("\n=== SC-1: Normal heartbeat ===");
        send_heartbeats(5, 20);
        check(wdt_timeout_o === 1'b0, "SC-1: no WDT timeout with regular heartbeat");
        check(hb_count_o >= 5, "SC-1: heartbeat count incremented");

        $display("\n=== SC-2: Heartbeat loss ===");
        heartbeat_i = 1'b0;
        repeat(150) @(posedge clk);
        check(wdt_timeout_o === 1'b1, "SC-2: WDT timeout after heartbeat loss");
        $display("  wdt_timeout_o=%b hb_count_o=%0d", wdt_timeout_o, hb_count_o);

        $display("\n=== SC-3: Heartbeat recovery ===");
        @(posedge clk);
        #1 heartbeat_i = 1'b1;
        @(posedge clk);
        #1 heartbeat_i = 1'b0;
        repeat(5) @(posedge clk);
        check(wdt_timeout_o === 1'b0, "SC-3: WDT timeout cleared after heartbeat resume");
        check(wdt_reset_o === 1'b0, "SC-3: WDT reset request cleared after heartbeat resume");

        //=== MI-065-SEC: ctrl_i 门控语义 ===
        $display("\n=== SC-4: ctrl_i[1]=0 (irq 关闭) → 超时不上报 wdt_timeout_o ===");
        ctrl_i = 2'b10;                       // irq_en=0, reset_en=1
        heartbeat_i = 1'b0;
        repeat(150) @(posedge clk);
        check(wdt_timeout_o === 1'b0, "SC-4: irq 关闭时 wdt_timeout_o 保持 0");
        check(wdt_reset_o === 1'b1, "SC-4: reset_en=1 时超时产生 wdt_reset_o");

        $display("\n=== SC-5: ctrl_i[0]=0 (复位关闭) → 只上报 irq, 不请求复位 ===");
        ctrl_i = 2'b01;                       // irq_en=1, reset_en=0
        @(posedge clk); #1 heartbeat_i = 1'b1;
        @(posedge clk); #1 heartbeat_i = 1'b0;
        repeat(150) @(posedge clk);
        check(wdt_timeout_o === 1'b1, "SC-5: irq 使能时超时上报 wdt_timeout_o");
        check(wdt_reset_o === 1'b0, "SC-5: reset 关闭时不产生复位请求");

        $display("\n========================================");
        $display("  MI-062-F tb_wdt_hb_monitor SUMMARY");
        $display("  PASS: %0d / FAIL: %0d", pass_cnt, fail_cnt);
        $display("========================================");
        if (fail_cnt == 0) $display("  RESULT: PASS");
        else begin
            $display("  RESULT: FAIL");
            $fatal(1, "tb_wdt_hb_monitor_mi062: %0d failure(s)", fail_cnt);
        end
        $display("========================================");
        $finish;
    end

    initial begin
        #100000;
        $display("[FAIL] TIMEOUT: TB timeout");
        $fatal(1, "tb_wdt_hb_monitor_mi062: TIMEOUT");
    end

endmodule
