//=============================================================================
// mac_10g_top.sv — MAC_10G 顶层骨架 (Phase 1)
// 项目: MAC_10G Phase 1
// 功能: 实例化所有Phase 1模块，连接时钟+复位+接口信号
//=============================================================================

`include "mac_10g_pkg.sv"

module mac_10g_top (
    //=========================================================================
    // 全局时钟和复位
    //=========================================================================
    input  logic                     xgmii_clk,      // 156.25MHz XGMII时钟
    input  logic                     sys_clk,        // 系统时钟
    input  logic                     rst_n,          // 全局异步复位(低有效)

    //=========================================================================
    // XGMII 接口 (连接PHY)
    //=========================================================================
    // TX
    output logic [63:0]              xgmii_txd,
    output logic [7:0]               xgmii_txc,
    // RX
    input  logic [63:0]              xgmii_rxd,
    input  logic [7:0]               xgmii_rxc,
    input  logic                     xgmii_rx_clk,

    //=========================================================================
    // AXI4-Stream 数据接口 (连接MAC Core)
    //=========================================================================
    // TX (MAC Core → Top)
    input  logic [63:0]              s_axis_tx_tdata,
    input  logic [7:0]               s_axis_tx_tkeep,
    input  logic                     s_axis_tx_tvalid,
    input  logic                     s_axis_tx_tlast,
    output logic                     s_axis_tx_tready,

    // RX (Top → MAC Core)
    output logic [63:0]              m_axis_rx_tdata,
    output logic [7:0]               m_axis_rx_tkeep,
    output logic                     m_axis_rx_tvalid,
    output logic                     m_axis_rx_tlast,
    input  logic                     m_axis_rx_tready,

    //=========================================================================
    // AXI4-Lite 管理接口 (连接处理器)
    //=========================================================================
    input  logic [11:0]              s_axi_awaddr,
    input  logic                     s_axi_awvalid,
    output logic                     s_axi_awready,
    input  logic [31:0]              s_axi_wdata,
    input  logic [3:0]               s_axi_wstrb,
    input  logic                     s_axi_wvalid,
    output logic                     s_axi_wready,
    output logic [1:0]               s_axi_bresp,
    output logic                     s_axi_bvalid,
    input  logic                     s_axi_bready,
    input  logic [11:0]              s_axi_araddr,
    input  logic                     s_axi_arvalid,
    output logic                     s_axi_arready,
    output logic [31:0]              s_axi_rdata,
    output logic [1:0]               s_axi_rresp,
    output logic                     s_axi_rvalid,
    input  logic                     s_axi_rready
);

    import mac_10g_pkg::*;

    //=========================================================================
    // 内部信号声明
    //=========================================================================
    // 复位同步输出
    logic xgmii_rst_n_sync;
    logic sys_rst_n_sync;

    // CDC FIFO信号 (TX方向: 用户侧→XGMII侧)
    logic [71:0]  tx_fifo_wr_data;
    logic         tx_fifo_wr_en;
    logic         tx_fifo_full;
    logic [71:0]  tx_fifo_rd_data;
    logic         tx_fifo_rd_en;
    logic         tx_fifo_empty;

    // CDC FIFO信号 (RX方向: XGMII侧→用户侧)
    logic [71:0]  rx_fifo_wr_data;
    logic         rx_fifo_wr_en;
    logic         rx_fifo_full;
    logic [71:0]  rx_fifo_rd_data;
    logic         rx_fifo_rd_en;
    logic         rx_fifo_empty;

    // 时钟生成信号
    logic         clk_gen_out;
    logic         clk_gen_locked;

    // CSR内部总线
    logic [11:0]  reg_addr;
    logic         reg_wr_en;
    logic         reg_rd_en;
    logic [31:0]  reg_wr_data;
    logic [3:0]   reg_wr_strb;
    logic [31:0]  reg_rd_data;
    logic         reg_rd_ack;
    logic         reg_wr_ack;

    //=========================================================================
    // 模块实例化
    //=========================================================================

    // --- 复位同步 (XGMII域) ---
    reset_sync u_xgmii_rst_sync (
        .clk_dst        (xgmii_clk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (xgmii_rst_n_sync)
    );

    // --- 复位同步 (SYS域) ---
    reset_sync u_sys_rst_sync (
        .clk_dst        (sys_clk),
        .async_rst_n_in (rst_n),
        .sync_rst_n_out (sys_rst_n_sync)
    );

    // --- 时钟生成 ---
    clk_gen u_clk_gen (
        .clk_in         (sys_clk),
        .clk_rst_n      (sys_rst_n_sync),
        .cfg_div_ratio  (8'h01),
        .cfg_clk_en     (1'b1),
        .cfg_bypass     (1'b0),
        .clk_out        (clk_gen_out),
        .clk_out_2x     (),
        .clk_locked     (clk_gen_locked)
    );

    // --- TX CDC异步FIFO (用户侧→XGMII侧) ---
    cdc_async_fifo #(.DATA_WIDTH(72), .FIFO_DEPTH(8192)) u_tx_cdc_fifo (
        .wr_clk   (sys_clk),
        .wr_rst_n (sys_rst_n_sync),
        .wr_en    (tx_fifo_wr_en),
        .wr_data  (tx_fifo_wr_data),
        .full     (tx_fifo_full),
        .rd_clk   (xgmii_clk),
        .rd_rst_n (xgmii_rst_n_sync),
        .rd_en    (tx_fifo_rd_en),
        .rd_data  (tx_fifo_rd_data),
        .empty    (tx_fifo_empty)
    );

    // --- RX CDC异步FIFO (XGMII侧→用户侧) ---
    cdc_async_fifo #(.DATA_WIDTH(72), .FIFO_DEPTH(65536)) u_rx_cdc_fifo (
        .wr_clk   (xgmii_clk),
        .wr_rst_n (xgmii_rst_n_sync),
        .wr_en    (rx_fifo_wr_en),
        .wr_data  (rx_fifo_wr_data),
        .full     (rx_fifo_full),
        .rd_clk   (sys_clk),
        .rd_rst_n (sys_rst_n_sync),
        .rd_en    (rx_fifo_rd_en),
        .rd_data  (rx_fifo_rd_data),
        .empty    (rx_fifo_empty)
    );

    // --- XGMII接口适配 ---
    xgmii_if u_xgmii_if (
        .xgmii_clk      (xgmii_clk),
        .xgmii_rst_n    (xgmii_rst_n_sync),
        .xgmii_txd      (xgmii_txd),
        .xgmii_txc      (xgmii_txc),
        .xgmii_tx_clk   (),
        .xgmii_rxd      (xgmii_rxd),
        .xgmii_rxc      (xgmii_rxc),
        .xgmii_rx_clk   (xgmii_rx_clk),
        .axis_tx_tdata  (),
        .axis_tx_tkeep  (),
        .axis_tx_tvalid (),
        .axis_tx_tlast  (),
        .axis_tx_tready (),
        .axis_rx_tdata  (),
        .axis_rx_tkeep  (),
        .axis_rx_tvalid (),
        .axis_rx_tlast  (),
        .axis_rx_tready ()
    );

    // --- AXI4-Stream TX接口适配 ---
    axis_if_tx u_axis_if_tx (
        .clk            (sys_clk),
        .rst_n          (sys_rst_n_sync),
        .s_axis_tdata   (s_axis_tx_tdata),
        .s_axis_tkeep   (s_axis_tx_tkeep),
        .s_axis_tvalid  (s_axis_tx_tvalid),
        .s_axis_tlast   (s_axis_tx_tlast),
        .s_axis_tready  (s_axis_tx_tready),
        .fifo_wr_data   (tx_fifo_wr_data),
        .fifo_wr_en     (tx_fifo_wr_en),
        .fifo_full      (tx_fifo_full),
        .tx_pause_req   ()
    );

    // --- AXI4-Stream RX接口适配 ---
    axis_if_rx u_axis_if_rx (
        .clk            (sys_clk),
        .rst_n          (sys_rst_n_sync),
        .fifo_rd_data   (rx_fifo_rd_data),
        .fifo_empty     (rx_fifo_empty),
        .fifo_rd_en     (rx_fifo_rd_en),
        .m_axis_tdata   (m_axis_rx_tdata),
        .m_axis_tkeep   (m_axis_rx_tkeep),
        .m_axis_tvalid  (m_axis_rx_tvalid),
        .m_axis_tlast   (m_axis_rx_tlast),
        .m_axis_tready  (m_axis_rx_tready)
    );

    // --- AXI4-Lite管理接口 ---
    axi_lite_if u_axi_lite_if (
        .clk            (sys_clk),
        .rst_n          (sys_rst_n_sync),
        .s_axi_awaddr   (s_axi_awaddr),
        .s_axi_awvalid  (s_axi_awvalid),
        .s_axi_awready  (s_axi_awready),
        .s_axi_wdata    (s_axi_wdata),
        .s_axi_wstrb    (s_axi_wstrb),
        .s_axi_wvalid   (s_axi_wvalid),
        .s_axi_wready   (s_axi_wready),
        .s_axi_bresp    (s_axi_bresp),
        .s_axi_bvalid   (s_axi_bvalid),
        .s_axi_bready   (s_axi_bready),
        .s_axi_araddr   (s_axi_araddr),
        .s_axi_arvalid  (s_axi_arvalid),
        .s_axi_arready  (s_axi_arready),
        .s_axi_rdata    (s_axi_rdata),
        .s_axi_rresp    (s_axi_rresp),
        .s_axi_rvalid   (s_axi_rvalid),
        .s_axi_rready   (s_axi_rready),
        .reg_addr       (reg_addr),
        .reg_wr_en      (reg_wr_en),
        .reg_rd_en      (reg_rd_en),
        .reg_wr_data    (reg_wr_data),
        .reg_wr_strb    (reg_wr_strb),
        .reg_rd_data    (reg_rd_data),
        .reg_rd_ack     (reg_rd_ack),
        .reg_wr_ack     (reg_wr_ack)
    );

    //=========================================================================
    // 顶层集成SVA断言
    //=========================================================================
    // 复位同步后时钟域稳定
    property reset_sync_stable;
        @(posedge xgmii_clk)
        $rose(xgmii_rst_n_sync) |-> ##[1:5] $stable(xgmii_rst_n_sync);
    endproperty

endmodule
