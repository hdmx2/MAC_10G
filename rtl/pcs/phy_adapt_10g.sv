// phy_adapt_10g.sv — WBS-5-B.2 XGMII DDR↔SDR adapter
// GREEN phase: full functional implementation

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
    input  wire                      xgmii_clk,
    input  wire                      mac_clk,
    input  wire                      rst_n,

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

    //==========================================================================
    // MAC → XGMII (RX Path): rx_data_i (64b SDR) → xgmii_txd_o (32b DDR)
    //==========================================================================

    // Stage 0: capture on mac_clk
    reg [SDR_DATA_WIDTH-1:0] mac_rx_data;
    reg [CTRL_SDR_WIDTH-1:0] mac_rx_ctrl;
    reg                      mac_rx_valid;

    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            mac_rx_data  <= 0;
            mac_rx_ctrl  <= 0;
            mac_rx_valid <= 0;
        end else begin
            mac_rx_data  <= rx_data_i;
            mac_rx_ctrl  <= rx_ctrl_i;
            mac_rx_valid <= rx_valid_i;
        end
    end

    // Stage 1: CDC to xgmii_clk
    reg [SDR_DATA_WIDTH-1:0] xgmii_tx_data_s1;
    reg [CTRL_SDR_WIDTH-1:0] xgmii_tx_ctrl_s1;
    reg                      xgmii_tx_valid_s1;

    always @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_tx_data_s1  <= 0;
            xgmii_tx_ctrl_s1  <= 0;
            xgmii_tx_valid_s1 <= 0;
        end else begin
            xgmii_tx_data_s1  <= mac_rx_data;
            xgmii_tx_ctrl_s1  <= mac_rx_ctrl;
            xgmii_tx_valid_s1 <= mac_rx_valid;
        end
    end

    // Stage 2: output register on xgmii_clk
    reg [SDR_DATA_WIDTH-1:0] xgmii_tx_data_s2;
    reg [CTRL_SDR_WIDTH-1:0] xgmii_tx_ctrl_s2;
    reg                      xgmii_tx_valid_s2;

    always @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_tx_data_s2  <= 0;
            xgmii_tx_ctrl_s2  <= 0;
            xgmii_tx_valid_s2 <= 0;
        end else begin
            xgmii_tx_data_s2  <= xgmii_tx_data_s1;
            xgmii_tx_ctrl_s2  <= xgmii_tx_ctrl_s1;
            xgmii_tx_valid_s2 <= xgmii_tx_valid_s1;
        end
    end

    // DDR output: posedge drives low 32, negedge drives high 32
    always @(posedge xgmii_clk) begin
        xgmii_txd_o <= xgmii_tx_data_s2[31:0];
        xgmii_txc_o <= xgmii_tx_ctrl_s2[3:0];
    end

    always @(negedge xgmii_clk) begin
        xgmii_txd_o <= xgmii_tx_data_s2[63:32];
        xgmii_txc_o <= xgmii_tx_ctrl_s2[7:4];
    end

    //==========================================================================
    // XGMII → MAC (TX Path): xgmii_rxd_i (32b DDR) → tx_data_o (64b SDR)
    //==========================================================================

    // Capture on xgmii_clk edges
    reg [DDR_DATA_WIDTH-1:0] xgmii_rx_pos_cap;
    reg [CTRL_WIDTH-1:0]     xgmii_rxc_pos_cap;
    reg [DDR_DATA_WIDTH-1:0] xgmii_rx_neg_cap;
    reg [CTRL_WIDTH-1:0]     xgmii_rxc_neg_cap;

    always @(posedge xgmii_clk) begin
        xgmii_rx_pos_cap  <= xgmii_rxd_i;
        xgmii_rxc_pos_cap <= xgmii_rxc_i;
    end

    always @(negedge xgmii_clk) begin
        xgmii_rx_neg_cap  <= xgmii_rxd_i;
        xgmii_rxc_neg_cap <= xgmii_rxc_i;
    end

    // Delay pos_cap by 1 to align {pos_N, neg_N} on posedge N+1.
    // Use blocking assignment for pos_dly within the combine block so it updates
    // in active region before the NBA read, avoiding stale pos_dly.
    reg [DDR_DATA_WIDTH-1:0] xgmii_rx_pos_dly;
    reg [CTRL_WIDTH-1:0]     xgmii_rxc_pos_dly;

    // Combine pos+neg into 64-bit SDR on xgmii_clk posedge
    reg [SDR_DATA_WIDTH-1:0] xgmii_rx_combined;
    reg [CTRL_SDR_WIDTH-1:0] xgmii_rxc_combined;
    reg                      xgmii_rx_captured;

    always @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_rx_pos_dly  <= 0;
            xgmii_rxc_pos_dly <= 0;
            xgmii_rx_combined <= 0;
            xgmii_rxc_combined <= 0;
            xgmii_rx_captured  <= 0;
        end else begin
            xgmii_rx_pos_dly  = xgmii_rx_pos_cap;   // blocking: update in active region
            xgmii_rxc_pos_dly = xgmii_rxc_pos_cap;
            xgmii_rx_combined  <= {xgmii_rx_pos_dly, xgmii_rx_neg_cap};   // NBA reads updated pos_dly
            xgmii_rxc_combined <= {xgmii_rxc_pos_dly, xgmii_rxc_neg_cap};
            xgmii_rx_captured  <= 1'b1;
        end
    end

    // CDC 2FF synchronizer: xgmii_clk → mac_clk
    // Stage 1: sample from xgmii domain (no reset — avoids metastability reset race)
    reg [SDR_DATA_WIDTH-1:0] mac_tx_data_s1;
    reg [CTRL_SDR_WIDTH-1:0] mac_tx_ctrl_s1;
    reg                      mac_tx_valid_s1;

    always @(posedge mac_clk) begin
        mac_tx_data_s1  <= xgmii_rx_combined;
        mac_tx_ctrl_s1  <= xgmii_rxc_combined;
        mac_tx_valid_s1 <= xgmii_rx_captured;
    end

    // Stage 2: synchronizer output (with reset)
    reg [SDR_DATA_WIDTH-1:0] mac_tx_data_s2;
    reg [CTRL_SDR_WIDTH-1:0] mac_tx_ctrl_s2;
    reg                      mac_tx_valid_s2;

    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            mac_tx_data_s2  <= 0;
            mac_tx_ctrl_s2  <= 0;
            mac_tx_valid_s2 <= 0;
        end else begin
            mac_tx_data_s2  <= mac_tx_data_s1;
            mac_tx_ctrl_s2  <= mac_tx_ctrl_s1;
            mac_tx_valid_s2 <= mac_tx_valid_s1;
        end
    end

    // Output: gated by tx_ready_i (MAC back-pressure)
    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_data_o  <= 0;
            tx_ctrl_o  <= 0;
            tx_valid_o <= 0;
        end else begin
            tx_data_o  <= mac_tx_data_s2;
            tx_ctrl_o  <= mac_tx_ctrl_s2;
            tx_valid_o <= mac_tx_valid_s2 && tx_ready_i;
        end
    end

    //==========================================================================
    // rx_ready_o: 3-cycle post-reset delay before asserting ready
    //==========================================================================
    reg [2:0] ready_cnt;

    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            ready_cnt  <= 0;
            rx_ready_o <= 0;
        end else begin
            if (ready_cnt < 3) begin
                ready_cnt  <= ready_cnt + 1;
                rx_ready_o <= 0;
            end else begin
                rx_ready_o <= 1'b1;
            end
        end
    end

endmodule
