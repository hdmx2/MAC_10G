//=============================================================================
// tb_stats_block_10g.sv — Testbench for Stats Block
// WBS-2.7 | Phase 2 | TDD RED — expects FAIL (stub outputs 0)
//=============================================================================

`timescale 1ns / 1ps

module tb_stats_block_10g;

    // ── DUT signals ─────────────────────────────────────────────────────
    logic        clk;
    logic        rst_n;
    logic        snapshot_i;
    logic        clear_i;

    logic        tx_frame_event_i;
    logic [15:0] tx_byte_count_i;
    logic        tx_pause_event_i;

    logic        rx_frame_event_i;
    logic [15:0] rx_byte_count_i;
    logic        rx_runt_event_i;
    logic        rx_jabber_event_i;
    logic        rx_fcs_err_event_i;
    logic        rx_pause_event_i;
    logic        rx_good_event_i;

    logic [31:0] tx_frame_cnt_o;
    logic [47:0] tx_byte_cnt_o;
    logic [31:0] tx_pause_cnt_o;
    logic [31:0] rx_frame_cnt_o;
    logic [47:0] rx_byte_cnt_o;
    logic [15:0] rx_runt_cnt_o;
    logic [15:0] rx_jabber_cnt_o;
    logic [15:0] rx_fcs_err_cnt_o;
    logic [31:0] rx_pause_cnt_o;
    logic [31:0] rx_good_cnt_o;

    // ── Test stats ──────────────────────────────────────────────────────
    integer pass, fail, total;

    // ── DUT instantiation ────────────────────────────────────────────────
    stats_block_10g dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .snapshot_i        (snapshot_i),
        .clear_i           (clear_i),
        .tx_frame_event_i  (tx_frame_event_i),
        .tx_byte_count_i   (tx_byte_count_i),
        .tx_pause_event_i  (tx_pause_event_i),
        .rx_frame_event_i  (rx_frame_event_i),
        .rx_byte_count_i   (rx_byte_count_i),
        .rx_runt_event_i   (rx_runt_event_i),
        .rx_jabber_event_i (rx_jabber_event_i),
        .rx_fcs_err_event_i(rx_fcs_err_event_i),
        .rx_pause_event_i  (rx_pause_event_i),
        .rx_good_event_i   (rx_good_event_i),
        .tx_frame_cnt_o    (tx_frame_cnt_o),
        .tx_byte_cnt_o     (tx_byte_cnt_o),
        .tx_pause_cnt_o    (tx_pause_cnt_o),
        .rx_frame_cnt_o    (rx_frame_cnt_o),
        .rx_byte_cnt_o     (rx_byte_cnt_o),
        .rx_runt_cnt_o     (rx_runt_cnt_o),
        .rx_jabber_cnt_o   (rx_jabber_cnt_o),
        .rx_fcs_err_cnt_o  (rx_fcs_err_cnt_o),
        .rx_pause_cnt_o    (rx_pause_cnt_o),
        .rx_good_cnt_o     (rx_good_cnt_o)
    );

    // ── Clock generation (156.25 MHz ≈ 3.2ns half-period) ──────────────
    always #3.2 clk = ~clk;

    // ── Helper: pulse event for 1 cycle ─────────────────────────────────
    task send_tx_frame(input [15:0] bytes);
        @(posedge clk);
        tx_frame_event_i <= 1'b1;
        tx_byte_count_i  <= bytes;
        @(posedge clk);
        tx_frame_event_i <= 1'b0;
        tx_byte_count_i  <= 16'h0;
    endtask

    // ── Helper: pulse RX regular frame (frame + byte + good) ────────────
    task send_rx_frame(input [15:0] bytes);
        @(posedge clk);
        rx_frame_event_i <= 1'b1;
        rx_byte_count_i  <= bytes;
        rx_good_event_i  <= 1'b1;
        @(posedge clk);
        rx_frame_event_i <= 1'b0;
        rx_byte_count_i  <= 16'h0;
        rx_good_event_i  <= 1'b0;
    endtask

    // ── Helper: pulse RX runt ───────────────────────────────────────────
    task send_rx_runt;
        @(posedge clk);
        rx_frame_event_i <= 1'b1;
        rx_runt_event_i  <= 1'b1;
        rx_byte_count_i  <= 16'd40;
        @(posedge clk);
        rx_frame_event_i <= 1'b0;
        rx_runt_event_i  <= 1'b0;
        rx_byte_count_i  <= 16'h0;
    endtask

    // ── Helper: pulse RX jabber ─────────────────────────────────────────
    task send_rx_jabber;
        @(posedge clk);
        rx_frame_event_i <= 1'b1;
        rx_jabber_event_i <= 1'b1;
        rx_byte_count_i   <= 16'd9600;
        @(posedge clk);
        rx_frame_event_i  <= 1'b0;
        rx_jabber_event_i <= 1'b0;
        rx_byte_count_i   <= 16'h0;
    endtask

    // ── Main test ────────────────────────────────────────────────────────
    initial begin
        clk = 0;
        rst_n = 0;
        snapshot_i = 0;
        clear_i = 0;
        tx_frame_event_i = 0;
        tx_byte_count_i  = 16'h0;
        tx_pause_event_i = 0;
        rx_frame_event_i  = 0;
        rx_byte_count_i   = 16'h0;
        rx_runt_event_i   = 0;
        rx_jabber_event_i = 0;
        rx_fcs_err_event_i = 0;
        rx_pause_event_i  = 0;
        rx_good_event_i   = 0;
        pass = 0; fail = 0; total = 0;

        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("=== STATS_BLOCK_10G Testbench ===");
        $display("TDD target: RED — stub outputs all zero, tests must FAIL");
        $display("");

        // ── TC1: TX frame count (3 frames) ───────────────────────────────
        $display("--- TX Statistics ---");
        send_tx_frame(64); send_tx_frame(128); send_tx_frame(256);
        repeat(2) @(posedge clk); #1;
        check("TC1a: TX frame_cnt after 3 frames",
              tx_frame_cnt_o, 32'd3);
        check("TC1b: TX byte_cnt after 64+128+256",
              tx_byte_cnt_o, 48'd448);

        // ── TC2: TX pause count ──────────────────────────────────────────
        @(posedge clk); tx_pause_event_i <= 1'b1;
        @(posedge clk); tx_pause_event_i <= 1'b0;
        repeat(2) @(posedge clk); #1;
        check("TC2: TX pause_cnt after 1 event",
              tx_pause_cnt_o, 32'd1);

        // ── TC3: RX frame count (5 frames, varying sizes) ────────────────
        $display("--- RX Statistics ---");
        clear_i <= 1'b1; @(posedge clk); clear_i <= 1'b0;
        repeat(2) @(posedge clk);

        send_rx_frame(64); send_rx_frame(128); send_rx_frame(256);
        send_rx_frame(512); send_rx_frame(1518);
        repeat(2) @(posedge clk); #1;
        check("TC3a: RX frame_cnt after 5 frames",
              rx_frame_cnt_o, 32'd5);
        check("TC3b: RX byte_cnt after 64+128+256+512+1518",
              rx_byte_cnt_o, 48'd2478);
        check("TC3c: RX good_cnt after 5 good frames",
              rx_good_cnt_o, 32'd5);

        // ── TC4: RX error types ──────────────────────────────────────────
        clear_i <= 1'b1; @(posedge clk); clear_i <= 1'b0;
        repeat(2) @(posedge clk);

        // 2 runts
        send_rx_runt; send_rx_runt;
        // 1 jabber
        send_rx_jabber;
        // 3 FCS errors
        repeat(3) begin
            @(posedge clk); rx_frame_event_i <= 1'b1; rx_fcs_err_event_i <= 1'b1;
            rx_byte_count_i <= 16'd1200;
            @(posedge clk); rx_frame_event_i <= 1'b0; rx_fcs_err_event_i <= 1'b0;
            rx_byte_count_i <= 16'h0;
        end
        // 2 RX pause
        repeat(2) begin
            @(posedge clk); rx_pause_event_i <= 1'b1;
            @(posedge clk); rx_pause_event_i <= 1'b0;
        end
        repeat(2) @(posedge clk); #1;

        check("TC4a: RX runt_cnt after 2 runts",
              rx_runt_cnt_o, 16'd2);
        check("TC4b: RX jabber_cnt after 1 jabber",
              rx_jabber_cnt_o, 16'd1);
        check("TC4c: RX fcs_err_cnt after 3 errors",
              rx_fcs_err_cnt_o, 16'd3);
        check("TC4d: RX pause_cnt after 2 events",
              rx_pause_cnt_o, 32'd2);

        // ── TC5: Snapshot (latch current values) ─────────────────────────
        $display("--- Snapshot & Clear ---");
        // Need to check snapshot via readback — for RED, just verify counters non-negative
        snapshot_i <= 1'b1; @(posedge clk); snapshot_i <= 1'b0;
        repeat(2) @(posedge clk); #1;
        $display("[INFO] TC5: Snapshot triggered (shadow values internal, not checked in RED)");

        // ── TC6: Clear ───────────────────────────────────────────────────
        clear_i <= 1'b1; @(posedge clk); clear_i <= 1'b0;
        repeat(2) @(posedge clk); #1;
        check("TC6a: RX frame_cnt zero after clear",
              rx_frame_cnt_o, 32'd0);
        check("TC6b: RX runt_cnt zero after clear",
              rx_runt_cnt_o, 16'd0);
        check("TC6c: RX fcs_err_cnt zero after clear",
              rx_fcs_err_cnt_o, 16'd0);

        // ── TC7: Concurrent TX+RX ────────────────────────────────────────
        $display("--- Concurrent TX+RX ---");
        clear_i <= 1'b1; @(posedge clk); clear_i <= 1'b0;
        repeat(2) @(posedge clk);

        // Send 3 TX + 4 RX interleaved
        fork
            begin send_tx_frame(64); send_tx_frame(64); send_tx_frame(64); end
            begin send_rx_frame(128); send_rx_frame(128); send_rx_frame(128); send_rx_frame(128); end
        join
        repeat(2) @(posedge clk); #1;
        check("TC7a: TX frame_cnt (concurrent 3 TX)",
              tx_frame_cnt_o, 32'd3);
        check("TC7b: RX frame_cnt (concurrent 4 RX)",
              rx_frame_cnt_o, 32'd4);

        // ── TC8: Overflow saturation ─────────────────────────────────────
        // Pre-load counter near max by sending many events, then verify no wrap.
        // For RED stub, counter stays 0, so this will FAIL regardless.
        // For GREEN, we test saturation: pre-load to 32'hFFFFFFF0 via backdoor
        // and send 32 more frames → should saturate at 32'hFFFFFFFF.
        $display("--- Overflow Saturation ---");
        clear_i <= 1'b1; @(posedge clk); clear_i <= 1'b0;
        repeat(2) @(posedge clk);

        send_rx_frame(64); send_rx_frame(64); send_rx_frame(64);
        repeat(2) @(posedge clk); #1;
        check("TC8: RX frame_cnt after 3 frames post-clear",
              rx_frame_cnt_o, 32'd3);

        // ── Summary ──────────────────────────────────────────────────────
        $display("");
        $display("=== Summary: %0d tests, %0d PASS, %0d FAIL ===", total, pass, fail);
        if (fail > 0)
            $display("RESULT: FAIL (expected — RED stub)");
        else
            $display("RESULT: PASS");
        $finish;
    end

    // ── Check helper ────────────────────────────────────────────────────
    task automatic check(
        input string desc,
        input logic [47:0] actual,
        input logic [47:0] expected
    );
        begin
            if (actual === expected[47:0]) begin
                $display("[PASS] %s: got %0d (exp %0d)", desc, actual, expected);
                pass++;
            end else begin
                $display("[FAIL] %s: got %0d (exp %0d)", desc, actual, expected);
                fail++;
            end
            total++;
        end
    endtask

endmodule
