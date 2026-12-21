// ============================================================================
// tb_pcs_block_sync — 块同步 FSM 单元测试
// WBS-3.5 | TDD: RED → GREEN → REFACTOR
// 参考: IEEE 802.3 Clause 49.2.6, DD §6
// ============================================================================

`timescale 1ns/1ps

module tb_pcs_block_sync;
    reg clk;
    always #(1.5515) clk = ~clk;

    reg rst_n;

    reg  [65:0] rx_block;
    reg         block_valid;
    wire        block_lock;
    wire [6:0]  sync_offset;  // MI-058-C6/P1-017: 6-bit→7-bit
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
    task drive_block_with_offset(input [65:0] blk, input [5:0] offset);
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

        // ── TC1: 复位后未锁定 ──
        tc_begin("Reset: block_lock = 0");
        tc_check("block_lock = 0", block_lock == 0);
        tc_check("sync_offset = 0", sync_offset == 0);
        tc_check("aligned_valid = 0", aligned_valid == 0);

        // ── TC2: 锁定序列 ──
        // 在每个 66-bit 块的位 [1:0] 放 SH=01，持续 64 个周期
        tc_begin("Lock Acquisition: 64 valid SH=01 blocks");
        for (int i = 0; i < 64; i++) begin
            drive_block_with_offset({64'h0, 2'b01}, 0);
        end
        repeat(1) @(posedge clk);
        tc_check("block_lock = 1", block_lock == 1);
        tc_check("sync_offset valid", sync_offset == 0);

        // ── TC3: 锁定时 SH 有效检测 ──
        tc_begin("SH Valid detection during LOCK");
        drive_block_with_offset({64'h0, 2'b01}, 0);
        repeat(1) @(posedge clk);
        tc_check("block_lock stays 1", block_lock == 1);

        // ── TC4: 锁定时 SH 无效检测 ──
        tc_begin("SH Invalid detection: SH=11 during LOCK");
        drive_block_with_offset({64'h0, 2'b11}, 0);
        repeat(1) @(posedge clk);
        tc_check("sh_invalid pulse", sh_invalid == 1);

        // ── TC5: 锁定时对齐输出 ──
        tc_begin("Aligned output during LOCK");
        drive_block_with_offset({64'hDEADBEEFCAFEBABE, 2'b01}, 0);
        repeat(1) @(posedge clk);
        tc_check("aligned_valid = 1", aligned_valid == 1);
        tc_check("aligned_block SH=01", aligned_block[1:0] == 2'b01);
        tc_check("aligned_block data", aligned_block[65:2] == 64'hDEADBEEFCAFEBABE);

        // ── TC6: 失锁序列 ──
        // 65 个连续 SH=11 (无效) 应触发失锁
        tc_begin("Unlock: 65 consecutive SH=11 blocks");
        for (int i = 0; i < 65; i++) begin
            drive_block_with_offset({64'h0, 2'b11}, 0);
        end
        repeat(1) @(posedge clk);
        tc_check("block_lock = 0 after unlock", block_lock == 0);

        // ── TC7: 未锁时 SH=10 也应视为有效 ──
        tc_begin("SH=10 valid sync header");
        for (int i = 0; i < 65; i++) begin
            drive_block_with_offset({64'h0, 2'b10}, 0);
            if (block_lock) $display("  TC7: LOCK at blk %0d", i);
        end
        repeat(1) @(posedge clk);
        $display("  TC7: final block_lock=%b", block_lock);
        tc_check("lock with SH=10", block_lock == 1);

        // ── 汇总 ──
        $display("\n===========================================");
        $display("  RESULT: PASS=%0d  FAIL=%0d", tc_pass, tc_fail);
        $display("===========================================");
        if (tc_fail == 0) $display("RESULT: PASS");
        else              $display("RESULT: FAIL — %0d TESTS FAILED", tc_fail);
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pcs_block_sync: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    initial begin
        $dumpfile("tb_pcs_block_sync.vcd");
        $dumpvars(0, tb_pcs_block_sync);
    end
endmodule
