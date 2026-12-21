`timescale 1ns / 1ps
// ============================================================================

// pcs_64b66b_enc — 64B/66B 编码器 (WBS-3.1)

// TDD: REFACTOR — +SVA 断言 + cover 功能点

// IEEE 802.3 Clause 49.2.4; DD §1

// ============================================================================



import mac_10g_pkg::*;

module pcs_64b66b_enc (

    input  wire        clk,

    input  wire        rst_n,

    // XGMII 输入 (8 lanes)

    input  wire [63:0] xgmii_txd_i,

    input  wire [7:0]  xgmii_txc_i,

    input  wire        xgmii_valid_i,

    // 66-bit 编码输出

    output reg  [65:0] tx_block0_o,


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
    //   IEEE 802.3 Table 49-1 / Figure 49-7:
    //     txc[i]=1 表示 lane i 为控制字符; 数据 lane 自 lane0 起连续。
    //     控制块 = BTF(byte0) + 7 字节 payload; BTF 隐式表示 C0/S0/O0/Tn,
    //     payload 承载其后的控制/数据字节 (本实现按字节对齐, /I/ 填 0x07)。
    //   终止块 BTF 由 /T/ 所在 lane 决定:
    //     lane0..7 -> 0x87 0x99 0xAA 0xB4 0xCC 0xD2 0xE1 0xFF
    //   C…C D…D 格式: 4C+4D->0x55, 5C+3D->0x66, 6C+2D->0x33, 7C+1D->0x2D
    //   (10GBASE-R MAC 发送通路不产生后四类, 保留以覆盖标准码表)
    localparam logic [7:0] TXC_4C4D = 8'h0F;  // lanes0-3 C, lanes4-7 D
    localparam logic [7:0] TXC_5C3D = 8'h1F;  // lanes0-4 C, lanes5-7 D
    localparam logic [7:0] TXC_6C2D = 8'h3F;  // lanes0-5 C, lanes6-7 D
    localparam logic [7:0] TXC_7C1D = 8'h7F;  // lanes0-6 C, lane7 D
    localparam logic [55:0] IDLE56  = {7{XGMII_CHAR_IDLE}};

    reg [65:0] enc_block0;




    always @* begin
        enc_block0 = 66'h0;
        enc_block0[1:0] = 2'b10;  // default SH=10

        // txc bit0 = lane0; 控制字符位于 txc 置 1 的 lane
        case (txc_q)
            // ── 纯数据块 (8×D): SH=01, 无 BTF, 64bit 全为数据 ──
            XGMII_TXC_DATA: begin
                enc_block0[1:0]  = 2'b01;
                enc_block0[65:2] = txd_q;
            end

            // ── /S/ 或 /O/ 起始块 (1C+7D) ──
            XGMII_TXC_START: begin
                case (txd_q[7:0])
                    XGMII_CHAR_START:   enc_block0[9:2] = 8'h78;  // /S/ + 7D
                    XGMII_CHAR_ORDERED: enc_block0[9:2] = 8'h4B;  // /O/ + 7D (见表注)
                    default:            enc_block0[9:2] = 8'h00;  // 非法字符 -> 错误块
                endcase
                if (txd_q[7:0] == XGMII_CHAR_START || txd_q[7:0] == XGMII_CHAR_ORDERED)
                    enc_block0[65:10] = txd_q[63:8];
                else
                    enc_block0[65:10] = IDLE56;
            end

            // ── 终止块: BTF 由 /T/ 所在 lane 决定; 数据自 byte1 起, 其后填 /I/ ──
            //   Table 49-1: T lane0..7 -> 0x87/0x99/0xAA/0xB4/0xCC/0xD2/0xE1/0xFF
            XGMII_TXC_TERM_1B: begin  // 1D + /T/ lane1 -> 0x99
                enc_block0[9:2]   = 8'h99;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[65:18] = 48'h0707_0707_0707;
            end
            XGMII_TXC_TERM_2B: begin  // 2D + /T/ lane2 -> 0xAA
                enc_block0[9:2]   = 8'hAA;
                enc_block0[25:10] = txd_q[15:0];
                enc_block0[65:26] = 40'h07_0707_0707;
            end
            XGMII_TXC_TERM_3B: begin  // 3D + /T/ lane3 -> 0xB4
                enc_block0[9:2]   = 8'hB4;
                enc_block0[33:10] = txd_q[23:0];
                enc_block0[65:34] = 32'h0707_0707;
            end
            XGMII_TXC_TERM_4B: begin  // 4D + /T/ lane4 -> 0xCC
                enc_block0[9:2]   = 8'hCC;
                enc_block0[41:10] = txd_q[31:0];
                enc_block0[65:42] = 24'h07_0707;
            end
            XGMII_TXC_TERM_5B: begin  // 5D + /T/ lane5 -> 0xD2
                enc_block0[9:2]   = 8'hD2;
                enc_block0[49:10] = txd_q[39:0];
                enc_block0[65:50] = 16'h0707;
            end
            XGMII_TXC_TERM_6B: begin  // 6D + /T/ lane6 -> 0xE1
                enc_block0[9:2]   = 8'hE1;
                enc_block0[57:10] = txd_q[47:0];
                enc_block0[65:58] = 8'h07;
            end
            XGMII_TXC_TERM_7B: begin  // 7D + /T/ lane7 -> 0xFF
                enc_block0[9:2]   = 8'hFF;
                enc_block0[65:10] = txd_q[55:0];
            end

            // ── 低 lane 控制 + 高 lane 数据 (Table 49-1 C…C D…D) ──
            TXC_4C4D: begin  // 4C+4D -> 0x55
                enc_block0[9:2]   = 8'h55;
                enc_block0[33:10] = IDLE56[23:0];
                enc_block0[65:34] = txd_q[63:32];
            end
            TXC_5C3D: begin  // 5C+3D -> 0x66
                enc_block0[9:2]   = 8'h66;
                enc_block0[41:10] = IDLE56[31:0];
                enc_block0[65:42] = txd_q[63:40];
            end
            TXC_6C2D: begin  // 6C+2D -> 0x33
                enc_block0[9:2]   = 8'h33;
                enc_block0[49:10] = IDLE56[39:0];
                enc_block0[65:50] = txd_q[63:48];
            end
            TXC_7C1D: begin  // 7C+1D -> 0x2D
                enc_block0[9:2]   = 8'h2D;
                enc_block0[57:10] = IDLE56[47:0];
                enc_block0[65:58] = txd_q[63:56];
            end

            // ── 全控制 txc=0xFF: /T/ lane0 或 全 /I/ ──
            XGMII_TXC_IDLE: begin
                if (txd_q[7:0] == XGMII_CHAR_TERM &&
                    txd_q[63:8]  == 56'h0707_0707_0707_07) begin
                    enc_block0[9:2]   = 8'h87;  // T lane0 + 7C
                    enc_block0[65:10] = IDLE56;
                end else if (txd_q == 64'h0707_0707_0707_0707) begin
                    enc_block0[9:2]   = 8'h1E;  // 8C
                    enc_block0[65:10] = IDLE56;
                end else begin
                    enc_block0[9:2]   = 8'h00;  // 非法控制字符组合 -> 错误块
                    enc_block0[65:10] = IDLE56;
                end
            end

            // ── 无效 txc → Error Block (BTF=0x00 不在 Table 49-1 有效集合内) ──
            default: begin
                enc_block0[9:2]   = 8'h00;
                enc_block0[65:10] = IDLE56;
            end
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


            tx_valid_o  <= 1'b0;

            enc_busy_o  <= 1'b0;

        end else begin

            tx_block0_o <= enc_block0;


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

        (valid_q_d1 && txc_q_d1 == XGMII_TXC_START && txd_q_d1[7:0] == XGMII_CHAR_START) |->

        (tx_block0_o[9:2] == 8'h78);

    endproperty

    a_start_btf: assert property(p_start_btf)

        else $error("[SVA-ENC-04] /S/ BTF != 0x78 at time %t", $time);



    // SVA-ENC-05: /O/ BTF 为 0x4B

    property p_ordered_btf;

        @(posedge clk) disable iff (!rst_n)

        (valid_q_d1 && txc_q_d1 == XGMII_TXC_START && txd_q_d1[7:0] == XGMII_CHAR_ORDERED) |->

        (tx_block0_o[9:2] == 8'h4B);

    endproperty

    a_ordered_btf: assert property(p_ordered_btf)

        else $error("[SVA-ENC-05] /O/ BTF != 0x4B at time %t", $time);



    // SVA-ENC-06: 全 IDLE 块 BTF 为 0x1E (txc=0xFF 且 8 lane 均为 /I/)

    property p_idle_btf;

        @(posedge clk) disable iff (!rst_n)

        (valid_q_d1 && txc_q_d1 == XGMII_TXC_IDLE &&
         txd_q_d1 == 64'h0707_0707_0707_0707) |-> (tx_block0_o[9:2] == 8'h1E);

    endproperty

    a_idle_btf: assert property(p_idle_btf)

        else $error("[SVA-ENC-06] IDLE BTF != 0x1E at time %t", $time);



    // SVA-ENC-07: 非法 txc 产生错误块 (BTF=0x00, 非 Table 49-1 有效值)

    property p_error_btf;

        @(posedge clk) disable iff (!rst_n)

        (valid_q_d1 && txc_q_d1 == 8'h02) |-> (tx_block0_o[9:2] == 8'h00);

    endproperty

    a_error_btf: assert property(p_error_btf)

        else $error("[SVA-ENC-07] Error BTF != 0x00 at time %t", $time);



    // SVA-ENC-08: /T/ Lane0 BTF 为 0x87 (txc=0xFF, lane0=/T/, lane1-7=/I/)

    property p_term0_btf;

        @(posedge clk) disable iff (!rst_n)

        (valid_q_d1 && txc_q_d1 == XGMII_TXC_IDLE && txd_q_d1[7:0] == XGMII_CHAR_TERM &&
         txd_q_d1[63:8] == 56'h0707_0707_0707_07) |-> (tx_block0_o[9:2] == 8'h87);

    endproperty

    a_term0_btf: assert property(p_term0_btf)

        else $error("[SVA-ENC-08] /T/L0 BTF != 0x87 at time %t", $time);



    // SVA-ENC-09: /T/ Lane4 BTF 为 0xCC

    property p_term4_btf;

        @(posedge clk) disable iff (!rst_n)

        (valid_q_d1 && txc_q_d1 == XGMII_TXC_TERM_4B) |-> (tx_block0_o[9:2] == 8'hCC);

    endproperty

    a_term4_btf: assert property(p_term4_btf)

        else $error("[SVA-ENC-09] /T/L4 BTF != 0xCC at time %t", $time);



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

    cover_enc_error:  cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h00);

    cover_enc_term0:  cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h87);

    cover_enc_term7:  cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'hFF);

    cover_enc_4c4d:   cover property (@(posedge clk) tx_valid_o && tx_block0_o[9:2] == 8'h55);

`endif



`ifdef XSIM
    // txc=0x03 (2 控制 + 6 数据) 不属于 IEEE 802.3 Table 49-1 的任何块格式,
    //   10GBASE-R 数据通路不会产生, 编码器按非法 txc 走错误块 (BTF=0x00);
    //   用不可达断言防止后续误用。
    a_txc_03_unreachable: assert property (
        @(posedge clk) disable iff (!rst_n)
        xgmii_valid_i |-> (xgmii_txc_i != 8'h03)
    ) else $error("[pcs_64b66b_enc] txc=0x03 (2C+6D) is not a valid 10GBASE-R block format");
`endif

endmodule

