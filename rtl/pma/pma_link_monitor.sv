//=============================================================================
// WBS-4-B.4 pma_link_monitor — PMA Link Status Monitor (RED — stub)
// Phase 4 Batch 2 | TDD RED
// DD §9.4: link_up/down detection, BER error count, lock loss statistics
// RED stub: ports declared, all outputs tied to 0
//=============================================================================

`timescale 1ns/1ps

module pma_link_monitor #(
    parameter int LINK_STABLE_CYCLES = 256,
    parameter int LINK_DOWN_CYCLES  = 64
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        pll_locked_i,
    input  logic        block_lock_i,
    input  logic        hi_ber_i,
    input  logic        rx_valid_i,
    output logic        link_up_o,
    output logic        link_down_pulse_o,
    output logic [31:0] ber_err_cnt_o,
    output logic [15:0] lock_loss_cnt_o
);

    // RED stub: all outputs tied to 0
    assign link_up_o         = 1'b0;
    assign link_down_pulse_o = 1'b0;
    assign ber_err_cnt_o     = 32'h0;
    assign lock_loss_cnt_o   = 16'h0;

endmodule : pma_link_monitor
