//===========================================================================
// Module:     stats_collector
// WBS:        WBS-4-C.5
// Phase:      RED — all outputs tied to 0
//===========================================================================
module stats_collector (
    input  logic         clk,
    input  logic         rst_n,

    // Event inputs from PCS/PMA
    input  logic         rx_block_valid,
    input  logic         rx_block_invalid,
    input  logic         hi_ber_event,
    input  logic         lock_loss_event,
    input  logic         reset_event,
    input  logic         link_up,
    input  logic [5:0]   rx_block_bytes,

    // CSR interface (via pcs_csr_if)
    input  logic         csr_wr_en,
    input  logic         csr_rd_en,
    input  logic [31:0]  csr_addr,
    input  logic [31:0]  csr_wr_data,
    output logic [31:0]  csr_rd_data
);

    // --- RED: all outputs to 0 ---
    assign csr_rd_data = 32'h0;

endmodule
