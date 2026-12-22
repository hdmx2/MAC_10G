`timescale 1ns / 1ps
//=============================================================================
// axis_if_rx.sv — AXI4-Stream 64-bit RX接口适配
// 项目: MAC_10G Phase 1
// 功能: FIFO侧 73-bit → 用户侧 64-bit + tkeep[7:0] + tlast
// MI-055 (CRT-106): 扩展到 73 位, 修正解包顺序, 传播 tlast
//=============================================================================

module axis_if_rx #(
    parameter int DATA_WIDTH = 64,
    parameter int KEEP_WIDTH = 8,
    parameter int FIFO_WIDTH = 73   // DATA_WIDTH + KEEP_WIDTH + 1 (tlast)
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // FIFO侧 (73-bit输入)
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
    // PERF-RX-LAT-64NS: 取消输出寄存器, 由 FIFO show-ahead 头字直驱 AXI-Stream
    //
    // 前移前 (MI-051-D 的寄存器化):
    //   FIFO rd_data(BRAM 输出寄存器) → data_r/valid_r (第 2 级寄存器) → m_axis_*
    //   即"FIFO 头字可见"与"AXIS tvalid"之间多出 1 个 s_axi 周期 (10ns)。
    //
    // 前移后:
    //   m_axis_tvalid = !fifo_empty        (empty 为 FIFO 内寄存器输出, 头字同沿可见)
    //   m_axis_tdata/tkeep/tlast = fifo_rd_data[...]  (FIFO 内已寄存的 show-ahead 头字)
    //   fifo_rd_en = m_axis_tvalid && m_axis_tready  (只在真正握手时 pop)
    //
    // AXI-Stream 背压语义保持:
    //   - tready 低 → 不 pop → rd_data 不变 → tdata/tkeep/tlast 稳定, tvalid 保持
    //   - 空 FIFO → tvalid=0, 不 pop (无下溢)
    //   - 复位: empty 复位值为 1 → tvalid=0, 不产生假拍
    //   - tlast/tkeep 未另行寄存, 与 tdata 同源同拍, 不会与数据失配
    //
    // 时序风险 (MI-051-D 当年正是因为 BRAM→端口 6.794ns/WNS-1.802ns 才加的这一级):
    //   当时 FIFO 的 rd_data 为 BRAM 直出 (组合); 现 cdc_async_fifo 的 FWFT 已改为
    //   "rd_data <= mem[rd_addr_next]" 注册输出, 路径变为 BRAM→rd_data 寄存器→端口,
    //   已无 BRAM 直通端口的长路径。但"rd_data 寄存器→顶层端口"仍是单级,
    //   必须在 Vivado 2020.2 综合/实现复核 WNS (见 DD §8.7 与实施说明)。
    //=========================================================================
    assign m_axis_tdata  = fifo_rd_data[63:0];
    assign m_axis_tkeep  = fifo_rd_data[71:64];
    assign m_axis_tlast  = fifo_rd_data[72];
    assign m_axis_tvalid = !fifo_empty;
    assign fifo_rd_en    = !fifo_empty && m_axis_tready;

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // valid-ready握手合规: 握手后若 FIFO 非空, 下一拍 valid 仍有效
    property valid_ready_handshake;
        @(posedge clk) disable iff (!rst_n)
        m_axis_tvalid && m_axis_tready && !fifo_empty |=> m_axis_tvalid;
    endproperty
    valid_ready_check: assert property (valid_ready_handshake);

    // 不空读: FIFO 空时不允许读
    property no_underflow;
        @(posedge clk) disable iff (!rst_n)
        fifo_empty |-> !fifo_rd_en;
    endproperty
    underflow_check: assert property (no_underflow);

    // tkeep连续性: valid 时 tkeep 不全 0
    // MI-065-DP: 允许 tlast=1 且 tkeep=0 的空尾拍 —
    //   rx_engine 在 ST_CHECK/ST_DROP 输出空 last beat 标记帧边界/整帧丢弃,
    //   原断言会把这个合法尾拍误判为协议违例。
    property tkeep_non_zero_on_valid;
        @(posedge clk) disable iff (!rst_n)
        (m_axis_tvalid && !m_axis_tlast) |-> m_axis_tkeep != '0;
    endproperty
    tkeep_check: assert property (tkeep_non_zero_on_valid);

    // 不空读 (pop 必须有数据)
    property pop_only_when_not_empty;
        @(posedge clk) disable iff (!rst_n)
        fifo_rd_en |-> !fifo_empty;
    endproperty
    pop_check: assert property (pop_only_when_not_empty);

`ifdef XSIM
    // PERF-RX-LAT-64NS: AXI-Stream 反压稳定性 (直驱后由 SVA 兜住)
    //   tvalid 拉高而 tready 未握手 → 下一拍 tdata/tkeep/tlast/tvalid 全部保持
    property p_hold_under_backpressure;
        @(posedge clk) disable iff (!rst_n)
        (m_axis_tvalid && !m_axis_tready) |=> (m_axis_tvalid &&
                                               $stable(m_axis_tdata) &&
                                               $stable(m_axis_tkeep) &&
                                               $stable(m_axis_tlast));
    endproperty
    hold_under_bp_check: assert property (p_hold_under_backpressure)
        else $error("[axis_if_rx] 反压期间 AXI-Stream 输出不稳定");

    // 不重复/不跳字: 本拍 pop 的头字必须就是本拍呈现给用户的数据
    property p_pop_data_expected;
        @(posedge clk) disable iff (!rst_n)
        fifo_rd_en |-> (m_axis_tdata == fifo_rd_data[63:0]) &&
                       (m_axis_tkeep == fifo_rd_data[71:64]) &&
                       (m_axis_tlast == fifo_rd_data[72]);
    endproperty
    pop_data_expected_check: assert property (p_pop_data_expected)
        else $error("[axis_if_rx] pop 拍数据与 FIFO 头字不一致 (重复/跳字)");
`endif

endmodule
