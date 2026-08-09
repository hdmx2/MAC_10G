// ============================================================================
// pcs_64b66b_dec — 64B/66B 解码器 (WBS-3.2)
// TDD: RED STUB — 全 0 输出，预期 TB FAIL
// 接口符合 DD §2.2 Table 2-1
// ============================================================================

module pcs_64b66b_dec (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] rx_block_i,
    input  wire        rx_valid_i,
    input  wire        block_lock_i,
    output reg  [63:0] xgmii_rxd_o,
    output reg  [7:0]  xgmii_rxc_o,
    output reg         sh_err_o,
    output reg         ctrl_err_o,
    output reg         dec_busy_o
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_rxd_o <= 64'h0;
            xgmii_rxc_o <= 8'h0;
            sh_err_o    <= 1'b0;
            ctrl_err_o  <= 1'b0;
            dec_busy_o  <= 1'b0;
        end else begin
            xgmii_rxd_o <= 64'h0;
            xgmii_rxc_o <= 8'h0;
            sh_err_o    <= 1'b0;
            ctrl_err_o  <= 1'b0;
            dec_busy_o  <= 1'b0;
        end
    end

endmodule
