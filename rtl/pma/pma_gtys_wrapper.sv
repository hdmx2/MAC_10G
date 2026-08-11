//==============================================================================
// pma_gtys_wrapper — GTYE4_CHANNEL Wrapper (GREEN)
// WBS-4-B.2  |  Phase 4 Batch 2  |  GREEN
//
// Detailed Design §9.2: GTYE4_CHANNEL primitive encapsulation
//   32-bit @ 322.265MHz parallel TX/RX data interface
//   Behavioral model for XSim (GTYE4_CHANNEL is encrypted, cannot instantiate)
//
// TX path:  tx_ready handshake → consume tx_data_i on tx_valid_i
// RX path:  generates periodic known-pattern data on rx_data_o
// Reset:    tx_reset → tx_resetdone, rx_reset → rx_resetdone
// PLL:      pll_locked after delay post-reset
//==============================================================================
`timescale 1ns / 1ps

module pma_gtys_wrapper #(
    parameter DATA_WIDTH = 32,
    parameter PLL_LOCK_DELAY    = 100,
    parameter RESET_DONE_DELAY  = 16,
    parameter RX_PATTERN_SEED   = 32'hA5A5_5A5A
) (
    input  logic                   clk,
    input  logic                   rst_n,

    input  logic                   tx_reset_i,
    input  logic                   rx_reset_i,
    input  logic                   tx_userrdy_i,
    input  logic                   rx_userrdy_i,

    input  logic [DATA_WIDTH-1:0]  tx_data_i,
    input  logic                   tx_valid_i,
    output logic                   tx_ready_o,

    output logic [DATA_WIDTH-1:0]  rx_data_o,
    output logic                   rx_valid_o,

    output logic                   tx_resetdone_o,
    output logic                   rx_resetdone_o,
    output logic                   pll_locked_o
);

    logic [7:0] pll_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pll_locked_o <= 1'b0;
            pll_cnt      <= '0;
        end else begin
            if (!pll_locked_o) begin
                if (pll_cnt < PLL_LOCK_DELAY)
                    pll_cnt <= pll_cnt + 1'd1;
                else
                    pll_locked_o <= 1'b1;
            end
        end
    end

    logic [7:0] tx_rstdone_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_resetdone_o <= 1'b0;
            tx_rstdone_cnt <= '0;
        end else begin
            if (tx_reset_i) begin
                tx_resetdone_o  <= 1'b0;
                tx_rstdone_cnt  <= '0;
            end else if (!tx_resetdone_o && pll_locked_o && tx_userrdy_i) begin
                if (tx_rstdone_cnt < RESET_DONE_DELAY)
                    tx_rstdone_cnt <= tx_rstdone_cnt + 1'd1;
                else
                    tx_resetdone_o <= 1'b1;
            end
        end
    end

    logic [7:0] rx_rstdone_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_resetdone_o <= 1'b0;
            rx_rstdone_cnt <= '0;
        end else begin
            if (rx_reset_i) begin
                rx_resetdone_o  <= 1'b0;
                rx_rstdone_cnt  <= '0;
            end else if (!rx_resetdone_o && pll_locked_o && rx_userrdy_i) begin
                if (rx_rstdone_cnt < RESET_DONE_DELAY)
                    rx_rstdone_cnt <= rx_rstdone_cnt + 1'd1;
                else
                    rx_resetdone_o <= 1'b1;
            end
        end
    end

    assign tx_ready_o = tx_resetdone_o;

    logic [DATA_WIDTH-1:0] rx_lfsr;
    logic [3:0]            rx_valid_interval;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_lfsr           <= RX_PATTERN_SEED;
            rx_valid_interval <= '0;
            rx_valid_o        <= 1'b0;
            rx_data_o         <= '0;
        end else begin
            if (!rx_resetdone_o) begin
                rx_lfsr           <= RX_PATTERN_SEED;
                rx_valid_interval <= '0;
                rx_valid_o        <= 1'b0;
                rx_data_o         <= '0;
            end else begin
                if (rx_valid_interval == 4'd7) begin
                    rx_valid_o        <= 1'b1;
                    rx_data_o         <= rx_lfsr;
                    rx_lfsr           <= {rx_lfsr[0], rx_lfsr[DATA_WIDTH-1:1]} ^
                                         (rx_lfsr[0] ? 32'h8020_0003 : '0);
                    rx_valid_interval <= '0;
                end else begin
                    rx_valid_o        <= 1'b0;
                    rx_valid_interval <= rx_valid_interval + 1'd1;
                end
            end
        end
    end

endmodule
