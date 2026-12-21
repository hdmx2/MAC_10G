// ============================================================================
// tb_pcs_block_sync_mi058c6 — MI-058-C6 P1-017 位宽修复 TDD
// 验证: sync_offset_o 从 6-bit → 7-bit, 支持 offset=64/65 不截断
// 参考: IEEE 802.3 Clause 49.2.6; TR-2026-003 P1-017
// ============================================================================

`timescale 1ns/1ps

module tb_pcs_block_sync_mi058c6;
    reg clk;
    always #(1.5515) clk = ~clk;   // 322.266 MHz pcs_clk

    reg rst_n;

    reg  [65:0] rx_block;
    reg         block_valid;
    wire        block_lock;
    wire [6:0]  sync_offset;       // MI-058-C6: 6-bit → 7-bit (P1-017)
    wire [65:0] aligned_block;
    wire        aligned_valid;
    wire        sh_valid;
    wire        sh_invalid;

    pcs_block_sync dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .rx_block_i       (rx_block),
        .block_valid_i    (block_valid),
        .block_lock_o     (block_lock),
        .sync_offset_o    (sync_offset),
        .aligned_block_o  (aligned_block),
        .aligned_valid_o  (aligned_valid),
        .sh_valid_o       (sh_valid),
        .sh_invalid_o     (sh_invalid)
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

    // 驱动 66-bit 块 (含指定偏移的 SH 模式)
    // MI-053: 增加 1 拍等待以适配 sh_at_offset_r / aligned_block_r 流水线级
    task drive_block_with_offset(input [65:0] blk, input [6:0] offset);
        rx_block <= blk;
        block_valid <= 1'b1;
        @(posedge clk);
        block_valid <= 1'b0;
        @(posedge clk);  // 流水线级 1: shreg 捕获 + extract_valid_r
        @(posedge clk);  // 流水线级 2 (MI-053): FSM 评估 + 输出寄存器
    endtask

    initial begin
        clk = 0; rst_n = 0; tc_pass = 0; tc_fail = 0; tc_num = 0;
        rx_block = 66'h0; block_valid = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        // ── TC1: P1-017 位宽验证 — sync_offset_o 应为 7-bit ──
        tc_begin("P1-017: sync_offset_o width = 7-bit");
        tc_check("sync_offset is 7-bit wide", $bits(sync_offset) == 7);

        // ── TC2: 复位后未锁定 ──
        tc_begin("Reset: block_lock = 0, sync_offset = 0");
        tc_check("block_lock = 0", block_lock == 0);
        tc_check("sync_offset = 0", sync_offset == 0);
        tc_check("aligned_valid = 0", aligned_valid == 0);

        // ── TC3: P1-017 offset=64 不截断 — 通过 force 验证 ──
        // 强制 current_offset=64, 在 shreg[65:64] 放有效 SH, 触发锁定
        tc_begin("P1-017: offset=64 no truncation (force current_offset=64)");
        // 强制 current_offset = 64
        force dut.current_offset = 7'd64;
        // 构造块: bit[65:64]=01 (有效 SH), 在 offset=64 位置读取
        // shreg[65:64] = rx_block[65:64] (最新移入的块高位)
        rx_block <= {2'b01, 64'h0};   // bit[65:64]=01
        block_valid <= 1'b1;
        @(posedge clk);
        block_valid <= 1'b0;
        @(posedge clk);  // shreg 捕获 + extract
        @(posedge clk);  // FSM 评估: sh_at_offset_r = shreg[65:64] = 01 → valid
        // 此时 sh_cnt=1, current_offset 仍为 64 (force)
        // 继续发送 63 个有效块完成锁定 (64 total)
        for (int i = 1; i < 64; i++) begin
            rx_block <= {2'b01, 64'h0};
            block_valid <= 1'b1;
            @(posedge clk);
            block_valid <= 1'b0;
            @(posedge clk);
            @(posedge clk);
        end
        repeat(2) @(posedge clk);
        tc_check("block_lock = 1 at offset=64", block_lock == 1);
        // P1-017 核心: sync_offset_o 应为 64, 不是截断后的 0
        tc_check("sync_offset = 64 (no truncation to 0)", sync_offset == 7'd64);
        tc_check("sync_offset != 0 (old 6-bit truncation)", sync_offset != 7'd0);
        release dut.current_offset;

        // ── TC4: P1-017 offset 范围验证 — current_offset 0-65 共 66 个位置 ──
        // FSM: current_offset < 65 递增, =65 归零。范围 0-65 (7-bit 需求)
        tc_begin("P1-017: current_offset range 0-65 (66 positions, 7-bit)");
        rst_n = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);
        // 发送 65 个无效块, current_offset: 0→1→...→64→65
        for (int i = 0; i < 65; i++) begin
            rx_block <= 66'h0;  // 全 0, SH=00 无效
            block_valid <= 1'b1;
            @(posedge clk);
            block_valid <= 1'b0;
            @(posedge clk);
            @(posedge clk);
        end
        // 65 个无效块后, current_offset = 65 (需 7-bit 表示, 6-bit 会截断)
        @(posedge clk);  // 等 NBA 完成后再采样
        tc_check("current_offset = 65 after 65 invalid (7-bit needed)", dut.current_offset == 7'd65);
        tc_check("current_offset reaches 65 (not capped at 63)", dut.current_offset > 7'd63);
        // 第 66 个无效块: current_offset 65 → 0 (归零)
        rx_block <= 66'h0;
        block_valid <= 1'b1;
        @(posedge clk);
        block_valid <= 1'b0;
        @(posedge clk);
        @(posedge clk);  // T3: extract_valid_r <= 1
        @(posedge clk);  // T4: FSM 评估 extract_valid_r=1 → current_offset <= 0
        @(posedge clk);  // T5: 等 NBA 生效后采样
        tc_check("current_offset wraps to 0 after 66 invalid", dut.current_offset == 7'd0);

        // ── TC5: 锁定序列 (offset=0 基线回归) ──
        tc_begin("Lock Acquisition: 64 valid SH=01 blocks at offset=0");
        rst_n = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);
        for (int i = 0; i < 64; i++) begin
            drive_block_with_offset({64'h0, 2'b01}, 0);
        end
        repeat(1) @(posedge clk);
        tc_check("block_lock = 1", block_lock == 1);
        tc_check("sync_offset = 0", sync_offset == 0);

        // ── 汇总 ──
        $display("\n===========================================");
        $display("  MI-058-C6 RESULT: PASS=%0d  FAIL=%0d", tc_pass, tc_fail);
        $display("===========================================");
        if (tc_fail == 0) $display("RESULT: PASS");
        else              $display("RESULT: FAIL — %0d TESTS FAILED", tc_fail);
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pcs_block_sync_mi058c6: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    initial begin
        $dumpfile("tb_pcs_block_sync_mi058c6.vcd");
        $dumpvars(0, tb_pcs_block_sync_mi058c6);
    end
endmodule
