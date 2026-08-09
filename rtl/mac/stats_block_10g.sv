//=============================================================================
// stats_block_10g.sv — MAC Statistics Counters (TX + RX bidirectional)
// WBS-2.7 | Phase 2 | TDD GREEN — full implementation
//
// Specification:
//   TX stats: frame_cnt[31:0], byte_cnt[47:0], pause_cnt[31:0]
//   RX stats: frame_cnt[31:0], byte_cnt[47:0], runt_cnt[15:0], jabber_cnt[15:0],
//             fcs_err_cnt[15:0], pause_cnt[31:0], good_cnt[31:0]
//   Control:  snapshot_i latches current values to shadow registers
//             clear_i zeros all counters
//   Protection: counter saturation (no wrap-around) — when counter is at max,
//             further increments are suppressed.
//=============================================================================

`timescale 1ns / 1ps

module stats_block_10g (
    input  logic        clk,
    input  logic        rst_n,

    // ── Control ──────────────────────────────────────────────────────────
    input  logic        snapshot_i,
    input  logic        clear_i,

    // ── TX event inputs ──────────────────────────────────────────────────
    input  logic        tx_frame_event_i,
    input  logic [15:0] tx_byte_count_i,
    input  logic        tx_pause_event_i,

    // ── RX event inputs ──────────────────────────────────────────────────
    input  logic        rx_frame_event_i,
    input  logic [15:0] rx_byte_count_i,
    input  logic        rx_runt_event_i,
    input  logic        rx_jabber_event_i,
    input  logic        rx_fcs_err_event_i,
    input  logic        rx_pause_event_i,
    input  logic        rx_good_event_i,

    // ── TX counter outputs ───────────────────────────────────────────────
    output logic [31:0] tx_frame_cnt_o,
    output logic [47:0] tx_byte_cnt_o,
    output logic [31:0] tx_pause_cnt_o,

    // ── RX counter outputs ───────────────────────────────────────────────
    output logic [31:0] rx_frame_cnt_o,
    output logic [47:0] rx_byte_cnt_o,
    output logic [15:0] rx_runt_cnt_o,
    output logic [15:0] rx_jabber_cnt_o,
    output logic [15:0] rx_fcs_err_cnt_o,
    output logic [31:0] rx_pause_cnt_o,
    output logic [31:0] rx_good_cnt_o
);

    // ── Internal counters ────────────────────────────────────────────────
    logic [31:0] tx_frame_cnt;
    logic [47:0] tx_byte_cnt;
    logic [31:0] tx_pause_cnt;

    logic [31:0] rx_frame_cnt;
    logic [47:0] rx_byte_cnt;
    logic [15:0] rx_runt_cnt;
    logic [15:0] rx_jabber_cnt;
    logic [15:0] rx_fcs_err_cnt;
    logic [31:0] rx_pause_cnt;
    logic [31:0] rx_good_cnt;

    // ── Shadow registers (snapshot) ──────────────────────────────────────
    logic [31:0] tx_frame_cnt_shadow;
    logic [47:0] tx_byte_cnt_shadow;
    logic [31:0] tx_pause_cnt_shadow;

    logic [31:0] rx_frame_cnt_shadow;
    logic [47:0] rx_byte_cnt_shadow;
    logic [15:0] rx_runt_cnt_shadow;
    logic [15:0] rx_jabber_cnt_shadow;
    logic [15:0] rx_fcs_err_cnt_shadow;
    logic [31:0] rx_pause_cnt_shadow;
    logic [31:0] rx_good_cnt_shadow;

    // ── Output assignment ────────────────────────────────────────────────
    assign tx_frame_cnt_o = tx_frame_cnt_shadow;
    assign tx_byte_cnt_o  = tx_byte_cnt_shadow;
    assign tx_pause_cnt_o = tx_pause_cnt_shadow;

    assign rx_frame_cnt_o  = rx_frame_cnt_shadow;
    assign rx_byte_cnt_o   = rx_byte_cnt_shadow;
    assign rx_runt_cnt_o   = rx_runt_cnt_shadow;
    assign rx_jabber_cnt_o = rx_jabber_cnt_shadow;
    assign rx_fcs_err_cnt_o = rx_fcs_err_cnt_shadow;
    assign rx_pause_cnt_o  = rx_pause_cnt_shadow;
    assign rx_good_cnt_o   = rx_good_cnt_shadow;

    // ── Saturation helper: 48-bit adder with clamp ───────────────────────
    // Only increment if result ≤ max (no overflow)
    function automatic logic [47:0] sat_add48(
        input logic [47:0] current,
        input logic [15:0] delta
    );
        sat_add48 = current;
        if (current <= (48'hFFFFFFFFFFFF - {32'd0, delta}))
            sat_add48 = current + {32'd0, delta};
        else
            sat_add48 = 48'hFFFFFFFFFFFF;
    endfunction

    // ── Main sequential block ────────────────────────────────────────────
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // ── Reset all counters ───────────────────────────────────────
            tx_frame_cnt <= 32'h0;
            tx_byte_cnt  <= 48'h0;
            tx_pause_cnt <= 32'h0;

            rx_frame_cnt  <= 32'h0;
            rx_byte_cnt   <= 48'h0;
            rx_runt_cnt   <= 16'h0;
            rx_jabber_cnt <= 16'h0;
            rx_fcs_err_cnt <= 16'h0;
            rx_pause_cnt  <= 32'h0;
            rx_good_cnt   <= 32'h0;

            // ── Reset shadow registers ───────────────────────────────────
            tx_frame_cnt_shadow <= 32'h0;
            tx_byte_cnt_shadow  <= 48'h0;
            tx_pause_cnt_shadow <= 32'h0;

            rx_frame_cnt_shadow   <= 32'h0;
            rx_byte_cnt_shadow    <= 48'h0;
            rx_runt_cnt_shadow    <= 16'h0;
            rx_jabber_cnt_shadow  <= 16'h0;
            rx_fcs_err_cnt_shadow <= 16'h0;
            rx_pause_cnt_shadow   <= 32'h0;
            rx_good_cnt_shadow    <= 32'h0;

        end else begin

            // ── Snapshot: latch current counters to shadow ───────────────
            if (snapshot_i) begin
                tx_frame_cnt_shadow <= tx_frame_cnt;
                tx_byte_cnt_shadow  <= tx_byte_cnt;
                tx_pause_cnt_shadow <= tx_pause_cnt;

                rx_frame_cnt_shadow   <= rx_frame_cnt;
                rx_byte_cnt_shadow    <= rx_byte_cnt;
                rx_runt_cnt_shadow    <= rx_runt_cnt;
                rx_jabber_cnt_shadow  <= rx_jabber_cnt;
                rx_fcs_err_cnt_shadow <= rx_fcs_err_cnt;
                rx_pause_cnt_shadow   <= rx_pause_cnt;
                rx_good_cnt_shadow    <= rx_good_cnt;
            end

            // ── Clear: zero all counters and shadows ─────────────────────
            if (clear_i) begin
                tx_frame_cnt <= 32'h0;
                tx_byte_cnt  <= 48'h0;
                tx_pause_cnt <= 32'h0;

                rx_frame_cnt  <= 32'h0;
                rx_byte_cnt   <= 48'h0;
                rx_runt_cnt   <= 16'h0;
                rx_jabber_cnt <= 16'h0;
                rx_fcs_err_cnt <= 16'h0;
                rx_pause_cnt  <= 32'h0;
                rx_good_cnt   <= 32'h0;

                tx_frame_cnt_shadow <= 32'h0;
                tx_byte_cnt_shadow  <= 48'h0;
                tx_pause_cnt_shadow <= 32'h0;

                rx_frame_cnt_shadow   <= 32'h0;
                rx_byte_cnt_shadow    <= 48'h0;
                rx_runt_cnt_shadow    <= 16'h0;
                rx_jabber_cnt_shadow  <= 16'h0;
                rx_fcs_err_cnt_shadow <= 16'h0;
                rx_pause_cnt_shadow   <= 32'h0;
                rx_good_cnt_shadow    <= 32'h0;

            end else begin
                // ── TX statistics ────────────────────────────────────────
                if (tx_frame_event_i) begin
                    tx_frame_cnt <= (tx_frame_cnt == 32'hFFFFFFFF) ?
                                    32'hFFFFFFFF : tx_frame_cnt + 32'd1;
                    tx_byte_cnt  <= sat_add48(tx_byte_cnt, tx_byte_count_i);
                end

                if (tx_pause_event_i) begin
                    tx_pause_cnt <= (tx_pause_cnt == 32'hFFFFFFFF) ?
                                    32'hFFFFFFFF : tx_pause_cnt + 32'd1;
                end

                // ── RX statistics ────────────────────────────────────────
                if (rx_frame_event_i) begin
                    rx_frame_cnt <= (rx_frame_cnt == 32'hFFFFFFFF) ?
                                    32'hFFFFFFFF : rx_frame_cnt + 32'd1;
                    rx_byte_cnt  <= sat_add48(rx_byte_cnt, rx_byte_count_i);
                end

                if (rx_runt_event_i) begin
                    rx_runt_cnt <= (rx_runt_cnt == 16'hFFFF) ?
                                   16'hFFFF : rx_runt_cnt + 16'd1;
                end

                if (rx_jabber_event_i) begin
                    rx_jabber_cnt <= (rx_jabber_cnt == 16'hFFFF) ?
                                     16'hFFFF : rx_jabber_cnt + 16'd1;
                end

                if (rx_fcs_err_event_i) begin
                    rx_fcs_err_cnt <= (rx_fcs_err_cnt == 16'hFFFF) ?
                                      16'hFFFF : rx_fcs_err_cnt + 16'd1;
                end

                if (rx_pause_event_i) begin
                    rx_pause_cnt <= (rx_pause_cnt == 32'hFFFFFFFF) ?
                                    32'hFFFFFFFF : rx_pause_cnt + 32'd1;
                end

                if (rx_good_event_i) begin
                    rx_good_cnt <= (rx_good_cnt == 32'hFFFFFFFF) ?
                                   32'hFFFFFFFF : rx_good_cnt + 32'd1;
                end
            end
        end
    end

    // ══════════════════════════════════════════════════════════════════════
    // SVA — Formal assertions and coverage
    // ══════════════════════════════════════════════════════════════════════
`ifdef XSIM

    // ── Assert: snapshot and clear are mutually exclusive ────────────────
    snapshot_clear_mutex: assert property (
        @(posedge clk) !(snapshot_i && clear_i)
    ) else $error("[SVA] snapshot_i and clear_i asserted simultaneously");

    // ── Assert: TX frame_event single-cycle pulse ────────────────────────
    tx_frame_pulse: assert property (
        @(posedge clk) disable iff (!rst_n)
        tx_frame_event_i |=> !tx_frame_event_i
    ) else $error("[SVA] tx_frame_event_i not a single-cycle pulse");

    // ── Assert: TX pause_event single-cycle pulse ────────────────────────
    tx_pause_pulse: assert property (
        @(posedge clk) disable iff (!rst_n)
        tx_pause_event_i |=> !tx_pause_event_i
    ) else $error("[SVA] tx_pause_event_i not a single-cycle pulse");

    // ── Assert: After clear, TX counters are zero ────────────────────────
    clear_zeros_tx: assert property (
        @(posedge clk) disable iff (!rst_n)
        clear_i |=> (tx_frame_cnt == 32'h0 && tx_byte_cnt == 48'h0 && tx_pause_cnt == 32'h0)
    ) else $error("[SVA] TX counters not all zero after clear");

    // ── Assert: After clear, RX counters are zero ────────────────────────
    clear_zeros_rx: assert property (
        @(posedge clk) disable iff (!rst_n)
        clear_i |=> (rx_frame_cnt == 32'h0 && rx_runt_cnt == 16'h0 && rx_fcs_err_cnt == 16'h0)
    ) else $error("[SVA] RX counters not all zero after clear");

    // ── Cover: TX frame event ────────────────────────────────────────────
    cover_tx_frame: cover property (
        @(posedge clk) disable iff (!rst_n)
        tx_frame_event_i && !clear_i
    );

    // ── Cover: TX pause event ────────────────────────────────────────────
    cover_tx_pause: cover property (
        @(posedge clk) disable iff (!rst_n)
        tx_pause_event_i && !clear_i
    );

    // ── Cover: RX frame + good ──────────────────────────────────────────
    cover_rx_frame_good: cover property (
        @(posedge clk) disable iff (!rst_n)
        rx_frame_event_i && rx_good_event_i && !clear_i
    );

    // ── Cover: RX error types ────────────────────────────────────────────
    cover_rx_runt: cover property (
        @(posedge clk) disable iff (!rst_n)
        rx_runt_event_i && !clear_i
    );

    cover_rx_jabber: cover property (
        @(posedge clk) disable iff (!rst_n)
        rx_jabber_event_i && !clear_i
    );

    cover_rx_fcs_err: cover property (
        @(posedge clk) disable iff (!rst_n)
        rx_fcs_err_event_i && !clear_i
    );

    // ── Cover: Snapshot operation ────────────────────────────────────────
    cover_snapshot: cover property (
        @(posedge clk) disable iff (!rst_n)
        snapshot_i && !clear_i
    );

    // ── Cover: Clear operation ───────────────────────────────────────────
    cover_clear: cover property (
        @(posedge clk) disable iff (!rst_n)
        clear_i && !snapshot_i
    );

    // ── Cover: Concurrent TX + RX ────────────────────────────────────────
    cover_concurrent: cover property (
        @(posedge clk) disable iff (!rst_n)
        tx_frame_event_i && rx_frame_event_i && !clear_i
    );

`endif

endmodule
