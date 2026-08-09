// ============================================================================
// pcs_scrambler — 自同步加扰器 RED (WBS-3.4)
// G(x) = x^58 + x^39 + 1, IEEE 802.3 Clause 49.2.6
// RED stub: 全零输出，用于验证 TB 编译与 FAIL 预期
// ============================================================================

module pcs_scrambler (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] block_i,
    input  wire        valid_i,
    input  wire        bypass_i,
    output reg  [65:0] block_o,
    output reg         valid_o
);

    reg [57:0] lfsr;  // dummy for TB/SVA compilation

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr    <= 58'h0;
            block_o <= 66'h0;
            valid_o <= 1'b0;
        end else begin
            lfsr    <= 58'h0;
            block_o <= 66'h0;
            valid_o <= valid_i;
        end
    end

endmodule
