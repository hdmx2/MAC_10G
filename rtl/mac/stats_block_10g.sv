//=============================================================================
// stats_block_10g.sv — MAC Statistics Counters (TX + RX bidirectional)
// WBS-2.7 | Phase 2 | TDD RED — stub (all outputs zero)
//
// Specification:
//   TX stats: frame_cnt[31:0], byte_cnt[47:0], pause_cnt[31:0]
//   RX stats: frame_cnt[31:0], byte_cnt[47:0], runt_cnt[15:0], jabber_cnt[15:0],
//             fcs_err_cnt[15:0], pause_cnt[31:0], good_cnt[31:0]
//   Control:  snapshot_i latches current values to shadow registers
//             clear_i zeros all counters
//   Protection: counter saturation (no wrap-around)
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

    // ── Stub: all outputs zero ──────────────────────────────────────────
    assign tx_frame_cnt_o = 32'h0;
    assign tx_byte_cnt_o  = 48'h0;
    assign tx_pause_cnt_o = 32'h0;

    assign rx_frame_cnt_o  = 32'h0;
    assign rx_byte_cnt_o   = 48'h0;
    assign rx_runt_cnt_o   = 16'h0;
    assign rx_jabber_cnt_o = 16'h0;
    assign rx_fcs_err_cnt_o = 16'h0;
    assign rx_pause_cnt_o  = 32'h0;
    assign rx_good_cnt_o   = 32'h0;

endmodule
