//===========================================================================
// Module:     intr_ctrl
// WBS:        WBS-4-C.4
// Phase:      RED — all outputs tied to 0
//===========================================================================
module intr_ctrl #(
    parameter NUM_SOURCES = 32
) (
    input  logic                 clk,
    input  logic                 rst_n,

    // Interrupt source inputs (edge-sensitive: 0→1 sets STATUS bit)
    input  logic [NUM_SOURCES-1:0] intr_src_i,

    // AXI4-Lite CSR interface (via pcs_csr_if)
    input  logic                 csr_wr_en,
    input  logic                 csr_rd_en,
    input  logic [31:0]          csr_addr,
    input  logic [31:0]          csr_wr_data,
    output logic [31:0]          csr_rd_data,

    // Aggregated interrupt output (level)
    output logic                 intr_out
);

    // --- RED: all outputs to 0 ---
    assign csr_rd_data = 32'h0;
    assign intr_out     = 1'b0;

endmodule
