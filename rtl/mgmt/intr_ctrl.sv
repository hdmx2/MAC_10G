//===========================================================================
// Module:     intr_ctrl
// WBS:        WBS-4-C.4
// Phase:      GREEN — full implementation
// Description: Interrupt controller aggregating 32 edge-sensitive sources.
//              STATUS bits = edge-triggered latch. intr_out = OR(STATUS & ENABLE).
//              Registers:
//               0x000 INTR_STATUS[31:0]  RO — pulse-to-set, cleared by INTR_CLEAR
//               0x004 INTR_ENABLE[31:0]  RW — per-bit interrupt enable
//               0x008 INTR_SET[31:0]     WO — write-1 to set STATUS (test)
//               0x00C INTR_CLEAR[31:0]  WO — write-1 to clear STATUS
//===========================================================================
module intr_ctrl #(
    parameter NUM_SOURCES = 32
) (
    input  logic                 clk,
    input  logic                 rst_n,

    input  logic [NUM_SOURCES-1:0] intr_src_i,

    input  logic                 csr_wr_en,
    input  logic                 csr_rd_en,
    input  logic [31:0]          csr_addr,
    input  logic [31:0]          csr_wr_data,
    output logic [31:0]          csr_rd_data,

    output logic                 intr_out
);

    //===================================================================
    // Local registers
    //===================================================================
    logic [NUM_SOURCES-1:0] status;     // interrupt status (edge-latched)
    logic [NUM_SOURCES-1:0] enable;     // per-source enable (RW)
    logic [NUM_SOURCES-1:0] src_d1;     // intr_src_i delayed for edge detect

    //===================================================================
    // Address decode
    //===================================================================
    localparam ADDR_STATUS = 32'h000;
    localparam ADDR_ENABLE = 32'h004;
    localparam ADDR_SET    = 32'h008;
    localparam ADDR_CLEAR  = 32'h00C;

    logic hit_status, hit_enable, hit_set, hit_clear;

    always_comb begin
        hit_status = csr_rd_en && (csr_addr == ADDR_STATUS);
        hit_enable = csr_rd_en && (csr_addr == ADDR_ENABLE);
        hit_set    = csr_wr_en && (csr_addr == ADDR_SET);
        hit_clear  = csr_wr_en && (csr_addr == ADDR_CLEAR);
    end

    //===================================================================
    // CSR read mux
    //===================================================================
    wire wr_hit_enable = csr_wr_en && (csr_addr == ADDR_ENABLE);

    always_comb begin
        csr_rd_data = 32'h0;
        if (hit_status) csr_rd_data = { {(32-NUM_SOURCES){1'b0}}, status };
        if (hit_enable) csr_rd_data = { {(32-NUM_SOURCES){1'b0}}, enable };
    end

    //===================================================================
    // Combinational helpers
    //===================================================================
    logic [NUM_SOURCES-1:0] edge_rise;
    logic [NUM_SOURCES-1:0] csr_wr_data_set;
    logic [NUM_SOURCES-1:0] csr_wr_data_clear;

    always_comb begin
        edge_rise        = intr_src_i & ~src_d1;
        csr_wr_data_set  = hit_set  ? csr_wr_data[NUM_SOURCES-1:0] : '0;
        csr_wr_data_clear = hit_clear ? csr_wr_data[NUM_SOURCES-1:0] : '0;
    end

    //===================================================================
    // Main sequential logic
    //===================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            status  <= '0;
            enable  <= '0;
            src_d1  <= '0;
        end else begin
            // --- Edge detection: 0→1 on intr_src_i sets STATUS ---
            src_d1 <= intr_src_i;

            // status bit set on rising edge of intr_src_i, or via INTR_SET
            status <= (status & ~csr_wr_data_clear) | edge_rise | csr_wr_data_set;

            // INTR_ENABLE: RW
            if (wr_hit_enable)
                enable <= csr_wr_data[NUM_SOURCES-1:0];
        end
    end

    //===================================================================
    // Interrupt output: OR of (STATUS & ENABLE)
    //===================================================================
    assign intr_out = |(status & enable);

endmodule
