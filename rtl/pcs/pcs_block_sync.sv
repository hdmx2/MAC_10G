// ============================================================================
// pcs_block_sync — 块同步 FSM (WBS-3.5)
// TDD: RED STUB — 全 0 输出，预期 TB FAIL
// 接口: DD §6.2; FSM 六态: LOCK_0→…→LOCK_5→UNLOCK
// ============================================================================

module pcs_block_sync (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] rx_block_i,
    input  wire        block_valid_i,
    output reg         block_lock_o,
    output reg  [5:0]  sync_offset_o,
    output reg  [65:0] aligned_block_o,
    output reg         aligned_valid_o,
    output reg         sh_valid_o,
    output reg         sh_invalid_o
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            block_lock_o    <= 1'b0;
            sync_offset_o   <= 6'h0;
            aligned_block_o <= 66'h0;
            aligned_valid_o <= 1'b0;
            sh_valid_o      <= 1'b0;
            sh_invalid_o    <= 1'b0;
        end else begin
            block_lock_o    <= 1'b0;
            sync_offset_o   <= 6'h0;
            aligned_block_o <= 66'h0;
            aligned_valid_o <= 1'b0;
            sh_valid_o      <= 1'b0;
            sh_invalid_o    <= 1'b0;
        end
    end

endmodule
