//=============================================================================
// flow_ctrl_10g.sv — IEEE 802.3x PAUSE Flow Control (RX-side timer)
// WBS-2.6 | Phase 2 | TDD RED — stub (all outputs tied to 0)
//
// Specification:
//   - Receives PAUSE frame decode from rx_engine (rx_pause_req_i pulse)
//   - Loads pause_quanta and starts 512-bit-time counter
//   - Asserts tx_pause_apply_o to halt tx_engine during pause interval
//   - New PAUSE frame overrides current timer (IEEE 802.3 §31 Annex 31B)
//
// Timing at 156.25MHz XGMII (64-bit data path):
//   1 quanta = 512 bit-times = 8 clock cycles
//
// Ports:
//   clk, rst_n
//   rx_pause_req_i[15:0] pause_quanta_i     — from rx_engine PAUSE parser
//   tx_pause_apply_o                        — to tx_engine: stop TX
//   pause_timer_active_o                    — status: timer running
//=============================================================================

`timescale 1ns / 1ps

module flow_ctrl_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        rx_pause_req_i,
    input  logic [15:0] rx_pause_quanta_i,
    output logic        tx_pause_apply_o,
    output logic        pause_timer_active_o
);

    // RED stub — all outputs zero
    assign tx_pause_apply_o     = 1'b0;
    assign pause_timer_active_o = 1'b0;

endmodule
