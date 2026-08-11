//==============================================================================
// pma_loopback_mux — PMA Loopback Multiplexer (GREEN)
// WBS-4-B.3  |  Phase 4 Batch 2  |  GREEN
//
// Detailed Design §9.3: 4-mode loopback MUX
//   NORMAL   (00): tx passthrough, rx from external
//   PCS_NEAR (01): tx passthrough, rx loopback from tx
//   PCS_FAR  (10): tx passthrough, rx loopback from tx
//   GTY_INT  (11): tx passthrough, rx from external (GTY handles internal lb)
//
// All outputs are registered for timing closure.
//==============================================================================
`timescale 1ns / 1ps

module pma_loopback_mux #(
    parameter DATA_WIDTH = 32
) (
    input  logic                   clk,
    input  logic                   rst_n,

    input  logic [1:0]             mode_i,

    input  logic [DATA_WIDTH-1:0]  tx_data_i,
    input  logic                   tx_valid_i,

    input  logic [DATA_WIDTH-1:0]  rx_data_ext_i,
    input  logic                   rx_valid_ext_i,

    output logic [DATA_WIDTH-1:0]  tx_data_o,
    output logic                   tx_valid_o,

    output logic [DATA_WIDTH-1:0]  rx_data_o,
    output logic                   rx_valid_o
);

    //--------------------------------------------------------------------------
    // Mode definitions
    //--------------------------------------------------------------------------
    localparam MODE_NORMAL   = 2'b00;
    localparam MODE_PCS_NEAR = 2'b01;
    localparam MODE_PCS_FAR  = 2'b10;
    localparam MODE_GTY_INT  = 2'b11;

    //--------------------------------------------------------------------------
    // TX path: always passthrough
    //--------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_data_o  <= '0;
            tx_valid_o <= 1'b0;
        end else begin
            tx_data_o  <= tx_data_i;
            tx_valid_o <= tx_valid_i;
        end
    end

    //--------------------------------------------------------------------------
    // RX path: mode-dependent selection
    //   NORMAL / GTY_INT:  from external
    //   PCS_NEAR / PCS_FAR: loopback from tx
    //--------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_data_o  <= '0;
            rx_valid_o <= 1'b0;
        end else begin
            case (mode_i)
                MODE_NORMAL,
                MODE_GTY_INT: begin
                    rx_data_o  <= rx_data_ext_i;
                    rx_valid_o <= rx_valid_ext_i;
                end
                MODE_PCS_NEAR,
                MODE_PCS_FAR: begin
                    rx_data_o  <= tx_data_i;
                    rx_valid_o <= tx_valid_i;
                end
                default: begin
                    // Safety fallback: NORMAL behavior
                    rx_data_o  <= rx_data_ext_i;
                    rx_valid_o <= rx_valid_ext_i;
                end
            endcase
        end
    end

endmodule
