//=============================================================================
// WBS-4-B.4 pma_link_monitor — PMA Link Status Monitor (GREEN)
// Phase 4 Batch 2 | TDD GREEN — Full Implementation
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

endmodule : pma_link_monitor
