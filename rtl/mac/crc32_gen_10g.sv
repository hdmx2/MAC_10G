//=============================================================================
// crc32_gen_10g.sv — 10G MAC TX CRC32 Generator (TDD GREEN: full RTL)
// WBS-2.3 | Phase 2 | IEEE 802.3 CRC32 with 64-bit parallel input
//
// Architecture: 2-state FSM (IDLE → ACTIVE), frame-end detected by
//   data_valid_i falling edge. Single always_ff block to avoid XSim
//   cross-block NBA issues (per LL-008 experience).
//
// CRC algorithm: MSB-first straight CRC via mac_10g_pkg::crc64b()
//   poly=0x04C11DB7, init=0xFFFFFFFF, data+FCS residual=0x6904BB59
//   FCS = ~CRC32, byte-reversed for XGMII lane ordering:
//     lane0(d[7:0])=~crc[31:24], lane3(d[31:24])=~crc[7:0]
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

endmodule
