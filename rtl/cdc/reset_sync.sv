//=============================================================================
// reset_sync.sv — 多时钟域复位同步释放 (异步复位、同步释放)
// 项目: MAC_10G Phase 1
//=============================================================================

module reset_sync (
    input  logic clk_dst,
    input  logic async_rst_n_in,   // 异步复位输入 (低有效)
    output logic sync_rst_n_out    // 同步释放输出 (低有效)
);

    //=========================================================================
    // 2级FF同步释放链
    // 第1级：异步复位（捕获async_rst_n_in）
    // 第2级：同步释放到clk_dst时钟域
    //=========================================================================
    logic sync_ff1;

    always_ff @(posedge clk_dst or negedge async_rst_n_in) begin
        if (!async_rst_n_in) begin
            sync_ff1       <= 1'b0;
            sync_rst_n_out <= 1'b0;
        end else begin
            sync_ff1       <= 1'b1;
            sync_rst_n_out <= sync_ff1;
        end
    end

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 同步释放脉冲 2~3 周期
    // async_rst_n_in释放后，sync_rst_n_out应在2~3周期内释放
    property sync_release_timing;
        @(posedge clk_dst)
        $rose(async_rst_n_in) |-> ##1 sync_ff1 ##1 sync_rst_n_out;
    endproperty
    sync_release_check: assert property (sync_release_timing)
        else $error("[reset_sync] Sync release not within 2-3 cycles");

endmodule
