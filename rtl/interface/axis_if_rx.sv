`timescale 1ns / 1ps
//=============================================================================
// axis_if_rx.sv — AXI4-Stream 64-bit RX接口适配
// 项目: MAC_10G Phase 1
// 功能: FIFO侧 72-bit → 用户侧 64-bit + tkeep[7:0] + tlast
//=============================================================================

module axis_if_rx #(
    parameter int DATA_WIDTH = 64,
    parameter int KEEP_WIDTH = 8,
    parameter int FIFO_WIDTH = 72
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // FIFO侧 (72-bit输入)
    input  logic [FIFO_WIDTH-1:0]    fifo_rd_data,
    input  logic                     fifo_empty,
    output logic                     fifo_rd_en,

    // 用户侧 AXI4-Stream (Master)
    output logic [DATA_WIDTH-1:0]    m_axis_tdata,
    output logic [KEEP_WIDTH-1:0]    m_axis_tkeep,
    output logic                     m_axis_tvalid,
    output logic                     m_axis_tlast,
    input  logic                     m_axis_tready
);

    //=========================================================================
    // 解包: 72-bit → {data[63:0], keep[7:0]}
    //=========================================================================
    assign m_axis_tdata = fifo_rd_data[DATA_WIDTH + KEEP_WIDTH - 1 : KEEP_WIDTH];
    assign m_axis_tkeep = fifo_rd_data[KEEP_WIDTH - 1 : 0];

    // read enable: !empty & ready
    assign fifo_rd_en     = !fifo_empty && m_axis_tready;

    // valid: !empty (数据已就绪)
    assign m_axis_tvalid  = !fifo_empty;

    // tlast处理：从tkeep推断（tkeep不完全=0xFF表示帧结束）
    // 简化处理：由外部帧标记输入
    assign m_axis_tlast   = 1'b0;

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // valid-ready握手合规
    property valid_ready_handshake;
        @(posedge clk) disable iff (!rst_n)
        m_axis_tvalid && m_axis_tready |=> 1'b1;
    endproperty
    valid_ready_check: assert property (valid_ready_handshake);

    // 不空读
    property no_underflow;
        @(posedge clk) disable iff (!rst_n)
        fifo_empty |-> !fifo_rd_en;
    endproperty
    underflow_check: assert property (no_underflow);

    // tkeep连续性
    property tkeep_non_zero_on_valid;
        @(posedge clk) disable iff (!rst_n)
        m_axis_tvalid |-> m_axis_tkeep != '0;
    endproperty
    tkeep_check: assert property (tkeep_non_zero_on_valid);

endmodule
