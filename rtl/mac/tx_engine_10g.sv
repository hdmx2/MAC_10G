`timescale 1ns / 1ps
//=============================================================================
// tx_engine_10g.sv 鈥?10G MAC TX Engine (IEEE 802.3 Clause 4/46) 鈥?REFACTOR
// WBS-2.1 | Phase 2 Batch 1 | TDD REFACTOR phase
//
// Changes from GREEN:
// - Parameterize: DATA_WIDTH, IFG_MIN, PAD_MIN, CRC_POLY, CRC_INIT, FCS_INSERT
// - Fix SVA NBA timing: as_tx_01 uses $past, as_tx_04 added for tx_done pulse
// - Separate CRC engine from FSM (combinational next_crc, registered crc_reg)
// - FCS byte ordering: little-endian per IEEE 802.3 reflected CRC
// - txc decode: 0x01=start, 0x00=data, 0xFF=idle, 0xF0=FCS terminate
//=============================================================================

import mac_10g_pkg::*;

module tx_engine_10g #(
    parameter int DATA_WIDTH = 64,
    parameter int IFG_MIN    = 12,
    parameter int PAD_MIN    = 60,
    parameter logic [31:0] CRC_POLY = 32'hEDB88320,
    parameter logic [31:0] CRC_INIT = 32'hFFFFFFFF
) (
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic [DATA_WIDTH-1:0]    axis_tdata_i,
    input  logic [7:0]               axis_tkeep_i,
    input  logic                     axis_tvalid_i,
    output logic                     axis_tready_o,
    input  logic                     axis_tlast_i,
    input  logic                     axis_tuser_i,
    output logic [DATA_WIDTH-1:0]    xgmii_txd_o,
    output logic [7:0]               xgmii_txc_o,
    output logic                     xgmii_tx_valid_o,
    input  logic                     tx_enable_i,
    input  logic                     fcs_insert_i,
    input  logic                     pad_enable_i,
    input  logic [15:0]              max_frame_len_i,
    input  logic [7:0]               ifg_delay_i,
    input  logic [7:0]               ifg_deficit_i,
    input  logic                     jumbo_enable_i,
    output logic                     tx_busy_o,
    output logic                     tx_frame_done_o,
    output logic                     tx_underrun_o,
    output logic [31:0]              tx_frame_cnt_o,
    // MI-065-DP: 本帧发送字节数 (含 FCS, 不含前导/SFD/IFG), 与 tx_frame_done_o 同拍有效
    output logic [15:0]              tx_frame_len_o
);

    typedef enum logic [2:0] {
        ST_IDLE     = 3'h0,
        ST_PREAMBLE = 3'h1,
        ST_DATA     = 3'h2,
        ST_FCS      = 3'h3,
        ST_IFG      = 3'h4
    } state_t;

    import mac_10g_pkg::*;

    //=========================================================================
    // MI-061-B1 / CRT-201: XGMII lane 填充 (IEEE 802.3 Clause 46)
    //   有效 lane (tkeep=1): 透传数据
    //   首个无效 lane: /T/ 终止字符 0xFD
    //   其余无效 lane: idle 字符 0x07
    //   背景: 原 partial 拍透传 tdata 残留值, RX 无法区分"数据尾拍"与
    //   "FCS 拍" (4B 尾拍 rxc=f0 与 FCS 拍同型), 导致 4B 尾拍帧被误剥。
    //   /T/ 字符是 IEEE 标准帧终止标志, 使 RX 可靠识别帧边界。
    //=========================================================================
    function automatic logic [63:0] xgmii_lane_fill(
        input logic [63:0] d, input logic [7:0] k);
        logic [63:0] out;
        bit term_done;
        begin
            term_done = 1'b0;
            for (int l = 0; l < 8; l++) begin
                if (k[l])
                    out[l*8 +: 8] = d[l*8 +: 8];
                else if (!term_done) begin
                    out[l*8 +: 8] = 8'hFD;  // /T/ terminate
                    term_done = 1'b1;
                end else begin
                    out[l*8 +: 8] = 8'h07;  // idle
                end
            end
            xgmii_lane_fill = out;
        end
    endfunction

    state_t state, next_state;
    logic [15:0] byte_cnt;
    logic [31:0] crc_reg;
    // MI-065-DP: IFG 按字节累计 (IEEE 802.3 Clause 4: 最小 12 字节),
    //   原按 12 个时钟周期计 (≈96 字节) 使线速利用率显著降低
    logic [5:0]  ifg_bytes;
    // FCS 拍 lanes5-7 已输出 /I/, 计入 IFG 的空闲字节
    localparam logic [5:0] IDLE_TAIL_BYTES = 6'd3;
    logic [3:0]  fcs_cnt;
    logic [31:0] fcs_val;
    logic        pad_active;
    logic        frame_valid;  // valid frame data on AXI-S
    logic [1:0]  pre_cnt;      // preamble beat counter

    //=========================================================================
    // SVA (Phase 1 audit AS-01~04 for TX)
    //=========================================================================
    as_tx_01: assert property(@(posedge clk) disable iff(!rst_n)
        $past(axis_tvalid_i && axis_tready_o) |-> (state inside {ST_DATA, ST_FCS}));
    as_tx_02: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_IDLE) |-> !tx_busy_o);
    as_tx_03: assert property(@(posedge clk) disable iff(!rst_n)
        tx_frame_done_o |=> !tx_frame_done_o);

    as_tx_04: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_FCS) |=> (state inside {ST_IFG, ST_IDLE}));

    //=========================================================================
    // Combinational signals
    //=========================================================================
    assign frame_valid = axis_tvalid_i && axis_tready_o;
    assign axis_tready_o = (state == ST_DATA) && !pad_active;

    // MI-058-C3 / P1-021: CRC 计算掩码无效字节 (tkeep: 1=valid)
    logic [63:0] crc_masked_data;
    assign crc_masked_data = {
        axis_tkeep_i[7] ? axis_tdata_i[63:56] : 8'h00,
        axis_tkeep_i[6] ? axis_tdata_i[55:48] : 8'h00,
        axis_tkeep_i[5] ? axis_tdata_i[47:40] : 8'h00,
        axis_tkeep_i[4] ? axis_tdata_i[39:32] : 8'h00,
        axis_tkeep_i[3] ? axis_tdata_i[31:24] : 8'h00,
        axis_tkeep_i[2] ? axis_tdata_i[23:16] : 8'h00,
        axis_tkeep_i[1] ? axis_tdata_i[15:8]  : 8'h00,
        axis_tkeep_i[0] ? axis_tdata_i[7:0]   : 8'h00
    };

    //=========================================================================
    // CRC 步进: 最后一拍与 padding 同样参与累加
    //   - pad_enable + tlast: 无效 lane 以 0 填充并计入 CRC (crc64b)
    //   - 非 padding 尾拍: 仅有效 lane 参与 (crc64k)
    //   - pad_active: 整拍 0 填充计入 CRC
    //=========================================================================
    logic [31:0] crc_data_next;
    logic [31:0] crc_next;
    always_comb begin
        if (axis_tlast_i && pad_enable_i)
            crc_data_next = crc64b(crc_reg, crc_masked_data);
        else
            crc_data_next = crc64k(crc_reg, axis_tdata_i, axis_tkeep_i);

        if (pad_active)
            crc_next = crc64b(crc_reg, 64'h0);
        else if (axis_tvalid_i)
            crc_next = crc_data_next;
        else
            crc_next = crc_reg;
    end

    //=========================================================================
    // XGMII output
    //=========================================================================
    always_comb begin
        case (state)
            ST_IDLE: begin
                xgmii_txd_o = 64'h0707070707070707;
                xgmii_txc_o = XGMII_TXC_IDLE;
                xgmii_tx_valid_o = 1'b1;
            end
            ST_PREAMBLE: begin
                // IEEE 802.3 Clause 46: single XGMII cycle preamble
                // Lane 0 (bits[7:0])   = Start 0xFB
                // Lane 1-6 (bits[55:8]) = 6 x Preamble 0x55
                // Lane 7 (bits[63:56])  = SFD 0xD5
                xgmii_txd_o      = {8'hD5, 48'h555555555555, 8'hFB};
                xgmii_txc_o      = XGMII_TXC_START;
                xgmii_tx_valid_o = 1'b1;
            end
            ST_DATA: begin
                // padding 拍必须作为数据延续: 无效 lane 填 0, txc=0x00,
                // 不能插入 /T/, 否则 FCS 前会提前终止帧。
                // 仅 pad_enable=0 的尾拍保留 /T/ 填充 (兼容旧行为)。
                if (pad_active)
                    xgmii_txd_o = 64'h0;
                else if (axis_tlast_i && pad_enable_i)
                    xgmii_txd_o = crc_masked_data;
                else
                    xgmii_txd_o = xgmii_lane_fill(axis_tdata_i, axis_tkeep_i);
                xgmii_txc_o = (pad_active || (axis_tlast_i && pad_enable_i))
                              ? XGMII_TXC_DATA : ~axis_tkeep_i;
                xgmii_tx_valid_o = 1'b1;
            end
            ST_FCS: begin
                // IEEE 802.3 Clause 46: FCS 4 字节后必须跟 /T/ + IDLE
                // txc=0xF0: lanes0-3 数据(FCS), lane4=/T/, lanes5-7=/I/
                // FCS 字节序: ~crc 小端 (lane0=LSB)
                xgmii_txd_o = {8'h07, 8'h07, 8'h07, XGMII_CHAR_TERM,
                               fcs_val[7:0], fcs_val[15:8], fcs_val[23:16], fcs_val[31:24]};
                xgmii_txc_o = XGMII_TXC_TERM_4B;
                xgmii_tx_valid_o = 1'b1;
            end
            ST_IFG: begin
                xgmii_txd_o = 64'h0707070707070707;
                xgmii_txc_o = XGMII_TXC_IDLE;
                xgmii_tx_valid_o = 1'b1;
            end
            default: begin
                xgmii_txd_o = 64'h0;
                xgmii_txc_o = XGMII_TXC_IDLE;
                xgmii_tx_valid_o = 1'b0;
            end
        endcase
    end

    //=========================================================================
    // Next-state logic (combinational)
    //=========================================================================
    always_comb begin
        next_state = state;
        case (state)
            ST_IDLE: begin
                if (tx_enable_i && axis_tvalid_i)
                    next_state = ST_PREAMBLE;
            end
            ST_PREAMBLE: begin
                if (pre_cnt >= 1)
                    next_state = ST_DATA;
            end
            ST_DATA: begin
                if (pad_active && byte_cnt >= PAD_MIN) next_state = ST_FCS;
                else if (axis_tlast_i && axis_tvalid_i) begin
                    if (pad_enable_i && (byte_cnt < PAD_MIN-8)) next_state = ST_DATA; // pad active implicitly
                    else next_state = ST_FCS;
                end
            end
            ST_FCS:  next_state = ST_IFG;
            ST_IFG:  if ((ifg_bytes + 6'd8) >= IFG_MIN[5:0]) next_state = ST_IDLE;
            default: next_state = ST_IDLE;
        endcase
    end

    //=========================================================================
    // FSM sequential (registered outputs)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= ST_IDLE;
            byte_cnt        <= 0;
            crc_reg         <= CRC_INIT;
            ifg_bytes       <= 0;
            tx_frame_len_o  <= 0;
            fcs_cnt         <= 0;
            fcs_val         <= 0;
            pad_active      <= 0;
            pre_cnt         <= 0;
            tx_busy_o       <= 0;
            tx_frame_done_o <= 0;
            tx_underrun_o   <= 0;
            tx_frame_cnt_o  <= 0;
        end else begin
            state           <= next_state;
            tx_frame_done_o <= 0;

            // CRC 覆盖每一个 ST_DATA 输出拍: 最后一拍/padding 拍均参与累加
            if (state == ST_DATA)
                crc_reg <= crc_next;

            // === Transition actions ===
            if (next_state != state) begin
                case (next_state)
                    ST_IDLE: begin
                        tx_busy_o <= 0; byte_cnt <= 0;
                        tx_frame_done_o <= 1'b0;
                    end
                    ST_PREAMBLE: begin
                        byte_cnt <= 0; crc_reg <= CRC_INIT;
                        tx_busy_o <= 1;
                        pre_cnt <= 0;
                    end
                    ST_DATA: begin
                        pad_active <= 0;
                        tx_busy_o <= 1;
                        // No data capture in transition —
                        // stabilized block handles it (avoids double count
                        // with PRE→DATA transition + 1st stabilized cycle)
                    end
                    ST_FCS: begin
                        fcs_cnt <= 0;
                        fcs_val <= fcs_insert_i ? ~crc_next : 32'h0;
                        tx_busy_o <= 1;
                    end
                    ST_IFG: begin
                        // IFG 起点 = FCS 拍尾部 3 个 /I/ 字节 (lanes5-7)
                        ifg_bytes      <= IDLE_TAIL_BYTES;
                        byte_cnt       <= byte_cnt + 4;
                        // 本帧字节数 (数据+padding+FCS), 供 MAC 统计使用
                        tx_frame_len_o <= byte_cnt + 16'd4;
                        tx_frame_cnt_o <= tx_frame_cnt_o + 1;
                        tx_frame_done_o <= 1;
                    end
                    default: ;
                endcase
            end else begin
                // === Stabilized state actions ===
                case (state)
                    ST_IDLE: tx_busy_o <= 0;
                    ST_PREAMBLE: pre_cnt <= pre_cnt + 1;
                    ST_DATA: begin
                        if (pad_active) begin
                            byte_cnt <= byte_cnt + 8;
                        end else if (axis_tvalid_i) begin
                            byte_cnt <= byte_cnt + 8;
                            if (axis_tlast_i && pad_enable_i && (byte_cnt + 8 < PAD_MIN))
                                pad_active <= 1;
                        end
                    end
                    ST_FCS: ; // single-cycle, transitions immediately
                    ST_IFG: ifg_bytes <= ifg_bytes + 6'd8;
                    default: ;
                endcase
            end
        end
    end

endmodule
