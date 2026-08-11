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
            logic [N-1:0] sync_stage [0:SYNC_STAGES-1];

            // 第0级 (直接采样 signal_in)，带 ASYNC_REG
            (* ASYNC_REG = "TRUE" *)
            always_ff @(posedge clk_dst or negedge rst_n_dst) begin
                if (!rst_n_dst)
                    sync_stage[0] <= '0;
                else
                    sync_stage[0] <= signal_in;
            end

            // 第1..SYNC_STAGES-1 级，每级带 ASYNC_REG
            for (genvar i = 1; i < SYNC_STAGES; i++) begin : gen_stage
                (* ASYNC_REG = "TRUE" *)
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
    // 输出延迟 (SYNC_STAGES~SYNC_STAGES+1) 周期稳定
    generate
        if (SYNC_STAGES > 1) begin : gen_sva
            property output_stable_after_sync;
                @(posedge clk_dst) disable iff (!rst_n_dst)
                $changed(signal_in) |->
                    ##(SYNC_STAGES) $stable(signal_out)
                    ##1 (signal_out == $past(signal_in, SYNC_STAGES));
            endproperty
            output_stable_check: assert property (output_stable_after_sync)
                else $error("[cdc_sync_2ff] Output not stable within %0d cycles", SYNC_STAGES+1);
        end
    endgenerate

    // 复位时输出为0
    property reset_output_zero;
        @(posedge clk_dst) disable iff (!rst_n_dst)
        !rst_n_dst |-> signal_out == '0;
    endproperty

endmodule
