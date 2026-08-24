`timescale 1ns / 1ps
//=============================================================================
// cdc_pulse_sync.sv — 脉冲同步器 (toggle-based, 单周期脉冲 CDC)
// 项目: MAC_10G MI-058-C5
//
// 原理: 源域每个输入脉冲翻转一个 toggle 寄存器; toggle 跨域后用 2-FF 同步;
//       目的域检测 toggle 的边沿, 产生单周期输出脉冲.
//       保证: 每个源脉冲 → 恰好一个目的脉冲 (无丢失/无重复), 前提是相邻
//       源脉冲间隔 ≥ 目的域 2 个同步周期.
//
// 用途: pma_link_down_pulse (pcs_clk, 单周期) → intr_ctrl (s_axi_aclk)
//       GJB 7400 CDC: 单周期脉冲跨域必须使用脉冲同步器, 不能用 2-FF 直采
//=============================================================================

module cdc_pulse_sync (
    // 源时钟域
    input  logic src_clk,
    input  logic src_rst_n,
    input  logic pulse_in,        // 源域单周期脉冲

    // 目的时钟域
    input  logic dst_clk,
    input  logic dst_rst_n,
    output logic pulse_out         // 目的域单周期脉冲
);

    //-------------------------------------------------------------------------
    // 源域: 脉冲 → toggle 翻转
    //-------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) logic toggle;

    always_ff @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n)
            toggle <= 1'b0;
        else if (pulse_in)
            toggle <= ~toggle;
    end

    //-------------------------------------------------------------------------
    // 目的域: toggle 2-FF 同步 + 边沿检测
    //-------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) logic toggle_sync_meta;
    (* ASYNC_REG = "TRUE" *) logic toggle_sync_d1;
    logic toggle_sync_d2;

    always_ff @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            toggle_sync_meta <= 1'b0;
            toggle_sync_d1   <= 1'b0;
            toggle_sync_d2   <= 1'b0;
        end else begin
            toggle_sync_meta <= toggle;       // 第 1 级 (metastable)
            toggle_sync_d1   <= toggle_sync_meta;  // 第 2 级 (stable)
            toggle_sync_d2   <= toggle_sync_d1;    // 边沿检测参考
        end
    end

    // 上升沿 + 下降沿均产生脉冲 (toggle 任一边沿 = 一个源脉冲)
    assign pulse_out = (toggle_sync_d1 ^ toggle_sync_d2);

    //=========================================================================
    // SVA 断言
    //=========================================================================
`ifdef XSIM
    // 输出脉冲为单周期
    a_pulse_oneshot: assert property (@(posedge dst_clk) disable iff (!dst_rst_n)
        pulse_out |=> !pulse_out)
        else $error("[cdc_pulse_sync] 输出脉冲非单周期");

    // 复位时输出为 0
    a_reset_zero: assert property (@(posedge dst_clk)
        !dst_rst_n |-> pulse_out == 1'b0)
        else $error("[cdc_pulse_sync] 复位时输出非 0");
`endif

endmodule
