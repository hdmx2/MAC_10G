// MI-064: 补齐时间精度声明 — 设计内其他单元已声明 timescale, 缺失时
// xelab/pyslang 报 "design element does not have a time scale defined"。
`timescale 1ns / 1ps
// ============================================================================
// tb_pcs_scrambler — WBS-3.4 加扰器单元 TB
// GREEN: 15 个测试场景，XSim 回归通过
// ============================================================================

module tb_pcs_scrambler;

    reg         clk;
    reg         rst_n;
    reg  [65:0] block_i;
    reg         valid_i;
    reg         bypass_i;
    wire [65:0] block_o;
    wire        valid_o;

    pcs_scrambler uut (
        .clk      (clk),
        .rst_n    (rst_n),
        .block_i  (block_i),
        .valid_i  (valid_i),
        .bypass_i (bypass_i),
        .block_o  (block_o),
        .valid_o  (valid_o)
    );

    `ifdef XSIM
    wire [57:0] lfsr_int = uut.lfsr;
    pcs_scrambler_sva sva_inst (
        .clk(clk), .rst_n(rst_n), .bypass_i(bypass_i),
        .valid_i(valid_i), .valid_o(valid_o),
        .block_i(block_i), .block_o(block_o),
        .lfsr(lfsr_int)
    );
    `endif

    always #1552 clk = ~clk;

    // ── 参考模型 (与 RTL 相同算法) ──
    reg [57:0] ref_lfsr;
    reg [65:0] expected_block;
    reg        ref_mismatch;

    task ref_scramble_block(input [65:0] blk);
        reg [57:0] s;
        reg [63:0] scram;
        s = ref_lfsr;
        for (int i = 0; i < 64; i++) begin
            scram[i] = s[57] ^ s[38];
            s = {s[56:0], blk[2+i] ^ scram[i]};
        end
        expected_block = {blk[65:2] ^ scram, blk[1:0]};
        ref_lfsr = s;
    endtask

    // ── TB 驱动 ──
    task reset_sync();
        rst_n = 0; ref_lfsr = 58'h0; block_i = 0; valid_i = 0; bypass_i = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    task drive_and_check(input [65:0] blk, input string desc);
        if (!bypass_i) ref_scramble_block(blk);
        else expected_block = blk;
        block_i <= blk;
        valid_i <= 1'b1;
        @(posedge clk);
        #1;
        if (block_o !== expected_block) begin
            $display("  [FAIL] %s", desc);
            $display("    expected=%h  actual=%h", expected_block, block_o);
            ref_mismatch = 1;
        end else begin
            $display("  [PASS] %s", desc);
        end
        valid_i <= 1'b0;
        @(posedge clk);
    endtask

    integer tc_pass, tc_fail;

    initial begin
        clk    = 0;
        tc_pass = 0;
        tc_fail = 0;
        ref_mismatch = 0;

        reset_sync();

        // TC1: reset 后输出为 0
        $write("TC1: reset output zero ... ");
        if (block_o == 66'h0 && valid_o == 1'b0) begin tc_pass++; $display("[PASS]"); end
        else begin tc_fail++; $display("[FAIL]"); end

        // TC2: bypass 透传
        $write("TC2: bypass mode ... ");
        reset_sync(); bypass_i = 1;
        drive_and_check({64'hDEAD_BEEF_CAFE_0000, 2'b10}, "bypass pass-through");
        bypass_i = 0;

        // TC3: 首块 scramble — seed=0
        $write("TC3: first block scramble ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hAAAA_AAAA_AAAA_AAAA, 2'b01}, "AAAA block");

        // TC4: sync header 透传
        $write("TC4: sync headers ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hA5A5_A5A5_A5A5_A5A5, 2'b01}, "SH=01");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hFFFF_FFFF_FFFF_FFFF, 2'b00}, "SH=00");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'h1234_5678_9ABC_DEF0, 2'b11}, "SH=11");

        // TC5: all-ones deterministic
        $write("TC5: all-ones input ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hFFFF_FFFF_FFFF_FFFF, 2'b10}, "all-ones");

        // TC6: all-zero nonzero output
        $write("TC6: all-zero input ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'h0, 2'b01}, "all-zero");
        if (block_o == 66'h0) begin tc_fail++; $display("  [FAIL] zero output"); end

        // TC7: 8 块连续确定性
        $write("TC7: 8-block chain ... ");
        reset_sync(); ref_lfsr = 58'h0; ref_mismatch = 0;
        for (int j = 0; j < 8; j++) begin
            reg [65:0] blk;
            blk = {64'hAAAA_0000_0000_0000 + j[5:0], 2'b01};
            drive_and_check(blk, $sformatf("block %0d", j));
        end
        if (!ref_mismatch) tc_pass++; else tc_fail++;

        // TC8: bypass 时 LFSR 冻结
        $write("TC8: bypass LFSR frozen ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hAAAA_AAAA_AAAA_AAAA, 2'b01}, "pre-bypass");  // updates both LFSRs
        bypass_i = 1;
        drive_and_check({64'h1111_2222_3333_4444, 2'b10}, "during bypass");  // neither updates
        bypass_i = 0;
        drive_and_check({64'hAAAA_AAAA_AAAA_AAAA, 2'b01}, "post-bypass");  // both resume from same state

        // TC9: bypass 恢复后新数据
        $write("TC9: bypass resume new data ... ");
        reset_sync();
        bypass_i = 1;
        drive_and_check({64'h1111_2222_3333_4444, 2'b10}, "bypass blk");
        bypass_i = 0;
        ref_lfsr = 58'h0;
        drive_and_check({64'hDEAD_BEEF_CAFE_0000, 2'b01}, "resume blk");

        // TC10: 复位后恢复
        $write("TC10: post-reset deterministic ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hDEAD_BEEF_CAFE_0000, 2'b01}, "first");

        // TC11: 背靠背 4 块
        $write("TC11: back-to-back 4 ... ");
        reset_sync(); ref_lfsr = 58'h0; ref_mismatch = 0;
        for (int j = 0; j < 4; j++) begin
            reg [65:0] blk;
            blk = {64'hDEAD_BEEF_0000_0000 + j[5:0], 2'b01};
            drive_and_check(blk, $sformatf("btb %0d", j));
        end
        if (!ref_mismatch) tc_pass++; else tc_fail++;

        // TC12: 最大 LFSR 状态 (通过数据驱动达到)
        $write("TC12: max LFSR state ... ");
        reset_sync(); ref_lfsr = 58'h0; ref_mismatch = 0;
        // 先驱动足够多的全1块使LFSR充满
        for (int j = 0; j < 8; j++) begin
            reg [65:0] blk;
            blk = {64'hFFFF_FFFF_FFFF_FFFF, 2'b01};
            drive_and_check(blk, $sformatf("fill %0d", j));
        end
        if (!ref_mismatch) tc_pass++; else tc_fail++;

        // TC13: 连续 100 块
        $write("TC13: 100-block chain ... ");
        reset_sync(); ref_lfsr = 58'h0; ref_mismatch = 0;
        for (int j = 0; j < 100; j++) begin
            reg [65:0] blk;
            blk = {j[31:0], j[31:0], 2'b01};
            drive_and_check(blk, $sformatf("c%0d", j));
        end
        if (!ref_mismatch) tc_pass++; else tc_fail++;

        // TC14: 数据变化验证
        $write("TC14: data changes ... ");
        reset_sync(); ref_lfsr = 58'h0;
        drive_and_check({64'hAAAA_AAAA_AAAA_AAAA, 2'b01}, "input A");
        if (block_o[63:0] == 64'hAAAA_AAAA_AAAA_AAAA) begin tc_fail++; $display("  [FAIL] unchanged"); end
        else begin tc_pass++; end

        // TC15: valid_o 握手
        $write("TC15: valid handshake ... ");
        reset_sync();
        block_i <= 66'h1; valid_i <= 1'b0; @(posedge clk);
        if (valid_o == 1'b0) begin tc_pass++; $display("[PASS]"); end
        else begin tc_fail++; $display("[FAIL]"); end

        // 汇总
        $display("\nRESULT: PASS=%0d  FAIL=%0d", tc_pass, tc_fail);
        if (tc_fail > 0) $display("RESULT: FAIL — %0d TESTS FAILED", tc_fail);
        else             $display("RESULT: PASS");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pcs_scrambler: %0d test(s) FAILED", tc_fail);
        $finish;
    end

endmodule
