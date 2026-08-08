//=============================================================================
// crc32_chk_10g.sv — 10G MAC RX CRC32 Checker (TDD REFACTOR: SVA + polish)
// WBS-2.3 | Phase 2 | IEEE 802.3 CRC32 residual checker
//
// REFACTOR changes:
//   - SVA: fcs_pass_o and fcs_fail_o are mutually exclusive
//   - SVA: each is asserted at most one cycle per frame (one-shot)
//   - CRC_MAGIC = 32'h6904BB59 documented per LL-008
//=============================================================================

`timescale 1ns / 1ps

module crc32_chk_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        data_valid_i,
    input  logic [63:0] data_i,
    input  logic [7:0]  keep_i,
    output logic        fcs_pass_o,
    output logic        fcs_fail_o
);

    import mac_10g_pkg::*;

    // Straight-CRC residual magic number (LL-008); NOT reflected CRC 0xC704DD7B
    localparam logic [31:0] CRC_MAGIC = 32'h6904BB59;

    typedef enum logic [1:0] {IDLE = 2'b00, ACTIVE = 2'b01, CHECK = 2'b10} state_t;
    state_t     state;
    logic [31:0] crc_reg;

    //=========================================================================
    // CRC FSM — single always_ff block
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            crc_reg    <= CRC32_INIT;
            fcs_pass_o <= 1'b0;
            fcs_fail_o <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    fcs_pass_o <= 1'b0;
                    fcs_fail_o <= 1'b0;
                    if (data_valid_i) begin
                        crc_reg <= crc64b(CRC32_INIT, data_i);
                        state   <= ACTIVE;
                    end
                end
                ACTIVE: begin
                    if (data_valid_i)
                        crc_reg <= crc64b(crc_reg, data_i);
                    else
                        state <= CHECK;
                end
                CHECK: begin
                    if (crc_reg == CRC_MAGIC)
                        fcs_pass_o <= 1'b1;
                    else
                        fcs_fail_o <= 1'b1;
                    crc_reg <= CRC32_INIT;
                    state   <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end

    //=========================================================================
    // SVA: fcs_pass_o and fcs_fail_o must never be asserted simultaneously
    //=========================================================================
    property pass_fail_mutex;
        @(posedge clk) disable iff (!rst_n)
        !(fcs_pass_o && fcs_fail_o);
    endproperty
    SVA_CHK_01: assert property (pass_fail_mutex)
        else $error("[SVA_CHK_01] fcs_pass_o and fcs_fail_o both asserted");

    //=========================================================================
    // SVA: pass/fail each one-shot (if asserted, deasserted next cycle)
    //=========================================================================
    property pass_one_shot;
        @(posedge clk) disable iff (!rst_n)
        fcs_pass_o |=> !fcs_pass_o;
    endproperty
    SVA_CHK_02: assert property (pass_one_shot)
        else $error("[SVA_CHK_02] fcs_pass_o asserted for >1 cycle");

    property fail_one_shot;
        @(posedge clk) disable iff (!rst_n)
        fcs_fail_o |=> !fcs_fail_o;
    endproperty
    SVA_CHK_03: assert property (fail_one_shot)
        else $error("[SVA_CHK_03] fcs_fail_o asserted for >1 cycle");

endmodule
