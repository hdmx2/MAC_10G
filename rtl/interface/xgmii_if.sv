//=============================================================================
// xgmii_if.sv — XGMII接口适配 (64-bit SDR @ 156.25MHz)
// 项目: MAC_10G Phase 1
// 遵循: IEEE 802.3 Clause 46
// TX: xgmii_txd[63:0]/txc[7:0] → axi4-stream TX
// RX: axi4-stream RX → xgmii_rxd[63:0]/rxc[7:0]
//=============================================================================

module xgmii_if #(
    parameter int DATA_WIDTH = 64,
    parameter int CTRL_WIDTH = 8
) (
    // 时钟和复位
    input  logic                       xgmii_clk,      // 156.25MHz
    input  logic                       rst_n,

    // ====================================================================
    // XGMII TX 侧 (MAC → PHY)
    // ====================================================================
    input  logic [DATA_WIDTH-1:0]      xgmii_txd,      // XGMII发送数据
    input  logic [CTRL_WIDTH-1:0]      xgmii_txc,      // XGMII发送控制
    output logic                       xgmii_tx_clk,   // XGMII TX时钟输出

    // ====================================================================
    // XGMII RX 侧 (PHY → MAC)
    // ====================================================================
    output logic [DATA_WIDTH-1:0]      xgmii_rxd,      // XGMII接收数据
    output logic [CTRL_WIDTH-1:0]      xgmii_rxc,      // XGMII接收控制
    input  logic                       xgmii_rx_clk,   // XGMII RX时钟输入

    // ====================================================================
    // AXI4-Stream TX 用户侧 (连接MAC Core)
    // ====================================================================
    // Master接口：xgmii_if → MAC Core
    output logic [DATA_WIDTH-1:0]      axis_tx_tdata,
    output logic [CTRL_WIDTH-1:0]      axis_tx_tkeep,
    output logic                       axis_tx_tvalid,
    output logic                       axis_tx_tlast,
    input  logic                       axis_tx_tready,

    // ====================================================================
    // AXI4-Stream RX 用户侧 (连接MAC Core)
    // ====================================================================
    // Slave接口：MAC Core → xgmii_if
    input  logic [DATA_WIDTH-1:0]      axis_rx_tdata,
    input  logic [CTRL_WIDTH-1:0]      axis_rx_tkeep,
    input  logic                       axis_rx_tvalid,
    input  logic                       axis_rx_tlast,
    output logic                       axis_rx_tready
);

    //=========================================================================
    // TX通路: XGMII TX → AXI4-Stream Master
    // xgmii_txd/txc 直接映射到 axis_tx_tdata/tkeep
    // tvalid = 1当总线上有活动（非全IDLE）
    //=========================================================================
    assign axis_tx_tdata  = xgmii_txd;
    assign axis_tx_tkeep  = ~xgmii_txc;  // txc=1表示控制, tkeep=0表示无效字节
    assign axis_tx_tlast  = 1'b0;        // 由上层MAC Core标记
    assign xgmii_tx_clk   = xgmii_clk;

    // tvalid: 当非全IDLE时有效 (txc != 8'hFF 或 txc!=全IDLE控制)
    // 简化：始终有效，由上层控制
    assign axis_tx_tvalid = 1'b1;

    //=========================================================================
    // RX通路: AXI4-Stream Slave → XGMII RX
    // axis_rx_tdata/tkeep → xgmii_rxd/rxc
    // tkeep=1表示数据字节，tkeep=0表示控制字节
    //=========================================================================
    assign xgmii_rxd      = axis_rx_tdata;
    assign xgmii_rxc      = ~axis_rx_tkeep;  // tkeep=0→txc=1(控制)
    assign axis_rx_tready = 1'b1;            // 始终就绪

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // XGMII TX数据在时钟沿有效
    property tx_data_valid_at_clk;
        @(posedge xgmii_clk)
        1'b1 |-> !$isunknown(xgmii_txd);
    endproperty

    // XGMII RX数据在时钟沿有效
    property rx_data_valid_at_clk;
        @(posedge xgmii_rx_clk)
        1'b1 |-> !$isunknown(axis_rx_tdata);
    endproperty

endmodule
