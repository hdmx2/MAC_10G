`timescale 1ns / 1ps
//=============================================================================
// tb_cdc_async_fifo_mi054.sv — MI-054 TDD RED→GREEN Testbench
// 目标: 验证 CRT-101 修复 (empty/full 寄存器化) 后功能正确性 + 寄存器化行为
// TDD RED: 当前 RTL (组合 empty/full) → 寄存器化测试用例 FAIL
// TDD GREEN: 修复后 RTL (寄存器 empty/full) → 全部 PASS
//=============================================================================

module tb_cdc_async_fifo_mi054;

    //=========================================================================
    // 参数
    //=========================================================================
    localparam DATA_WIDTH = 72;
    localparam FIFO_DEPTH = 16;
    localparam WR_CLK_PERIOD = 10;  // 100 MHz
    localparam RD_CLK_PERIOD = 8;   // 125 MHz

    //=========================================================================
    // DUT 信号
    //=========================================================================
    logic                     wr_clk;
    logic                     wr_rst_n;
    logic                     wr_en;
    logic [DATA_WIDTH-1:0]    wr_data;
    logic                     full;
    logic                     almost_full;
    logic                     prog_full;

    logic                     rd_clk;
    logic                     rd_rst_n;
    logic                     rd_en;
    logic [DATA_WIDTH-1:0]    rd_data;
    logic                     empty;
    logic                     almost_empty;
    logic                     prog_empty;

    logic [$clog2(FIFO_DEPTH):0] rd_count;
    logic [$clog2(FIFO_DEPTH):0] wr_count;

    //=========================================================================
    // DUT 实例化
    //=========================================================================
    cdc_async_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .FIFO_DEPTH(FIFO_DEPTH),
        .ALMOST_FULL_THRESH(2),
        .ALMOST_EMPTY_THRESH(2),
        .FWFT(1)
    ) u_dut (
        .wr_clk        (wr_clk),
        .wr_rst_n      (wr_rst_n),
        .wr_en         (wr_en),
        .wr_data       (wr_data),
        .full          (full),
        .almost_full   (almost_full),
        .prog_full     (prog_full),
        .rd_clk        (rd_clk),
        .rd_rst_n      (rd_rst_n),
        .rd_en         (rd_en),
        .rd_data       (rd_data),
        .empty         (empty),
        .almost_empty  (almost_empty),
        .prog_empty    (prog_empty),
        .rd_count      (rd_count),
        .wr_count      (wr_count)
    );

    //=========================================================================
    // 时钟生成
    //=========================================================================
    initial wr_clk = 1'b0;
    initial rd_clk = 1'b0;
    always #(WR_CLK_PERIOD/2) wr_clk = ~wr_clk;
    always #(RD_CLK_PERIOD/2) rd_clk = ~rd_clk;

    //=========================================================================
    // 测试统计
    //=========================================================================
    integer tc_pass = 0;
    integer tc_fail = 0;
    integer tc_total = 0;

    task automatic check_tc(input integer tc_num, input string tc_name, input logic pass);
        tc_total++;
        if (pass) begin
            tc_pass++;
            $display("  TC%0d: %s - PASS", tc_num, tc_name);
        end else begin
            tc_fail++;
            $display("  TC%0d: %s - FAIL", tc_num, tc_name);
        end
    endtask

    //=========================================================================
    // 复位任务
    //=========================================================================
    task automatic do_reset();
        wr_en = 1'b0;
        wr_data = '0;
        rd_en = 1'b0;
        wr_rst_n = 1'b0;
        rd_rst_n = 1'b0;
        repeat(10) @(posedge wr_clk);
        repeat(10) @(posedge rd_clk);
        // 释放复位 — 同步释放避免竞争
        @(negedge wr_clk);
        wr_rst_n = 1'b1;
        @(negedge rd_clk);
        rd_rst_n = 1'b1;
        repeat(10) @(posedge wr_clk);
        repeat(10) @(posedge rd_clk);
    endtask

    //=========================================================================
    // 写任务 (单次写)
    //=========================================================================
    task automatic write_one(input [DATA_WIDTH-1:0] data);
        @(negedge wr_clk);
        wr_en = 1'b1;
        wr_data = data;
        @(negedge wr_clk);
        wr_en = 1'b0;
    endtask

    //=========================================================================
    // 读任务 (单次读)
    //=========================================================================
    task automatic read_one();
        @(negedge rd_clk);
        rd_en = 1'b1;
        @(negedge rd_clk);
        rd_en = 1'b0;
    endtask

    //=========================================================================
    // 主测试流程
    //=========================================================================
    initial begin
        $display("========================================");
        $display(" tb_cdc_async_fifo_mi054 — MI-054 TDD");
        $display(" CRT-101: empty/full 寄存器化验证");
        $display("========================================");

        //===========================================================
        // TC1-TC5: 复位行为验证
        //===========================================================
        $display("[Phase 1] 复位行为验证");
        do_reset();
        @(posedge rd_clk); #1;
        check_tc(1, "复位后 empty=1", (empty === 1'b1));
        check_tc(2, "复位后 full=0", (full === 1'b0));
        check_tc(3, "复位后 almost_full=0", (almost_full === 1'b0));
        check_tc(4, "复位后 almost_empty=1", (almost_empty === 1'b1));
        check_tc(5, "复位后 prog_empty=1", (prog_empty === 1'b1));

        //===========================================================
        // TC6-TC10: 基本写读 + FWFT 验证
        //===========================================================
        $display("[Phase 2] 基本写读 + FWFT");
        do_reset();

        // 写 1 个数据
        write_one(72'h01_AABBCCDDEEFF0011);
        // 等待同步 (3-FF 同步器 + 余量)
        repeat(10) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        check_tc(6, "写入后 empty=0", (empty === 1'b0));
        check_tc(7, "FWFT rd_data 正确", (rd_data === 72'h01_AABBCCDDEEFF0011));

        // 读 1 个数据
        read_one();
        repeat(5) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        check_tc(8, "读空后 empty=1", (empty === 1'b1));
        check_tc(9, "读空后 full=0", (full === 1'b0));
        check_tc(10, "读空后 rd_count=0", (rd_count === '0));

        //===========================================================
        // TC11-TC15: FIFO 满检测 + 寄存器化验证
        //===========================================================
        $display("[Phase 3] FIFO 满检测 + 寄存器化");
        do_reset();

        // 写 FIFO_DEPTH-1 个数据 (差 1 个满)
        for (int i = 0; i < FIFO_DEPTH - 1; i++) begin
            @(negedge wr_clk);
            // 等待 not full
            while (full === 1'b1) @(negedge wr_clk);
            wr_en = 1'b1;
            wr_data = {8'h01, 64'h1000 + i};
        end
        @(negedge wr_clk);
        wr_en = 1'b0;
        // 等待同步
        repeat(15) @(posedge wr_clk);

        // 写最后 1 个 (第 FIFO_DEPTH 个)
        @(negedge wr_clk);
        wr_en = 1'b1;
        wr_data = {8'h01, 64'hFFFF};
        // 关键: 写入发生在下个 posedge, wptr_gray 同时更新
        // 在该 posedge 后: full_comb=1 (新 wptr_gray), full_reg=0 (旧 full_comb)
        @(posedge wr_clk); #1;
        // 此处: wptr_gray 刚更新, full_comb=1, full_reg=0 (1 周期延迟)
        // TDD RED: 组合 full=1 (立即), 期望 0 → FAIL
        // TDD GREEN: 寄存 full=0 (延迟), 期望 0 → PASS
        check_tc(11, "满写入后 full 寄存器化 (延迟1拍, 期望0)", (full === 1'b0));
        // Deassert wr_en after the check
        @(negedge wr_clk);
        wr_en = 1'b0;

        @(posedge wr_clk); #1;
        // 再过 1 拍, 寄存 full 应为 1
        check_tc(12, "满写入后 full 最终=1", (full === 1'b1));
        check_tc(13, "满后 wr_count=FIFO_DEPTH", (wr_count === FIFO_DEPTH));

        // 尝试再写 (应被 full 阻止)
        @(negedge wr_clk);
        wr_en = 1'b1;
        wr_data = {8'h01, 64'hEEEE};
        @(negedge wr_clk);
        wr_en = 1'b0;
        @(posedge wr_clk); #1;
        check_tc(14, "满后写入被阻止 (wr_count 不变)", (wr_count === FIFO_DEPTH));

        // 读出验证数据完整性
        @(posedge rd_clk); #1;
        // 等待同步
        repeat(15) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        check_tc(15, "满FIFO后 empty=0 (有数据)", (empty === 1'b0));

        //===========================================================
        // TC16-TC20: FIFO 空检测 + 寄存器化验证
        //===========================================================
        $display("[Phase 4] FIFO 空检测 + 寄存器化");
        do_reset();

        // 写 1 个数据
        write_one(72'h02_BEEFCAFE);
        repeat(10) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        check_tc(16, "写入1个后 empty=0", (empty === 1'b0));

        // 手动执行 read 以精确控制时序 (替代 read_one)
        // 当前状态: FIFO 有 1 个数据, empty=0 (registered)
        @(negedge rd_clk);
        rd_en = 1'b1;
        // 下个 posedge: rptr_bin 增量, rptr_gray 更新, empty_comb 变 1
        // empty_reg 在该 posedge 仍为旧值 (0)
        @(posedge rd_clk); #1;
        // 此处: rptr_gray 刚更新, empty_comb=1, empty_reg=0 (1 周期延迟)
        // TDD RED: 组合 empty=1 (立即), 期望 0 → FAIL
        // TDD GREEN: 寄存 empty=0 (延迟), 期望 0 → PASS
        check_tc(17, "读空后 empty 寄存器化 (延迟1拍, 期望0)", (empty === 1'b0));
        @(negedge rd_clk);
        rd_en = 1'b0;

        @(posedge rd_clk); #1;
        // 再过 1 拍, 寄存 empty 应为 1
        check_tc(18, "读空后 empty 最终=1", (empty === 1'b1));
        check_tc(19, "空后 rd_count=0", (rd_count === '0));
        check_tc(20, "空后 full=0", (full === 1'b0));

        //===========================================================
        // TC21-TC25: 回绕测试 (写满→读空→再写满)
        //===========================================================
        $display("[Phase 5] 回绕测试");
        do_reset();

        // 第 1 轮: 写满
        for (int i = 0; i < FIFO_DEPTH; i++) begin
            @(negedge wr_clk);
            while (full === 1'b1) @(negedge wr_clk);
            wr_en = 1'b1;
            wr_data = {8'hAA, 64'hA000 + i};
        end
        @(negedge wr_clk);
        wr_en = 1'b0;
        repeat(15) @(posedge wr_clk);
        @(posedge wr_clk); #1;
        @(posedge wr_clk); #1;
        check_tc(21, "第1轮写满 full=1", (full === 1'b1));

        // 第 1 轮: 读空
        for (int i = 0; i < FIFO_DEPTH; i++) begin
            @(negedge rd_clk);
            while (empty === 1'b1) @(negedge rd_clk);
            rd_en = 1'b1;
        end
        @(negedge rd_clk);
        rd_en = 1'b0;
        repeat(15) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        @(posedge rd_clk); #1;
        check_tc(22, "第1轮读空 empty=1", (empty === 1'b1));

        // 第 2 轮: 再写满 (Gray 码指针已回绕)
        for (int i = 0; i < FIFO_DEPTH; i++) begin
            @(negedge wr_clk);
            while (full === 1'b1) @(negedge wr_clk);
            wr_en = 1'b1;
            wr_data = {8'hBB, 64'hB000 + i};
        end
        @(negedge wr_clk);
        wr_en = 1'b0;
        repeat(15) @(posedge wr_clk);
        @(posedge wr_clk); #1;
        @(posedge wr_clk); #1;
        check_tc(23, "第2轮回绕写满 full=1", (full === 1'b1));
        check_tc(24, "第2轮有数据 empty=0", (empty === 1'b0));

        // 第 2 轮: 再读空
        for (int i = 0; i < FIFO_DEPTH; i++) begin
            @(negedge rd_clk);
            while (empty === 1'b1) @(negedge rd_clk);
            rd_en = 1'b1;
        end
        @(negedge rd_clk);
        rd_en = 1'b0;
        repeat(15) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        @(posedge rd_clk); #1;
        check_tc(25, "第2轮回绕读空 empty=1", (empty === 1'b1));

        //===========================================================
        // TC26-TC30: 数据完整性验证 (写读比对)
        //===========================================================
        $display("[Phase 6] 数据完整性验证");
        do_reset();

        // 写 8 个数据并记录
        for (int i = 0; i < 8; i++) begin
            @(negedge wr_clk);
            wr_en = 1'b1;
            wr_data = {8'h03, 64'hD000 + i*16};
        end
        @(negedge wr_clk);
        wr_en = 1'b0;
        repeat(20) @(posedge rd_clk);

        // 读出并比对
        begin
            logic [DATA_WIDTH-1:0] expected;
            integer mismatch_cnt;
            mismatch_cnt = 0;
            for (int i = 0; i < 8; i++) begin
                @(negedge rd_clk);
                while (empty === 1'b1) @(negedge rd_clk);
                rd_en = 1'b1;
                @(posedge rd_clk); #1;
                expected = {8'h03, 64'hD000 + i*16};
                if (rd_data !== expected) begin
                    mismatch_cnt++;
                    $display("    数据不一致[%0d]: 期望 %h, 实际 %h",
                             i, expected, rd_data);
                end
            end
            @(negedge rd_clk);
            rd_en = 1'b0;
            check_tc(26, "8个数据完整性比对", (mismatch_cnt == 0));
        end

        // FWFT 预取验证: 写入后无需 rd_en 即可看到首个数据
        do_reset();
        write_one(72'h04_0123456789ABCDEF);
        repeat(15) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        check_tc(27, "FWFT 首数据自动出现", (rd_data === 72'h04_0123456789ABCDEF));
        check_tc(28, "FWFT empty=0 (有预取数据)", (empty === 1'b0));

        // 连续写读 (同时)
        do_reset();
        fork
            begin
                // 写线程
                for (int i = 0; i < 16; i++) begin
                    @(negedge wr_clk);
                    while (full === 1'b1) @(negedge wr_clk);
                    wr_en = 1'b1;
                    wr_data = {8'h05, 64'hF000 + i};
                end
                @(negedge wr_clk);
                wr_en = 1'b0;
            end
            begin
                // 读线程 (等待数据到达后开始读)
                repeat(20) @(posedge rd_clk);
                for (int i = 0; i < 16; i++) begin
                    @(negedge rd_clk);
                    while (empty === 1'b1) @(negedge rd_clk);
                    rd_en = 1'b1;
                end
                @(negedge rd_clk);
                rd_en = 1'b0;
            end
        join
        repeat(20) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        @(posedge rd_clk); #1;
        check_tc(29, "同时读写后 empty=1 (全部读出)", (empty === 1'b1));
        check_tc(30, "同时读写后 full=0", (full === 1'b0));

        //===========================================================
        // TC31: 不溢出安全验证
        //===========================================================
        $display("[Phase 7] 安全验证");
        do_reset();
        // 写满 + 额外尝试写 4 个
        for (int i = 0; i < FIFO_DEPTH + 4; i++) begin
            @(negedge wr_clk);
            wr_en = 1'b1;
            wr_data = {8'h06, 64'hC000 + i};
        end
        @(negedge wr_clk);
        wr_en = 1'b0;
        repeat(15) @(posedge wr_clk);
        @(posedge wr_clk); #1;
        @(posedge wr_clk); #1;
        // full 应为 1, wr_count 不超过 FIFO_DEPTH
        check_tc(31, "溢出保护: full=1", (full === 1'b1));

        //===========================================================
        // TC32: 不下溢安全验证
        //===========================================================
        do_reset();
        // 空 FIFO 时尝试读 4 个
        for (int i = 0; i < 4; i++) begin
            @(negedge rd_clk);
            rd_en = 1'b1;
        end
        @(negedge rd_clk);
        rd_en = 1'b0;
        repeat(5) @(posedge rd_clk);
        @(posedge rd_clk); #1;
        check_tc(32, "下溢保护: empty=1 (仍空)", (empty === 1'b1));

        //===========================================================
        // 汇总
        //===========================================================
        $display("========================================");
        $display(" RESULT: %0d/%0d PASS, %0d FAIL", tc_pass, tc_total, tc_fail);
        $display("========================================");
        if (tc_fail > 0)
            $display(" RED PHASE: 寄存器化测试用例 FAIL — 预期行为");
        else
            $display(" GREEN PHASE: 全部 PASS — 修复验证通过");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_cdc_async_fifo_mi054: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    //=========================================================================
    // 超时保护
    //=========================================================================
    initial begin
        #1000000;
        $display("[FAIL] TIMEOUT: Simulation timeout");
        $fatal(1, "tb_cdc_async_fifo_mi054: TIMEOUT");
    end

endmodule
