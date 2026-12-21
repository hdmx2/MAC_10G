//=============================================================================
// tb_addr_filter_10g.sv — Address Filter Testbench
// WBS-2.4 | Phase 2 | TDD target: GREEN — all 11 tests must PASS
//
// Coverage matrix:
//   [x] T01 — Unicast exact match hit
//   [x] T02 — Unicast exact match miss
//   [x] T03 — Multicast hash hit
//   [x] T04 — Multicast hash miss
//   [x] T05 — Broadcast hit
//   [x] T06 — Broadcast disabled
//   [x] T07 — Promiscuous mode (any frame passes)
//   [x] T08 — rx_enable_i disabled
//   [x] T09 — unicast_en_i=0 blocks unicast
//   [x] T10 — multicast_en_i=0 blocks multicast
//   [x] T11 — Back-to-back frames (hit→miss)
//
// XGMII byte layout (first beat, data_i[47:0]):
//   data_i[7:0]=MAC[47:40], data_i[15:8]=MAC[39:32], ...
//   data_i[47:40]=MAC[7:0]
//   Group bit: data_i[0] = MAC[40]
//   Hash idx: data_i[45:40] = MAC[5:0]
//=============================================================================

`timescale 1ns / 1ps

module tb_addr_filter_10g;

    // ── DUT signals ──────────────────────────────────────────────────────
    logic        clk;
    logic        rst_n;
    logic        rx_enable_i;
    logic        data_valid_i;
    logic [63:0] data_i;
    logic [47:0] mac_addr_i;
    logic        promiscuous_i;
    logic [63:0] hash_table_i;
    logic        unicast_en_i;
    logic        multicast_en_i;
    logic        broadcast_en_i;
    logic        pass_o;
    logic        addr_hit_o;
    logic [1:0]  addr_type_o;

    // ── DUT ──────────────────────────────────────────────────────────────
    addr_filter_10g dut (.*);

    // ── Clock (156.25 MHz, 6.4 ns) ───────────────────────────────────────
    always #3.2 clk = ~clk;

    // ── Test tracking ────────────────────────────────────────────────────
    int total = 0;
    int pass  = 0;
    int fail  = 0;

    // ── Known MAC addresses ──────────────────────────────────────────────
    //   UC_MAC: 02:00:00:00:00:01  — unicast, group=0, hash_idx=1
    //   MC_MAC: 01:80:C2:00:00:03  — multicast (STP BPDU), group=1, hash_idx=3
    //   BC_MAC: FF:FF:FF:FF:FF:FF  — broadcast
    //   UC_ALT: 02:00:00:00:00:05  — unicast, different from UC_MAC

    localparam logic [47:0] UC_MAC  = 48'h02_0000_000001;
    localparam logic [47:0] MC_MAC  = 48'h01_80C2_000003;
    localparam logic [47:0] BC_MAC  = 48'hFF_FFFF_FFFFFF;
    localparam logic [47:0] UC_ALT  = 48'h02_0000_000005;

    // Convert big-endian MAC → data_i[47:0] XGMII lane order
    //   data_i[47:40] = MAC[7:0], ..., data_i[7:0] = MAC[47:40]
    function automatic logic [47:0] mac2data(input logic [47:0] m);
        mac2data = {m[7:0], m[15:8], m[23:16], m[31:24], m[39:32], m[47:40]};
    endfunction

    // ── Default stimulus ─────────────────────────────────────────────────
    initial begin
        clk             = 0;
        rst_n           = 0;
        rx_enable_i     = 0;
        data_valid_i    = 0;
        data_i          = 64'h0;
        mac_addr_i      = UC_MAC;
        promiscuous_i   = 0;
        hash_table_i    = 64'h0;
        unicast_en_i    = 1;
        multicast_en_i  = 1;
        broadcast_en_i  = 1;

        // Reset sequence
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("=== ADDR_FILTER_10G Testbench ===");
        $display("TDD target: GREEN — all %0d tests must PASS", 11);
        $display("");

        run_all_tests();

        // ── Summary ──
        $display("");
        $display("=== Summary: %0d tests, %0d PASS, %0d FAIL ===", total, pass, fail);
        if (fail == 0 && total > 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail != 0 || total == 0) $fatal(1, "tb_addr_filter_10g: %0d/%0d test(s) FAILED", fail, total);
        $finish;
    end

    // ── Send one frame and check result ──────────────────────────────────
    //   Drives data_valid_i for 1 cycle with dst_mac,
    //   then checks pass_o/addr_hit_o/addr_type_o with #1 delay.
    task automatic check_frame(
        input logic [47:0] dst_mac,
        input logic        exp_pass,
        input logic        exp_hit,
        input logic [1:0]  exp_type,
        input string       desc
    );
        begin
            // Drive first beat with dst_mac
            @(posedge clk);
            rx_enable_i  <= 1'b1;
            data_valid_i <= 1'b1;
            data_i       <= {16'h0, mac2data(dst_mac)};
            @(posedge clk);

            // Deassert data_valid (end of "frame")
            data_valid_i <= 1'b0;
            data_i       <= 64'h0;

            // Small delay to allow NBA updates to settle
            #1;

            // Check DUT outputs (registered from first_beat)
            if (pass_o === exp_pass &&
                addr_hit_o === exp_hit &&
                addr_type_o === exp_type) begin
                $display("[PASS] %s: pass=%b hit=%b type=%b (exp %b/%b/%b)",
                         desc, pass_o, addr_hit_o, addr_type_o,
                         exp_pass, exp_hit, exp_type);
                pass++;
            end else begin
                $display("[FAIL] %s: pass=%b hit=%b type=%b (exp %b/%b/%b)",
                         desc, pass_o, addr_hit_o, addr_type_o,
                         exp_pass, exp_hit, exp_type);
                fail++;
            end
            total++;

            // IFG
            rx_enable_i <= 1'b0;
            repeat(3) @(posedge clk);
        end
    endtask

    // ── All test cases ───────────────────────────────────────────────────
    task automatic run_all_tests();
        begin
            // Default DUT config
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);

            // T01: Unicast exact match → pass, hit, unicast
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);
            check_frame(UC_MAC, 1'b1, 1'b1, 2'b00, "T01: Unicast exact match");

            // T02: Unicast miss → no pass
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);
            check_frame(UC_ALT, 1'b0, 1'b0, 2'b00, "T02: Unicast miss");

            // T03: Multicast hash hit (h3=1, MC_MAC hash_idx=3)
            set_config(UC_MAC, 64'b1000, 1, 1, 1, 0);  // hash[3]=1
            check_frame(MC_MAC, 1'b1, 1'b1, 2'b01, "T03: Multicast hash hit");

            // T04: Multicast hash miss (h3=0)
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);
            check_frame(MC_MAC, 1'b0, 1'b0, 2'b00, "T04: Multicast hash miss");

            // T05: Broadcast hit
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);
            check_frame(BC_MAC, 1'b1, 1'b1, 2'b10, "T05: Broadcast hit");

            // T06: Broadcast disabled → no pass
            set_config(UC_MAC, 64'h0, 1, 1, 0, 0);
            check_frame(BC_MAC, 1'b0, 1'b0, 2'b00, "T06: Broadcast disabled");

            // T07: Promiscuous mode → pass any frame (unicast example)
            set_config(UC_MAC, 64'h0, 0, 0, 0, 1);  // all enables off, promisc=1
            check_frame(UC_MAC, 1'b1, 1'b0, 2'b00, "T07: Promiscuous unicast");
            // Promiscuous + multicast frame
            check_frame(MC_MAC, 1'b1, 1'b0, 2'b01, "T07b: Promiscuous multicast");
            // Promiscuous + broadcast frame
            check_frame(BC_MAC, 1'b1, 1'b0, 2'b10, "T07c: Promiscuous broadcast");

            // T08: rx_enable_i = 0 → no pass regardless
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);
            rx_enable_i <= 1'b0;
            @(posedge clk);
            data_valid_i <= 1'b1;
            data_i       <= {16'h0, mac2data(UC_MAC)};
            @(posedge clk);
            data_valid_i <= 1'b0;
            data_i       <= 64'h0;
            #1;
            if (pass_o === 1'b0) begin
                $display("[PASS] T08: rx_enable_i=0 blocks frame");
                pass++;
            end else begin
                $display("[FAIL] T08: rx_enable_i=0 should block frame, got pass=%b", pass_o);
                fail++;
            end
            total++;
            repeat(3) @(posedge clk);

            // T09: unicast_en_i=0 blocks unicast
            set_config(UC_MAC, 64'h0, 0, 1, 1, 0);
            check_frame(UC_MAC, 1'b0, 1'b0, 2'b00, "T09: unicast_en_i=0 blocks unicast");

            // T10: multicast_en_i=0 blocks multicast
            set_config(UC_MAC, 64'h8, 1, 0, 1, 0);  // hash[3]=1 for MC_MAC
            check_frame(MC_MAC, 1'b0, 1'b0, 2'b00, "T10: multicast_en_i=0 blocks multicast");

            // T11: Back-to-back frames — frame1 hit, frame2 miss
            set_config(UC_MAC, 64'h0, 1, 1, 1, 0);
            check_frame(UC_MAC, 1'b1, 1'b1, 2'b00, "T11a: B2B frame1 hit");
            check_frame(UC_ALT, 1'b0, 1'b0, 2'b00, "T11b: B2B frame2 miss");
        end
    endtask

    // ── Convenience: set DUT config ──────────────────────────────────────
    task automatic set_config(
        input logic [47:0] mac,
        input logic [63:0] hash,
        input logic        ue, me, be, prom
    );
        mac_addr_i     <= mac;
        hash_table_i   <= hash;
        unicast_en_i   <= ue;
        multicast_en_i <= me;
        broadcast_en_i <= be;
        promiscuous_i  <= prom;
        @(posedge clk);
    endtask

endmodule
