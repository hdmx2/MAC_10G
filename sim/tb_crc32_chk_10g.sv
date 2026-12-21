//=============================================================================
// tb_crc32_chk_10g.sv — CRC32 Checker Testbench
// WBS-2.3 | Phase 2 | TDD GREEN target: all test vectors must PASS
// Tests both correct-FCS (expect PASS) and bad-FCS (expect FAIL) frames
// CRC_MAGIC = 32'hC704DD7B (MI-061-B3: straight CRC residual, NOT reflected;
//   independent Python reference verified: M + FCS(big-endian complement) = 0xC704DD7B)
//=============================================================================

`timescale 1ns / 1ps

module tb_crc32_chk_10g;

    // DUT signals
    logic        clk;
    logic        rst_n;
    logic        data_valid_i;
    logic [63:0] data_i;
    logic [7:0]  keep_i;
    logic        fcs_pass_o;
    logic        fcs_fail_o;

    // Clock generation (156.25 MHz)
    always #3.2 clk = ~clk;

    crc32_chk_10g dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .data_valid_i (data_valid_i),
        .data_i       (data_i),
        .keep_i       (keep_i),
        .fcs_pass_o   (fcs_pass_o),
        .fcs_fail_o   (fcs_fail_o)
    );

    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    //=========================================================================
    // Test vectors — data beats + FCS beat, explicit 8-bit byte sizing
    //=========================================================================

    typedef struct {
        int           num_beats;
        logic [63:0]  data [0:15];   // data beats + FCS beat
        logic [7:0]   last_keep;
        logic [63:0]  fcs_beat;      // FCS as separate 64-bit beat
        logic [7:0]   fcs_keep;
        logic         expect_pass;   // 1=PASS, 0=FAIL
        string        desc;
    } test_vector_t;

    test_vector_t tv[0:4];
    int              tv_count = 5;

    //=========================================================================
    // Send frame (data beats + FCS beat) and check pass/fail output
    //=========================================================================

    task automatic send_frame_and_check(
        input int           n_data_beats,
        input logic [63:0]  beats [0:15],
        input logic [7:0]   last_keep,
        input logic [63:0]  fcs_beat,
        input logic [7:0]   fcs_keep,
        input logic         expect_pass,
        input string        desc
    );
        begin
            // Drive data beats
            for (int i = 0; i < n_data_beats; i++) begin
                data_valid_i <= 1'b1;
                data_i       <= beats[i];
                // MI-059-B: checker keep convention: 0=data, 1=control
                keep_i       <= (i == n_data_beats-1) ? last_keep : 8'h00;
                @(posedge clk);
            end

            // Drive FCS beat
            data_valid_i <= 1'b1;
            data_i       <= fcs_beat;
            keep_i       <= fcs_keep;
            @(posedge clk);

            data_valid_i <= 1'b0;
            data_i       <= 64'h0;
            keep_i       <= 8'h0;

            // Wait for pass/fail with timeout
            fork
                begin
                    int timeout = 200;
                    logic check_done;
                    check_done = 1'b0;
                    while (timeout > 0 && !check_done) begin
                        @(posedge clk);
                        if (fcs_pass_o === 1'b1 || fcs_fail_o === 1'b1) begin
                            check_done = 1'b1;
                            if (expect_pass) begin
                                if (fcs_pass_o === 1'b1) begin
                                    $display("[PASS] %s: fcs_pass_o asserted (expected PASS)", desc);
                                    pass_count++;
                                end else begin
                                    $display("[FAIL] %s: fcs_fail_o asserted (expected PASS)", desc);
                                    fail_count++;
                                end
                            end else begin
                                if (fcs_fail_o === 1'b1) begin
                                    $display("[PASS] %s: fcs_fail_o asserted (expected FAIL)", desc);
                                    pass_count++;
                                end else begin
                                    $display("[FAIL] %s: fcs_pass_o asserted (expected FAIL)", desc);
                                    fail_count++;
                                end
                            end
                        end
                        timeout--;
                    end
                    if (!check_done) begin
                        $display("[FAIL] %s: timeout (no pass/fail within 200 cycles)", desc);
                        fail_count++;
                    end
                end
            join
            test_count++;

            repeat(4) @(posedge clk);
        end
    endtask

    //=========================================================================
    // Initialize test vectors
    //=========================================================================

    function void init_test_vectors();
        //---- TV-C1: 64B all-zero, correct FCS ----
        // MI-059-B: FCS beat = byte-reversed FCS (MSB-first for straight CRC)
        //   FCS value = 0x6CC6B1AE, byte-reversed = 0xAEB1C66C
        //   fcs_keep=0xF0 (checker: 0=data, 1=control; lower 4 bytes = FCS data)
        tv[0].num_beats = 8;
        for (int i = 0; i < 8; i++) tv[0].data[i] = 64'h0;
        tv[0].last_keep = 8'h00;
        tv[0].fcs_beat  = {32'h0, 32'hAEB1C66C};
        tv[0].fcs_keep  = 8'hF0;
        tv[0].expect_pass = 1'b1;
        tv[0].desc = "TV-C1: 64B all-zero, correct FCS → PASS";

        //---- TV-C2: 64B incrementing, correct FCS ----
        tv[1].num_beats = 8;
        for (int i = 0; i < 8; i++) begin
            tv[1].data[i] = {8'(i*8+7), 8'(i*8+6), 8'(i*8+5), 8'(i*8+4),
                             8'(i*8+3), 8'(i*8+2), 8'(i*8+1), 8'(i*8+0)};
        end
        tv[1].last_keep = 8'h00;
        tv[1].fcs_beat  = {32'h0, 32'h0AF74243};
        tv[1].fcs_keep  = 8'hF0;
        tv[1].expect_pass = 1'b1;
        tv[1].desc = "TV-C2: 64B inc, correct FCS → PASS";

        //---- TV-C3: 64B all-zero, BAD FCS (1-bit corruption) ----
        tv[2].num_beats = 8;
        for (int i = 0; i < 8; i++) tv[2].data[i] = 64'h0;
        tv[2].last_keep = 8'h00;
        tv[2].fcs_beat  = {32'h0, 32'hAEB1C66D};
        tv[2].fcs_keep  = 8'hF0;
        tv[2].expect_pass = 1'b0;
        tv[2].desc = "TV-C3: 64B all-zero, BAD FCS (1b flip) → FAIL";

        //---- TV-C4: 60B incrementing (min frame), correct FCS ----
        // 7 full beats + 1 partial (keep=F0: lower 4 bytes data), FCS beat: keep=F0
        tv[3].num_beats = 8;
        for (int i = 0; i < 7; i++) begin
            tv[3].data[i] = {8'(i*8+7), 8'(i*8+6), 8'(i*8+5), 8'(i*8+4),
                             8'(i*8+3), 8'(i*8+2), 8'(i*8+1), 8'(i*8+0)};
        end
        tv[3].data[7] = {8'h00, 8'h00, 8'h00, 8'h00,
                         8'(56+3), 8'(56+2), 8'(56+1), 8'(56+0)};
        tv[3].last_keep = 8'hF0;
        // MI-061-B3: 60B 递增帧正确 FCS = 0x53941927 (Python 独立参考),
        //   字节反转字 = 0x27199453 (旧值 0x88EB5146 基于错误零填充模型)
        tv[3].fcs_beat  = {32'h0, 32'h27199453};
        tv[3].fcs_keep  = 8'hF0;
        tv[3].expect_pass = 1'b1;
        tv[3].desc = "TV-C4: 60B inc, correct FCS → PASS";

        //---- TV-C5: 128B all-FF, correct FCS ----
        tv[4].num_beats = 16;
        for (int i = 0; i < 16; i++) tv[4].data[i] = 64'hFFFFFFFFFFFFFFFF;
        tv[4].last_keep = 8'h00;
        tv[4].fcs_beat  = {32'h0, 32'hA6B42A32};
        tv[4].fcs_keep  = 8'hF0;
        tv[4].expect_pass = 1'b1;
        tv[4].desc = "TV-C5: 128B all-FF, correct FCS → PASS";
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

        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);

        $display("=== CRC32_CHK_10G Testbench ===");
        $display("TDD target: GREEN — all vectors must PASS");
        $display("");

        for (int t = 0; t < tv_count; t++) begin
            send_frame_and_check(tv[t].num_beats, tv[t].data, tv[t].last_keep,
                                 tv[t].fcs_beat, tv[t].fcs_keep,
                                 tv[t].expect_pass, tv[t].desc);
        end

        $display("");
        $display("=== Summary: %0d tests, %0d PASS, %0d FAIL ===", test_count, pass_count, fail_count);
        if (fail_count == 0 && test_count > 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");

        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_count != 0 || test_count == 0) $fatal(1, "tb_crc32_chk_10g: %0d/%0d test(s) FAILED", fail_count, test_count);
        $finish;
    end

endmodule
