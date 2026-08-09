`timescale 1ns / 1ps
//=============================================================================
// crc32_chk_10g.sv 鈥?10G MAC RX CRC32 Checker (TDD REFACTOR: SVA+r)
// WBS-2.3 | Phase 2 | IEEE 802.3 CRC32 residual checker
//
// Features:
//   - 64-bit parallel CRC32 using mac_10g_pkg::crc64b (MSB-first straight CRC)
//   - Residual comparison against CRC_MAGIC = 32'h6904BB59
//   - Frame detection via data_valid_i transitions
//   - Single-cycle pass/fail output after frame end
//
// SVA (REFACTOR):
//   - fcs_pass_o and fcs_fail_o are mutually exclusive
//   - Both pass/fail outputs are one-shot pulses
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

    localparam logic [31:0] CRC_MAGIC = 32'h6904BB59;

    typedef enum logic [1:0] {IDLE = 2'b00, ACTIVE = 2'b01, CHECK = 2'b10} state_t;
    state_t     state;
    logic [31:0] crc_reg;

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
    // SVA 鈥?REFACTOR phase assertions
    //=========================================================================

    // fcs_pass_o and fcs_fail_o must be mutually exclusive
    property p_pass_fail_mutex;
        @(posedge clk) disable iff (!rst_n)
        !(fcs_pass_o && fcs_fail_o);
    endproperty
    a_pass_fail_mutex: assert property(p_pass_fail_mutex)
        else $warning("[SVA] crc32_chk: fcs_pass_o and fcs_fail_o asserted simultaneously");

    // fcs_pass_o must be a single-cycle pulse
    property p_pass_one_shot;
        @(posedge clk) disable iff (!rst_n)
        $rose(fcs_pass_o) |=> !fcs_pass_o;
    endproperty
    a_pass_one_shot: assert property(p_pass_one_shot)
        else $warning("[SVA] crc32_chk: fcs_pass_o not a one-shot pulse");

    // fcs_fail_o must be a single-cycle pulse
    property p_fail_one_shot;
        @(posedge clk) disable iff (!rst_n)
        $rose(fcs_fail_o) |=> !fcs_fail_o;
    endproperty
    a_fail_one_shot: assert property(p_fail_one_shot)
        else $warning("[SVA] crc32_chk: fcs_fail_o not a one-shot pulse");

endmodule
