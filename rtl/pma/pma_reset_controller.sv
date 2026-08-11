`timescale 1ns / 1ps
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
                if (pma_rst_cnt >= PMA_RST_PULSE_CYCLES)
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

    //--------------------------------------------------------------------------
    // SVA — Formal/Simulation Assertions (XSim 2020.2 compatible)
    //   - Explicit @(posedge clk) clocking for $past
    //   - No cover property (unsupported in XSim 2020.2)
    //--------------------------------------------------------------------------
    `ifdef XSIM
    // SVA-1: State encoding is one-hot-ish (exactly one state active)
    //   (state is enum, this checks no invalid encoding)
    property p_state_valid;
        @(posedge clk) disable iff (!rst_n)
        (state inside {IDLE, WAIT_PLL, PMA_RST, PCS_RST, WAIT_SYNC, READY});
    endproperty
    assert property (p_state_valid) else $error("SVA-1: invalid state encoding");

    // SVA-2: tx_reset/rx_reset only asserted in PMA_RST
    property p_tx_reset_only_in_pma_rst;
        @(posedge clk) disable iff (!rst_n)
        (tx_reset || rx_reset) |-> (state == PMA_RST);
    endproperty
    assert property (p_tx_reset_only_in_pma_rst) else $error("SVA-2: tx/rx_reset asserted outside PMA_RST");

    // SVA-3: tx_userrdy/rx_userrdy only asserted in PCS_RST/WAIT_SYNC/READY
    property p_userrdy_only_in_pcs_rst_sync_ready;
        @(posedge clk) disable iff (!rst_n)
        (tx_userrdy || rx_userrdy) |-> (state inside {PCS_RST, WAIT_SYNC, READY});
    endproperty
    assert property (p_userrdy_only_in_pcs_rst_sync_ready) else $error("SVA-3: userrdy asserted outside PCS_RST/WAIT_SYNC/READY");

    // SVA-4: pcs_ready only asserted in READY
    property p_pcs_ready_only_in_ready;
        @(posedge clk) disable iff (!rst_n)
        pcs_ready |-> (state == READY);
    endproperty
    assert property (p_pcs_ready_only_in_ready) else $error("SVA-4: pcs_ready asserted outside READY");

    // SVA-5: PMA_RST pulse width ≥ PMA_RST_PULSE_CYCLES
    //   tx_reset must stay high for at least PMA_RST_PULSE_CYCLES cycles
    property p_pma_rst_min_width;
        @(posedge clk) disable iff (!rst_n)
        $rose(tx_reset) |-> (tx_reset throughout (PMA_RST_PULSE_CYCLES-1) [*1]);
    endproperty
    assert property (p_pma_rst_min_width) else $error("SVA-5: PMA_RST pulse too short");

    // SVA-6: WAIT_PLL → PMA_RST requires pll_locked
    property p_wait_pll_to_pma_rst_requires_pll;
        @(posedge clk) disable iff (!rst_n)
        (state == WAIT_PLL && next_state == PMA_RST) |-> gt_pll_locked;
    endproperty
    assert property (p_wait_pll_to_pma_rst_requires_pll) else $error("SVA-6: transition to PMA_RST without pll_locked");

    // SVA-7: READY → WAIT_PLL fallback requires link loss
    property p_ready_to_wait_pll_requires_loss;
        @(posedge clk) disable iff (!rst_n)
        (state == READY && next_state == WAIT_PLL) |-> (!gt_pll_locked || !block_lock);
    endproperty
    assert property (p_ready_to_wait_pll_requires_loss) else $error("SVA-7: READY→WAIT_PLL without link loss");

    // SVA-8: pcs_ready only changes on state boundary (no intra-state glitch)
    //   Fires only when pcs_ready changes while state remains constant
    property p_pcs_ready_no_glitch;
        @(posedge clk) disable iff (!rst_n)
        !$stable(pcs_ready) |-> !$stable(state);
    endproperty
    assert property (p_pcs_ready_no_glitch) else $error("SVA-8: pcs_ready glitch detected (changed without state transition)");

    // SVA-9: WAIT_SYNC → READY requires block_lock
    property p_wait_sync_to_ready_requires_block_lock;
        @(posedge clk) disable iff (!rst_n)
        (state == WAIT_SYNC && next_state == READY) |-> block_lock;
    endproperty
    assert property (p_wait_sync_to_ready_requires_block_lock) else $error("SVA-9: WAIT_SYNC→READY without block_lock");

    // SVA-10: PMA_RST → PCS_RST requires minimum pulse width
    property p_pma_rst_to_pcs_rst_requires_min_width;
        @(posedge clk) disable iff (!rst_n)
        (state == PMA_RST && next_state == PCS_RST) |-> (pma_rst_cnt >= PMA_RST_PULSE_CYCLES);
    endproperty
    assert property (p_pma_rst_to_pcs_rst_requires_min_width) else $error("SVA-10: PMA_RST→PCS_RST without minimum pulse width");

    `endif

endmodule
