`timescale 1ns / 1ps
//=============================================================================
// axis_if_rx.sv — AXI4-Stream 64-bit RX接口适配
// 项目: MAC_10G Phase 1
// 功能: FIFO侧 74-bit → 用户侧 64-bit + tkeep[7:0] + tlast + tuser
// MI-055 (CRT-106): 扩展到 73 位, 修正解包顺序, 传播 tlast
// P1-05: 扩展到 74 位, [73]=tuser 错误位 — 区分 0 字节正常帧尾拍 与 整帧丢弃界标
//=============================================================================

module axis_if_rx #(
    parameter int DATA_WIDTH = 64,
    parameter int KEEP_WIDTH = 8,
    parameter int FIFO_WIDTH = 74   // DATA_WIDTH + KEEP_WIDTH + 1 (tlast) + 1 (tuser)
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // FIFO侧 (74-bit输入)
    input  logic [FIFO_WIDTH-1:0]    fifo_rd_data,
    input  logic                     fifo_empty,
    output logic                     fifo_rd_en,

    // 用户侧 AXI4-Stream (Master)
    output logic [DATA_WIDTH-1:0]    m_axis_tdata,
    output logic [KEEP_WIDTH-1:0]    m_axis_tkeep,
    output logic                     m_axis_tvalid,
    output logic                     m_axis_tlast,
    output logic                     m_axis_tuser,
    input  logic                     m_axis_tready
);

    //=========================================================================
    // MI-051-D: 输出寄存器化 (打断 BRAM FIFO → 顶层端口长组合路径)
    //   关键路径: u_rx_cdc/mem_reg_bram_27/CLKBWRCLK → m_axis_rx_tdata[22]
    //   原延迟: 6.794ns (logic 3.353ns + route 3.441ns), WNS=-1.802ns
    //   优化: 加 1 级寄存器, 切分为 BRAM→reg (单周期) + reg→port (短路径)
    //   模式: FWFT 风格 (FIFO 头部预取到寄存器), 握手协议保持兼容
    //=========================================================================
    logic [DATA_WIDTH-1:0] data_r;
    logic [KEEP_WIDTH-1:0] keep_r;
    logic                  valid_r;
    logic                  last_r;   // MI-055: tlast 寄存器
    logic                  user_r;   // P1-05: tuser 寄存器

    // 预取条件: 输出寄存器空闲, 或当前数据被消费
    wire pop_fifo = !fifo_empty && (!valid_r || (valid_r && m_axis_tready));

    assign fifo_rd_en = pop_fifo;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_r <= 1'b0;
            data_r  <= '0;
            keep_r  <= '0;
            last_r  <= 1'b0;
            user_r  <= 1'b0;
        end else if (pop_fifo) begin
            // FWFT: fifo_rd_data 已是头部数据, 直接打入寄存器
            // MI-055 (CRT-106 P0-024): 修正解包顺序
            //   [73]=tuser, [72]=tlast, [71:64]=tkeep, [63:0]=tdata
            valid_r <= 1'b1;
            data_r  <= fifo_rd_data[63:0];
            keep_r  <= fifo_rd_data[71:64];
            last_r  <= fifo_rd_data[72];
            user_r  <= fifo_rd_data[73];   // P1-05
        end else if (valid_r && m_axis_tready) begin
            // 已消费但 FIFO 空, 无新数据
            valid_r <= 1'b0;
            last_r  <= 1'b0;
            user_r  <= 1'b0;
        end
    end

    assign m_axis_tdata  = data_r;
    assign m_axis_tkeep  = keep_r;
    assign m_axis_tvalid = valid_r;
    // MI-055 (CRT-106 P0-022): 从 FIFO 传播 tlast (原硬编码 1'b0)
    assign m_axis_tlast  = last_r;
    // P1-05: tuser=1 表示本帧在 MAC RX 边界被整帧丢弃
    assign m_axis_tuser  = user_r;

    //=========================================================================
    // SVA 断言 (MI-051-D: 适配寄存器化输出)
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

    // MI-051-D 新增: 寄存器化预取合规 — pop_fifo 必须配合 !fifo_empty
    property pop_only_when_not_empty;
        @(posedge clk) disable iff (!rst_n)
        fifo_rd_en |-> !fifo_empty;
    endproperty
    pop_check: assert property (pop_only_when_not_empty);

`ifdef XSIM
    // MI-065-DP: rd_en |=> rd_data == 期望字
    //   FIFO 已改为真正 show-ahead + post-pop empty, 弹出后一拍输出寄存器
    //   必须等于弹出时 FIFO 给出的期望字; 违反即为重复字/跳字。
    property p_pop_data_expected;
        @(posedge clk) disable iff (!rst_n)
        fifo_rd_en |=> (data_r == $past(fifo_rd_data));
    endproperty
    pop_data_expected_check: assert property (p_pop_data_expected)
        else $error("[axis_if_rx] rd_en |=> rd_data == 期望字 失配 (重复/跳字)");
`endif

endmodule
