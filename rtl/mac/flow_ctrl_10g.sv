`timescale 1ns / 1ps
//=============================================================================
// flow_ctrl_10g.sv 鈥?IEEE 802.3x PAUSE Flow Control
// WBS-2.6 | Phase 2 | TDD REFACTOR 鈥?SVA assertions + polish
//
// Specification:
//   - Receives PAUSE requests from rx_engine (rx_pause_req_i pulse + quanta)
//   - Controls tx_engine via tx_pause_apply_o
//   - Timer: pause_quanta 脳 512 bit-times (= quanta 脳 8 cycles @ 64-bit path)
//   - New PAUSE frame can override current timer per IEEE 802.3 搂31 Annex 31B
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

    // 鈹€鈹€ Local parameters 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    localparam QUANTA_CYCLES = 8;                               // 512 bit-time / 64-bit
    localparam CYCLE_CNT_W   = 20;                              // 16-bit quanta + 3-bit shift

    // 鈹€鈹€ Internal signals 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic [CYCLE_CNT_W-1:0]  cycle_cnt;                         // remaining cycles
    logic                    load_timer;                        // load new quanta

    // 鈹€鈹€ PAUSE timer 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    // On rx_pause_req_i pulse: load cycle_cnt = rx_pause_quanta_i 脳 8.
    // Skip load if quanta == 0 (IEEE 802.3: zero-quanta PAUSE cancels).
    // New PAUSE override per IEEE 802.3 搂31 Annex 31B.

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_cnt <= {CYCLE_CNT_W{1'b0}};
        end else begin
            if (rx_pause_req_i && rx_pause_quanta_i != 16'h0) begin
                // Load new quanta: quanta 脳 8 = quanta << 3
                cycle_cnt <= {rx_pause_quanta_i, 3'b000};
            end else if (rx_pause_req_i && rx_pause_quanta_i == 16'h0) begin
                // Zero-quanta PAUSE: cancel timer
                cycle_cnt <= {CYCLE_CNT_W{1'b0}};
            end else if (cycle_cnt > 0) begin
                cycle_cnt <= cycle_cnt - 1'b1;
            end
        end
    end

    // 鈹€鈹€ Output logic 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_pause_apply_o    <= 1'b0;
            pause_timer_active_o <= 1'b0;
        end else begin
            if (rx_pause_req_i && rx_pause_quanta_i != 16'h0) begin
                // Non-zero PAUSE 鈫?assert
                tx_pause_apply_o    <= 1'b1;
                pause_timer_active_o <= 1'b1;
            end else if (rx_pause_req_i && rx_pause_quanta_i == 16'h0) begin
                // Zero-quanta PAUSE 鈫?cancel
                tx_pause_apply_o    <= 1'b0;
                pause_timer_active_o <= 1'b0;
            end else if (cycle_cnt == 1) begin
                // About to hit zero 鈫?deassert next cycle
                tx_pause_apply_o    <= 1'b0;
                pause_timer_active_o <= 1'b0;
            end
            // else: hold current state
        end
    end

    // =====================================================================
    //  SVA Assertions
    // =====================================================================

    `ifdef XSIM
    // pause_timer_active_o must track tx_pause_apply_o exactly
    assert_pause_active_consist: assert property (@(posedge clk) disable iff (!rst_n)
        pause_timer_active_o == tx_pause_apply_o)
    else $error("[SVA] pause_timer_active_o (%b) != tx_pause_apply_o (%b) at %t",
                pause_timer_active_o, tx_pause_apply_o, $time);

    // cycle_cnt is bounded: never exceeds max 65535 脳 8 = 524280
    assert_cycle_cnt_bound: assert property (@(posedge clk) disable iff (!rst_n)
        cycle_cnt <= 21'd524280)
    else $error("[SVA] cycle_cnt=%0d exceeds max 524280 at %t", cycle_cnt, $time);

    // Zero-quanta PAUSE: if rx_pause_req_i && quanta==0,
    //   then next cycle tx_pause_apply_o == 0
    assert_zero_quanta: assert property (@(posedge clk) disable iff (!rst_n)
        (rx_pause_req_i && rx_pause_quanta_i == 16'h0) |=>
        (tx_pause_apply_o == 1'b0 && pause_timer_active_o == 1'b0))
    else $error("[SVA] zero-quanta PAUSE did not clear outputs at %t", $time);

    // PAUSE pulse: rx_pause_req_i must be a single-cycle pulse
    assert_pause_pulse: assert property (@(posedge clk) disable iff (!rst_n)
        rx_pause_req_i |=> !rx_pause_req_i)
    else $error("[SVA] rx_pause_req_i asserted for consecutive cycles at %t", $time);

    // Cover points
    cover_pause_trigger:  cover property (@(posedge clk) rx_pause_req_i && rx_pause_quanta_i > 0);
    cover_pause_expire:   cover property (@(posedge clk) tx_pause_apply_o ##1 !tx_pause_apply_o);
    cover_pause_override: cover property (@(posedge clk) pause_timer_active_o && rx_pause_req_i);
    cover_zero_quanta:    cover property (@(posedge clk) rx_pause_req_i && rx_pause_quanta_i == 16'h0);
    `endif

endmodule
