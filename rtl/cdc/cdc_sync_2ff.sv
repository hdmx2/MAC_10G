`timescale 1ns / 1ps
//=============================================================================
// cdc_sync_2ff.sv — 参数化多级FF同步器 (参数化位宽 N, 级数 SYNC_STAGES)
// 项目: MAC_10G Phase 1
// Phase 1 审计修复: AS-03 (参数化同步器级数 + ASYNC_REG 属性)
//=============================================================================

module cdc_sync_2ff #(
    parameter int N           = 1,    // 同步位宽 (1~32)
    parameter int SYNC_STAGES = 3     // 同步级数 (默认3-FF)
) (
    input  logic             clk_dst,
    input  logic             rst_n_dst,
    input  logic [N-1:0]     signal_in,
    output logic [N-1:0]     signal_out
);

    //=========================================================================
    // 参数化多级FF同步链 (每级带 ASYNC_REG 属性)
    // SYNC_STAGES=1 时直通，绕过同步链
    //=========================================================================
    generate
        if (SYNC_STAGES == 1) begin : gen_passthrough
            assign signal_out = signal_in;
        end else begin : gen_sync_chain
            // 同步FF链：sync_stage[0..SYNC_STAGES-1]
            // MI-042 修复: ASYNC_REG 属性标注在 reg 声明上 (而非 always_ff 块前)
            //   原代码将 (* ASYNC_REG *) 放在 always_ff 前，Vivado 未正确应用
            //   到数组元素，导致 report_cdc 显示 "No ASYNC_REG"
            //   修复: 在 logic 声明上标注，确保 Vivado 正确识别
            (* ASYNC_REG = "TRUE" *) logic [N-1:0] sync_stage [0:SYNC_STAGES-1];

            // 第0级 (直接采样 signal_in)
            always_ff @(posedge clk_dst or negedge rst_n_dst) begin
                if (!rst_n_dst)
                    sync_stage[0] <= '0;
                else
                    sync_stage[0] <= signal_in;
            end

            // 第1..SYNC_STAGES-1 级
            for (genvar i = 1; i < SYNC_STAGES; i++) begin : gen_stage
                always_ff @(posedge clk_dst or negedge rst_n_dst) begin
                    if (!rst_n_dst)
                        sync_stage[i] <= '0;
                    else
                        sync_stage[i] <= sync_stage[i-1];
                end
            end

            assign signal_out = sync_stage[SYNC_STAGES-1];
        end
    endgenerate

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // MI-061-B2 / CRT-201: 输出传播区间断言
    //   原断言 `##(SYNC_STAGES) $stable(signal_out)` 数学上无效:
    //     out(m) = in(m-SYNC_STAGES), 输入在 k 拍变化后, 输出恰在 k+S 拍
    //     传播该变化, 故 k+S 拍 $stable(signal_out) 必然为假 → 任何输入
    //     变化都误报 "Output not stable within N cycles"
    //   且 CDC 同步延迟存在 ±1 周期非确定性 (源/目的时钟沿相位关系)
    //   修复: 局部变量捕获变化值 val, 放宽为 ##[S:S+1] 区间断言
    generate
        if (SYNC_STAGES > 1) begin : gen_sva
            property output_propagates;
                logic [N-1:0] val;
                @(posedge clk_dst) disable iff (!rst_n_dst)
                // MI-061-B2: XSim 不支持 $changed+局部变量隐式时钟, 用显式比较
                ((signal_in != $past(signal_in)), val = signal_in)
                |-> ##[SYNC_STAGES:SYNC_STAGES+1] (signal_out == val);
            endproperty
            output_stable_check: assert property (output_propagates)
                else $error("[cdc_sync_2ff] Output failed to propagate input value within [%0d:%0d] cycles",
                            SYNC_STAGES, SYNC_STAGES+1);
        end
    endgenerate

    // 复位时输出为0
    property reset_output_zero;
        @(posedge clk_dst) disable iff (!rst_n_dst)
        !rst_n_dst |-> signal_out == '0;
    endproperty

endmodule
