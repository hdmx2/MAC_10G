`timescale 1ns / 1ps
//=============================================================================
// reset_sync.sv — 多时钟域复位同步释放 (异步复位、3-FF同步释放)
// 项目: MAC_10G Phase 1
// Phase 1 审计修复: AS-04 (3-FF + ASYNC_REG 属性)
//=============================================================================

module reset_sync (
    input  logic clk_dst,
    input  logic async_rst_n_in,   // 异步复位输入 (低有效)
    output logic sync_rst_n_out    // 同步释放输出 (低有效)
);

    //=========================================================================
    // 3级FF同步释放链 (每级带 ASYNC_REG 属性)
    // 第1级：异步复位（捕获async_rst_n_in）
    // 第2~3级：同步释放到clk_dst时钟域
    // MI-042 修复: ASYNC_REG 属性标注在 logic 声明上 (而非 always_ff 块前)
    //   原代码将 (* ASYNC_REG *) 放在 always_ff 前，Vivado 未正确应用
    //   到各寄存器，导致 report_cdc 显示 "No ASYNC_REG"
    //   修复: 在每个 logic 声明上标注，确保 Vivado 正确识别
    //=========================================================================
    (* ASYNC_REG = "TRUE" *) logic sync_ff1;
    (* ASYNC_REG = "TRUE" *) logic sync_ff2;
    (* ASYNC_REG = "TRUE" *) logic sync_rst_n_out_r;

    always_ff @(posedge clk_dst or negedge async_rst_n_in) begin
        if (!async_rst_n_in) begin
            sync_ff1       <= 1'b0;
            sync_ff2       <= 1'b0;
            sync_rst_n_out_r <= 1'b0;
        end else begin
            sync_ff1       <= 1'b1;
            sync_ff2       <= sync_ff1;
            sync_rst_n_out_r <= sync_ff2;
        end
    end

    assign sync_rst_n_out = sync_rst_n_out_r;

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 同步释放脉冲 3~4 周期 (3-FF 同步链)
    // async_rst_n_in释放后，sync_rst_n_out应在3~4周期内释放
    // MI-042 修复: 添加 disable iff (!async_rst_n_in) 防止复位中途重新
    //   置位时断言误报 (原代码在循环复位/释放测试中产生 SVA 错误)
    property sync_release_timing;
        @(posedge clk_dst) disable iff (!async_rst_n_in)
        $rose(async_rst_n_in) |-> ##1 sync_ff1 ##1 sync_ff2 ##1 sync_rst_n_out;
    endproperty
    sync_release_check: assert property (sync_release_timing)
        else $error("[reset_sync] Sync release not within 3-4 cycles");

endmodule
