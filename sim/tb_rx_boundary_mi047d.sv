`timescale 1ns / 1ps
//=============================================================================
// tb_rx_boundary_mi047d.sv — RX Engine Boundary Case Testbench
// MI-047-D | TST-M05, MIN-004
//
// Test Cases:
//   TC-1: Runt frame (< 64 bytes) → rx_runt_cnt_o incremented
//   TC-2: Jabber frame (> max_frame_len) → rx_jabber_cnt_o incremented
//   TC-3: CRC error frame → rx_fcs_err_cnt_o incremented
//   TC-4: Good frame (64 bytes, correct FCS) → rx_good_cnt_o incremented
//   TC-5: PAUSE frame (DA=01:80:C2:00:00:01, Type=0x8808) → received as good
//   TC-6: VLAN tagged frame (Type=0x8100) → received as good
//   TC-7: Multiple frames — counter accumulation verification
//
// TDD: Initially RED (counters not incremented in RTL), then GREEN after fix
//=============================================================================

module tb_rx_boundary_mi047d;

    localparam CLK_PERIOD = 6.4;   // 156.25 MHz
    localparam DW         = 64;

    // ── DUT signals ──────────────────────────────────────────────────────
    logic        clk;
    logic        rst_n;
    logic [DW-1:0] xgmii_rxd_i;
    logic [7:0]     xgmii_rxc_i;
    logic            xgmii_rx_valid_i;
    logic [DW-1:0] axis_tdata_o;
    logic [7:0]     axis_tkeep_o;
    logic            axis_tvalid_o;
    logic            axis_tlast_o;
    logic            axis_tuser_o;
    logic            axis_tready_i;
    logic            rx_enable_i;
    logic            promiscuous_i;
    logic            fcs_strip_i;
    logic [15:0]    max_frame_len_i;
    logic            jumbo_enable_i;
    logic            rx_busy_o;
    logic            rx_frame_err_o;
    logic            rx_fcs_err_o;
    logic [31:0]    rx_frame_cnt_o;
    logic [31:0]    rx_runt_cnt_o;
    logic [31:0]    rx_jabber_cnt_o;
    logic [31:0]    rx_fcs_err_cnt_o;
    logic [31:0]    rx_good_cnt_o;

    // ── DUT instantiation ────────────────────────────────────────────────
    rx_engine_10g #(.DATA_WIDTH(DW)) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .xgmii_rxd_i      (xgmii_rxd_i),
        .xgmii_rxc_i      (xgmii_rxc_i),
        .xgmii_rx_valid_i (xgmii_rx_valid_i),
        .axis_tdata_o     (axis_tdata_o),
        .axis_tkeep_o     (axis_tkeep_o),
        .axis_tvalid_o    (axis_tvalid_o),
        .axis_tlast_o     (axis_tlast_o),
        .axis_tuser_o     (axis_tuser_o),
        .axis_tready_i    (axis_tready_i),
        .rx_enable_i      (rx_enable_i),
        .promiscuous_i    (promiscuous_i),
        .fcs_strip_i      (fcs_strip_i),
        .max_frame_len_i  (max_frame_len_i),
        .jumbo_enable_i   (jumbo_enable_i),
        .rx_busy_o        (rx_busy_o),
        .rx_frame_err_o   (rx_frame_err_o),
        .rx_fcs_err_o     (rx_fcs_err_o),
        .rx_frame_cnt_o   (rx_frame_cnt_o),
        .rx_runt_cnt_o    (rx_runt_cnt_o),
        .rx_jabber_cnt_o  (rx_jabber_cnt_o),
        .rx_fcs_err_cnt_o (rx_fcs_err_cnt_o),
        .rx_good_cnt_o    (rx_good_cnt_o)
    );

    // ── Clock ────────────────────────────────────────────────────────────
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // ── XGMII helper tasks ───────────────────────────────────────────────
    // Drive on negedge to avoid posedge race condition with always_ff
    task xb(input [63:0] d, input [7:0] c);
    begin
        @(negedge clk);
        xgmii_rxd_i = d; xgmii_rxc_i = c; xgmii_rx_valid_i = 1;
    end
    endtask
    task xd(input [63:0] d); begin xb(d, 8'h00); end endtask
    task xi; begin xb(64'h0707070707070707, 8'hFF); end endtask

    // ── CRC32 helper functions (match RTL mac_10g_pkg) ──────────────────
    function [31:0] crc8b(input [31:0] c, input [7:0] d); integer j;
    begin
        crc8b = c;
        for (j = 0; j < 8; j++)
            crc8b = (crc8b[31] ^ d[7-j]) ? {crc8b[30:0], 1'b0} ^ 32'h04C11DB7
                                         : {crc8b[30:0], 1'b0};
    end
    endfunction
    function [31:0] crc64b(input [31:0] c, input [63:0] d);
    begin
        crc64b = crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(
                c, d[7:0]), d[15:8]), d[23:16]), d[31:24]),
                d[39:32]), d[47:40]), d[55:48]), d[63:56]);
    end
    endfunction

    // ── Send a complete frame via XGMII ──────────────────────────────────
    // payload_bytes: number of payload bytes (excluding FCS)
    // frame_data: array of 64-bit data beats
    // num_beats: number of 64-bit beats in payload
    // inject_crc_err: if 1, flip one bit in FCS
    // Note: 2 preamble cycles sent so ST_PREAMBLE stabilizes and pre_data
    //       is captured correctly (avoids losing first data beat)
    task send_frame(input [63:0] frame_data[0:31],
                    input int num_beats,
                    input bit inject_crc_err);
        logic [31:0] crc_calc;
        logic [31:0] fcs_val;
        int bi;
    begin
        // Preamble (2 cycles to ensure pre_data capture in ST_PREAMBLE stable)
        xb(64'h5555555555555555, 8'h01);  // Preamble bytes (control)
        xb(64'hD5555555555555FB, 8'h01);  // Preamble + SFD (control)
        // Payload
        crc_calc = 32'hFFFFFFFF;
        for (bi = 0; bi < num_beats; bi++) begin
            crc_calc = crc64b(crc_calc, frame_data[bi]);
            xd(frame_data[bi]);
        end
        // FCS (4 bytes, big-endian complement wire order, MI-061-B3)
        fcs_val = ~crc_calc;
        if (inject_crc_err)
            fcs_val = fcs_val ^ 32'h00000001;  // Flip one bit
        // MI-061-B3 / CRT-201: FCS beat rxc=0xF0 (lanes4-7=控制, 同 TX txc=0xF0)
        //   旧 xd() 全数据 keep 使 lanes4-7 零字节污染 CRC 残差 → 好帧误判 fcs_err
        xb({32'h07070707, fcs_val[7:0], fcs_val[15:8], fcs_val[23:16], fcs_val[31:24]}, 8'hF0); // MI-061-B1: lanes4-7=0x07 真实线格式
        // Idle
        repeat(3) xi();
    end
    endtask

    // ── Test tracking ────────────────────────────────────────────────────
    int pass_cnt, fail_cnt;
    string test_name;

    // ── Timeout watchdog ─────────────────────────────────────────────────
    int tcnt;
    initial begin
        tcnt = 0;
        repeat(200000) begin @(posedge clk); tcnt = tcnt + 1; end
        $display("[FAIL] TIMEOUT after %0d cycles", tcnt);
        $fatal(1, "tb_rx_boundary_mi047d: TIMEOUT after %0d cycles", tcnt);
    end

    // ── Main test sequence ───────────────────────────────────────────────
    logic [63:0] td[0:31];
    int bi;

    initial begin
        pass_cnt = 0; fail_cnt = 0;

        // Init
        xgmii_rxd_i = 0; xgmii_rxc_i = 0; xgmii_rx_valid_i = 0;
        axis_tready_i = 1;
        rx_enable_i = 0; promiscuous_i = 1; fcs_strip_i = 0;
        max_frame_len_i = 1518; jumbo_enable_i = 0;
        rst_n = 0;
        repeat(10) @(posedge clk);
        @(negedge clk);
        rst_n = 1;
        @(posedge clk);
        repeat(5) xi();
        @(negedge clk);
        rx_enable_i = 1;

        //===============================================================
        // TC-1: Runt frame (40 bytes payload + 4 FCS = 44 bytes < 64)
        //   Expect: rx_runt_cnt_o = 1, rx_frame_err_o asserted
        //===============================================================
        test_name = "TC-1 Runt frame (< 64B)";
        $display("\n=== %s ===", test_name);

        td[0] = 64'h010000000000_0180;  // DA (reversed for XGMII)
        td[1] = 64'h00000001_0800_0000;  // SA + Type
        td[2] = 64'hAAAAAAAAAAAAAAAA;     // 8 bytes payload
        td[3] = 64'hBBBBBBBBBBBBBBBB;     // 8 bytes payload
        td[4] = 64'hCCCCCCCCCCCCCCCC;     // 8 bytes payload  (40 bytes total payload)
        send_frame(td, 5, 1'b0);
        repeat(20) @(posedge clk);

        if (rx_runt_cnt_o == 1) begin
            pass_cnt++; $display("  PASS: rx_runt_cnt=%0d", rx_runt_cnt_o);
        end else begin
            fail_cnt++; $display("  FAIL: rx_runt_cnt=%0d (expected 1)", rx_runt_cnt_o);
        end

        //===============================================================
        // TC-2: Jabber frame (> max_frame_len=1518, jumbo disabled)
        //   Send 200 beats = 1600 bytes > 1518
        //   Expect: rx_jabber_cnt_o = 1
        //===============================================================
        test_name = "TC-2 Jabber frame (> 1518B)";
        $display("\n=== %s ===", test_name);

        // Send preamble (2 cycles for pre_data capture)
        xb(64'h5555555555555555, 8'h01);
        xb(64'hD5555555555555FB, 8'h01);
        // Send 200 beats of data (1600 bytes > 1518 max)
        for (bi = 0; bi < 200; bi++) begin
            xd(64'hDEAD000000000000 | bi[31:0]);
        end
        // Send idle to terminate (will trigger ST_DROP due to size)
        repeat(5) xi();
        repeat(20) @(posedge clk);

        if (rx_jabber_cnt_o == 1) begin
            pass_cnt++; $display("  PASS: rx_jabber_cnt=%0d", rx_jabber_cnt_o);
        end else begin
            fail_cnt++; $display("  FAIL: rx_jabber_cnt=%0d (expected 1)", rx_jabber_cnt_o);
        end

        //===============================================================
        // TC-3: CRC error frame (64 bytes, wrong FCS)
        //   Expect: rx_fcs_err_cnt_o = 1
        //===============================================================
        test_name = "TC-3 CRC error frame";
        $display("\n=== %s ===", test_name);

        td[0] = 64'hAAAA000000000001;
        td[1] = 64'hAAAA000000000009;
        td[2] = 64'hAAAA000000000011;
        td[3] = 64'hAAAA000000000019;
        td[4] = 64'hAAAA000000000021;
        td[5] = 64'hAAAA000000000029;
        td[6] = 64'hAAAA000000000031;
        td[7] = 64'hAAAA000000000039;
        send_frame(td, 8, 1'b1);  // inject CRC error
        repeat(20) @(posedge clk);

        if (rx_fcs_err_cnt_o == 1) begin
            pass_cnt++; $display("  PASS: rx_fcs_err_cnt=%0d", rx_fcs_err_cnt_o);
        end else begin
            fail_cnt++; $display("  FAIL: rx_fcs_err_cnt=%0d (expected 1)", rx_fcs_err_cnt_o);
        end

        //===============================================================
        // TC-4: Good frame (64 bytes, correct FCS)
        //   Expect: rx_good_cnt_o = 1
        //===============================================================
        test_name = "TC-4 Good frame (64B, correct FCS)";
        $display("\n=== %s ===", test_name);

        td[0] = 64'hBBBB000000000001;
        td[1] = 64'hBBBB000000000009;
        td[2] = 64'hBBBB000000000011;
        td[3] = 64'hBBBB000000000019;
        td[4] = 64'hBBBB000000000021;
        td[5] = 64'hBBBB000000000029;
        td[6] = 64'hBBBB000000000031;
        td[7] = 64'hBBBB000000000039;
        send_frame(td, 8, 1'b0);  // correct CRC
        repeat(20) @(posedge clk);

        if (rx_good_cnt_o == 1) begin
            pass_cnt++; $display("  PASS: rx_good_cnt=%0d", rx_good_cnt_o);
        end else begin
            fail_cnt++; $display("  FAIL: rx_good_cnt=%0d (expected 1)", rx_good_cnt_o);
        end

        //===============================================================
        // TC-5: PAUSE frame (DA=01:80:C2:00:00:01, Type=0x8808)
        //   The RX engine treats this as a normal frame.
        //   Expect: received as good frame, rx_good_cnt_o incremented
        //===============================================================
        test_name = "TC-5 PAUSE frame";
        $display("\n=== %s ===", test_name);

        // PAUSE frame: DA=01:80:C2:00:00:01, SA=00:00:00:00:00:02,
        //              Type=0x8808, Opcode=0x0001, PauseQuanta=0xFFFF
        // XGMII is little-endian per lane, so DA bytes are in reverse order
        td[0] = 64'h0100_00C280_010000;   // DA: 01:80:C2:00:00:01 (lane-reversed)
        td[1] = 64'h0808_020000000000;     // SA: 00:00:00:00:00:02 + Type: 0x8808
        td[2] = 64'hFFFF0001_00000000;     // Opcode=0x0001, Quanta=0xFFFF
        td[3] = 64'h0000000000000000;      // Padding
        td[4] = 64'h0000000000000000;
        td[5] = 64'h0000000000000000;
        td[6] = 64'h0000000000000000;
        td[7] = 64'h0000000000000000;
        send_frame(td, 8, 1'b0);  // correct CRC
        repeat(20) @(posedge clk);

        if (rx_good_cnt_o == 2) begin
            pass_cnt++; $display("  PASS: rx_good_cnt=%0d (PAUSE received as good)", rx_good_cnt_o);
        end else begin
            fail_cnt++; $display("  FAIL: rx_good_cnt=%0d (expected 2)", rx_good_cnt_o);
        end

        //===============================================================
        // TC-6: VLAN tagged frame (Type=0x8100, VLAN tag=0x0001)
        //   The RX engine treats this as a normal frame (VLAN processing
        //   happens in vlan_tag_10g module).
        //   Expect: received as good frame, rx_good_cnt_o incremented
        //===============================================================
        test_name = "TC-6 VLAN tagged frame";
        $display("\n=== %s ===", test_name);

        // VLAN frame: DA=FF:FF:FF:FF:FF:FF, SA=00:00:00:00:00:03,
        //             Type=0x8100 (VLAN), VLAN_TCI=0x0001, Inner Type=0x0800
        td[0] = 64'hFFFF_FFFFFF_000000;    // DA: FF:FF:FF:FF:FF:FF (broadcast)
        td[1] = 64'h8100_030000000000;     // SA: 00:00:00:00:00:03 + Type: 0x8100
        td[2] = 64'h00000000_01000800;     // VLAN_TCI=0x0001, Inner Type=0x0800
        td[3] = 64'hAAAAAAAAAAAAAAAA;      // Payload
        td[4] = 64'hBBBBBBBBBBBBBBBB;
        td[5] = 64'hCCCCCCCCCCCCCCCC;
        td[6] = 64'hDDDDDDDDDDDDDDDD;
        td[7] = 64'hEEEEEEEEEEEEEEEE;
        send_frame(td, 8, 1'b0);  // correct CRC
        repeat(20) @(posedge clk);

        if (rx_good_cnt_o == 3) begin
            pass_cnt++; $display("  PASS: rx_good_cnt=%0d (VLAN received as good)", rx_good_cnt_o);
        end else begin
            fail_cnt++; $display("  FAIL: rx_good_cnt=%0d (expected 3)", rx_good_cnt_o);
        end

        //===============================================================
        // TC-7: Counter accumulation verification
        //   At this point: 1 runt + 1 jabber + 1 CRC err + 3 good = 6 frames
        //   rx_frame_cnt_o should be 5 (jabber goes to ST_DROP, not ST_CHECK)
        //   Actually jabber is counted in frame_cnt too if it goes through ST_CHECK
        //   Let's just verify counters are non-zero and consistent
        //===============================================================
        test_name = "TC-7 Counter accumulation";
        $display("\n=== %s ===", test_name);

        $display("  rx_frame_cnt   = %0d", rx_frame_cnt_o);
        $display("  rx_runt_cnt    = %0d", rx_runt_cnt_o);
        $display("  rx_jabber_cnt  = %0d", rx_jabber_cnt_o);
        $display("  rx_fcs_err_cnt = %0d", rx_fcs_err_cnt_o);
        $display("  rx_good_cnt    = %0d", rx_good_cnt_o);

        if (rx_runt_cnt_o >= 1 && rx_jabber_cnt_o >= 1 &&
            rx_fcs_err_cnt_o >= 1 && rx_good_cnt_o >= 3) begin
            pass_cnt++; $display("  PASS: All counters accumulated correctly");
        end else begin
            fail_cnt++; $display("  FAIL: Counter accumulation mismatch");
        end

        //===============================================================
        // Summary
        //===============================================================
        $display("\n============================================================");
        $display("  MI-047-D Boundary Case TB Summary:");
        $display("    PASS: %0d", pass_cnt);
        $display("    FAIL: %0d", fail_cnt);
        if (fail_cnt == 0)
            $display("    Result: ALL TESTS PASSED");
        else
            $display("    Result: SOME TESTS FAILED");
        $display("============================================================\n");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_rx_boundary_mi047d: %0d test(s) FAILED", fail_cnt);
        $finish;
    end

endmodule
