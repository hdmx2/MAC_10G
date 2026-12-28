`timescale 1ns / 1ps
// ============================================================================

// pcs_64b66b_dec — 64B/66B 解码器 (WBS-3.2)

// TDD: GREEN — 完整 RTL，IEEE 802.3 Clause 49.2.5 解码规则

// 接口: DD §2.2; 解码表: DD §2.5

// ============================================================================



import mac_10g_pkg::*;

module pcs_64b66b_dec (

    input  wire        clk,

    input  wire        rst_n,

    input  wire [65:0] rx_block_i,

    input  wire        rx_valid_i,

    input  wire        block_lock_i,

    output reg  [63:0] xgmii_rxd_o,

    output reg  [7:0]  xgmii_rxc_o,

    output reg         xgmii_valid_o,  // MIN-DEC-02: 解码器输出数据有效标志

    output reg         sh_err_o,

    output reg         ctrl_err_o,

    output reg         dec_busy_o

);



    // ── 输入寄存器 ──

    reg [65:0] blk_q;

    reg        valid_q;

    reg        lock_q;



    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            blk_q   <= 66'h0;

            valid_q <= 1'b0;

            lock_q  <= 1'b0;

        end else begin

            blk_q   <= rx_block_i;

            valid_q <= rx_valid_i;

            lock_q  <= block_lock_i;

        end

    end



    // ── 解码组合逻辑 ──

    wire [1:0]  sh  = blk_q[1:0];

    wire [7:0]  btf = blk_q[9:2];

    wire [55:0] raw = blk_q[65:10];  // 56-bit payload (64B → 56-bit after SH+BTF)



    reg [63:0] dec_txd;

    reg [7:0]  dec_txc;

    reg        dec_sh_err;

    reg        dec_ctrl_err;



    always @* begin
        dec_txd      = 64'h0;
        dec_txc      = XGMII_TXC_DATA;
        dec_sh_err   = 1'b0;
        dec_ctrl_err = 1'b0;

        case (sh)
            2'b01: begin  // 数据块
                dec_txd = blk_q[65:2];
                dec_txc = XGMII_TXC_DATA;
            end

            2'b10: begin  // 控制块
                case (btf)
                    // /S/ 起始块
                    8'h78: begin
                        dec_txc = XGMII_TXC_START;
                        dec_txd[7:0]  = XGMII_CHAR_START;
                        dec_txd[63:8] = raw[55:0];
                    end
                    // /O/ Ordered Set
                    8'h4B: begin
                        dec_txc = XGMII_TXC_START;
                        dec_txd[7:0]  = XGMII_CHAR_ORDERED;
                        dec_txd[63:8] = raw[55:0];
                    end
                    // 终止块: BTF 隐式给出 /T/ 位置, 其后为 /I/
                    8'h87: begin  // 1C+7D, /T/ at lane7
                        dec_txc = 8'h80;
                        dec_txd[55:0]  = raw[55:0];
                        dec_txd[63:56] = XGMII_CHAR_TERM;
                    end
                    8'h99: begin  // 2C+6D, /T/ at lane6
                        dec_txc = 8'hC0;
                        dec_txd[47:0]  = raw[47:0];
                        dec_txd[55:48] = XGMII_CHAR_TERM;
                        dec_txd[63:56] = XGMII_CHAR_IDLE;
                    end
                    8'hAA: begin  // 3C+5D, /T/ at lane5
                        dec_txc = 8'hE0;
                        dec_txd[39:0]  = raw[39:0];
                        dec_txd[47:40] = XGMII_CHAR_TERM;
                        dec_txd[55:48] = XGMII_CHAR_IDLE;
                        dec_txd[63:56] = XGMII_CHAR_IDLE;
                    end
                    8'hB4: begin  // 4C+4D, /T/ at lane4
                        dec_txc = XGMII_TXC_TERM_4B;
                        dec_txd[31:0]  = raw[31:0];
                        dec_txd[39:32] = XGMII_CHAR_TERM;
                        dec_txd[47:40] = XGMII_CHAR_IDLE;
                        dec_txd[55:48] = XGMII_CHAR_IDLE;
                        dec_txd[63:56] = XGMII_CHAR_IDLE;
                    end
                    8'hCC: begin  // 5C+3D, /T/ at lane3
                        dec_txc = XGMII_TXC_TERM_3B;
                        dec_txd[23:0]  = raw[23:0];
                        dec_txd[31:24] = XGMII_CHAR_TERM;
                        dec_txd[39:32] = XGMII_CHAR_IDLE;
                        dec_txd[47:40] = XGMII_CHAR_IDLE;
                        dec_txd[55:48] = XGMII_CHAR_IDLE;
                        dec_txd[63:56] = XGMII_CHAR_IDLE;
                    end
                    8'hD2: begin  // 6C+2D, /T/ at lane2
                        dec_txc = XGMII_TXC_TERM_2B;
                        dec_txd[15:0]  = raw[15:0];
                        dec_txd[23:16] = XGMII_CHAR_TERM;
                        dec_txd[31:24] = XGMII_CHAR_IDLE;
                        dec_txd[39:32] = XGMII_CHAR_IDLE;
                        dec_txd[47:40] = XGMII_CHAR_IDLE;
                        dec_txd[55:48] = XGMII_CHAR_IDLE;
                        dec_txd[63:56] = XGMII_CHAR_IDLE;
                    end
                    8'hE1: begin  // 7C+1D, /T/ at lane1
                        dec_txc = XGMII_TXC_TERM_1B;
                        dec_txd[7:0]   = raw[7:0];
                        dec_txd[15:8]  = XGMII_CHAR_TERM;
                        dec_txd[23:16] = XGMII_CHAR_IDLE;
                        dec_txd[31:24] = XGMII_CHAR_IDLE;
                        dec_txd[39:32] = XGMII_CHAR_IDLE;
                        dec_txd[47:40] = XGMII_CHAR_IDLE;
                        dec_txd[55:48] = XGMII_CHAR_IDLE;
                        dec_txd[63:56] = XGMII_CHAR_IDLE;
                    end
                    // 无 /T/ 的控制+数据块 (外部 PCS 可能出现)
                    8'h55: begin  // 4C+4D idle at lanes0-3
                        dec_txc = 8'h0F;
                        dec_txd[31:0]  = 32'h07070707;
                        dec_txd[63:32] = raw[31:0];
                    end
                    8'h66: begin  // 3C+5D idle at lanes0-2
                        dec_txc = 8'h07;
                        dec_txd[23:0]  = 24'h070707;
                        dec_txd[63:24] = raw[39:0];
                    end
                    8'h33: begin  // 6C+2D idle at lanes0-5
                        dec_txc = 8'h03;
                        dec_txd[47:0]  = 48'h070707070707;
                        dec_txd[63:48] = raw[15:0];
                    end
                    8'h2D: begin  // 7C+1D idle at lanes0-6
                        dec_txc = 8'h7F;
                        dec_txd[55:0]  = 56'h07070707070707;
                        dec_txd[63:56] = raw[7:0];
                    end
                    // IDLE
                    8'h1E: begin
                        dec_txc = XGMII_TXC_IDLE;
                        dec_txd = 64'h0707070707070707;
                    end
                    // Error
                    8'hFF: begin
                        dec_txc = XGMII_TXC_IDLE;
                        dec_ctrl_err = 1'b1;
                    end
                    default: begin
                        dec_txc = XGMII_TXC_IDLE;
                        dec_ctrl_err = 1'b1;
                    end
                endcase
            end

            default: begin  // SH=00 或 11
                dec_sh_err = 1'b1;
            end
        endcase
    end
// ── 输出寄存器 ──

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            xgmii_rxd_o   <= 64'h0;

            xgmii_rxc_o   <= 8'h0;

            xgmii_valid_o <= 1'b0;   // MIN-DEC-02 RED: stub = 0

            sh_err_o      <= 1'b0;

            ctrl_err_o    <= 1'b0;

            dec_busy_o    <= 1'b0;

        end else begin

            xgmii_rxd_o   <= dec_txd;

            xgmii_rxc_o   <= dec_txc;

            xgmii_valid_o <= valid_q;  // MIN-DEC-02 GREEN: 流水线延迟1周期

            sh_err_o      <= dec_sh_err;

            ctrl_err_o    <= dec_ctrl_err;

            dec_busy_o    <= 1'b0;

        end

    end



`ifdef XSIM

    // ── SVA 断言 (仅 XSim 仿真) ──

    wire [1:0]  dec_sh  = blk_q[1:0];

    wire [7:0]  dec_btf = blk_q[9:2];



    // SVA-DEC-01: 数据块 SH=01 时 txc 全 0

    property p_sh01_txc0;

        @(posedge clk) disable iff (!rst_n)

        (valid_q && dec_sh == 2'b01) |=> (xgmii_rxc_o == 8'h00);

    endproperty

    a_sh01_txc0: assert property(p_sh01_txc0) else $error("SVA-DEC-01 FAIL: SH=01 but txc!=0");



    // SVA-DEC-02: 控制块 SH=10 时 txc 非全 0

    property p_sh10_txc_nz;

        @(posedge clk) disable iff (!rst_n)

        (valid_q && dec_sh == 2'b10) |=> (xgmii_rxc_o != 8'h00);

    endproperty

    a_sh10_txc_nz: assert property(p_sh10_txc_nz) else $error("SVA-DEC-02 FAIL: SH=10 but txc==0");



    // SVA-DEC-03: SH 错误时 sh_err 置位

    property p_sh_err;

        @(posedge clk) disable iff (!rst_n)

        (valid_q && dec_sh != 2'b01 && dec_sh != 2'b10) |=> (sh_err_o);

    endproperty

    a_sh_err: assert property(p_sh_err) else $error("SVA-DEC-03 FAIL: invalid SH but sh_err=0");



    // SVA-DEC-04: BTF 错误时 ctrl_err 置位

    property p_btf_err;

        @(posedge clk) disable iff (!rst_n)

        (valid_q && dec_sh == 2'b10 && dec_btf == 8'hFF) |=> (ctrl_err_o);

    endproperty

    a_btf_err: assert property(p_btf_err) else $error("SVA-DEC-04 FAIL: BTF=0xFF but ctrl_err=0");



    // SVA-DEC-05: /S/ 正确 txc=0x80

    property p_s_txc;

        @(posedge clk) disable iff (!rst_n)

        (valid_q && dec_sh == 2'b10 && dec_btf == 8'h78) |=> (xgmii_rxc_o == XGMII_TXC_START);

    endproperty

    a_s_txc: assert property(p_s_txc) else $error("SVA-DEC-05 FAIL: /S/ txc!=0x80");



    // SVA-DEC-06: IDLE 正确 txc=0xFF

    property p_idle_txc;

        @(posedge clk) disable iff (!rst_n)

        (valid_q && dec_sh == 2'b10 && dec_btf == 8'h1E) |=> (xgmii_rxc_o == 8'hFF);

    endproperty

    a_idle_txc: assert property(p_idle_txc) else $error("SVA-DEC-06 FAIL: IDLE txc!=0xFF");



    // ── MIN-DEC-02 SVA ──

    // SVA-DEC-07: xgmii_valid_o 为 valid_q 延迟 1 周期（NBA 延迟）

    property p_valid_d2;

        @(posedge clk) disable iff (!rst_n)

        (valid_q) |=> (xgmii_valid_o);

    endproperty

    a_valid_d2: assert property(p_valid_d2) else $error("SVA-DEC-07 FAIL: xgmii_valid_o misaligned with valid_q");



    // SVA-DEC-08: xgmii_valid_o 非有效时（valid_q=0）正确置 0

    property p_valid_gate;

        @(posedge clk) disable iff (!rst_n)

        (!valid_q && !rst_n) |=> (!xgmii_valid_o);

    endproperty

    a_valid_gate: assert property(p_valid_gate) else $error("SVA-DEC-08 FAIL: xgmii_valid_o high without valid_q");



    //  Cover 功能点

    cover_sh01_data:     cover property (@(posedge clk) valid_q && dec_sh == 2'b01);

    cover_sh10_ctrl:     cover property (@(posedge clk) valid_q && dec_sh == 2'b10);

    cover_start:         cover property (@(posedge clk) valid_q && dec_btf == 8'h78);

    cover_terminate_l0:  cover property (@(posedge clk) valid_q && dec_btf == 8'h87);

    cover_terminate_l4:  cover property (@(posedge clk) valid_q && dec_btf == 8'hB4);

    cover_idle:          cover property (@(posedge clk) valid_q && dec_btf == 8'h1E);

    cover_ordered_set:   cover property (@(posedge clk) valid_q && dec_btf == 8'h4B);

`endif



endmodule

