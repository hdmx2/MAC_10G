// phy_adapt_10g.sv — WBS-5-B.2 XGMII DDR↔SDR adapter
// RED phase: stub, all outputs driven to 0

`timescale 1ns / 1ps

module phy_adapt_10g #(
    parameter DDR_DATA_WIDTH  = 32,
    parameter SDR_DATA_WIDTH  = 64,
    parameter CTRL_WIDTH      = 4,
    parameter CTRL_SDR_WIDTH  = 8,
    parameter TX_FIFO_DEPTH   = 8,
    parameter RX_FIFO_DEPTH   = 8
) (
    // Clocks and reset
    input  wire                   xgmii_clk,
    input  wire                   mac_clk,
    input  wire                   rst_n,

    // XGMII TX DDR interface (→ PHY/PCS)
    output reg  [DDR_DATA_WIDTH-1:0] xgmii_txd_o,
    output reg  [CTRL_WIDTH-1:0]     xgmii_txc_o,

    // XGMII RX DDR interface (← PHY/PCS)
    input  wire [DDR_DATA_WIDTH-1:0] xgmii_rxd_i,
    input  wire [CTRL_WIDTH-1:0]     xgmii_rxc_i,

    // MAC 64-bit SDR TX interface
    output reg  [SDR_DATA_WIDTH-1:0] tx_data_o,
    output reg  [CTRL_SDR_WIDTH-1:0] tx_ctrl_o,
    output reg                       tx_valid_o,
    input  wire                      tx_ready_i,

    // MAC 64-bit SDR RX interface
    input  wire [SDR_DATA_WIDTH-1:0] rx_data_i,
    input  wire [CTRL_SDR_WIDTH-1:0] rx_ctrl_i,
    input  wire                      rx_valid_i,
    output reg                       rx_ready_o
);

    // RED stub: all outputs zero
    always_ff @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_txd_o <= {DDR_DATA_WIDTH{1'b0}};
            xgmii_txc_o <= {CTRL_WIDTH{1'b0}};
        end else begin
            xgmii_txd_o <= {DDR_DATA_WIDTH{1'b0}};
            xgmii_txc_o <= {CTRL_WIDTH{1'b0}};
        end
    end

    always_ff @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_data_o  <= {SDR_DATA_WIDTH{1'b0}};
            tx_ctrl_o  <= {CTRL_SDR_WIDTH{1'b0}};
            tx_valid_o <= 1'b0;
            rx_ready_o <= 1'b0;
        end else begin
            tx_data_o  <= {SDR_DATA_WIDTH{1'b0}};
            tx_ctrl_o  <= {CTRL_SDR_WIDTH{1'b0}};
            tx_valid_o <= 1'b0;
            rx_ready_o <= 1'b0;
        end
    end

endmodule
