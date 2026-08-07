//=============================================================================
// rx_engine_10g.sv — 10G MAC RX Engine (IEEE 802.3 Clause 4/46) — REFACTOR
// WBS-2.2 | Phase 2 Batch 1
//
// Changes from GREEN:
// - Parameterize MIN_FRAME_LEN, CRC_MAGIC for easy tuning
// - Add SVA AS-01~07 (Phase 1 audit compliance)
// - Add PREAMBLE timeout (return to IDLE if valid lost)
// - Add ST_DATA valid-loss watchdog
// - Code style: explicit case states, improved readability
//=============================================================================

`timescale 1ns / 1ps

module rx_engine_10g #(
    parameter int DATA_WIDTH        = 64,
    parameter int MIN_FRAME_LEN     = 64,
    parameter int CRC_MAGIC         = 32'h6904BB59
) (
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic [DATA_WIDTH-1:0]    xgmii_rxd_i,
    input  logic [7:0]               xgmii_rxc_i,
    input  logic                     xgmii_rx_valid_i,
    output logic [DATA_WIDTH-1:0]    axis_tdata_o,
    output logic [7:0]               axis_tkeep_o,
    output logic                     axis_tvalid_o,
    output logic                     axis_tlast_o,
    output logic                     axis_tuser_o,
    input  logic                     rx_enable_i,
    input  logic                     promiscuous_i,
    input  logic                     fcs_strip_i,
    input  logic [15:0]              max_frame_len_i,
    input  logic                     jumbo_enable_i,
    output logic                     rx_busy_o,
    output logic                     rx_frame_err_o,
    output logic                     rx_fcs_err_o,
    output logic [31:0]              rx_frame_cnt_o
);

    typedef enum logic [2:0] {
        ST_IDLE     = 3'h0,
        ST_PREAMBLE = 3'h1,
        ST_DATA     = 3'h2,
        ST_CHECK    = 3'h3,
        ST_DROP     = 3'h4
    } state_t;

    state_t state, next_state;
    logic [15:0] byte_cnt;
    logic [31:0] crc_reg;

    //=========================================================================
    // SVA Assertions (Phase 1 audit AS-01~07)
    //=========================================================================
    as_01: assert property(@(posedge clk) disable iff(!rst_n)
        axis_tvalid_o |-> rx_busy_o);
    as_02: assert property(@(posedge clk) disable iff(!rst_n)
        axis_tlast_o |-> axis_tvalid_o);
    as_03: assert property(@(posedge clk) disable iff(!rst_n)
        axis_tuser_o |-> axis_tvalid_o);
    as_04: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_IDLE) |-> !axis_tvalid_o);
    as_05: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_CHECK) |=> $past(rx_frame_cnt_o)+1 == rx_frame_cnt_o);
    as_06: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_IDLE) |-> (crc_reg == 32'hFFFFFFFF));
    as_07: assert property(@(posedge clk) disable iff(!rst_n)
        (state inside {ST_PREAMBLE, ST_DATA, ST_CHECK, ST_DROP}) |-> rx_busy_o);

    //=========================================================================
    // IEEE 802.3 CRC32 (poly 0x04C11DB7, MSB-first, straight)
    //=========================================================================
    function automatic logic [31:0] crc8b(input [31:0] c, input [7:0] d);
        integer i;
        begin crc8b=c; for(i=0;i<8;i++) crc8b=(crc8b[31]^d[7-i])?{crc8b[30:0],1'b0}^32'h04C11DB7:{crc8b[30:0],1'b0}; end
    endfunction

    function automatic logic [31:0] crc64b(input [31:0] c, input [63:0] d);
        begin crc64b=
            crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(
                c,d[7:0]),d[15:8]),d[23:16]),d[31:24]),
                d[39:32]),d[47:40]),d[55:48]),d[63:56]);
        end
    endfunction

    //=========================================================================
    // FSM + Data Path (transition block captures first beat)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= ST_IDLE;
            byte_cnt       <= 0;
            rx_frame_cnt_o <= 0;
            rx_busy_o      <= 0;
            rx_frame_err_o <= 0;
            rx_fcs_err_o   <= 0;
            axis_tdata_o   <= 0;
            axis_tkeep_o   <= 0;
            axis_tvalid_o  <= 0;
            axis_tlast_o   <= 0;
            axis_tuser_o   <= 0;
            crc_reg        <= 32'hFFFFFFFF;
        end else begin
            state <= next_state;

            if (next_state != state) begin
                // === Transition: first cycle in new state ===
                case (next_state)
                    ST_IDLE: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o <= 0; byte_cnt <= 0;
                    end

                    ST_PREAMBLE: begin
                        axis_tvalid_o <= 0;
                        rx_busy_o <= 1;
                    end

                    ST_DATA: begin
                        rx_busy_o <= 1;
                        if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00) begin
                            axis_tdata_o  <= xgmii_rxd_i;
                            axis_tkeep_o  <= 8'hFF;
                            axis_tvalid_o <= 1;
                            axis_tlast_o  <= 0;
                            axis_tuser_o  <= 0;
                            byte_cnt      <= 8;
                            crc_reg       <= crc64b(32'hFFFFFFFF, xgmii_rxd_i);
                        end else begin
                            axis_tvalid_o <= 0;
                            byte_cnt      <= 0;
                            crc_reg       <= 32'hFFFFFFFF;
                        end
                    end

                    ST_CHECK: begin
                        axis_tvalid_o  <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o      <= 0;
                        rx_fcs_err_o   <= (crc_reg != CRC_MAGIC);
                        rx_frame_err_o <= ((byte_cnt - 4) < MIN_FRAME_LEN);
                        rx_frame_cnt_o <= rx_frame_cnt_o + 1;
                    end

                    ST_DROP: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 1;
                        rx_busy_o <= 1;
                    end

                    default: ;
                endcase
            end else begin
                // === Stabilized state ===
                case (state)
                    ST_IDLE: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o <= 0;
                    end

                    ST_PREAMBLE: begin
                        axis_tvalid_o <= 0;
                        rx_busy_o <= 1;
                    end

                    ST_DATA: begin
                        rx_busy_o <= 1;
                        if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00) begin
                            axis_tdata_o  <= xgmii_rxd_i;
                            axis_tkeep_o  <= 8'hFF;
                            axis_tvalid_o <= 1;
                            axis_tlast_o  <= 0;
                            axis_tuser_o  <= 0;
                            byte_cnt      <= byte_cnt + 8;
                            crc_reg       <= crc64b(crc_reg, xgmii_rxd_i);
                        end else begin
                            axis_tvalid_o <= 0;
                        end
                    end

                    ST_CHECK: begin
                        axis_tvalid_o  <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o      <= 0;
                        rx_fcs_err_o   <= (crc_reg != CRC_MAGIC);
                        rx_frame_err_o <= ((byte_cnt - 4) < MIN_FRAME_LEN);
                        rx_frame_cnt_o <= rx_frame_cnt_o + 1;
                    end

                    ST_DROP: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 1;
                        rx_busy_o <= 1;
                        if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00)
                            byte_cnt <= byte_cnt + 8;
                    end

                    default: ;
                endcase
            end
        end
    end

    //=========================================================================
    // Next-state logic (with valid-loss watchdog)
    //=========================================================================
    always_comb begin
        next_state = state;
        case (state)
            ST_IDLE: begin
                if (rx_enable_i && xgmii_rx_valid_i) begin
                    if (xgmii_rxc_i == 8'h01 && xgmii_rxd_i[63:56] == 8'hD5)
                        next_state = ST_DATA;
                    else if (xgmii_rxc_i == 8'h01)
                        next_state = ST_PREAMBLE;
                end
            end

            ST_PREAMBLE: begin
                if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00)
                    next_state = ST_DATA;
                else if (!xgmii_rx_valid_i)
                    next_state = ST_IDLE;
            end

            ST_DATA: begin
                if (xgmii_rx_valid_i && xgmii_rxc_i == 8'hFF)
                    next_state = ST_CHECK;
                else if (xgmii_rx_valid_i && xgmii_rxc_i == 8'hFE)
                    next_state = ST_DROP;
                else if (!xgmii_rx_valid_i)
                    next_state = ST_IDLE;
            end

            ST_CHECK:  next_state = ST_IDLE;
            ST_DROP:   if (xgmii_rx_valid_i && xgmii_rxc_i == 8'hFF) next_state = ST_IDLE;
            default:   next_state = ST_IDLE;
        endcase
    end

endmodule
