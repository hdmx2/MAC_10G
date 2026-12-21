// ============================================================================
// tb_pcs_descrambler — 自同步解扰器 Testbench (WBS-3.3)
// 测试覆盖: TC-01 正常解扰, TC-02 bypass 直通, TC-03 同步头透传,
//           TC-04 自同步恢复, TC-05 连续数据流, TC-06 valid 握手
//
// 策略：维护虚拟 scrambler LFSR，逐块生成加扰数据→解扰→比对原始
// 驱动模式：NBA <= (与 scrambler TB 一致, 避免 always_comb 竞态)
// ============================================================================

`timescale 1ns / 1ps

module tb_pcs_descrambler;

    reg         clk;
    reg         rst_n;
    reg  [65:0] block_i;
    reg         valid_i;
    reg         bypass_i;

    wire [65:0] block_o;
    wire        valid_o;

    pcs_descrambler uut (
        .clk      (clk),
        .rst_n    (rst_n),
        .block_i  (block_i),
        .valid_i  (valid_i),
        .bypass_i (bypass_i),
        .block_o  (block_o),
        .valid_o  (valid_o)
    );

    localparam LFSR_W = 58;

    integer pass_cnt, fail_cnt;
    reg [LFSR_W-1:0] virt_lfsr;

    // ── 加扰函数：返回 {scrambled_payload, SH}, 更新 virt_lfsr ──
    function automatic [65:0] scramble_block(input [65:0] raw);
        logic [LFSR_W-1:0] s;
        logic [63:0] sb;
        begin
            s = virt_lfsr;
            for (int i = 0; i < 64; i++) begin
                sb[i] = s[57] ^ s[38];
                s = {s[56:0], raw[2+i] ^ sb[i]};
            end
            scramble_block = {raw[65:2] ^ sb, raw[1:0]};
            virt_lfsr = s;
        end
    endfunction

    // ── 时钟 ──
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // ── 驱动+检查 (NBA 模式，与 scrambler TB 一致) ──
    task drive_and_check(input [65:0] raw, input string tag);
        reg [65:0] scrambled;
        begin
            scrambled = scramble_block(raw);
            block_i  <= scrambled;
            valid_i  <= 1'b1;
            @(posedge clk);
            #1;
            if (block_o !== raw) begin
                $display("[%s FAIL] out=0x%h exp=0x%h", tag, block_o, raw);
                fail_cnt = fail_cnt + 1;
            end else begin
                $display("[%s OK]   out=0x%h", tag, block_o);
                pass_cnt = pass_cnt + 1;
            end
            valid_i  <= 1'b0;
            @(posedge clk);
        end
    endtask

    // ── 驱动 bypass（无加扰，直通检查原始值）──
    task drive_bypass(input [65:0] raw, input string tag);
        begin
            block_i  <= raw;
            valid_i  <= 1'b1;
            @(posedge clk);
            #1;
            if (block_o !== raw) begin
                $display("[%s FAIL] out=0x%h exp=0x%h", tag, block_o, raw);
                fail_cnt = fail_cnt + 1;
            end else begin
                $display("[%s OK]   out=0x%h", tag, block_o);
                pass_cnt = pass_cnt + 1;
            end
            valid_i  <= 1'b0;
            @(posedge clk);
        end
    endtask

    // ── 驱动不带检查（热身用）──
    task drive_warmup(input [65:0] raw);
        begin
            block_i  <= scramble_block(raw);
            valid_i  <= 1'b1;
            @(posedge clk);
            valid_i  <= 1'b0;
            @(posedge clk);
        end
    endtask

    // ── 主序列 ──
    initial begin
        pass_cnt  = 0;
        fail_cnt  = 0;
        valid_i   = 1'b0;
        bypass_i  = 1'b0;
        block_i   = 66'h0;
        virt_lfsr = {LFSR_W{1'b0}};

        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // ═══ TC-01 正常解扰 ═══
        $display("=== TC-01 正常解扰 ===");
        bypass_i  = 1'b0;
        virt_lfsr = 58'hDEAD_BEEF_12345;
        drive_warmup({64'hAAAA_BBBB_CCCC_DDDD, 2'b01});
        drive_warmup({64'h1111_2222_3333_4444, 2'b01});
        for (int i = 0; i < 6; i++)
            drive_and_check({64'hDEAD_BEEF_CAFE_BABE + i, 2'b01}, $sformatf("TC01-%0d", i));

        // ═══ TC-02 Bypass ═══
        $display("=== TC-02 Bypass ===");
        bypass_i  = 1'b1;
        drive_bypass({64'h1234_5678_9ABC_DEF0, 2'b10}, "TC02");
        bypass_i  = 1'b0;

        // ═══ TC-03 同步头透传 ═══
        $display("=== TC-03 同步头透传 ===");
        bypass_i  = 1'b0;
        virt_lfsr = 58'h555_5555_5555_55;
        drive_warmup({64'hAAAA_AAAA_AAAA_AAAA, 2'b01});
        drive_and_check({64'hAAAA_AAAA_AAAA_AAAA, 2'b01}, "TC03a");
        drive_and_check({64'h5555_5555_5555_5555, 2'b10}, "TC03b");

        // ═══ TC-04 自同步恢复 ═══
        $display("=== TC-04 自同步恢复 ===");
        bypass_i  = 1'b0;
        virt_lfsr = 58'hF00D_F00D_F00D_F;
        drive_warmup({64'hAAAA_AAAA_AAAA_AAAA, 2'b01});
        drive_warmup({64'hBBBB_BBBB_BBBB_BBBB, 2'b01});
        for (int i = 0; i < 4; i++)
            drive_and_check({64'hF00D_F00D_F00D_F00D + i, 2'b01}, $sformatf("TC04-%0d", i));

        // ═══ TC-05 连续数据流 ═══
        $display("=== TC-05 连续数据流 ===");
        bypass_i  = 1'b0;
        virt_lfsr = 58'hCCC_CCCC_CCCC_CC;
        drive_warmup({64'hDEAD_DEAD_DEAD_DEAD, 2'b01});
        drive_warmup({64'hBEEF_BEEF_BEEF_BEEF, 2'b01});
        for (int i = 0; i < 8; i++)
            drive_and_check({64'hCCCC_CCCC_CCCC_CCCC + i, 2'b01}, $sformatf("TC05-%0d", i));

        // ═══ TC-06 valid 握手 ═══
        $display("=== TC-06 valid 握手 ===");
        bypass_i  = 1'b0;
        virt_lfsr = 58'h123_4567_89AB_CD;
        drive_warmup({64'hDEAD_DEAD_DEAD_DEAD, 2'b01});
        drive_warmup({64'hBEEF_BEEF_BEEF_BEEF, 2'b01});
        drive_and_check({64'h1111_2222_3333_4444, 2'b01}, "TC06a");
        // valid=0 时输出应为 0
        repeat (2) @(posedge clk);
        if (valid_o !== 1'b0) begin
            $display("[TC06b FAIL] valid_o=%b", valid_o);
            fail_cnt = fail_cnt + 1;
        end else begin
            $display("[TC06b OK]   valid_o=0");
            pass_cnt = pass_cnt + 1;
        end
        drive_and_check({64'h5555_6666_7777_8888, 2'b01}, "TC06c");

        // ═══ 结果 ═══
        $display("==============================");
        $display(" RESULT: PASS=%0d  FAIL=%0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display(" TB RESULT: PASS");
        else               $display(" TB RESULT: FAIL");
        $display("==============================");
        // P0-03: $stop 同样不带非零退出码, 失败先以 $fatal 上报, 再保留原 $stop 调试语义
        if (fail_cnt != 0) $fatal(1, "tb_pcs_descrambler: %0d/%0d check(s) FAILED", fail_cnt, pass_cnt + fail_cnt);
        $stop;
    end

endmodule
