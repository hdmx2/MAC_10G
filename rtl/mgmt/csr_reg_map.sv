//===========================================================================
// Module:     csr_reg_map
// WBS:        WBS-4-C.2
// Phase:      RED — all outputs tied to 0, all registers return 0
// Description: Phase 4 unified CSR address decoder and register file.
//              Maps 0x000-0x5FF address space: PCS/PMA control+status,
//              MDIO, interrupt, and statistics sub-module routing.
//===========================================================================
module csr_reg_map (
    input  logic         clk,
    input  logic         rst_n,

    // Bus interface (simple strobe, no AXI)
    input  logic         bus_wr_en,
    input  logic         bus_rd_en,
    input  logic [11:0]  bus_addr,
    input  logic [31:0]  bus_wr_data,
    output logic [31:0]  bus_rd_data,

    // Live status mirror inputs
    input  logic         block_lock_i,
    input  logic         hi_ber_i,
    input  logic         pcs_ready_i,
    input  logic         pll_locked_i,
    input  logic         tx_resetdone_i,
    input  logic         rx_resetdone_i,
    input  logic         link_up_i,
    input  logic [2:0]   reset_fsm_state_i,

    // Statistics sub-module interface (→ stats_collector)
    output logic         stats_csr_rd_en_o,
    output logic [31:0]  stats_csr_addr_o,
    input  logic [31:0]  stats_csr_rd_data_i,

    // Interrupt sub-module interface (→ intr_ctrl)
    output logic         intr_csr_wr_en_o,
    output logic         intr_csr_rd_en_o,
    output logic [31:0]  intr_csr_addr_o,
    output logic [31:0]  intr_csr_wr_data_o,
    input  logic [31:0]  intr_csr_rd_data_i,

    // MDIO sub-module interface (→ mdio_master_45)
    output logic         mdio_start_o,
    output logic [1:0]   mdio_op_o,
    output logic [4:0]   mdio_phy_addr_o,
    output logic [4:0]   mdio_devad_o,
    output logic [15:0]  mdio_reg_addr_o,
    output logic [15:0]  mdio_wr_data_o,
    input  logic         mdio_busy_i,
    input  logic         mdio_done_i,
    input  logic         mdio_err_i,
    input  logic [15:0]  mdio_rd_data_i
);

    // RED: all outputs tied to 0
    assign bus_rd_data       = 32'h0;
    assign stats_csr_rd_en_o = 1'b0;
    assign stats_csr_addr_o  = 32'h0;
    assign intr_csr_wr_en_o  = 1'b0;
    assign intr_csr_rd_en_o  = 1'b0;
    assign intr_csr_addr_o   = 32'h0;
    assign intr_csr_wr_data_o = 32'h0;
    assign mdio_start_o      = 1'b0;
    assign mdio_op_o         = 2'b0;
    assign mdio_phy_addr_o   = 5'h0;
    assign mdio_devad_o      = 5'h0;
    assign mdio_reg_addr_o   = 16'h0;
    assign mdio_wr_data_o    = 16'h0;

endmodule
