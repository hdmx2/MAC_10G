//=============================================================================
// flow_ctrl_10g.sv — IEEE 802.3x PAUSE Flow Control
// WBS-2.6 | Phase 2 | TDD GREEN — full implementation
//
// Specification:
//   - Receives PAUSE requests from rx_engine (rx_pause_req_i pulse + quanta)
//   - Controls tx_engine via tx_pause_apply_o
//   - Timer: pause_quanta × 512 bit-times (= quanta × 8 cycles @ 64-bit path)
//   - New PAUSE frame can override current timer per IEEE 802.3 §31 Annex 31B
//
// Key parameters:
//   QUANTA_CYCLES = 8   (512 bit-time / 64-bit XGMII path)
//   CLK = 156.25 MHz    (6.4 ns period)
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

    // ── Local parameters ─────────────────────────────────────────────────
    localparam QUANTA_CYCLES = 8;                               // 512 bit-time / 64-bit
    localparam CYCLE_CNT_W   = 20;                              // 16-bit quanta + 3-bit shift

    // ── Internal signals ─────────────────────────────────────────────────
    logic [CYCLE_CNT_W-1:0]  cycle_cnt;                         // remaining cycles
    logic                    load_timer;                        // load new quanta

    // ── PAUSE timer ─────────────────────────────────────────────────────
    // On rx_pause_req_i pulse: load cycle_cnt = rx_pause_quanta_i × 8.
    // Skip load if quanta == 0 (IEEE 802.3: zero-quanta PAUSE cancels).
    // New PAUSE override per IEEE 802.3 §31 Annex 31B.

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_cnt <= {CYCLE_CNT_W{1'b0}};
        end else begin
            if (rx_pause_req_i && rx_pause_quanta_i != 16'h0) begin
                // Load new quanta: quanta × 8 = quanta << 3
                cycle_cnt <= {rx_pause_quanta_i, 3'b000};
            end else if (rx_pause_req_i && rx_pause_quanta_i == 16'h0) begin
                // Zero-quanta PAUSE: cancel timer
                cycle_cnt <= {CYCLE_CNT_W{1'b0}};
            end else if (cycle_cnt > 0) begin
                cycle_cnt <= cycle_cnt - 1'b1;
            end
        end
    end

    // ── Output logic ─────────────────────────────────────────────────────
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_pause_apply_o    <= 1'b0;
            pause_timer_active_o <= 1'b0;
        end else begin
            if (rx_pause_req_i && rx_pause_quanta_i != 16'h0) begin
                // Non-zero PAUSE → assert
                tx_pause_apply_o    <= 1'b1;
                pause_timer_active_o <= 1'b1;
            end else if (rx_pause_req_i && rx_pause_quanta_i == 16'h0) begin
                // Zero-quanta PAUSE → cancel
                tx_pause_apply_o    <= 1'b0;
                pause_timer_active_o <= 1'b0;
            end else if (cycle_cnt == 1) begin
                // About to hit zero → deassert next cycle
                tx_pause_apply_o    <= 1'b0;
                pause_timer_active_o <= 1'b0;
            end
            // else: hold current state
        end
    end

endmodule
