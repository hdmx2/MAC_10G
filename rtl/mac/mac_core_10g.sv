`timescale 1ns / 1ps
//=============================================================================
// mac_core_10g.sv — 10G Ethernet MAC Core Wrapper
//
// Connects the 8 MAC submodules into a unified MAC core:
//   TX path:  AXI-Stream TX -> TX Engine -> XGMII TX output
//             (CRC32 Gen + VLAN Tag monitor the TX data stream)
//   RX path:  XGMII RX input -> RX Engine -> AXI-Stream RX output
//             (CRC32 Chk + Addr Filter monitor the RX data stream)
//   Flow Control: IEEE 802.3x PAUSE timer
//   Stats Block:  TX/RX frame/byte/error counters
//
// All submodule interfaces are adapted via internal wires where port
// names or widths differ from the wrapper's external interface.
//=============================================================================

module mac_core_10g #(
    parameter int DATA_WIDTH    = 64,
    parameter int MIN_FRAME_LEN = 64,
    parameter int IFG_MIN       = 12,
    parameter int PAD_MIN       = 60
) (
    // ------------------------------------------------------------------
    // Clock and reset
    // ------------------------------------------------------------------
    input  logic                     clk,
    input  logic                     rst_n,

    // ------------------------------------------------------------------
    // TX AXI-Stream input (from host)
    // ------------------------------------------------------------------
    input  logic [DATA_WIDTH-1:0]    axis_tdata_i,
    input  logic [7:0]               axis_tkeep_i,
    input  logic                     axis_tvalid_i,
    output logic                     axis_tready_o,
    input  logic                     axis_tlast_i,
    input  logic                     axis_tuser_i,

    // ------------------------------------------------------------------
    // RX AXI-Stream output (to host)
    // ------------------------------------------------------------------
    output logic [DATA_WIDTH-1:0]    axis_tdata_o,
    output logic [7:0]               axis_tkeep_o,
    output logic                     axis_tvalid_o,
    output logic                     axis_tlast_o,
    output logic                     axis_tuser_o,
    input  logic                     axis_tready_i,

    // ------------------------------------------------------------------
    // XGMII TX interface
    // ------------------------------------------------------------------
    output logic [DATA_WIDTH-1:0]    xgmii_txd_o,
    output logic [7:0]               xgmii_txc_o,
    output logic                     xgmii_tx_valid_o,

    // ------------------------------------------------------------------
    // XGMII RX interface
    // ------------------------------------------------------------------
    input  logic [DATA_WIDTH-1:0]    xgmii_rxd_i,
    input  logic [7:0]               xgmii_rxc_i,
    input  logic                     xgmii_rx_valid_i,

    // ------------------------------------------------------------------
    // Control inputs
    // ------------------------------------------------------------------
    input  logic                     tx_enable_i,
    input  logic                     rx_enable_i,
    input  logic                     fcs_insert_i,
    input  logic                     fcs_strip_i,
    input  logic                     pad_enable_i,
    input  logic                     promiscuous_i,
    input  logic [15:0]              max_frame_len_i,
    input  logic                     jumbo_enable_i,
    input  logic [7:0]               ifg_delay_i,
    // 0016: 802.1Q VLAN 配置 (来自 CSR VLAN_CTRL 0x640 / VLAN_TCI 0x644)
    input  logic                     vlan_insert_en_i,    // TX 插入
    input  logic                     vlan_strip_en_i,     // RX 剥离
    input  logic                     vlan_passthru_en_i,  // TX 已带标签不重复插入
    input  logic [15:0]              vlan_tci_i,          // {PCP,DEI,VID}
    input  logic [47:0]              mac_addr_i,
    input  logic [63:0]              hash_table_i,
    input  logic                     unicast_en_i,
    input  logic                     multicast_en_i,
    input  logic                     broadcast_en_i,
    input  logic                     stats_snapshot_i,
    input  logic                     stats_clear_i,

    // ------------------------------------------------------------------
    // Statistics outputs
    // ------------------------------------------------------------------
    output logic [31:0]              tx_frame_cnt_o,
    output logic [47:0]              tx_byte_cnt_o,
    output logic [31:0]              tx_pause_cnt_o,
    output logic [31:0]              rx_frame_cnt_o,
    output logic [47:0]              rx_byte_cnt_o,
    output logic [15:0]              rx_runt_cnt_o,
    output logic [15:0]              rx_jabber_cnt_o,
    output logic [15:0]              rx_fcs_err_cnt_o,
    output logic [31:0]              rx_pause_cnt_o,
    output logic [31:0]              rx_good_cnt_o,
    // 0017: VLAN 事件脉冲 (xgmii 域单拍), 供顶层计数后映射为 CSR 只读寄存器
    output logic                     vlan_ins_evt_o,
    output logic                     vlan_strip_evt_o,
    output logic                     vlan_short_evt_o,
    // MI-067: 统计计数器溢出(饱和)标志, 粘滞到 stats_clear_i
    //   0=tx_frame 1=tx_byte 2=tx_pause 3=rx_frame 4=rx_byte
    //   5=rx_runt 6=rx_jabber 7=rx_fcs_err 8=rx_pause 9=rx_good
    output logic [10:0]              stats_ovf_o,

    // ------------------------------------------------------------------
    // Status outputs
    // ------------------------------------------------------------------
    output logic                     pause_active_o,
    output logic                     tx_busy_o,
    output logic                     rx_busy_o,
    output logic                     rx_frame_err_o,
    output logic                     rx_fcs_err_o,
    output logic [1:0]               addr_type_o
);

    //=====================================================================
    // Internal wires — TX path
    //=====================================================================
    logic       tx_frame_valid;       // TX data beat valid (AXI-S handshake)
    logic       tx_frame_done;        // TX frame complete pulse
    logic       tx_underrun;          // TX underrun flag
    logic [31:0] tx_eng_frame_cnt;   // TX engine internal frame counter
    // MI-065-DP: 本帧发送字节数 (含 FCS), 与 tx_frame_done 同拍有效
    logic [15:0] tx_eng_frame_len;

    // 0016: TX VLAN 插入级输出 (位于 tx_engine 之前 → tx_engine 的 CRC/FCS
    //   自动覆盖插入后的标签, 满足 "FCS 必须覆盖标签" 要求)
    logic [63:0] tx_v_tdata;
    logic [7:0]  tx_v_tkeep;
    logic        tx_v_tvalid;
    logic        tx_v_tlast;
    logic        tx_eng_tready;

    assign tx_frame_valid = tx_v_tvalid && tx_eng_tready;

    // CRC32 Gen outputs (monitors TX data stream)
    logic [31:0] crc_gen_fcs;
    logic        crc_gen_fcs_valid;

    // 0017: TX 侧 VLAN 事件 (插入/短帧未插入)
    logic        tx_vlan_ins_evt;
    logic        tx_vlan_short_evt;

    //=====================================================================
    // 0016: VLAN Tag 插入级 (TX)。insert_en=0 时纯透传, 只增加 1 拍延迟。
    //   计数器在本层不观测 (模块对外提供 ins_cnt_o/strip_cnt_o)。
    //=====================================================================
    vlan_tag_10g u_vlan_tx (
        .clk              (clk),
        .rst_n            (rst_n),
        .insert_en_i      (vlan_insert_en_i),
        .strip_en_i       (1'b0),
        .passthru_en_i    (vlan_passthru_en_i),
        .tci_i            (vlan_tci_i),
        .s_tdata          (axis_tdata_i),
        .s_tkeep          (axis_tkeep_i),
        .s_tvalid         (axis_tvalid_i),
        .s_tlast          (axis_tlast_i),
        .s_tready         (axis_tready_o),
        .m_tdata          (tx_v_tdata),
        .m_tkeep          (tx_v_tkeep),
        .m_tvalid         (tx_v_tvalid),
        .m_tlast          (tx_v_tlast),
        .m_tready         (tx_eng_tready),
        .rx_vlan_detected_o (),
        .rx_vlan_tci_o      (),
        .ins_evt_o          (tx_vlan_ins_evt),
        .strip_evt_o        (),
        .short_evt_o        (tx_vlan_short_evt),
        .ins_cnt_o          (),
        .strip_cnt_o        ()
    );

    //=====================================================================
    // Internal wires — RX path
    //=====================================================================
    logic       rx_data_valid;        // RX data beat (excludes idle/preamble)
    // MI-061-B1 / CRT-201: 数据拍判据与 rx_engine ST_DATA 对齐 (含 partial 尾拍与
    //   FCS 拍)。原判据 rxc==00 仅认满数据拍, 导致 addr_filter 在帧的 partial 尾拍
    //   即判"帧结束"清 pass_o, 经 tvalid 门控 (addr_pass) 吞掉尾拍字节。
    //   第九批: 0xFE 是 TERM_1B (1 数据字节 + /T/), 属合法尾拍, 不能排除;
    //   XGMII 错误字符 /E/(0xFE) 是控制 lane 的 txd 值, 不体现在 txc 上。
    //   仅排除: FF=idle, 01=preamble start 拍
    assign rx_data_valid = xgmii_rx_valid_i &&
                           (xgmii_rxc_i != 8'hFF) &&
                           (xgmii_rxc_i != 8'h01);

    // RX engine counter outputs (used for event detection)
    logic [31:0] rx_eng_frame_cnt;
    logic [31:0] rx_eng_runt_cnt;
    // MI-061-B1 / CRT-201: PAUSE 检测信号 (rx_engine → flow_ctrl / stats)
    logic        rx_pause_req;
    logic [15:0] rx_pause_quanta;
    logic [31:0] rx_eng_jabber_cnt;
    logic [31:0] rx_eng_fcs_err_cnt;
    logic [31:0] rx_eng_good_cnt;
    // MI-065-DP: 本帧接收字节数 (含 FCS), 与 rx_frame_cnt 更新同拍有效
    logic [15:0] rx_eng_frame_len;

    // CRC32 Chk outputs (monitors RX data stream)
    logic        crc_chk_pass;
    logic        crc_chk_fail;

    // Addr Filter outputs (addr_type_o wired to port; pass/hit internal)
    logic        addr_pass;
    logic        addr_hit;

    // RX frame event detection (edge-detect on rx_eng_frame_cnt)
    logic        rx_frame_event;
    logic [31:0] rx_frame_cnt_d;

    // MI-058-C3 / P1-025: RX jabber event detection (edge-detect on rx_eng_jabber_cnt)
    logic        rx_jabber_event;
    logic [31:0] rx_jabber_cnt_d;

    // MI-058-C3 / P1-024: RX output gating by addr_filter
    logic        rx_eng_tvalid;

    // 0016: RX VLAN 剥离级接口 / DD §5.2 sideband (仅波形观测, 不改变对外端口)
    logic [63:0] rx_eng_tdata;
    logic [7:0]  rx_eng_tkeep;
    logic        rx_eng_tlast;
    logic        rx_gate_tvalid;
    logic        rx_v_tready;
    logic        rx_vlan_detected;
    logic [15:0] rx_vlan_tci;
    logic        rx_vlan_strip_evt;
    // 0017: 本帧已剥离标签标志 + 修正后的帧长 (供 STATS 字节计数)
    logic        rx_vlan_stripped;
    logic [15:0] rx_frame_len_adj;

    //=====================================================================
    // Internal wires — Flow control
    //=====================================================================
    logic        tx_pause_apply;      // flow ctrl pause apply (unused)

    //=====================================================================
    // 1. TX Engine — AXI-Stream to XGMII conversion (main TX path)
    //=====================================================================
    tx_engine_10g #(
        .DATA_WIDTH (DATA_WIDTH),
        .IFG_MIN    (IFG_MIN),
        .PAD_MIN    (PAD_MIN)
    ) u_tx_engine (
        .clk               (clk),
        .rst_n             (rst_n),
        .axis_tdata_i      (tx_v_tdata),
        .axis_tkeep_i      (tx_v_tkeep),
        .axis_tvalid_i     (tx_v_tvalid),
        .axis_tready_o     (tx_eng_tready),
        .axis_tlast_i      (tx_v_tlast),
        .axis_tuser_i      (axis_tuser_i),
        .xgmii_txd_o       (xgmii_txd_o),
        .xgmii_txc_o       (xgmii_txc_o),
        .xgmii_tx_valid_o  (xgmii_tx_valid_o),
        .tx_enable_i       (tx_enable_i && !tx_pause_apply),  // MI-058-C3 / P1-023: flow_ctrl pause 门控
        .fcs_insert_i      (fcs_insert_i),
        .pad_enable_i      (pad_enable_i),
        .max_frame_len_i   (max_frame_len_i),
        .ifg_delay_i       (ifg_delay_i),
        .ifg_deficit_i     (8'd0),          // not exposed externally
        .jumbo_enable_i    (jumbo_enable_i),
        .tx_busy_o         (tx_busy_o),
        .tx_frame_done_o   (tx_frame_done),
        .tx_underrun_o     (tx_underrun),
        .tx_frame_cnt_o    (tx_eng_frame_cnt),
        .tx_frame_len_o    (tx_eng_frame_len)
    );

    //=====================================================================
    // 2. CRC32 Generator — computes FCS on TX data stream (parallel)
    //=====================================================================
    crc32_gen_10g u_crc32_gen (
        .clk           (clk),
        .rst_n         (rst_n),
        .data_valid_i  (tx_frame_valid),
        .data_i        (tx_v_tdata),
        .keep_i        (tx_v_tkeep),
        .fcs_o         (crc_gen_fcs),
        .fcs_valid_o   (crc_gen_fcs_valid)
    );

    // 0011: VLAN 数据通路未接入 — 原 u_vlan_tag 例化输出悬空 (不参与收发),
    //   且 vlan_tag_10g 的接口与 DD §5.2 定义不一致 (缺 tx_sof/eof、insert_en/
    //   strip_en、TCI 配置、rx_vlan_detected 与计数), CSR 亦无 VLAN 配置寄存器;
    //   直接串入 TX 会因模块寄存器输出在帧首产生 1 拍气泡并吞掉 idle。
    //   本批不改数据通路: 端口保留 (顶层接 0), 模块与 TB 保留, 见 0011 遗留清单。

    //=====================================================================
    // 4. RX Engine — XGMII to AXI-Stream conversion (main RX path)
    //=====================================================================
    rx_engine_10g #(
        .DATA_WIDTH    (DATA_WIDTH),
        .MIN_FRAME_LEN (MIN_FRAME_LEN)
    ) u_rx_engine (
        .clk               (clk),
        .rst_n             (rst_n),
        .xgmii_rxd_i       (xgmii_rxd_i),
        .xgmii_rxc_i       (xgmii_rxc_i),
        .xgmii_rx_valid_i  (xgmii_rx_valid_i),
        .axis_tdata_o      (rx_eng_tdata),
        .axis_tkeep_o      (rx_eng_tkeep),
        .axis_tvalid_o     (rx_eng_tvalid),      // MI-058-C3 / P1-024: 内部信号, 由 addr_pass 门控
        .axis_tlast_o      (rx_eng_tlast),
        .axis_tuser_o      (axis_tuser_o),
        .axis_tready_i     (rx_v_tready),
        .rx_enable_i       (rx_enable_i),
        .promiscuous_i     (promiscuous_i),
        .fcs_strip_i       (fcs_strip_i),
        .max_frame_len_i   (max_frame_len_i),
        .jumbo_enable_i    (jumbo_enable_i),
        .rx_busy_o         (rx_busy_o),
        .rx_frame_err_o    (rx_frame_err_o),
        .rx_fcs_err_o      (rx_fcs_err_o),
        .rx_frame_cnt_o    (rx_eng_frame_cnt),
        .rx_runt_cnt_o     (rx_eng_runt_cnt),
        .rx_jabber_cnt_o   (rx_eng_jabber_cnt),
        .rx_fcs_err_cnt_o  (rx_eng_fcs_err_cnt),
        .rx_good_cnt_o     (rx_eng_good_cnt),
        // MI-061-B1 / CRT-201: PAUSE 帧检测输出
        .rx_pause_req_o    (rx_pause_req),
        .rx_pause_quanta_o (rx_pause_quanta),
        .rx_frame_len_o    (rx_eng_frame_len)
    );

    // MI-058-C3 / P1-024: addr_filter pass_o 门控 RX AXI-Stream tvalid
    //   地址不匹配帧 (pass=0) 不输出到下游, promiscuous 模式下 addr_pass 恒 1
    // R3: 帧尾空拍 (tlast=1, tkeep=0) 不能被 addr_pass 吞掉 — 帧结束拍
    //   (rx_engine ST_CHECK / ST_DROP) 的 pass_o 已在最后一拍数据后被清零,
    //   若仍按 addr_pass 门控会丢失 tlast, 使下游看不到帧边界。
    assign rx_gate_tvalid = rx_eng_tvalid & (addr_pass | rx_eng_tlast);

    //=====================================================================
    // 0016: VLAN Tag 剥离级 (RX)。位于 FCS 校验/剥离之后 (rx_engine 之后),
    //   strip_en=0 时纯透传; 剥离后帧长 -4, 帧内不产生半拍 (无气泡)。
    //=====================================================================
    vlan_tag_10g u_vlan_rx (
        .clk              (clk),
        .rst_n            (rst_n),
        .insert_en_i      (1'b0),
        .strip_en_i       (vlan_strip_en_i),
        .passthru_en_i    (1'b0),
        .tci_i            (vlan_tci_i),
        .s_tdata          (rx_eng_tdata),
        .s_tkeep          (rx_eng_tkeep),
        .s_tvalid         (rx_gate_tvalid),
        .s_tlast          (rx_eng_tlast),
        .s_tready         (rx_v_tready),
        .m_tdata          (axis_tdata_o),
        .m_tkeep          (axis_tkeep_o),
        .m_tvalid         (axis_tvalid_o),
        .m_tlast          (axis_tlast_o),
        .m_tready         (axis_tready_i),
        .rx_vlan_detected_o (rx_vlan_detected),
        .rx_vlan_tci_o      (rx_vlan_tci),
        .ins_evt_o          (),
        .strip_evt_o        (rx_vlan_strip_evt),
        .short_evt_o        (),
        .ins_cnt_o          (),
        .strip_cnt_o        ()
    );

    //=====================================================================
    // 0017: RX 帧长/字节统计口径修正
    //   剥离前 rx_engine 已按 XGMII 上实际字节计数 (含 4B 标签), 与 AXI-S
    //   输出长度相差 4 字节。仅在本帧确实发生过剥离 (strip_evt) 时扣 4:
    //   - rx_vlan_stripped 在剥离拍置位, 帧尾 (rx_frame_event, stats 采样拍) 清零
    //   - FCS 校验 (crc32_chk / rx_engine ST_CHECK) 仍在剥离之前, 顺序不变
    //   注: 计数口径仍含 4B FCS (IEEE 帧长定义), 本批只扣除标签字节
    //=====================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_vlan_stripped <= 1'b0;
        else if (rx_vlan_strip_evt)
            rx_vlan_stripped <= 1'b1;
        else if (rx_frame_event)
            rx_vlan_stripped <= 1'b0;
    end

    // 剥离帧至少 16 字节 (DA+SA+TPID+TCI), 不存在下溢
    assign rx_frame_len_adj = rx_vlan_stripped ? (rx_eng_frame_len - 16'd4)
                                               : rx_eng_frame_len;

    assign vlan_ins_evt_o   = tx_vlan_ins_evt;
    assign vlan_strip_evt_o = rx_vlan_strip_evt;
    assign vlan_short_evt_o = tx_vlan_short_evt;

    //=====================================================================
    // 5. CRC32 Checker — verifies FCS on RX data stream (parallel)
    //=====================================================================
    crc32_chk_10g u_crc32_chk (
        .clk           (clk),
        .rst_n         (rst_n),
        .data_valid_i  (rx_data_valid),
        .data_i        (xgmii_rxd_i),
        .keep_i        (xgmii_rxc_i),
        .fcs_pass_o    (crc_chk_pass),
        .fcs_fail_o    (crc_chk_fail)
    );

    //=====================================================================
    // 6. Address Filter — classifies RX frames (unicast/mcast/bcast)
    //=====================================================================
    addr_filter_10g u_addr_filter (
        .clk            (clk),
        .rst_n          (rst_n),
        .rx_enable_i    (rx_enable_i),
        .data_valid_i   (rx_data_valid),
        .data_i         (xgmii_rxd_i),
        .mac_addr_i     (mac_addr_i),
        .promiscuous_i  (promiscuous_i),
        .hash_table_i   (hash_table_i),
        .unicast_en_i   (unicast_en_i),
        .multicast_en_i (multicast_en_i),
        .broadcast_en_i (broadcast_en_i),
        .pass_o         (addr_pass),
        .addr_hit_o     (addr_hit),
        .addr_type_o    (addr_type_o)
    );

    //=====================================================================
    // 7. Flow Control — IEEE 802.3x PAUSE timer
    //=====================================================================
    flow_ctrl_10g u_flow_ctrl (
        .clk                  (clk),
        .rst_n                (rst_n),
        // MI-061-B1 / CRT-201: 接入 rx_engine PAUSE 帧检测 (原恒接 0, 检测缺失)
        .rx_pause_req_i       (rx_pause_req),
        .rx_pause_quanta_i    (rx_pause_quanta),
        .tx_pause_apply_o     (tx_pause_apply),
        .pause_timer_active_o (pause_active_o)
    );

    //=====================================================================
    // 8. Statistics Block — TX/RX frame/byte/error counters
    //=====================================================================
    // Detect RX frame completion by edge-detecting the RX engine frame
    // counter.  rx_frame_err_o / rx_fcs_err_o are held-level signals from
    // the RX engine that reflect the most recently completed frame, so
    // they align with rx_frame_event one cycle after ST_CHECK.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_frame_cnt_d <= 32'h0;
        else
            rx_frame_cnt_d <= rx_eng_frame_cnt;
    end
    assign rx_frame_event = (rx_eng_frame_cnt != rx_frame_cnt_d);

    // MI-058-C3 / P1-025: RX jabber event edge-detect (rx_eng_jabber_cnt 变化)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_jabber_cnt_d <= 32'h0;
        else
            rx_jabber_cnt_d <= rx_eng_jabber_cnt;
    end
    assign rx_jabber_event = (rx_eng_jabber_cnt != rx_jabber_cnt_d);

    stats_block_10g u_stats_block (
        .clk                (clk),
        .rst_n              (rst_n),
        .snapshot_i         (stats_snapshot_i),
        .clear_i            (stats_clear_i),
        // TX event inputs
        .tx_frame_event_i   (tx_frame_done),
        // MI-065-DP: 接真实帧字节数 (原硬连 16'd0 致 tx_byte_cnt 恒 0)
        .tx_byte_count_i    (tx_eng_frame_len),
        .tx_pause_event_i   (1'b0),
        // RX event inputs
        .rx_frame_event_i   (rx_frame_event),
        // MI-065-DP: 接真实帧字节数 (原硬连 16'd0 致 rx_byte_cnt 恒 0)
        // 0017: 剥离帧扣除 4B 标签, 与 AXI-S 输出长度一致
        .rx_byte_count_i    (rx_frame_len_adj),
        .rx_runt_event_i    (rx_frame_event && rx_frame_err_o),
        .rx_jabber_event_i  (rx_jabber_event),    // MI-058-C3 / P1-025: jabber 事件检测
        .rx_fcs_err_event_i (rx_frame_event && rx_fcs_err_o),
        .rx_pause_event_i   (rx_pause_req),  // MI-061-B1: PAUSE 帧事件计数
        .rx_good_event_i    (rx_frame_event && !rx_fcs_err_o && !rx_frame_err_o),
        // TX counter outputs
        .tx_frame_cnt_o     (tx_frame_cnt_o),
        .tx_byte_cnt_o      (tx_byte_cnt_o),
        .tx_pause_cnt_o     (tx_pause_cnt_o),
        // RX counter outputs
        .rx_frame_cnt_o     (rx_frame_cnt_o),
        .rx_byte_cnt_o      (rx_byte_cnt_o),
        .rx_runt_cnt_o      (rx_runt_cnt_o),
        .rx_jabber_cnt_o    (rx_jabber_cnt_o),
        .rx_fcs_err_cnt_o   (rx_fcs_err_cnt_o),
        .rx_pause_cnt_o     (rx_pause_cnt_o),
        .rx_good_cnt_o      (rx_good_cnt_o),
        // MI-067: 溢出标志上报
        .ovf_o              (stats_ovf_o)
    );

endmodule
