`timescale 1ns / 1ps
// ============================================================================
// pcs_64b66b_enc — 64B/66B 编码器 (WBS-3.1)
// TDD: REFACTOR — +SVA 断言 + cover 功能点
// IEEE 802.3 Clause 49.2.4; DD §1
// ============================================================================

module pcs_64b66b_enc (
    input  wire        clk,
    input  wire        rst_n,
    // XGMII 输入 (8 lanes)
    input  wire [63:0] xgmii_txd_i,
    input  wire [7:0]  xgmii_txc_i,
    input  wire        xgmii_valid_i,
    // 66-bit 编码输出
    output reg  [65:0] tx_block0_o,
    output reg  [65:0] tx_block1_o,
    output reg         tx_valid_o,
    output reg         enc_busy_o
);

    // ── 输入寄存器 ──
    reg [63:0] txd_q;
    reg [7:0]  txc_q;
    reg        valid_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            txd_q   <= 64'h0;
            txc_q   <= 8'h0;
            valid_q <= 1'b0;
        end else begin
            txd_q   <= xgmii_txd_i;
            txc_q   <= xgmii_txc_i;
            valid_q <= xgmii_valid_i;
        end
    end

    // ── 64B/66B 编码组合逻辑 ──
    reg [65:0] enc_block0;
    reg [65:0] enc_block1;

    always @* begin
        enc_block0 = 66'h0;
        enc_block1 = 66'h0;
        enc_block0[1:0] = 2'b10;  // default SH=10

        casez (txc_q)
            // ── 纯数据块 (8×D) ──
            8'h00: begin
                enc_block0[1:0]  = 2'b01;
                enc_block0[65:2] = txd_q;
            end

            // ── /S/ 起始块 (1C+7D) ──
            8'h80: begin
                case (txd_q[7:0])
                    8'hFB: enc_block0[9:2] = 8'h78;  // /S/
                    8'h9C: enc_block0[9:2] = 8'h4B;  // /O/
                    default: enc_block0[9:2] = 8'hFF; // Error
                endcase
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[65:18] = txd_q[63:8];
            end

            // ── /T/ 终止块 ──
            8'h01: begin enc_block0[9:2] = 8'h87; enc_block0[17:10] = txd_q[7:0]; end
            8'h03: begin enc_block0[9:2] = 8'h99; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; end
            8'h07: begin enc_block0[9:2] = 8'hAA; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; end
            8'h0F: begin enc_block0[9:2] = 8'hB4; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; enc_block0[41:34] = txd_q[31:24]; end
            8'h1F: begin enc_block0[9:2] = 8'hCC; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; enc_block0[41:34] = txd_q[31:24]; enc_block0[49:42] = txd_q[39:32]; end
            8'h3F: begin enc_block0[9:2] = 8'hD2; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; enc_block0[41:34] = txd_q[31:24]; enc_block0[49:42] = txd_q[39:32]; enc_block0[57:50] = txd_q[47:40]; end
            8'h7F: begin enc_block0[9:2] = 8'hE1; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; enc_block0[41:34] = txd_q[31:24]; enc_block0[49:42] = txd_q[39:32]; enc_block0[57:50] = txd_q[47:40]; enc_block0[65:58] = txd_q[55:48]; end

            // ── IDLE / 4C+4D / 3C+5D ──
            8'hFF: begin enc_block0[9:2] = 8'h1E; enc_block0[17:10] = txd_q[7:0]; end
            8'hF0: begin enc_block0[9:2] = 8'h55; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; enc_block0[41:34] = txd_q[31:24]; enc_block0[65:42] = txd_q[63:32]; end
            8'hE0: begin enc_block0[9:2] = 8'h66; enc_block0[17:10] = txd_q[7:0]; enc_block0[25:18] = txd_q[15:8]; enc_block0[33:26] = txd_q[23:16]; enc_block0[65:34] = txd_q[63:24]; end

            // ── 无效 txc → Error Block ──
            default: enc_block0[9:2] = 8'hFF;
        endcase
    end

    // ── Pipeline 延迟 (用于 SVA 对齐) ──
    reg [63:0] txd_q_d1;
    reg [7:0]  txc_q_d1;
    reg        valid_q_d1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            txd_q_d1   <= 64'h0;
            txc_q_d1   <= 8'h0;
            valid_q_d1 <= 1'b0;
        end else begin
            txd_q_d1   <= txd_q;
            txc_q_d1   <= txc_q;
            valid_q_d1 <= valid_q;
        end
    end

    // ── 输出寄存器 ──
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_block0_o <= 66'h0;
            tx_block1_o <= 66'h0;
            tx_valid_o  <= 1'b0;
            enc_busy_o  <= 1'b0;
        end else begin
            tx_block0_o <= enc_block0;
            tx_block1_o <= enc_block1;
            tx_valid_o  <= valid_q;
            enc_busy_o  <= 1'b0;
        end
    end

    // ======================================================================
    // SVA 断言 & Cover (XSim 兼容)
    // ======================================================================
`ifdef XSIM
    // SVA-ENC-01: Sync Header 合法值 (01 或 10)
    property p_sh_valid;
        @(posedge clk) disable iff (!rst_n)
        (tx_valid_o) |-> (tx_block0_o[1:0] == 2'b01 || tx_block0_o[1:0] == 2'b10);
    endproperty
    a_sh_valid: assert property(p_sh_valid)
        else $error("[SVA-ENC-01] Invalid Sync Header: %b at time %t", tx_block0_o[1:0], $time);

    // SVA-ENC-02: 数据块 SH 必须为 01 (valid_q_d1 对齐 tx_block0_o)
    property p_data_sh;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'h00) |-> (tx_block0_o[1:0] == 2'b01);
    endproperty
    a_data_sh: assert property(p_data_sh)
        else $error("[SVA-ENC-02] Data block SH != 01 at time %t", $time);

    // SVA-ENC-03: 控制块 SH 必须为 10
    property p_ctrl_sh;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 != 8'h00) |-> (tx_block0_o[1:0] == 2'b10);
    endproperty
    a_ctrl_sh: assert property(p_ctrl_sh)
        else $error("[SVA-ENC-03] Control block SH != 10 (txc=%h) at time %t", txc_q_d1, $time);

    // SVA-ENC-04: /S/ BTF 为 0x78
    property p_start_btf;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'h80 && txd_q_d1[7:0] == 8'hFB) |->
        (tx_block0_o[9:2] == 8'h78);
    endproperty
    a_start_btf: assert property(p_start_btf)
        else $error("[SVA-ENC-04] /S/ BTF != 0x78 at time %t", $time);

    // SVA-ENC-05: /O/ BTF 为 0x4B
    property p_ordered_btf;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'h80 && txd_q_d1[7:0] == 8'h9C) |->
        (tx_block0_o[9:2] == 8'h4B);
    endproperty
    a_ordered_btf: assert property(p_ordered_btf)
        else $error("[SVA-ENC-05] /O/ BTF != 0x4B at time %t", $time);

    // SVA-ENC-06: IDLE BTF 为 0x1E
    property p_idle_btf;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'hFF) |-> (tx_block0_o[9:2] == 8'h1E);
    endproperty
    a_idle_btf: assert property(p_idle_btf)
        else $error("[SVA-ENC-06] IDLE BTF != 0x1E at time %t", $time);

    // SVA-ENC-07: 错误块 BTF 为 0xFF
    property p_error_btf;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'hAA) |-> (tx_block0_o[9:2] == 8'hFF);
    endproperty
    a_error_btf: assert property(p_error_btf)
        else $error("[SVA-ENC-07] Error BTF != 0xFF at time %t", $time);

    // SVA-ENC-08: /T/ Lane0 BTF 为 0x87
    property p_term0_btf;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'h01) |-> (tx_block0_o[9:2] == 8'h87);
    endproperty
    a_term0_btf: assert property(p_term0_btf)
        else $error("[SVA-ENC-08] /T/L0 BTF != 0x87 at time %t", $time);

    // SVA-ENC-09: 4C+4D BTF 为 0x55
    property p_4c4d_btf;
        @(posedge clk) disable iff (!rst_n)
        (valid_q_d1 && txc_q_d1 == 8'hF0) |-> (tx_block0_o[9:2] == 8'h55);
    endproperty
    a_4c4d_btf: assert property(p_4c4d_btf)
        else $error("[SVA-ENC-09] 4C+4D BTF != 0x55 at time %t", $time);

    // SVA-ENC-10: tx_valid 为单拍脉冲 (不连续两个周期有效)
    property p_valid_pulse;
        @(posedge clk) disable iff (!rst_n)
        tx_valid_o |=> !tx_valid_o;
    endproperty
    a_valid_pulse: assert property(p_valid_pulse)
        else $error("[SVA-ENC-10] tx_valid not single-cycle pulse at time %t", $time);

    // ── Cover 功能点 ──
    cover_enc_data:   cover property (@(posedge clk) tx_valid_o && tx_block0_o[1:0] == 2'b01);
    cover_enc_start:  cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h78);
    cover_enc_ordered:cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h4B);
    cover_enc_idle:   cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h1E);
    cover_enc_error:  cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'hFF);
    cover_enc_term:   cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h87);
    cover_enc_4c4d:   cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h55);
`endif

endmodule
