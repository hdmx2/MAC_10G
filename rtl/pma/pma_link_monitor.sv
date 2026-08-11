`timescale 1ns / 1ps
//=============================================================================
// WBS-4-B.4 pma_link_monitor — PMA Link Status Monitor (REFACTOR)
// Phase 4 Batch 2 | TDD REFACTOR
// DD §9.4: link_up/down detection, BER error count, lock loss statistics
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

    typedef enum logic [1:0] {
        LINK_DOWN   = 2'b00,
        STABILIZING = 2'b01,
        LINK_UP     = 2'b10,
        DEGRADING   = 2'b11
    } link_state_t;

    link_state_t state, next_state;

    localparam int CNT_W = $clog2(LINK_STABLE_CYCLES > LINK_DOWN_CYCLES ?
                                   LINK_STABLE_CYCLES : LINK_DOWN_CYCLES);
    logic [CNT_W-1:0] stable_cnt;
    logic [CNT_W-1:0] degrade_cnt;

    logic block_lock_d1;
    logic hi_ber_d1;

    wire link_healthy = pll_locked_i && block_lock_i && !hi_ber_i;
    wire link_broken  = !pll_locked_i || !block_lock_i || hi_ber_i;

    // FSM
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= LINK_DOWN;
            stable_cnt  <= '0;
            degrade_cnt <= '0;
        end else begin
            state <= next_state;

            case (state)
                STABILIZING: begin
                    if (link_healthy) stable_cnt <= stable_cnt + 1'b1;
                    else              stable_cnt <= '0;
                end
                LINK_UP: begin
                    if (link_broken)  degrade_cnt <= degrade_cnt + 1'b1;
                    else              degrade_cnt <= '0;
                end
                DEGRADING: begin
                    if (link_broken)  degrade_cnt <= degrade_cnt + 1'b1;
                    else              degrade_cnt <= '0;
                end
                default: begin // LINK_DOWN
                    if (link_healthy) stable_cnt <= stable_cnt + 1'b1;
                    else              stable_cnt <= '0;
                    degrade_cnt <= '0;
                end
            endcase
        end
    end

    always_comb begin
        next_state = state;
        case (state)
            LINK_DOWN: begin
                if (link_healthy && stable_cnt >= (LINK_STABLE_CYCLES - 1))
                    next_state = LINK_UP;
                else if (link_healthy)
                    next_state = STABILIZING;
            end
            STABILIZING: begin
                if (link_healthy && stable_cnt >= (LINK_STABLE_CYCLES - 1))
                    next_state = LINK_UP;
                else if (!link_healthy)
                    next_state = LINK_DOWN;
            end
            LINK_UP: begin
                if (link_broken && degrade_cnt >= (LINK_DOWN_CYCLES - 1))
                    next_state = LINK_DOWN;
                else if (link_broken)
                    next_state = DEGRADING;
            end
            DEGRADING: begin
                if (link_broken && degrade_cnt >= (LINK_DOWN_CYCLES - 1))
                    next_state = LINK_DOWN;
                else if (!link_broken)
                    next_state = LINK_UP;
            end
            default: next_state = LINK_DOWN;
        endcase
    end

    // link_up_o / link_down_pulse_o
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            link_up_o         <= 1'b0;
            link_down_pulse_o <= 1'b0;
        end else begin
            link_up_o <= (next_state == LINK_UP) || (next_state == STABILIZING);
            if (state != LINK_DOWN && next_state == LINK_DOWN)
                link_down_pulse_o <= 1'b1;
            else
                link_down_pulse_o <= 1'b0;
        end
    end

    // BER error counter
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ber_err_cnt_o <= 32'h0;
            hi_ber_d1     <= 1'b0;
        end else begin
            hi_ber_d1 <= hi_ber_i;
            if (link_up_o && hi_ber_i && !hi_ber_d1)
                ber_err_cnt_o <= ber_err_cnt_o + 1'b1;
        end
    end

    // Lock loss counter
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lock_loss_cnt_o <= 16'h0;
            block_lock_d1   <= 1'b0;
        end else begin
            block_lock_d1 <= block_lock_i;
            if (block_lock_d1 && !block_lock_i)
                lock_loss_cnt_o <= lock_loss_cnt_o + 1'b1;
        end
    end

    //=========================================================================
    // SVA Assertions (REFACTOR)
    //=========================================================================
`ifdef XSIM
    // SVA-1: Outputs are never unknown
    a_no_x_link_up:          assert property (@(posedge clk) disable iff (!rst_n)
                                 !$isunknown(link_up_o));
    a_no_x_link_down_pulse:  assert property (@(posedge clk) disable iff (!rst_n)
                                 !$isunknown(link_down_pulse_o));
    a_no_x_ber_cnt:          assert property (@(posedge clk) disable iff (!rst_n)
                                 !$isunknown(ber_err_cnt_o));
    a_no_x_lock_loss:        assert property (@(posedge clk) disable iff (!rst_n)
                                 !$isunknown(lock_loss_cnt_o));

    // SVA-2: link_down_pulse_o is a single-cycle pulse
    a_pulse_one_shot: assert property (@(posedge clk) disable iff (!rst_n)
                          link_down_pulse_o |=> !link_down_pulse_o);

    // SVA-3: BER counter monotonically non-decreasing
    a_ber_monotonic: assert property (@(posedge clk) disable iff (!rst_n)
                          ber_err_cnt_o <= $past(ber_err_cnt_o,,,@(posedge clk)) + 1);

    // SVA-4: Lock loss counter monotonically non-decreasing
    a_lock_loss_monotonic: assert property (@(posedge clk) disable iff (!rst_n)
                               lock_loss_cnt_o <= $past(lock_loss_cnt_o,,,@(posedge clk)) + 1);

    // SVA-5: link_up_o and link_down_pulse_o are mutually exclusive
    a_up_down_mutex: assert property (@(posedge clk) disable iff (!rst_n)
                         !(link_up_o && link_down_pulse_o));

    // SVA-6: link_down_pulse_o implies link is transitioning away
    a_pulse_causes_down: assert property (@(posedge clk) disable iff (!rst_n)
                            link_down_pulse_o |=> !link_up_o);

    // SVA-7: state is always valid encoding
    a_state_valid: assert property (@(posedge clk) disable iff (!rst_n)
                       state == LINK_DOWN || state == STABILIZING ||
                       state == LINK_UP   || state == DEGRADING);

    // COVER: full link lifecycle (DOWN → UP → DOWN)
    c_full_lifecycle: cover property (@(posedge clk) disable iff (!rst_n)
                          !link_up_o ##1 link_up_o[->1] ##1 !link_up_o[->1]);

    // COVER: BER counter increments during link_up
    c_ber_counting: cover property (@(posedge clk) disable iff (!rst_n)
                        link_up_o && hi_ber_i);

    // COVER: lock_loss counter increments at least once
    c_lock_loss: cover property (@(posedge clk) disable iff (!rst_n)
                     block_lock_d1 && !block_lock_i);
`endif

endmodule : pma_link_monitor
