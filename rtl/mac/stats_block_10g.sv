`timescale 1ns / 1ps
//=============================================================================
// stats_block_10g.sv 鈥?MAC Statistics Counters (TX + RX bidirectional)
// WBS-2.7 | Phase 2 | TDD GREEN 鈥?full implementation
//
// Specification:
//   TX stats: frame_cnt[31:0], byte_cnt[47:0], pause_cnt[31:0]
//   RX stats: frame_cnt[31:0], byte_cnt[47:0], runt_cnt[15:0], jabber_cnt[15:0],
//             fcs_err_cnt[15:0], pause_cnt[31:0], good_cnt[31:0]
//   Control:  snapshot_i latches current values to shadow registers
//             clear_i zeros all counters
//   Protection: counter saturation (no wrap-around) 鈥?when counter is at max,
//             further increments are suppressed.
//=============================================================================

`timescale 1ns / 1ps

module stats_block_10g (
    input  logic        clk,
    input  logic        rst_n,

    // 鈹€鈹€ Control 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic        snapshot_i,
    input  logic        clear_i,

    // 鈹€鈹€ TX event inputs 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic        tx_frame_event_i,
    input  logic [15:0] tx_byte_count_i,
    input  logic        tx_pause_event_i,

    // 鈹€鈹€ RX event inputs 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic        rx_frame_event_i,
    input  logic [15:0] rx_byte_count_i,
    input  logic        rx_runt_event_i,
    input  logic        rx_jabber_event_i,
    input  logic        rx_fcs_err_event_i,
    input  logic        rx_pause_event_i,
    input  logic        rx_good_event_i,

    // 鈹€鈹€ TX counter outputs 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    output logic [31:0] tx_frame_cnt_o,
    output logic [47:0] tx_byte_cnt_o,
    output logic [31:0] tx_pause_cnt_o,

    // 鈹€鈹€ RX counter outputs 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    output logic [31:0] rx_frame_cnt_o,
    output logic [47:0] rx_byte_cnt_o,
    output logic [15:0] rx_runt_cnt_o,
    output logic [15:0] rx_jabber_cnt_o,
    output logic [15:0] rx_fcs_err_cnt_o,
    output logic [31:0] rx_pause_cnt_o,
    output logic [31:0] rx_good_cnt_o
);

    // 鈹€鈹€ Internal counters 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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

    // 鈹€鈹€ Shadow registers (snapshot) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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

    // 鈹€鈹€ Output assignment 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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

    // 鈹€鈹€ Saturation helper: 48-bit adder with clamp 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    // Only increment if result 鈮?max (no overflow)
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

    // 鈹€鈹€ Main sequential block 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 鈹€鈹€ Reset all counters 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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

            // 鈹€鈹€ Reset shadow registers 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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

            // 鈹€鈹€ Snapshot: latch current counters to shadow 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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
                $display("[STATS-SNAP] %0t: snapshot rx_pause=%0d rx_pause_shadow=%0d",
                         $time, rx_pause_cnt, rx_pause_cnt_shadow);
            end

            // 鈹€鈹€ Clear: zero all counters and shadows 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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
                // 鈹€鈹€ TX statistics 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
                if (tx_frame_event_i) begin
                    tx_frame_cnt <= (tx_frame_cnt == 32'hFFFFFFFF) ?
                                    32'hFFFFFFFF : tx_frame_cnt + 32'd1;
                    tx_byte_cnt  <= sat_add48(tx_byte_cnt, tx_byte_count_i);
                end

                if (tx_pause_event_i) begin
                    tx_pause_cnt <= (tx_pause_cnt == 32'hFFFFFFFF) ?
                                    32'hFFFFFFFF : tx_pause_cnt + 32'd1;
                end

                // 鈹€鈹€ RX statistics 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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
                    $display("[STATS-DBG] %0t: rx_pause_event_i=1 rx_pause_cnt=%0d→%0d clear=%0b snap=%0b",
                             $time, rx_pause_cnt, rx_pause_cnt + 32'd1, clear_i, snapshot_i);
                end

                if (rx_good_event_i) begin
                    rx_good_cnt <= (rx_good_cnt == 32'hFFFFFFFF) ?
                                   32'hFFFFFFFF : rx_good_cnt + 32'd1;
                end
            end
        end
    end

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // SVA 鈥?Formal assertions and coverage
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
`ifdef XSIM

    // 鈹€鈹€ Assert: snapshot and clear are mutually exclusive 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    snapshot_clear_mutex: assert property (
        @(posedge clk) !(snapshot_i && clear_i)
    ) else $error("[SVA] snapshot_i and clear_i asserted simultaneously");

    // 鈹€鈹€ Assert: TX frame_event single-cycle pulse 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    tx_frame_pulse: assert property (
        @(posedge clk) disable iff (!rst_n)
        tx_frame_event_i |=> !tx_frame_event_i
    ) else $error("[SVA] tx_frame_event_i not a single-cycle pulse");

    // 鈹€鈹€ Assert: TX pause_event single-cycle pulse 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    tx_pause_pulse: assert property (
        @(posedge clk) disable iff (!rst_n)
        tx_pause_event_i |=> !tx_pause_event_i
    ) else $error("[SVA] tx_pause_event_i not a single-cycle pulse");

    // 鈹€鈹€ Assert: After clear, TX counters are zero 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    clear_zeros_tx: assert property (
        @(posedge clk) disable iff (!rst_n)
        clear_i |=> (tx_frame_cnt == 32'h0 && tx_byte_cnt == 48'h0 && tx_pause_cnt == 32'h0)
    ) else $error("[SVA] TX counters not all zero after clear: tx_frame=%0d tx_byte=%0d tx_pause=%0d",
                   tx_frame_cnt, tx_byte_cnt, tx_pause_cnt);

    // 鈹€鈹€ Assert: After clear, RX counters are zero 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    clear_zeros_rx: assert property (
        @(posedge clk) disable iff (!rst_n)
        clear_i |=> (rx_frame_cnt == 32'h0 && rx_runt_cnt == 16'h0 && rx_fcs_err_cnt == 16'h0)
    ) else $error("[SVA] RX counters not all zero after clear");

    // 鈹€鈹€ Cover: TX frame event 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    cover_tx_frame: cover property (
        @(posedge clk) disable iff (!rst_n)
        tx_frame_event_i && !clear_i
    );

    // 鈹€鈹€ Cover: TX pause event 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    cover_tx_pause: cover property (
        @(posedge clk) disable iff (!rst_n)
        tx_pause_event_i && !clear_i
    );

    // 鈹€鈹€ Cover: RX frame + good 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    cover_rx_frame_good: cover property (
        @(posedge clk) disable iff (!rst_n)
        rx_frame_event_i && rx_good_event_i && !clear_i
    );

    // 鈹€鈹€ Cover: RX error types 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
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

    // 鈹€鈹€ Cover: Snapshot operation 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    cover_snapshot: cover property (
        @(posedge clk) disable iff (!rst_n)
        snapshot_i && !clear_i
    );

    // 鈹€鈹€ Cover: Clear operation 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    cover_clear: cover property (
        @(posedge clk) disable iff (!rst_n)
        clear_i && !snapshot_i
    );

    // 鈹€鈹€ Cover: Concurrent TX + RX 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    cover_concurrent: cover property (
        @(posedge clk) disable iff (!rst_n)
        tx_frame_event_i && rx_frame_event_i && !clear_i
    );

`endif

endmodule
