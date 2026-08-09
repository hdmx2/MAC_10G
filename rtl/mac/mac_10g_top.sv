`timescale 1ns / 1ps
//=============================================================================
// mac_10g_top.sv 鈥?10G MAC Top-Level Integration (Phase 2 Core)
// WBS-2.8 | TDD RED: integration wrapper, expected to have issues
//
// Interconnects Phase 2 modules:
//   TX path:  AXI-S 鈫?tx_engine_10g 鈫?XGMII TX
//   RX path:  XGMII RX 鈫?addr_filter (parallel) 鈫?vlan_tag 鈫?rx_engine 鈫?AXI-S
//   Flow ctrl: PAUSE detector 鈫?flow_ctrl_10g
//   Stats:     stats_block_10g collects events from TX/RX
//=============================================================================

`timescale 1ns / 1ps

import mac_10g_pkg::*;

module mac_10g_top #(
    parameter int DATA_WIDTH    = 64,
    parameter int MIN_FRAME_LEN = 64,
    parameter int IFG_MIN       = 12,
    parameter int PAD_MIN       = 60
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // 鈹€鈹€ TX AXI-Stream (user side) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic [DATA_WIDTH-1:0]    axis_tdata_i,
    input  logic [7:0]               axis_tkeep_i,
    input  logic                     axis_tvalid_i,
    output logic                     axis_tready_o,
    input  logic                     axis_tlast_i,
    input  logic                     axis_tuser_i,

    // 鈹€鈹€ RX AXI-Stream (user side) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    output logic [DATA_WIDTH-1:0]    axis_tdata_o,
    output logic [7:0]               axis_tkeep_o,
    output logic                     axis_tvalid_o,
    output logic                     axis_tlast_o,
    output logic                     axis_tuser_o,
    input  logic                     axis_tready_i,

    // 鈹€鈹€ XGMII TX (to PHY) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    output logic [DATA_WIDTH-1:0]    xgmii_txd_o,
    output logic [7:0]               xgmii_txc_o,
    output logic                     xgmii_tx_valid_o,

    // 鈹€鈹€ XGMII RX (from PHY) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic [DATA_WIDTH-1:0]    xgmii_rxd_i,
    input  logic [7:0]               xgmii_rxc_i,
    input  logic                     xgmii_rx_valid_i,

    // 鈹€鈹€ Control 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic                     tx_enable_i,
    input  logic                     rx_enable_i,
    input  logic                     fcs_insert_i,
    input  logic                     fcs_strip_i,
    input  logic                     pad_enable_i,
    input  logic                     promiscuous_i,
    input  logic [15:0]              max_frame_len_i,
    input  logic                     jumbo_enable_i,
    input  logic [7:0]               ifg_delay_i,

    // 鈹€鈹€ VLAN 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic [1:0]               vlan_mode_i,
    input  logic [15:0]              vlan_tag_i,

    // 鈹€鈹€ Address filter 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic [47:0]              mac_addr_i,
    input  logic [63:0]              hash_table_i,
    input  logic                     unicast_en_i,
    input  logic                     multicast_en_i,
    input  logic                     broadcast_en_i,

    // 鈹€鈹€ Stats 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    input  logic                     stats_snapshot_i,
    input  logic                     stats_clear_i,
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

    // 鈹€鈹€ Flow control 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    output logic                     pause_active_o,

    // 鈹€鈹€ Status 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    output logic                     tx_busy_o,
    output logic                     rx_busy_o,
    output logic                     rx_frame_err_o,
    output logic                     rx_fcs_err_o,
    output logic [1:0]               addr_type_o
);

    localparam DWIDTH = DATA_WIDTH;

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // Internal wires
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲

    // 鈹€鈹€ TX engine 鈫?XGMII TX 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic [DWIDTH-1:0] tx_xgmii_txd;
    logic [7:0]        tx_xgmii_txc;
    logic              tx_xgmii_valid;
    logic              tx_frame_done;
    logic              tx_underrun;
    logic [31:0]       tx_frame_cnt_raw;

    // 鈹€鈹€ VLAN tag output 鈫?RX engine input 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic              vlan_valid;
    logic [DWIDTH-1:0] vlan_data;
    logic [7:0]        vlan_keep;

    // 鈹€鈹€ Address filter outputs 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic              af_pass;
    logic              af_addr_hit;

    // 鈹€鈹€ Flow control 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic              fc_pause_req;
    logic [15:0]       fc_pause_quanta;
    logic              fc_pause_apply;

    // 鈹€鈹€ Stats event wires 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic [15:0]       tx_byte_count_w;
    logic [15:0]       rx_byte_count_w;
    logic              rx_runt_event;
    logic              rx_jabber_event;
    logic              rx_fcs_err_event;
    logic              rx_good_event;
    logic              tx_pause_event;
    logic              rx_pause_event;

    // 鈹€鈹€ RX engine per-frame outputs 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic [31:0]       rx_frame_cnt_raw;
    logic [31:0]       rx_runt_cnt_raw;
    logic [31:0]       rx_jabber_cnt_raw;
    logic [31:0]       rx_fcs_err_cnt_raw;
    logic [31:0]       rx_good_cnt_raw;

    // 鈹€鈹€ RX frame done / stats helper 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    logic              rx_frame_done_rx;
    logic              rx_engine_runt;
    logic              rx_engine_jabber;

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // TX Engine
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    tx_engine_10g #(
        .DATA_WIDTH(DWIDTH),
        .IFG_MIN(IFG_MIN),
        .PAD_MIN(PAD_MIN)
    ) u_tx (
        .clk              (clk),
        .rst_n            (rst_n),
        .axis_tdata_i     (axis_tdata_i),
        .axis_tkeep_i     (axis_tkeep_i),
        .axis_tvalid_i    (axis_tvalid_i),
        .axis_tready_o    (axis_tready_o),
        .axis_tlast_i     (axis_tlast_i),
        .axis_tuser_i     (axis_tuser_i),
        .xgmii_txd_o      (tx_xgmii_txd),
        .xgmii_txc_o      (tx_xgmii_txc),
        .xgmii_tx_valid_o (tx_xgmii_valid),
        .tx_enable_i      (tx_enable_i),
        .fcs_insert_i     (fcs_insert_i),
        .pad_enable_i     (pad_enable_i),
        .max_frame_len_i  (max_frame_len_i),
        .ifg_delay_i      (ifg_delay_i),
        .ifg_deficit_i    (8'h00),
        .jumbo_enable_i   (jumbo_enable_i),
        .tx_busy_o        (tx_busy_o),
        .tx_frame_done_o  (tx_frame_done),
        .tx_underrun_o    (tx_underrun),
        .tx_frame_cnt_o   (tx_frame_cnt_raw)
    );

    assign xgmii_txd_o      = tx_xgmii_txd;
    assign xgmii_txc_o      = tx_xgmii_txc;
    assign xgmii_tx_valid_o = tx_xgmii_valid;

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // Address Filter (operates on raw XGMII RX, first beat only)
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    addr_filter_10g u_addr_filter (
        .clk             (clk),
        .rst_n           (rst_n),
        .rx_enable_i     (rx_enable_i),
        .data_valid_i    (xgmii_rx_valid_i),
        .data_i          (xgmii_rxd_i),
        .mac_addr_i      (mac_addr_i),
        .promiscuous_i   (promiscuous_i),
        .hash_table_i    (hash_table_i),
        .unicast_en_i    (unicast_en_i),
        .multicast_en_i  (multicast_en_i),
        .broadcast_en_i  (broadcast_en_i),
        .pass_o          (af_pass),
        .addr_hit_o      (af_addr_hit),
        .addr_type_o     (addr_type_o)
    );

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // VLAN Tag Processor (insert/remove/pass-through)
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    vlan_tag_10g u_vlan (
        .clk           (clk),
        .rst_n         (rst_n),
        .data_valid_i  (xgmii_rx_valid_i),
        .data_i        (xgmii_rxd_i),
        .keep_i        (xgmii_rxc_i),
        .vlan_mode_i   (vlan_mode_i),
        .vlan_tag_i    (vlan_tag_i),
        .data_valid_o  (vlan_valid),
        .data_o        (vlan_data),
        .keep_o        (vlan_keep)
    );

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // RX Engine (processes VLAN-processed XGMII stream)
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    rx_engine_10g #(
        .DATA_WIDTH(DWIDTH),
        .MIN_FRAME_LEN(MIN_FRAME_LEN)
    ) u_rx (
        .clk               (clk),
        .rst_n             (rst_n),
        .xgmii_rxd_i       (vlan_data),
        .xgmii_rxc_i       (vlan_keep),
        .xgmii_rx_valid_i  (vlan_valid),
        .axis_tdata_o      (axis_tdata_o),
        .axis_tkeep_o      (axis_tkeep_o),
        .axis_tvalid_o     (axis_tvalid_o),
        .axis_tlast_o      (axis_tlast_o),
        .axis_tuser_o      (axis_tuser_o),
        .axis_tready_i     (axis_tready_i),
        .rx_enable_i       (rx_enable_i),
        .promiscuous_i     (promiscuous_i),
        .fcs_strip_i       (fcs_strip_i),
        .max_frame_len_i   (max_frame_len_i),
        .jumbo_enable_i    (jumbo_enable_i),
        .rx_busy_o         (rx_busy_o),
        .rx_frame_err_o    (rx_frame_err_o),
        .rx_fcs_err_o      (rx_fcs_err_o),
        .rx_frame_cnt_o    (rx_frame_cnt_raw),
        .rx_runt_cnt_o     (rx_runt_cnt_raw),
        .rx_jabber_cnt_o   (rx_jabber_cnt_raw),
        .rx_fcs_err_cnt_o  (rx_fcs_err_cnt_raw),
        .rx_good_cnt_o     (rx_good_cnt_raw)
    );

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // PAUSE Frame Detector (watch XGMII RX for IEEE 802.3x PAUSE frames)
    //
    // PAUSE frame format (first beat of a valid pause frame):
    //   dst_mac[47:0]  = 48'h0180C2000001  (multicast, byte-reversed on XGMII)
    //   -- in XGMII lane order (per beat byte 0-7):
    //   data_i[7:0]    = 0x01  (dst_mac[47:40])
    //   data_i[15:8]   = 0x00  (dst_mac[39:32])
    //   data_i[23:16]  = 0xC2  (dst_mac[31:24])
    //   data_i[31:24]  = 0x80  (dst_mac[23:16])
    //   data_i[39:32]  = 0x01  (dst_mac[15:8])
    //   data_i[47:40]  = 0x00  (dst_mac[7:0])
    //
    //   = 48'h0180_C200_0001 鈫?XGMII beat bytes: 01 00 C2 80 01 00 ...
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲

    // PAUSE_DMAC: XGMII byte order = {DA[5],DA[4],DA[3],DA[2],DA[1],DA[0]}
    // where DA = 48'h0180C2000001. SV hex: bits[47:0] = {01,00,00,C2,80,01}
    localparam logic [47:0] PAUSE_DMAC = 48'h010000C28001;

    // State machine for pause frame detection
    // Beat timing: Preamble(beat0,xc=0x01) → Data0(beat1,DMAC+SA) → Data1(beat2,EtherType+Opcode) → Data2(beat3,Quanta)
    typedef enum logic [2:0] {
        PD_IDLE,
        PD_DMAC,      // First data beat: check DMAC (6 bytes) in xd[47:0]
        PD_ETYPE,     // Second data beat: check EtherType(0x8808) and Opcode(0x0001)
        PD_QUANTA,    // Third data beat: extract Pause Quanta
        PD_DONE
    } pd_state_t;

    pd_state_t pd_state, pd_next;

    // Registers: pipeline xgmii inputs one beat to align with pd_state
    logic        xgmii_rxv_r;
    logic [7:0]  xgmii_rxc_r;
    logic [63:0] xgmii_rxd_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pd_state    <= PD_IDLE;
            xgmii_rxv_r <= 1'b0;
            xgmii_rxc_r <= 8'h00;
            xgmii_rxd_r <= 64'h0;
        end else begin
            pd_state    <= pd_next;
            xgmii_rxv_r <= xgmii_rx_valid_i;
            xgmii_rxc_r <= xgmii_rxc_i;
            xgmii_rxd_r <= xgmii_rxd_i;
        end
    end

    always_comb begin
        pd_next         = pd_state;
        fc_pause_req    = 1'b0;
        fc_pause_quanta = 16'h0;

        case (pd_state)
            PD_IDLE: begin
                // Detect preamble beat (any frame start)
                if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h01)
                    pd_next = PD_DMAC;
            end

            PD_DMAC: begin
                // First data beat (pipelined): DMAC at bits[47:0]
                if (xgmii_rxv_r && xgmii_rxc_r == 8'h00) begin
                    if (xgmii_rxd_r[47:0] == PAUSE_DMAC)
                        pd_next = PD_ETYPE;
                    else
                        pd_next = PD_IDLE;
                end else if (!xgmii_rxv_r)
                    pd_next = PD_IDLE;
            end

            PD_ETYPE: begin
                // Second data beat (pipelined): EtherType=0x8808 at bits[47:32], Opcode=0x0001 at bits[63:48]
                if (xgmii_rxv_r && xgmii_rxc_r == 8'h00) begin
                    if (xgmii_rxd_r[47:32] == 16'h0888 &&
                        xgmii_rxd_r[63:48] == 16'h0100)
                        pd_next = PD_QUANTA;
                    else
                        pd_next = PD_IDLE;
                end else if (!xgmii_rxv_r)
                    pd_next = PD_IDLE;
            end

            PD_QUANTA: begin
                // Third data beat (pipelined): Quanta at bits[15:0]
                if (xgmii_rxv_r && xgmii_rxc_r == 8'h00) begin
                    fc_pause_req    = 1'b1;
                    fc_pause_quanta = {xgmii_rxd_r[7:0], xgmii_rxd_r[15:8]};
                    pd_next = PD_DONE;
                end else if (!xgmii_rxv_r)
                    pd_next = PD_IDLE;
            end

            PD_DONE: begin
                if (!xgmii_rxv_r)
                    pd_next = PD_IDLE;
            end

            default: pd_next = PD_IDLE;
        endcase
    end

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // Flow Control
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    flow_ctrl_10g u_flow_ctrl (
        .clk                  (clk),
        .rst_n                (rst_n),
        .rx_pause_req_i       (fc_pause_req),
        .rx_pause_quanta_i    (fc_pause_quanta),
        .tx_pause_apply_o     (fc_pause_apply),
        .pause_timer_active_o (pause_active_o)
    );

    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲
    // Statistics Block
    // 鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲鈺愨晲

    // TX byte count: derive from axis_tkeep_i during frame transmission
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tx_byte_count_w <= 16'h0;
        else if (tx_frame_done)
            tx_byte_count_w <= tx_byte_count_w; // hold last value (stats_block latches on event)
    end

    // RX byte count: count bytes on valid RX output
    logic [15:0] rx_byte_cnt_acc;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_byte_cnt_acc <= 16'h0;
        else if (!rx_enable_i)
            rx_byte_cnt_acc <= 16'h0;
        else if (axis_tvalid_o && axis_tready_i) begin
            // Count bytes: popcount(keep) per beat
            rx_byte_cnt_acc <= rx_byte_cnt_acc +
                {12'h0, axis_tkeep_o[0]} + {12'h0, axis_tkeep_o[1]} +
                {12'h0, axis_tkeep_o[2]} + {12'h0, axis_tkeep_o[3]} +
                {12'h0, axis_tkeep_o[4]} + {12'h0, axis_tkeep_o[5]} +
                {12'h0, axis_tkeep_o[6]} + {12'h0, axis_tkeep_o[7]};
        end
    end
    assign rx_byte_count_w = rx_byte_cnt_acc;

    assign rx_runt_event    = rx_engine_runt;    // stub: will wire in GREEN
    assign rx_jabber_event  = rx_engine_jabber;  // stub
    assign rx_fcs_err_event = rx_fcs_err_o;       // use top-level fcs_err flag
    assign rx_good_event    = !rx_fcs_err_o && rx_frame_done_rx;

    // Register: stretch fc_pause_req pulse to one full clock cycle
    // (combinational pulse → registered level for stats_block capture)
    logic fc_pause_req_1cyc;
    assign tx_pause_event   = fc_pause_req_1cyc;
    assign rx_pause_event   = fc_pause_req_1cyc;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            fc_pause_req_1cyc <= 1'b0;
        else
            fc_pause_req_1cyc <= fc_pause_req;
    end

    // DEBUG: trace fc_pause_req
    `ifdef XSIM
    always_ff @(posedge clk) begin
        if (fc_pause_req)
            $display("[DBG-PD] %0t: fc_pause_req=1  quanta=0x%04h  pd_state=%0d  rxv_r=%0b  rxc_r=0x%02h",
                     $time, fc_pause_quanta, pd_state, xgmii_rxv_r, xgmii_rxc_r);
    end
    `endif

    // RX frame done detection (for stats)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_frame_done_rx <= 1'b0;
        else
            rx_frame_done_rx <= axis_tvalid_o && axis_tready_i && axis_tlast_o;
    end

    // Placeholder: tie off rx_engine per-frame error flags from engine outputs
    assign rx_engine_runt   = rx_runt_cnt_raw  != 32'h0;  // FIXME GREEN
    assign rx_engine_jabber = rx_jabber_cnt_raw != 32'h0;  // FIXME GREEN

    stats_block_10g u_stats (
        .clk                (clk),
        .rst_n              (rst_n),
        .snapshot_i         (stats_snapshot_i),
        .clear_i            (stats_clear_i),
        .tx_frame_event_i   (tx_frame_done),
        .tx_byte_count_i    (tx_byte_count_w),
        .tx_pause_event_i   (tx_pause_event),
        .rx_frame_event_i   (rx_frame_done_rx),
        .rx_byte_count_i    (rx_byte_count_w),
        .rx_runt_event_i    (rx_runt_event),
        .rx_jabber_event_i  (rx_jabber_event),
        .rx_fcs_err_event_i (rx_fcs_err_event),
        .rx_pause_event_i   (rx_pause_event),
        .rx_good_event_i    (rx_good_event),
        .tx_frame_cnt_o     (tx_frame_cnt_o),
        .tx_byte_cnt_o      (tx_byte_cnt_o),
        .tx_pause_cnt_o     (tx_pause_cnt_o),
        .rx_frame_cnt_o     (rx_frame_cnt_o),
        .rx_byte_cnt_o      (rx_byte_cnt_o),
        .rx_runt_cnt_o      (rx_runt_cnt_o),
        .rx_jabber_cnt_o    (rx_jabber_cnt_o),
        .rx_fcs_err_cnt_o   (rx_fcs_err_cnt_o),
        .rx_pause_cnt_o     (rx_pause_cnt_o),
        .rx_good_cnt_o      (rx_good_cnt_o)
    );

endmodule
