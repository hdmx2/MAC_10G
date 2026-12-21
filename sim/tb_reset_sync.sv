// ============================================================================
// tb_reset_sync — 复位同步释放 单元测试
// MI-042: 验证 ASYNC_REG 标注重构后功能正确性
// TDD: RED → GREEN → REFACTOR
// ============================================================================

`timescale 1ns/1ps

module tb_reset_sync;
    reg  clk;
    reg  async_rst_n_in;
    wire sync_rst_n_out;

    // 100 MHz clock (10ns period)
    initial clk = 0;
    always #5 clk = ~clk;

    reset_sync dut (
        .clk_dst          (clk),
        .async_rst_n_in   (async_rst_n_in),
        .sync_rst_n_out   (sync_rst_n_out)
    );

    integer tc_pass, tc_fail, tc_num;

    task tc_begin(input string desc);
        tc_num = tc_num + 1;
        $display("\n=== TC-%0d: %s ===", tc_num, desc);
    endtask

    task tc_check(input string name, input integer cond);
        if (cond) begin
            tc_pass = tc_pass + 1;
            $display("  [PASS] %s", name);
        end else begin
            tc_fail = tc_fail + 1;
            $display("  [FAIL] %s", name);
        end
    endtask

    // 在 negedge 驱动复位信号，避免与 posedge always_ff 竞争
    task do_reset;
        begin
            @(negedge clk);
            async_rst_n_in = 1'b0;
            @(negedge clk);
        end
    endtask

    // 在 negedge 释放复位，3-FF 链从下一个 posedge 开始传播
    task do_release;
        begin
            @(negedge clk);
            async_rst_n_in = 1'b1;
        end
    endtask

    initial begin
        // 初始化为 0 (避免 X→1 被误判为 $rose 触发 SVA)
        async_rst_n_in = 1'b0;
        tc_pass = 0;
        tc_fail = 0;
        tc_num  = 0;

        #20;

        //==============================================================
        // TC-001: 异步复位 — async_rst_n_in=0 时立即输出 sync_rst_n_out=0
        //==============================================================
        // 先释放复位，建立 sync_rst_n_out=1 的状态
        do_release;
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
        #1;
        // 然后异步复位
        @(negedge clk);
        async_rst_n_in = 1'b0;
        #1;  // 异步复位立即生效 (不等时钟沿)
        tc_begin("异步复位立即生效");
        tc_check("sync_rst_n_out==0 when rst=0", (sync_rst_n_out === 1'b0));
        #20;

        //==============================================================
        // TC-002: 同步释放 — 释放后 3 posedge 内 sync_rst_n_out=1
        // 3-FF 链: posedge0(sync_ff1) → posedge1(sync_ff2) → posedge2(out_r)
        //==============================================================
        do_reset;
        do_release;            // negedge 释放
        @(posedge clk);        // posedge 0: sync_ff1 <= 1
        @(posedge clk);        // posedge 1: sync_ff2 <= 1
        @(posedge clk);        // posedge 2: sync_rst_n_out_r <= 1
        #1;                    // 等 assign 传播
        tc_begin("同步释放 3 posedge 后生效");
        tc_check("sync_rst_n_out==1 after 3 posedges", (sync_rst_n_out === 1'b1));

        //==============================================================
        // TC-003: 同步释放过程中 sync_rst_n_out 保持 0 (1~2 posedge)
        //==============================================================
        do_reset;
        do_release;            // negedge 释放
        @(posedge clk);        // posedge 0: sync_ff1=1, sync_ff2=0, out_r=0
        #1;
        tc_begin("同步释放前 sync_rst_n_out 保持 0");
        tc_check("sync_rst_n_out==0 after 1 posedge", (sync_rst_n_out === 1'b0));
        @(posedge clk);        // posedge 1: sync_ff2=1, out_r=0
        #1;
        tc_check("sync_rst_n_out==0 after 2 posedges", (sync_rst_n_out === 1'b0));

        //==============================================================
        // TC-004: 反复复位/释放 循环稳定性
        //==============================================================
        tc_begin("反复复位/释放循环 (5 次)");
        begin : gen_loop
            integer i;
            integer loop_ok;
            loop_ok = 1;
            for (i = 0; i < 5; i = i + 1) begin
                do_reset;
                #5;
                if (sync_rst_n_out !== 1'b0) loop_ok = 0;
                do_release;
                @(posedge clk);
                @(posedge clk);
                @(posedge clk);
                #1;
                if (sync_rst_n_out !== 1'b1) loop_ok = 0;
            end
            tc_check("5 次循环复位/释放均正确", (loop_ok == 1));
        end

        //==============================================================
        // 汇总
        //==============================================================
        $display("\n========================================");
        $display("reset_sync 测试汇总: PASS=%0d FAIL=%0d", tc_pass, tc_fail);
        if (tc_fail == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $display("========================================");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_reset_sync: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    // 超时保护
    initial begin
        #10000;
        $display("[FAIL] TIMEOUT: Simulation timeout!");
        $fatal(1, "tb_reset_sync: TIMEOUT (10us watchdog)");
    end
endmodule
