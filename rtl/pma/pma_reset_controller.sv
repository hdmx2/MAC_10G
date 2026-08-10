//==============================================================================
// pma_reset_controller — GTY Reset Sequence Controller
// WBS-4-B.1  |  Phase 4 Batch 2  |  GREEN
//
// Detailed Design §9.1: 6-state FSM for GTYE4_CHANNEL reset sequencing
//   IDLE → WAIT_PLL → PMA_RST → PCS_RST → WAIT_SYNC → READY
//
// Features:
//   - Async reset assertion (rst_n=0 → IDLE, all outputs cleared)
//   - Sync reset de-assertion via FSM transition
//   - PMA_RST minimum pulse width enforcement (PMA_RST_PULSE_CYCLES)
//   - WAIT_SYNC timeout → fallback to WAIT_PLL
//   - READY → IDLE on PLL or block_lock loss
//==============================================================================
`timescale 1ns / 1ps

module pma_reset_controller #(
    parameter PLL_TIMEOUT_CYCLES      = 200,
    parameter PMA_RST_PULSE_CYCLES    = 32,
    parameter SYNC_TIMEOUT_CYCLES     = 200
) (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        gt_pll_locked,
    input  logic        tx_resetdone,
    input  logic        rx_resetdone,
    input  logic        tx_userrdy_done,
    input  logic        rx_userrdy_done,
    input  logic        block_lock,

    output logic        tx_reset,
    output logic        rx_reset,
    output logic        tx_userrdy,
    output logic        rx_userrdy,
    output logic        pcs_ready
);

    //--------------------------------------------------------------------------
    // FSM State Encoding
    //--------------------------------------------------------------------------
    typedef enum logic [2:0] {
        IDLE       = 3'd0,
        WAIT_PLL   = 3'd1,
        PMA_RST    = 3'd2,
        PCS_RST    = 3'd3,
        WAIT_SYNC  = 3'd4,
        READY      = 3'd5
    } state_t;

    state_t state, next_state;

    //--------------------------------------------------------------------------
    // Timer registers
    //--------------------------------------------------------------------------
    logic [15:0] pll_timeout_cnt;
    logic [15:0] pma_rst_cnt;
    logic [15:0] sync_timeout_cnt;

    //--------------------------------------------------------------------------
    // FSM sequential block — state register + timers
    //--------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= IDLE;
            pll_timeout_cnt <= '0;
            pma_rst_cnt     <= '0;
            sync_timeout_cnt <= '0;
        end else begin
            state <= next_state;

            // Timer management
            case (next_state)
                WAIT_PLL: begin
                    pll_timeout_cnt <= pll_timeout_cnt + 1'b1;
                    pma_rst_cnt     <= '0;
                    sync_timeout_cnt <= '0;
                end
                PMA_RST: begin
                    pll_timeout_cnt <= '0;
                    pma_rst_cnt     <= pma_rst_cnt + 1'b1;
                    sync_timeout_cnt <= '0;
                end
                WAIT_SYNC: begin
                    pll_timeout_cnt <= '0;
                    pma_rst_cnt     <= '0;
                    sync_timeout_cnt <= sync_timeout_cnt + 1'b1;
                end
                PCS_RST: begin
                    pll_timeout_cnt <= '0;
                    pma_rst_cnt     <= '0;
                    sync_timeout_cnt <= '0;
                end
                READY: begin
                    pll_timeout_cnt <= '0;
                    pma_rst_cnt     <= '0;
                    sync_timeout_cnt <= '0;
                end
                default: begin
                    pll_timeout_cnt <= '0;
                    pma_rst_cnt     <= '0;
                    sync_timeout_cnt <= '0;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // FSM combinational block — next-state logic
    //--------------------------------------------------------------------------
    always_comb begin
        next_state = state;

        case (state)
            IDLE: begin
                next_state = WAIT_PLL;
            end

            WAIT_PLL: begin
                if (gt_pll_locked)
                    next_state = PMA_RST;
                // else: stay in WAIT_PLL regardless of timeout
            end

            PMA_RST: begin
                if (pma_rst_cnt >= PMA_RST_PULSE_CYCLES &&
                    tx_resetdone && rx_resetdone)
                    next_state = PCS_RST;
            end

            PCS_RST: begin
                if (tx_userrdy_done && rx_userrdy_done)
                    next_state = WAIT_SYNC;
            end

            WAIT_SYNC: begin
                if (block_lock)
                    next_state = READY;
                else if (sync_timeout_cnt >= SYNC_TIMEOUT_CYCLES - 1)
                    next_state = WAIT_PLL;  // fallback on timeout
            end

            READY: begin
                if (!gt_pll_locked || !block_lock)
                    next_state = WAIT_PLL;  // fallback on link loss
            end

            default: begin
                next_state = IDLE;
            end
        endcase
    end

    //--------------------------------------------------------------------------
    // Output logic — registered to avoid glitches
    //--------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_reset   <= 1'b0;
            rx_reset   <= 1'b0;
            tx_userrdy <= 1'b0;
            rx_userrdy <= 1'b0;
            pcs_ready  <= 1'b0;
        end else begin
            case (next_state)
                PMA_RST: begin
                    tx_reset   <= 1'b1;
                    rx_reset   <= 1'b1;
                    tx_userrdy <= 1'b0;
                    rx_userrdy <= 1'b0;
                    pcs_ready  <= 1'b0;
                end
                PCS_RST,
                WAIT_SYNC: begin
                    tx_reset   <= 1'b0;
                    rx_reset   <= 1'b0;
                    tx_userrdy <= 1'b1;
                    rx_userrdy <= 1'b1;
                    pcs_ready  <= 1'b0;
                end
                READY: begin
                    tx_reset   <= 1'b0;
                    rx_reset   <= 1'b0;
                    tx_userrdy <= 1'b1;
                    rx_userrdy <= 1'b1;
                    pcs_ready  <= 1'b1;
                end
                default: begin
                    tx_reset   <= 1'b0;
                    rx_reset   <= 1'b0;
                    tx_userrdy <= 1'b0;
                    rx_userrdy <= 1'b0;
                    pcs_ready  <= 1'b0;
                end
            endcase
        end
    end

endmodule
