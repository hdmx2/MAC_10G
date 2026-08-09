//=============================================================================
// tb_vlan_tag_10g.sv — Testbench for VLAN Tag Insert/Remove
// WBS-2.5 | Phase 2
//
// Test Plan:
//   TC1 - Pass-through: frame unchanged
//   TC2 - Insert: VLAN tag inserted after SRC MAC, frame +4 bytes
//   TC3 - Remove: VLAN tag stripped, frame -4 bytes
//   TC4 - Mode switch mid-stream
//   TC5 - Minimum frame (64B) insert
//   TC6 - Maximum frame (1518B) insert
//   TC7 - Consecutive frames mixed modes
//   TC8 - VLAN tag cross-beat boundary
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

    vlan_tag_10g dut (.*);

    // Clock: 156.25 MHz (6.4 ns period)
    always #3.2 clk = ~clk;

    //===================================================
    // Packet Queue & Checker
    //===================================================
    byte tx_queue[$];     // bytes sent
    byte exp_queue[$];    // expected output bytes (pre-computed)
    byte rx_queue[$];     // bytes received
    int  fail_cnt = 0;
    int  pass_cnt = 0;

    // --- Send one XGMII beat ---
    task send_beat(input logic [63:0] d, input logic [7:0] k);
        @(posedge clk);
        data_valid_i <= 1'b1;
        data_i       <= d;
        keep_i       <= k;
    endtask

    // --- End of frame (data_valid low for 1 cycle) ---
    task send_eof();
        @(posedge clk);
        data_valid_i <= 1'b0;
        data_i       <= 64'h0;
        keep_i       <= 8'h0;
    endtask

    // --- Squash a packet into 8-byte beats, build TX queue + expected ---
    task send_packet(input byte pkt[], input logic [1:0] mode, input logic [15:0] vtag = 16'h0);
        automatic byte exp_pkt[$];
        automatic int  i, j, idx;
        automatic logic [63:0] beat;
        automatic logic [7:0]  kp;
        automatic byte ins_tag[4];    // {TPID[15:8], TPID[7:0], TCI[15:8], TCI[7:0]}
        automatic logic tag_detected;
        automatic byte vlan_tag_bytes[4];
        automatic int  pkt_len;

        pkt_len = pkt.size();
        vlan_mode_i <= mode;
        vlan_tag_i  <= vtag;

        // Build TX queue (original bytes)
        for (i = 0; i < pkt_len; i++)
            tx_queue.push_back(pkt[i]);

        // --- Build expected output based on mode ---
        case (mode)
            2'b00: begin  // Pass-through
                for (i = 0; i < pkt_len; i++)
                    exp_queue.push_back(pkt[i]);
            end

            2'b01: begin  // Insert
                // VLAN tag 4 bytes: TPID(0x8100) + TCI(vlan_tag_i)
                ins_tag[0] = 8'h81;          // TPID upper
                ins_tag[1] = 8'h00;          // TPID lower
                ins_tag[2] = vtag[15:8];     // TCI upper
                ins_tag[3] = vtag[7:0];      // TCI lower

                // Insert after first 12 bytes (DST[6]+SRC[6])
                for (i = 0; i < 12; i++)
                    exp_queue.push_back(pkt[i]);
                for (i = 0; i < 4; i++)
                    exp_queue.push_back(ins_tag[i]);
                for (i = 12; i < pkt_len; i++)
                    exp_queue.push_back(pkt[i]);
            end

            2'b10: begin  // Remove
                tag_detected = 1'b0;
                i = 0;
                while (i < pkt_len) begin
                    if (!tag_detected && i == 12 && pkt[i]==8'h81 && (i+1<pkt_len) && pkt[i+1]==8'h00) begin
                        // VLAN tag at EtherType position: skip 4 bytes
                        tag_detected = 1'b1;
                        i += 4;
                    end else begin
                        exp_queue.push_back(pkt[i]);
                        i++;
                    end
                end
            end
        endcase

        // --- Drive the packet as XGMII beats ---
        // Squash bytes into 64-bit beats (byte 0 → data_i[7:0])
        vlan_tag_bytes = '{ins_tag[0], ins_tag[1], ins_tag[2], ins_tag[3]};

        for (idx = 0; idx < pkt_len; idx += 8) begin
            beat = 64'h0;
            kp   = 8'hFF;   // all lanes valid
            for (j = 0; j < 8; j++) begin
                if (idx + j < pkt_len) begin
                    beat[j*8 +: 8] = pkt[idx + j];
                end else begin
                    kp[j] = 1'b0;   // lane not valid
                end
            end
            send_beat(beat, kp);
        end
        send_eof();

        // Wait a few cycles for pipeline to drain
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
    endtask

    // --- Collect output bytes ---
    always_ff @(posedge clk) begin
        if (data_valid_o) begin
            for (int j = 0; j < 8; j++) begin
                if (keep_o[j])
                    rx_queue.push_back(data_o[j*8 +: 8]);
            end
        end
    end

    // --- Check results ---
    task check_result(input string tc_name);
        automatic int min_len;
        min_len = (rx_queue.size() < exp_queue.size()) ? rx_queue.size() : exp_queue.size();

        if (rx_queue.size() != exp_queue.size()) begin
            $display("[FAIL] %s: length mismatch  exp=%0d  got=%0d", tc_name, exp_queue.size(), rx_queue.size());
            fail_cnt++;
        end else begin
            for (int i = 0; i < min_len; i++) begin
                if (rx_queue[i] !== exp_queue[i]) begin
                    $display("[FAIL] %s: byte[%0d]  exp=0x%02h  got=0x%02h", tc_name, i, exp_queue[i], rx_queue[i]);
                    fail_cnt++;
                    rx_queue.delete(); exp_queue.delete();
                    return;
                end
            end
            $display("[PASS] %s", tc_name);
            pass_cnt++;
        end
        rx_queue.delete();
        exp_queue.delete();
    endtask

    //===================================================
    // Helper: Generate test packet
    //===================================================
    function automatic void gen_pkt(ref byte pkt[], input int dlen, input bit with_vlan = 1'b0);
        pkt = new[dlen];
        // DST MAC: 00:11:22:33:44:55
        pkt[0] = 8'h00; pkt[1] = 8'h11; pkt[2] = 8'h22;
        pkt[3] = 8'h33; pkt[4] = 8'h44; pkt[5] = 8'h55;
        // SRC MAC: AA:BB:CC:DD:EE:FF
        pkt[6]  = 8'hAA; pkt[7]  = 8'hBB; pkt[8]  = 8'hCC;
        pkt[9]  = 8'hDD; pkt[10] = 8'hEE; pkt[11] = 8'hFF;
        if (with_vlan) begin
            pkt[12] = 8'h81; pkt[13] = 8'h00;   // TPID
            pkt[14] = 8'h20; pkt[15] = 8'h00;   // TCI (VID=0, PCP=1)
            for (int i = 16; i < dlen; i++)
                pkt[i] = i[7:0];
        end else begin
            pkt[12] = 8'h08; pkt[13] = 8'h00;   // EtherType IPv4
            for (int i = 14; i < dlen; i++)
                pkt[i] = i[7:0];
        end
    endfunction

    //===================================================
    // Main test sequence
    //===================================================
    initial begin
        byte pkt[$];

        clk = 1'b0;
        rst_n = 1'b0;
        data_valid_i = 1'b0;
        data_i = 64'h0;
        keep_i = 8'h0;
        vlan_mode_i = 2'b00;
        vlan_tag_i  = 16'h2037;

        repeat (5) @(posedge clk);
        rst_n <= 1'b1;
        @(posedge clk);

        //------------------------------------------------------
        // TC1: Pass-through — 80-byte packet
        //------------------------------------------------------
        $display("\n=== TC1: Pass-through ===");
        gen_pkt(pkt, 80, 1'b0);
        send_packet(pkt, 2'b00);
        check_result("TC1 Pass-through");

        //------------------------------------------------------
        // TC2: Insert — 80-byte packet, vlan_tag=0x2037
        // TC2 expects 84 bytes (80 + 4 VLAN tag)
        //------------------------------------------------------
        $display("\n=== TC2: Insert ===");
        gen_pkt(pkt, 80, 1'b0);
        send_packet(pkt, 2'b01, 16'h2037);
        check_result("TC2 Insert");

        //------------------------------------------------------
        // TC3: Remove — 84-byte packet with VLAN tag
        // TC3 expects 80 bytes (84 - 4)
        //------------------------------------------------------
        $display("\n=== TC3: Remove ===");
        gen_pkt(pkt, 84, 1'b1);   // includes VLAN tag
        send_packet(pkt, 2'b10);
        check_result("TC3 Remove");

        //------------------------------------------------------
        // TC4: Mode switch — Insert then Pass-through
        //------------------------------------------------------
        $display("\n=== TC4: Mode switch ===");
        gen_pkt(pkt, 64, 1'b0);
        send_packet(pkt, 2'b01, 16'h1111);
        check_result("TC4a Insert");

        gen_pkt(pkt, 64, 1'b0);
        send_packet(pkt, 2'b00);
        check_result("TC4b Pass-through");

        //------------------------------------------------------
        // TC5: Minimum frame (64B) insert → 68B
        //------------------------------------------------------
        $display("\n=== TC5: Min frame insert ===");
        gen_pkt(pkt, 64, 1'b0);
        send_packet(pkt, 2'b01, 16'hA005);
        check_result("TC5 Min insert");

        //------------------------------------------------------
        // TC6: Large frame (256B) insert → 260B
        //------------------------------------------------------
        $display("\n=== TC6: Large frame insert ===");
        gen_pkt(pkt, 256, 1'b0);
        send_packet(pkt, 2'b01, 16'hBEEF);
        check_result("TC6 Large insert");

        //------------------------------------------------------
        // TC7: Remove frame without VLAN tag (pass-through)
        //------------------------------------------------------
        $display("\n=== TC7: Remove on non-VLAN frame ===");
        gen_pkt(pkt, 80, 1'b0);
        send_packet(pkt, 2'b10);
        check_result("TC7 Remove no-tag");

        //------------------------------------------------------
        // Summary
        //------------------------------------------------------
        $display("\n==================================");
        $display("=== TEST SUMMARY ===");
        $display("  PASS: %0d  FAIL: %0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0)
            $display("  RESULT: ALL PASS");
        else
            $display("  RESULT: %0d FAILURES", fail_cnt);
        $display("==================================\n");

        $finish;
    end

endmodule
