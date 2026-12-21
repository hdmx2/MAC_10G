`timescale 1ns / 1ps
//=============================================================================
// tb_cdc_pulse_sync_mi058c5.sv — MI-058-C5 TDD RED
//   验证 cdc_pulse_sync (toggle-based 脉冲同步器):
//     1. 源域单周期脉冲 → 目的域单周期脉冲
//     2. 多个连续脉冲不丢失 (每个 toggle 产生一个输出脉冲)
//     3. 无脉冲时输出为 0
//     4. 复位清零
//   P1-030 关联: pma_link_down_pulse (pcs_clk) → intr_ctrl (s_axi_aclk) 跨域
//=============================================================================
module tb_cdc_pulse_sync_mi058c5;

    localparam SRC_CLK_PERIOD = 3.1;   // pcs_clk 322 MHz
    localparam DST_CLK_PERIOD = 10.0;  // s_axi_aclk 100 MHz

    logic src_clk, dst_clk, rst_n;
    logic pulse_in;
    logic pulse_out;

    integer pass = 0;
    integer fail = 0;

    task check(input cond, input [255:0] msg);
        begin
            if (cond) pass = pass + 1;
            else begin fail = fail + 1; $error("FAIL: %0s", msg); end
        end
    endtask

    // 时钟生成 (异步, 相位偏移)
    initial src_clk = 0;
    initial dst_clk = 0;
    always #(SRC_CLK_PERIOD/2) src_clk = ~src_clk;
    always #(DST_CLK_PERIOD/2) dst_clk = ~dst_clk;

    // DUT
    cdc_pulse_sync u_dut (
        .src_clk    (src_clk),
        .src_rst_n  (rst_n),
        .pulse_in   (pulse_in),
        .dst_clk    (dst_clk),
        .dst_rst_n  (rst_n),
        .pulse_out  (pulse_out)
    );

    // 目的域脉冲计数
    integer out_pulse_cnt;
    always @(posedge dst_clk or negedge rst_n) begin
        if (!rst_n) out_pulse_cnt <= 0;
        else if (pulse_out) out_pulse_cnt <= out_pulse_cnt + 1;
    end

    // 复位
    initial begin
        rst_n = 0;
        pulse_in = 0;
        #(DST_CLK_PERIOD*5);
        rst_n = 1;
        #(DST_CLK_PERIOD*5);
    end

    // 测试序列
    initial begin
        @(posedge rst_n);
        #(DST_CLK_PERIOD*3);

        // === TC1: 单脉冲传递 ===
        $display("\n=== TC1: 单脉冲传递 ===");
        out_pulse_cnt = 0;
        @(posedge src_clk); pulse_in = 1;
        @(posedge src_clk); pulse_in = 0;
        // 等待足够时间让脉冲同步到目的域
        #(DST_CLK_PERIOD*10);
        check(out_pulse_cnt == 1, "TC1: 单脉冲产生 1 个输出脉冲");

        // === TC2: 无脉冲时输出为 0 ===
        $display("\n=== TC2: 无脉冲时输出为 0 ===");
        out_pulse_cnt = 0;
        #(DST_CLK_PERIOD*10);
        check(out_pulse_cnt == 0, "TC2: 无脉冲无输出");

        // === TC3: 多个间隔脉冲 (每个至少间隔 2 src 周期) ===
        $display("\n=== TC3: 多个间隔脉冲 ===");
        out_pulse_cnt = 0;
        @(posedge src_clk); pulse_in = 1;
        @(posedge src_clk); pulse_in = 0;
        #(SRC_CLK_PERIOD*4);
        @(posedge src_clk); pulse_in = 1;
        @(posedge src_clk); pulse_in = 0;
        #(SRC_CLK_PERIOD*4);
        @(posedge src_clk); pulse_in = 1;
        @(posedge src_clk); pulse_in = 0;
        #(DST_CLK_PERIOD*15);
        check(out_pulse_cnt == 3, "TC3: 3 个间隔脉冲产生 3 个输出");

        // === TC4: 输出脉冲为单周期 (one-shot) ===
        $display("\n=== TC4: 输出脉冲单周期 ===");
        out_pulse_cnt = 0;
        @(posedge src_clk); pulse_in = 1;
        @(posedge src_clk); pulse_in = 0;
        // 等待输出脉冲出现
        wait(pulse_out);
        @(posedge dst_clk);
        #1;  // 等 NBA 稳定后再采样组合输出
        check(pulse_out == 1'b0, "TC4: 输出脉冲为单周期 (下一周期已归零)");

        // === TC5: 复位清零 ===
        $display("\n=== TC5: 复位清零 ===");
        rst_n = 0;
        #(DST_CLK_PERIOD*3);
        check(pulse_out == 1'b0, "TC5: 复位后输出为 0");
        rst_n = 1;
        #(DST_CLK_PERIOD*3);

        $display("\n========================================");
        $display("cdc_pulse_sync TB: PASS=%0d FAIL=%0d", pass, fail);
        $display("========================================");
        if (fail == 0) $display("ALL TESTS PASSED");
        else $display("SOME TESTS FAILED");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail != 0) $fatal(1, "tb_cdc_pulse_sync_mi058c5: %0d test(s) FAILED", fail);
        $finish;
    end

endmodule
