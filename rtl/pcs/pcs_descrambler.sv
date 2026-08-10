// ============================================================================
// pcs_descrambler — RED stub (WBS-3.3)
// 仅端口声明 + 全零输出，预期 TB FAIL
// ============================================================================

module pcs_descrambler (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] block_i,
    input  wire        valid_i,
    input  wire        bypass_i,
    output reg  [65:0] block_o,
    output reg         valid_o
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            block_o <= 66'h0;
            valid_o <= 1'b0;
        end else begin
            block_o <= 66'h0;
            valid_o <= 1'b0;
        end
    end

endmodule
