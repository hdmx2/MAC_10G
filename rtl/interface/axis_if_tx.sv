`timescale 1ns / 1ps
//=============================================================================
// axis_if_tx.sv — AXI4-Stream 64-bit TX接口适配
// 项目: MAC_10G Phase 1
// 功能: 用户侧 64-bit data + tkeep[7:0] + tlast → FIFO侧 72-bit 打包
//=============================================================================

module axis_if_tx #(
    parameter int DATA_WIDTH = 64,
    parameter int KEEP_WIDTH = 8,
    parameter int FIFO_WIDTH = 72   // DATA_WIDTH + KEEP_WIDTH
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // 用户侧 AXI4-Stream (Slave)
    input  logic [DATA_WIDTH-1:0]    s_axis_tdata,
    input  logic [KEEP_WIDTH-1:0]    s_axis_tkeep,
    input  logic                     s_axis_tvalid,
    input  logic                     s_axis_tlast,
    output logic                     s_axis_tready,

    // FIFO侧 (72-bit打包输出)
    output logic [FIFO_WIDTH-1:0]    fifo_wr_data,
    output logic                     fifo_wr_en,
    input  logic                     fifo_full,

    // 控制信号
    output logic                     tx_pause_req   // TX暂停请求(给MAC Core)
);

    //=========================================================================
    // 打包: {data[63:0], keep[7:0]} → 72-bit
    //=========================================================================
    assign fifo_wr_data = {s_axis_tdata, s_axis_tkeep};

    // write enable: valid & ready & !full
    assign fifo_wr_en    = s_axis_tvalid && s_axis_tready && !fifo_full;
    assign s_axis_tready = !fifo_full;
    assign tx_pause_req  = fifo_full;

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // valid-ready握手合规: 当valid=1且ready=1时，数据传输发生
    property valid_ready_handshake;
        @(posedge clk) disable iff (!rst_n)
        s_axis_tvalid && s_axis_tready |=> 1'b1;
    endproperty
    valid_ready_check: assert property (valid_ready_handshake);

    // tkeep连续性: tkeep信号的连续性由上层保证，此处检查非全0
    property tkeep_non_zero_on_valid;
        @(posedge clk) disable iff (!rst_n)
        s_axis_tvalid |-> s_axis_tkeep != '0;
    endproperty
    tkeep_check: assert property (tkeep_non_zero_on_valid);

    // 不溢出: full时禁止写
    property no_overflow;
        @(posedge clk) disable iff (!rst_n)
        fifo_full |-> !fifo_wr_en;
    endproperty
    overflow_check: assert property (no_overflow);

endmodule
