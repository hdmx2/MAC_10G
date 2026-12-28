`timescale 1ns / 1ps
//=============================================================================
// OBSOLETE (0015): 顶层未例化，仅自身 TB 使用；已从综合/回归清单移除，勿新增引用。
// clk_gen.sv — 时钟生成模块 (参数化分频/倍频配置寄存器接口)
// 项目: MAC_10G Phase 1
//=============================================================================

module clk_gen #(
    parameter int CLK_DIV_MAX = 16  // 最大分频系数
) (
    input  logic                    clk_in,         // 输入时钟
    input  logic                    clk_rst_n,      // 复位(低有效)

    // 配置寄存器接口
    input  logic [7:0]              cfg_div_ratio,  // 分频系数 (≥1)
    input  logic                    cfg_clk_en,     // 时钟使能
    input  logic                    cfg_bypass,     // 旁路模式 (clk_out=clk_in)

    // 输出时钟
    output logic                    clk_out,        // 分频输出
    output logic                    clk_out_2x,     // 2倍频输出(门控占位)
    output logic                    clk_locked      // 时钟锁定(复位后稳定指示)
);

    //=========================================================================
    // 分频计数器
    //=========================================================================
    logic [$clog2(CLK_DIV_MAX):0] div_cnt;
    logic                          clk_out_int;
    logic [7:0]                    div_ratio_eff;  // 有效分频系数

    // 分频系数限制: 最小=1(直通), 最大=CLK_DIV_MAX
    assign div_ratio_eff = (cfg_div_ratio == 8'd0) ? 8'd1 :
                           (cfg_div_ratio > CLK_DIV_MAX) ? CLK_DIV_MAX :
                           cfg_div_ratio;

    always_ff @(posedge clk_in or negedge clk_rst_n) begin
        if (!clk_rst_n) begin
            div_cnt     <= '0;
            clk_out_int <= 1'b0;
        end else if (cfg_clk_en) begin
            if (div_cnt >= (div_ratio_eff >> 1)) begin
                div_cnt     <= '0;
                clk_out_int <= ~clk_out_int;
            end else begin
                div_cnt <= div_cnt + 1'b1;
            end
        end
    end

    //=========================================================================
    // 锁定指示 (复位后延迟数个周期)
    //=========================================================================
    logic [3:0] lock_cnt;

    always_ff @(posedge clk_in or negedge clk_rst_n) begin
        if (!clk_rst_n) begin
            lock_cnt   <= '0;
            clk_locked <= 1'b0;
        end else begin
            if (lock_cnt < 4'hF) begin
                lock_cnt <= lock_cnt + 1'b1;
            end
            clk_locked <= (lock_cnt >= 4'd8);  // 8周期后锁定
        end
    end

    //=========================================================================
    // 输出选择
    //=========================================================================
    assign clk_out = cfg_bypass ? clk_in : clk_out_int;

    // 2x输出 (占位，实际倍频需MMCM/PLL)
    assign clk_out_2x = 1'b0;

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 复位时输出=0
    property reset_out_low;
        @(posedge clk_in)
        !clk_rst_n |-> clk_out == 1'b0;
    endproperty
    reset_out_low_check: assert property (reset_out_low)
        else $error("[clk_gen] clk_out not low during reset");

endmodule
