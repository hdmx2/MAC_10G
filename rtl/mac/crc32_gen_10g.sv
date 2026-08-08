//=============================================================================
// crc32_gen_10g.sv — 10G MAC TX CRC32 Generator (TDD REFACTOR: SVA + polish)
// WBS-2.3 | Phase 2 | IEEE 802.3 CRC32 with 64-bit parallel input
//
// REFACTOR changes:
//   - SVA: fcs_valid_o is single-cycle pulse (never held across clocks)
//   - SVA: no unannounced data_valid_i toggle during ACTIVE (underrun check)
//   - IDLE clears fcs_o to avoid stale output from previous frame
//=============================================================================

`timescale 1ns / 1ps

module crc32_gen_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        data_valid_i,
    input  logic [63:0] data_i,
    input  logic [7:0]  keep_i,
    output logic [31:0] fcs_o,
    output logic        fcs_valid_o
);

    import mac_10g_pkg::*;

    typedef enum logic {IDLE = 1'b0, ACTIVE = 1'b1} state_t;
    state_t     state;
    logic [31:0] crc_reg;

    //=========================================================================
    // CRC FSM — single always_ff block
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= IDLE;
            crc_reg     <= CRC32_INIT;
            fcs_o       <= 32'h0;
            fcs_valid_o <= 1'b0;
        end else begin
            fcs_valid_o <= 1'b0;
            case (state)
                IDLE: begin
                    fcs_o <= 32'h0;  // clear stale output
                    if (data_valid_i) begin
                        crc_reg <= crc64b(CRC32_INIT, data_i);
                        state   <= ACTIVE;
                    end
                end
                ACTIVE: begin
                    if (data_valid_i) begin
                        crc_reg <= crc64b(crc_reg, data_i);
                    end else begin
                        fcs_o <= {~crc_reg[7:0],  ~crc_reg[15:8],
                                  ~crc_reg[23:16], ~crc_reg[31:24]};
                        fcs_valid_o <= 1'b1;
                        crc_reg <= CRC32_INIT;
                        state   <= IDLE;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end

    //=========================================================================
    // SVA: fcs_valid_o is a single-cycle pulse — never asserted for 2+ clocks
    //=========================================================================
    property fcs_valid_one_shot;
        @(posedge clk) disable iff (!rst_n)
        fcs_valid_o |=> !fcs_valid_o;
    endproperty
    SVA_GEN_01: assert property (fcs_valid_one_shot)
        else $error("[SVA_GEN_01] fcs_valid_o asserted for >1 cycle");

    //=========================================================================
    // SVA: once we enter ACTIVE, data_valid_i must not toggle from 1→0→1
    //      before fcs_valid_o is asserted (i.e., no mid-frame underrun+gaps)
    //=========================================================================
    property no_midframe_restart;
        @(posedge clk) disable iff (!rst_n)
        (state == ACTIVE && !data_valid_i) |=> !data_valid_i throughout
            (state == IDLE)[->1];
    endproperty
    SVA_GEN_02: assert property (no_midframe_restart)
        else $error("[SVA_GEN_02] data_valid_i toggled mid-frame before FCS output");

endmodule
