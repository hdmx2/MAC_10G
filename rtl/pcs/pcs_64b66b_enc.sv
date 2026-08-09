// ============================================================================
// pcs_64b66b_enc — 64B/66B 编码器 (WBS-3.1)
// TDD: GREEN — 完整 RTL，IEEE 802.3 Clause 49.2.4 编码表
// 接口: DD §1.2; 编码规则: DD §1.5 Table 1-3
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
    // IEEE 802.3-2018 Table 49-4: Block Type Field 编码
    reg [65:0] enc_block0;
    reg [65:0] enc_block1;

    always @* begin
        enc_block0 = 66'h0;
        enc_block1 = 66'h0;

        // 同步头默认为 10 (控制块)
        enc_block0[1:0] = 2'b10;

        casez (txc_q)
            // ── 纯数据块 (8×D) ──
            8'h00: begin
                enc_block0[1:0]  = 2'b01;          // SH=01
                enc_block0[65:2] = txd_q;           // 64-bit payload
            end

            // ── /S/ 起始块 (1C+7D) ──
            8'h80: begin
                case (txd_q[7:0])
                    8'hFB: enc_block0[9:2] = 8'h78;  // /S/ Start
                    8'h9C: enc_block0[9:2] = 8'h4B;  // /O/ Ordered Set
                    default: enc_block0[9:2] = 8'hFF; // Error
                endcase
                enc_block0[17:10] = txd_q[7:0];      // C0
                enc_block0[65:18] = txd_q[63:8];     // D1..D7
            end

            // ── /T/ 终止块 (txc 低 N 位 mask) ──
            8'h01: begin  // Lane0
                enc_block0[9:2]   = 8'h87;
                enc_block0[17:10] = txd_q[7:0];
            end
            8'h03: begin  // Lane1
                enc_block0[9:2]   = 8'h99;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
            end
            8'h07: begin  // Lane2
                enc_block0[9:2]   = 8'hAA;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
                enc_block0[33:26] = txd_q[23:16];
            end
            8'h0F: begin  // Lane3
                enc_block0[9:2]   = 8'hB4;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
                enc_block0[33:26] = txd_q[23:16];
                enc_block0[41:34] = txd_q[31:24];
            end
            8'h1F: begin  // Lane4
                enc_block0[9:2]   = 8'hCC;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
                enc_block0[33:26] = txd_q[23:16];
                enc_block0[41:34] = txd_q[31:24];
                enc_block0[49:42] = txd_q[39:32];
            end
            8'h3F: begin  // Lane5
                enc_block0[9:2]   = 8'hD2;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
                enc_block0[33:26] = txd_q[23:16];
                enc_block0[41:34] = txd_q[31:24];
                enc_block0[49:42] = txd_q[39:32];
                enc_block0[57:50] = txd_q[47:40];
            end
            8'h7F: begin  // Lane6
                enc_block0[9:2]   = 8'hE1;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
                enc_block0[33:26] = txd_q[23:16];
                enc_block0[41:34] = txd_q[31:24];
                enc_block0[49:42] = txd_q[39:32];
                enc_block0[57:50] = txd_q[47:40];
                enc_block0[65:58] = txd_q[55:48];
            end

            // ── 全 IDLE 帧间隙 (8×C) ──
            8'hFF: begin
                enc_block0[9:2]   = 8'h1E;
                enc_block0[17:10] = txd_q[7:0];
            end

            // ── 4C+4D ──
            8'hF0: begin
                enc_block0[9:2]   = 8'h55;
                enc_block0[17:10] = txd_q[7:0];    // C0
                enc_block0[25:18] = txd_q[15:8];   // C1
                enc_block0[33:26] = txd_q[23:16];  // C2
                enc_block0[41:34] = txd_q[31:24];  // C3
                enc_block0[65:42] = txd_q[63:32];  // D0-D3
            end

            // ── 3C+5D ──
            8'hE0: begin
                enc_block0[9:2]   = 8'h66;
                enc_block0[17:10] = txd_q[7:0];
                enc_block0[25:18] = txd_q[15:8];
                enc_block0[33:26] = txd_q[23:16];
                enc_block0[65:34] = txd_q[63:24];
            end

            // ── 无效 txc 模式 → 错误块 ──
            default: begin
                enc_block0[9:2] = 8'hFF;  // Error Block Type
            end

        endcase

        // tx_block1 暂不使用（单字模式）
        enc_block1 = 66'h0;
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

endmodule
