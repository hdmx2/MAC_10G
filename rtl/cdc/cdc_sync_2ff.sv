//=============================================================================
// cdc_sync_2ff.sv — 2-FF同步器 (参数化位宽 N=1~32)
// 项目: MAC_10G Phase 1
//=============================================================================

module cdc_sync_2ff #(
    parameter int N = 1  // 同步位宽 (1~32)
) (
    input  logic             clk_dst,
    input  logic             rst_n_dst,
    input  logic [N-1:0]     signal_in,
    output logic [N-1:0]     signal_out
);

    //=========================================================================
    // 2级FF同步链
    //=========================================================================
    logic [N-1:0] sync_ff1;

    always_ff @(posedge clk_dst or negedge rst_n_dst) begin
        if (!rst_n_dst) begin
            sync_ff1   <= '0;
            signal_out <= '0;
        end else begin
            sync_ff1   <= signal_in;
            signal_out <= sync_ff1;
        end
    end

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 输出延迟2~3周期稳定（从输入变化开始计数）
    // 输入变化后第2拍：sync_ff1捕获；第3拍：signal_out稳定
    property output_stable_after_sync;
        @(posedge clk_dst) disable iff (!rst_n_dst)
        $changed(signal_in) |-> ##2 $stable(signal_out) ##1 (signal_out == $past(signal_in, 2));
    endproperty
    output_stable_check: assert property (output_stable_after_sync)
        else $error("[cdc_sync_2ff] Output not stable within 3 cycles");

    // 复位时输出为0
    property reset_output_zero;
        @(posedge clk_dst) disable iff (!rst_n_dst)
        !rst_n_dst |-> signal_out == '0;
    endproperty

endmodule
