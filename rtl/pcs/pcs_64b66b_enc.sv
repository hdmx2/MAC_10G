// ============================================================================
// pcs_64b66b_enc — 64B/66B 编码器 (WBS-3.1)
// TDD: RED STUB — 全 0 输出，预期 TB FAIL
// 接口符合 DD §1.2 Table 1-1
// ============================================================================

module pcs_64b66b_enc (
    input  wire        clk,
    input  wire        rst_n,
    // XGMII 输入 (xgmii_clk域, 8 lanes)
    input  wire [63:0] xgmii_txd_i,
    input  wire [7:0]  xgmii_txc_i,
    input  wire        xgmii_valid_i,
    // 66-bit 编码输出
    output reg  [65:0] tx_block0_o,
    output reg  [65:0] tx_block1_o,
    output reg         tx_valid_o,
    output reg         enc_busy_o
);

    // ── RED STUB: 全部输出固定 0 ──
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_block0_o <= 66'h0;
            tx_block1_o <= 66'h0;
            tx_valid_o  <= 1'b0;
            enc_busy_o  <= 1'b0;
        end else begin
            tx_block0_o <= 66'h0;
            tx_block1_o <= 66'h0;
            tx_valid_o  <= 1'b0;
            enc_busy_o  <= 1'b0;
        end
    end

endmodule
