//=============================================================================
// tb_vlan_tag_10g.sv — Testbench for vlan_tag_10g (WBS-2.5)
// TDD RED: 12 tests, expected to FAIL against stub (all zeros)
//=============================================================================

`timescale 1ns / 1ps

module tb_vlan_tag_10g;

    logic        clk;
    logic        rst_n;
    logic        data_valid_i;
    logic [63:0] data_i;
    logic [7:0]  keep_i;
    logic [1:0]  vlan_mode_i;
    logic [15:0] vlan_tag_i;
    logic        data_valid_o;
    logic [63:0] data_o;
    logic [7:0]  keep_o;

    vlan_tag_10g dut (
        .clk, .rst_n, .data_valid_i, .data_i, .keep_i,
        .vlan_mode_i, .vlan_tag_i, .data_valid_o, .data_o, .keep_o);

    localparam CLK_PERIOD = 10;
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    localparam MAXL = 2048;
    localparam FRM64_LEN = 64;
    localparam [15:0] TEST_TCI = 16'h0ABC;
    localparam [7:0]  TPID_H   = 8'h81;
    localparam [7:0]  TPID_L   = 8'h00;

    logic [7:0] frm64 [0:MAXL-1];
    logic [7:0] ins_exp    [0:MAXL-1];
    logic [7:0] tagged_frm [0:MAXL-1];
    logic [7:0] rem_exp    [0:MAXL-1];
    int         ins_len, tagged_len, rem_len;
    int         total_tests, passed_tests;

    //=========================================================================
    // Tasks
    //=========================================================================

    function automatic logic [63:0] pk(input logic [7:0] bytes [0:MAXL-1], input int base);
        return {bytes[base+0], bytes[base+1], bytes[base+2], bytes[base+3],
                bytes[base+4], bytes[base+5], bytes[base+6], bytes[base+7]};
    endfunction

    task automatic send_beat(input logic [63:0] d, input logic [7:0] k);
        data_valid_i <= 1'b1; data_i <= d; keep_i <= k; @(posedge clk);
    endtask

    task automatic end_frame();
        data_valid_i <= 1'b0; @(posedge clk);
    endtask

    task automatic send_frame(input logic [7:0] bytes [0:MAXL-1], input int len);
        int idx; idx = 0;
        while (idx < len) begin
            int r; r = len - idx;
            if (r >= 8) begin send_beat(pk(bytes, idx), 8'hFF); idx += 8; end
            else begin
                logic [63:0] d; logic [7:0] k; int j;
                d = 64'h0; k = 8'h0;
                for (j = 0; j < r; j++) begin d[(7-j)*8 +: 8] = bytes[idx+j]; k[7-j] = 1'b1; end
                send_beat(d, k); idx += r;
            end
        end
        end_frame();
    endtask

    task automatic wait_output(ref logic [63:0] od[], ref logic [7:0] ok[], input int maxb);
        int cnt, to; cnt = 0; to = 0;
        od = new[0]; ok = new[0];
        while (cnt < maxb && to < 200) begin
            @(posedge clk); to++;
            if (data_valid_o) begin
                od = new[od.size()+1](od); ok = new[ok.size()+1](ok);
                od[od.size()-1] = data_o; ok[ok.size()-1] = keep_o;
                cnt++; to = 0;
            end
        end
    endtask

    function automatic int check(input logic [63:0] od[], input logic [7:0] ok[],
                                 input logic [7:0] exp [0:MAXL-1], input int elen, input string tn);
        int bi, bj, e; e = 0; bj = 0;
        for (bi = 0; bi < od.size(); bi++) begin
            int k; logic [7:0] km; km = ok[bi];
            for (k = 7; k >= 0; k--) if (km[k]) begin
                if (bj >= elen) begin $display("[FAIL] %s: extra byte b%0d l%0d", tn, bi, 7-k); e++; bj++; continue; end
                if (od[bi][(k*8)+:8] !== exp[bj]) begin
                    $display("[FAIL] %s: b%0d l%0d got 0x%02X exp 0x%02X", tn, bi, 7-k, od[bi][(k*8)+:8], exp[bj]); e++;
                end
                bj++;
            end
        end
        if (bj != elen) begin $display("[FAIL] %s: byte count got %0d exp %0d", tn, bj, elen); e++; end
        return e;
    endfunction

    task automatic insert_exp(input logic [7:0] src [0:MAXL-1], input int slen,
                              input logic [15:0] tci, output logic [7:0] dst [0:MAXL-1], output int dlen);
        int i; dlen = slen + 4;
        for (i=0;i<12;i++) dst[i]=src[i];
        dst[12]=TPID_H; dst[13]=TPID_L; dst[14]=tci[15:8]; dst[15]=tci[7:0];
        for (i=12;i<slen;i++) dst[i+4]=src[i];
    endtask

    task automatic remove_exp(input logic [7:0] fin [0:MAXL-1], input int flen,
                              output logic [7:0] dst [0:MAXL-1], output int dlen);
        int i; dlen = flen - 4;
        for (i=0;i<12;i++) dst[i]=fin[i];
        for (i=16;i<flen;i++) dst[i-4]=fin[i];
    endtask

    task automatic tag_frame(input logic [7:0] src [0:MAXL-1], input int slen,
                             input logic [15:0] tci, output logic [7:0] dst [0:MAXL-1], output int dlen);
        int i; dlen = slen + 4;
        for (i=0;i<12;i++) dst[i]=src[i];
        dst[12]=TPID_H; dst[13]=TPID_L; dst[14]=tci[15:8]; dst[15]=tci[7:0];
        for (i=12;i<slen;i++) dst[i+4]=src[i];
    endtask

    task automatic init_frm();
        frm64[0]=8'h00; frm64[1]=8'h11; frm64[2]=8'h22; frm64[3]=8'h33; frm64[4]=8'h44; frm64[5]=8'h55;
        frm64[6]=8'h66; frm64[7]=8'h77; frm64[8]=8'h88; frm64[9]=8'h99; frm64[10]=8'hAA; frm64[11]=8'hBB;
        frm64[12]=8'h08; frm64[13]=8'h00;
        frm64[14]=8'h00; frm64[15]=8'h01; frm64[16]=8'h02; frm64[17]=8'h03; frm64[18]=8'h04; frm64[19]=8'h05;
        frm64[20]=8'h06; frm64[21]=8'h07; frm64[22]=8'h08; frm64[23]=8'h09; frm64[24]=8'h0A; frm64[25]=8'h0B;
        frm64[26]=8'h0C; frm64[27]=8'h0D; frm64[28]=8'h0E; frm64[29]=8'h0F; frm64[30]=8'h10; frm64[31]=8'h11;
        frm64[32]=8'h12; frm64[33]=8'h13; frm64[34]=8'h14; frm64[35]=8'h15; frm64[36]=8'h16; frm64[37]=8'h17;
        frm64[38]=8'h18; frm64[39]=8'h19; frm64[40]=8'h1A; frm64[41]=8'h1B; frm64[42]=8'h1C; frm64[43]=8'h1D;
        frm64[44]=8'h1E; frm64[45]=8'h1F; frm64[46]=8'h20; frm64[47]=8'h21; frm64[48]=8'h22; frm64[49]=8'h23;
        frm64[50]=8'h24; frm64[51]=8'h25; frm64[52]=8'h26; frm64[53]=8'h27; frm64[54]=8'h28; frm64[55]=8'h29;
        frm64[56]=8'h2A; frm64[57]=8'h2B; frm64[58]=8'h2C; frm64[59]=8'h2D;
        frm64[60]=8'hDE; frm64[61]=8'hAD; frm64[62]=8'hBE; frm64[63]=8'hEF;
    endtask

    task automatic apply_rst();
        rst_n <= 1'b0; data_valid_i <= 1'b0; data_i <= 64'h0; keep_i <= 8'h0;
        vlan_mode_i <= 2'b00; vlan_tag_i <= 16'h0;
        repeat(4) @(posedge clk);
        rst_n <= 1'b1; repeat(2) @(posedge clk);
    endtask

    //=========================================================================
    // Main
    //=========================================================================
    logic [63:0] cap_d [];
    logic [7:0]  cap_k [];

    initial begin
        total_tests=0; passed_tests=0;
        init_frm(); apply_rst();

        // TC1: Pass-through 64B
        $display("=== TC1 ==="); total_tests++;
        vlan_mode_i <= 2'b00; @(posedge clk);
        send_frame(frm64, FRM64_LEN);
        wait_output(cap_d, cap_k, 8);
        if (check(cap_d, cap_k, frm64, FRM64_LEN, "TC1")==0) begin $display("[PASS] TC1"); passed_tests++; end

        // TC2: Insert 64B
        $display("=== TC2 ==="); total_tests++;
        vlan_mode_i <= 2'b01; vlan_tag_i <= TEST_TCI;
        insert_exp(frm64, FRM64_LEN, TEST_TCI, ins_exp, ins_len);
        @(posedge clk);
        send_frame(frm64, FRM64_LEN);
        wait_output(cap_d, cap_k, 9);
        if (check(cap_d, cap_k, ins_exp, ins_len, "TC2")==0) begin $display("[PASS] TC2"); passed_tests++; end

        // TC3: Remove tagged 68B
        $display("=== TC3 ==="); total_tests++;
        tag_frame(frm64, FRM64_LEN, TEST_TCI, tagged_frm, tagged_len);
        remove_exp(tagged_frm, tagged_len, rem_exp, rem_len);
        vlan_mode_i <= 2'b10; @(posedge clk);
        send_frame(tagged_frm, tagged_len);
        wait_output(cap_d, cap_k, 9);
        if (check(cap_d, cap_k, rem_exp, rem_len, "TC3")==0) begin $display("[PASS] TC3"); passed_tests++; end

        // TC4: Pass-through 60B
        $display("=== TC4 ==="); total_tests++;
        vlan_mode_i <= 2'b00; @(posedge clk);
        send_frame(frm64, 60);
        wait_output(cap_d, cap_k, 8);
        if (check(cap_d, cap_k, frm64, 60, "TC4")==0) begin $display("[PASS] TC4"); passed_tests++; end

        // TC5: Mode switch mid-frame
        $display("=== TC5 ==="); total_tests++;
        vlan_mode_i <= 2'b00; @(posedge clk);
        send_beat(pk(frm64,0),8'hFF); vlan_mode_i<=2'b01;
        send_beat(pk(frm64,8),8'hFF); send_beat(pk(frm64,16),8'hFF); send_beat(pk(frm64,24),8'hFF);
        send_beat(pk(frm64,32),8'hFF); send_beat(pk(frm64,40),8'hFF); send_beat(pk(frm64,48),8'hFF);
        send_beat(pk(frm64,56),8'hFF); end_frame();
        wait_output(cap_d, cap_k, 8);
        if (check(cap_d, cap_k, frm64, FRM64_LEN, "TC5")==0) begin $display("[PASS] TC5"); passed_tests++; end

        // TC6: Back-to-back
        $display("=== TC6 ==="); total_tests++;
        vlan_mode_i <= 2'b00; @(posedge clk);
        send_frame(frm64, FRM64_LEN); wait_output(cap_d, cap_k, 8);
        vlan_mode_i <= 2'b01; vlan_tag_i <= TEST_TCI;
        insert_exp(frm64, FRM64_LEN, TEST_TCI, ins_exp, ins_len);
        @(posedge clk);
        send_frame(frm64, FRM64_LEN); wait_output(cap_d, cap_k, 9);
        if (check(cap_d, cap_k, ins_exp, ins_len, "TC6")==0) begin $display("[PASS] TC6"); passed_tests++; end

        // TC7: Insert cross-cycle
        $display("=== TC7 ==="); total_tests++;
        vlan_mode_i <= 2'b01; vlan_tag_i <= TEST_TCI;
        insert_exp(frm64, FRM64_LEN, TEST_TCI, ins_exp, ins_len);
        @(posedge clk);
        send_frame(frm64, FRM64_LEN); wait_output(cap_d, cap_k, 9);
        if (check(cap_d, cap_k, ins_exp, ins_len, "TC7")==0) begin $display("[PASS] TC7"); passed_tests++; end

        // TC8: Remove cross-cycle
        $display("=== TC8 ==="); total_tests++;
        tag_frame(frm64, FRM64_LEN, TEST_TCI, tagged_frm, tagged_len);
        remove_exp(tagged_frm, tagged_len, rem_exp, rem_len);
        vlan_mode_i <= 2'b10; @(posedge clk);
        send_frame(tagged_frm, tagged_len); wait_output(cap_d, cap_k, 9);
        if (check(cap_d, cap_k, rem_exp, rem_len, "TC8")==0) begin $display("[PASS] TC8"); passed_tests++; end

        // TC9: Insert 60B
        $display("=== TC9 ==="); total_tests++;
        vlan_mode_i <= 2'b01; vlan_tag_i <= TEST_TCI;
        insert_exp(frm64, 60, TEST_TCI, ins_exp, ins_len);
        @(posedge clk);
        send_frame(frm64, 60); wait_output(cap_d, cap_k, 8);
        if (check(cap_d, cap_k, ins_exp, ins_len, "TC9")==0) begin $display("[PASS] TC9"); passed_tests++; end

        // TC10: Remove tagged 64B->60B
        $display("=== TC10 ==="); total_tests++;
        begin
            logic [7:0] t60 [0:MAXL-1], e60 [0:MAXL-1];
            int t60_len, e60_len;
            tag_frame(frm64, 60, TEST_TCI, t60, t60_len);
            remove_exp(t60, t60_len, e60, e60_len);
            vlan_mode_i <= 2'b10; @(posedge clk);
            send_frame(t60, t60_len); wait_output(cap_d, cap_k, 8);
            if (check(cap_d, cap_k, e60, e60_len, "TC10")==0) begin $display("[PASS] TC10"); passed_tests++; end
        end

        // TC11: Insert->Pass-through toggle
        $display("=== TC11 ==="); total_tests++;
        vlan_mode_i <= 2'b01; vlan_tag_i <= TEST_TCI; @(posedge clk);
        send_frame(frm64, FRM64_LEN); wait_output(cap_d, cap_k, 9);
        vlan_mode_i <= 2'b00; @(posedge clk);
        send_frame(frm64, FRM64_LEN); wait_output(cap_d, cap_k, 8);
        if (check(cap_d, cap_k, frm64, FRM64_LEN, "TC11")==0) begin $display("[PASS] TC11"); passed_tests++; end

        // TC12: Remove non-tagged
        $display("=== TC12 ==="); total_tests++;
        vlan_mode_i <= 2'b10; @(posedge clk);
        send_frame(frm64, FRM64_LEN); wait_output(cap_d, cap_k, 8);
        if (check(cap_d, cap_k, frm64, FRM64_LEN, "TC12")==0) begin $display("[PASS] TC12"); passed_tests++; end

        $display("========================================");
        $display("  Total: %0d  Pass: %0d  Fail: %0d", total_tests, passed_tests, total_tests-passed_tests);
        $display("========================================");
        if (total_tests==passed_tests) $display("  RESULT: ALL PASS");
        else $display("  RESULT: FAIL (expected in RED phase)");
        $display("========================================");
        $finish;
    end

endmodule
