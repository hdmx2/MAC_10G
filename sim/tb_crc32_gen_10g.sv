//=============================================================================
// tb_crc32_gen_10g.sv — CRC32 Generator Testbench
// WBS-2.3 | Phase 2 | TDD GREEN target: all test vectors must PASS
// Uses precomputed test vectors matching mac_10g_pkg CRC algorithm
// (MSB-first straight CRC, poly=0x04C11DB7, init=0xFFFFFFFF)
//=============================================================================

`timescale 1ns / 1ps

module tb_crc32_gen_10g;

    // DUT signals
    logic        clk;
    logic        rst_n;
    logic        data_valid_i;
    logic [63:0] data_i;
    logic [7:0]  keep_i;
    logic [31:0] fcs_o;
    logic        fcs_valid_o;

    // Clock generation (156.25 MHz, 6.4 ns period)
    always #3.2 clk = ~clk;

    // DUT instantiation
    crc32_gen_10g dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .data_valid_i (data_valid_i),
        .data_i       (data_i),
        .keep_i       (keep_i),
        .fcs_o        (fcs_o),
        .fcs_valid_o  (fcs_valid_o)
    );

    // Test control
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    //=========================================================================
    // Known test vectors — precomputed with INDEPENDENT Python reference
    // (MSB-first straight CRC, poly=0x04C11DB7, init=0xFFFFFFFF, FCS=~crc)
    // MI-061-B3 / CRT-201: FCS 字节序 = IEEE 802.3 真实线序 (大端补码, 字节反转字)
    //   lane0 (fcs_o[7:0]) = ~CRC[31:24] 先上线
    //   参考值: TV1 ~crc=0x6CC6B1AE → 反转字 0xAEB1C66C
    //           TV2 ~crc=0x4342F70A → 反转字 0x0AF74243
    //           TV3 ~crc=0x53941927 → 反转字 0x27199453 (60B, keep-aware 正确值)
    //           TV4 ~crc=0x322AB4A6 → 反转字 0xA6B42A32
    //=========================================================================

    typedef struct {
        int           num_beats;
        logic [63:0]  data [0:15];
        logic [7:0]   last_keep;
        logic [31:0]  expected_fcs;  // 32-bit FCS (XGMII lane order)
        string        desc;
    } test_vector_t;

    test_vector_t tv[0:3];
    int              tv_count = 4;

    //=========================================================================
    // Send a single frame to DUT and check FCS output
    //=========================================================================

    task automatic send_frame(
        input int           n_beats,
        input logic [63:0]  beats [0:15],
        input logic [7:0]   last_keep,
        input logic [31:0]  exp_fcs,
        input string        desc
    );
        begin
            // Drive data beats
            for (int i = 0; i < n_beats; i++) begin
                data_valid_i <= 1'b1;
                data_i       <= beats[i];
                keep_i       <= (i == n_beats-1) ? last_keep : 8'hFF;
                @(posedge clk);
            end
            data_valid_i <= 1'b0;
            data_i       <= 64'h0;
            keep_i       <= 8'h0;

            // Wait for fcs_valid_o with timeout
            fork
                begin
                    int timeout = 100;
                    while (timeout > 0 && fcs_valid_o !== 1'b1) begin
                        @(posedge clk);
                        timeout--;
                    end
                    if (fcs_valid_o === 1'b1) begin
                        if (fcs_o === exp_fcs) begin
                            $display("[PASS] %s: fcs_o=0x%08h (expected 0x%08h)", desc, fcs_o, exp_fcs);
                            pass_count++;
                        end else begin
                            $display("[FAIL] %s: fcs_o=0x%08h (expected 0x%08h)", desc, fcs_o, exp_fcs);
                            fail_count++;
                        end
                    end else begin
                        $display("[FAIL] %s: fcs_valid_o timeout (not asserted within 100 cycles)", desc);
                        fail_count++;
                    end
                end
            join
            test_count++;

            // Gap between frames
            repeat(4) @(posedge clk);
        end
    endtask

    //=========================================================================
    // Test vectors — each byte must be explicitly 8-bit to avoid truncation
    //=========================================================================

    function void init_test_vectors();
        // TV1: 64-byte all-zeros, 8 beats of 64'h0, full keep
        // MI-059-B: DUT outputs FCS value (natural byte order), not XGMII word
        tv[0].num_beats = 8;
        for (int i = 0; i < 8; i++) tv[0].data[i] = 64'h0;
        tv[0].last_keep = 8'hFF;
        tv[0].expected_fcs = 32'hAEB1C66C;
        tv[0].desc = "TV1: 64B all-zero";

        // TV2: 64-byte incrementing pattern (bytes 0x00..0x3F)
        // Each beat: {byte7, byte6, byte5, byte4, byte3, byte2, byte1, byte0}
        tv[1].num_beats = 8;
        for (int i = 0; i < 8; i++) begin
            tv[1].data[i] = {8'(i*8+7), 8'(i*8+6), 8'(i*8+5), 8'(i*8+4),
                             8'(i*8+3), 8'(i*8+2), 8'(i*8+1), 8'(i*8+0)};
        end
        tv[1].last_keep = 8'hFF;
        tv[1].expected_fcs = 32'h0AF74243;
        tv[1].desc = "TV2: 64B inc pattern";

        // TV3: 60-byte (min frame), 7 full beats + 1 partial with keep=8'h0F
        // Bytes 0x00..0x3B (60 bytes = 7*8 + 4)
        // MI-059-B: keep=0x0F (lower 4 bytes valid), data in lower 4 bytes
        tv[2].num_beats = 8;
        for (int i = 0; i < 7; i++) begin
            tv[2].data[i] = {8'(i*8+7), 8'(i*8+6), 8'(i*8+5), 8'(i*8+4),
                             8'(i*8+3), 8'(i*8+2), 8'(i*8+1), 8'(i*8+0)};
        end
        // Last beat: upper 4 bytes zero, lower 4 bytes are data bytes 56..59
        tv[2].data[7] = {8'h00, 8'h00, 8'h00, 8'h00,
                         8'(56+3), 8'(56+2), 8'(56+1), 8'(56+0)};
        tv[2].last_keep = 8'h0F;
        tv[2].expected_fcs = 32'h27199453;
        tv[2].desc = "TV3: 60B inc (keep=0x0F)";

        // TV4: 128-byte all-0xFF, 16 beats
        tv[3].num_beats = 16;
        for (int i = 0; i < 16; i++) tv[3].data[i] = 64'hFFFFFFFFFFFFFFFF;
        tv[3].last_keep = 8'hFF;
        tv[3].expected_fcs = 32'hA6B42A32;
        tv[3].desc = "TV4: 128B all-FF";
    endfunction

    //=========================================================================
    // Main test sequence
    //=========================================================================

    initial begin
        clk = 0;
        data_valid_i = 0;
        data_i = 64'h0;
        keep_i = 8'h0;

        init_test_vectors();

        // Reset
        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);

        // Run all test vectors
        $display("=== CRC32_GEN_10G Testbench ===");
        $display("TDD target: GREEN — all vectors must PASS");
        $display("");

        for (int t = 0; t < tv_count; t++) begin
            send_frame(tv[t].num_beats, tv[t].data, tv[t].last_keep,
                       tv[t].expected_fcs, tv[t].desc);
        end

        // Summary
        $display("");
        $display("=== Summary: %0d tests, %0d PASS, %0d FAIL ===", test_count, pass_count, fail_count);
        if (fail_count == 0 && test_count > 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");

        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_count != 0 || test_count == 0) $fatal(1, "tb_crc32_gen_10g: %0d/%0d test(s) FAILED", fail_count, test_count);
        $finish;
    end

endmodule
