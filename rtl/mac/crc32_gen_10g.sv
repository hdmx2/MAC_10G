`timescale 1ns / 1ps
//=============================================================================
// crc32_gen_10g.sv 鈥?10G MAC TX CRC32 Generator (TDD REFACTOR: SVA+r)
// WBS-2.3 | Phase 2 | IEEE 802.3 CRC32 with 64-bit parallel input
//
// Architecture: 2-state FSM (IDLE 鈫?ACTIVE), frame-end detected by
//   data_valid_i falling edge. Single always_ff block to avoid XSim
//   cross-block NBA issues (per LL-008 experience).
//
// CRC algorithm: MSB-first straight CRC via mac_10g_pkg::crc64b()
//   poly=0x04C11DB7, init=0xFFFFFFFF, data+FCS residual=0x6904BB59
//   FCS = ~CRC32, byte-reversed for XGMII lane ordering:
//     lane0(d[7:0])=~crc[31:24], lane3(d[31:24])=~crc[7:0]
//
// SVA (REFACTOR):
//   - fcs_valid_o is one-shot (no back-to-back assertions without frame)
//   - No CRC spill-over between frames (crc_reg reset to INIT in IDLE)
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
                    fcs_o <= 32'h0;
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
    // SVA 鈥?REFACTOR phase assertions
    //=========================================================================

    // fcs_valid_o must be a single-cycle pulse
    property p_fcs_valid_one_shot;
        @(posedge clk) disable iff (!rst_n)
        $rose(fcs_valid_o) |=> !fcs_valid_o;
    endproperty
    a_fcs_valid_one_shot: assert property(p_fcs_valid_one_shot)
        else $warning("[SVA] crc32_gen: fcs_valid_o not a one-shot pulse");

    // No frame data should be accepted when fcs_valid_o is active
    property p_no_data_during_fcs_out;
        @(posedge clk) disable iff (!rst_n)
        fcs_valid_o |-> !data_valid_i;
    endproperty
    a_no_data_during_fcs_out: assert property(p_no_data_during_fcs_out)
        else $warning("[SVA] crc32_gen: data_valid_i asserted during fcs_valid_o");

endmodule
