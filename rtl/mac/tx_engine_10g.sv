`timescale 1ns / 1ps
//=============================================================================
// tx_engine_10g.sv — 10G MAC TX Engine (IEEE 802.3 Clause 4/46) — REFACTOR
// WBS-2.1 | Phase 2 Batch 1 | TDD REFACTOR phase
//
// Changes from GREEN:
// - Parameterize: DATA_WIDTH, IFG_MIN, PAD_MIN, CRC_POLY, CRC_INIT, FCS_INSERT
// - Fix SVA NBA timing: as_tx_01 uses $past, as_tx_04 added for tx_done pulse
// - Separate CRC engine from FSM (combinational next_crc, registered crc_reg)
// - FCS byte ordering: little-endian per IEEE 802.3 reflected CRC
// - txc decode: 0x01=start, 0x00=data, 0xFF=idle, 0xF0=FCS terminate
//
// 2026-12 尾拍/FCS 修正 (第七批静态风险 R1/R2):
//   原实现尾拍整体零填充到 8 字节, 60B 帧线上变 68B、1514B 变 1524B (RX 判 jabber);
//   fcs_insert_i=0 时仍发 4 字节全零 FCS。现改为按 axis_tkeep_i 精确计数,
//   数据与 FCS 连续装拍 (尾拍只占真实字节数), 帧尾用 /T/ 终止:
//     - 数据相 = 真实字节 + (不足 PAD_MIN 时的零填充), FCS 紧跟其后
//     - 尾拍 txc = ~keep: 无效 lane 首个填 /T/, 其余 /I/
//     - fcs_insert_i=0 时不产生 FCS 字节, 数据后直接 /T/ 收尾
//     - 装拍恰好占满 8 lane 时额外输出一个 /T/ 收尾拍 (ST_TERM)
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
        ST_TAIL     = 3'h3,   // 尾拍装拍: 数据/补零/FCS 连续输出
        ST_TERM     = 3'h4,   // 装拍恰好满 8 lane 时的 /T/ 收尾拍
        ST_IFG      = 3'h5
    } state_t;

    import mac_10g_pkg::*;

    //=========================================================================
    // MI-061-B1 / CRT-201: XGMII lane 填充 (IEEE 802.3 Clause 46)
    //   有效 lane (keep=1): 透传数据
    //   首个无效 lane: /T/ 终止字符 0xFD
    //   其余无效 lane: idle 字符 0x07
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
    logic [1:0]  pre_cnt;      // preamble beat counter

    //=========================================================================
    // 尾拍装拍寄存器 (R1/R2)
    //   tail_real : 尾拍真实数据字节数 (popcount(tkeep), 0..8)
    //   pad_rem   : 仍需补的零字节数
    //   fcs_rem   : 仍需发送的 FCS 字节数 (0 或 4)
    //=========================================================================
    logic [63:0] tail_data;
    logic [3:0]  tail_real;
    logic [7:0]  pad_rem;
    logic [2:0]  fcs_rem;
    logic [2:0]  fcs_bytes;
    logic [31:0] fcs_val;

    //=========================================================================
    // SVA (Phase 1 audit AS-01~04 for TX)
    //   as_tx_01: 尾拍握手后下一拍处于装拍阶段 (ST_TAIL)
    //=========================================================================
    as_tx_01: assert property(@(posedge clk) disable iff(!rst_n)
        $past(axis_tvalid_i && axis_tready_o) |-> (state inside {ST_DATA, ST_TAIL}));
    as_tx_02: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_IDLE) |-> !tx_busy_o);
    as_tx_03: assert property(@(posedge clk) disable iff(!rst_n)
        tx_frame_done_o |=> !tx_frame_done_o);

    as_tx_04: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_TERM) |=> (state == ST_IFG));

    //=========================================================================
    // Combinational signals
    //=========================================================================
    assign axis_tready_o = (state == ST_DATA);

    // 尾拍真实字节数 / 数据总量 / 补零量
    logic [15:0] tail_rem_bytes;
    logic [15:0] tail_data_total;
    logic [15:0] tail_pad_need;
    assign tail_rem_bytes  = 16'($countones(axis_tkeep_i));
    assign tail_data_total = byte_cnt + tail_rem_bytes;
    assign tail_pad_need   = (pad_enable_i && (tail_data_total < PAD_MIN[15:0]))
                             ? (PAD_MIN[15:0] - tail_data_total) : 16'd0;

    // 当前装拍拍内字节划分
    logic [3:0] bt_real, bt_pad, bt_fcs, bt_total;
    always_comb begin
        bt_real  = (tail_real > 4'd8) ? 4'd8 : tail_real;
        bt_pad   = ((4'd8 - bt_real) < pad_rem) ? (4'd8 - bt_real) : pad_rem[3:0];
        bt_fcs   = ((4'd8 - bt_real - bt_pad) < fcs_rem) ? (4'd8 - bt_real - bt_pad)
                                                          : fcs_rem;
        bt_total = bt_real + bt_pad + bt_fcs;
    end

    // 尾拍装拍 lane 构造
    //   crc_payload 只含数据/补零 lane (FCS lane 置 0), 避免 CRC 与 fcs_use 组合环
    logic [63:0] tail_keep_data;
    logic [63:0] crc_payload;
    logic [7:0]  tail_keep_mask;
    logic [7:0]  crc_data_mask;
    // FCS 字节选择: fcs_val[7:0] 为第一个 FCS 字节, 依次递进
    logic [31:0] crc_beat;
    logic [31:0] fcs_use;
    assign crc_beat = crc64k(crc_reg, crc_payload, crc_data_mask);
    assign fcs_use  = ((bt_real + bt_pad) != 4'd0) ? ~crc_beat : fcs_val;

    always_comb begin
        tail_keep_data = 64'h0;
        crc_payload    = 64'h0;
        tail_keep_mask = 8'h0;
        crc_data_mask  = 8'h0;
        for (int l = 0; l < 8; l++) begin
            if (l < bt_real) begin
                tail_keep_data[l*8 +: 8] = tail_data[l*8 +: 8];
                crc_payload[l*8 +: 8]    = tail_data[l*8 +: 8];
                tail_keep_mask[l]        = 1'b1;
                crc_data_mask[l]         = 1'b1;
            end else if (l < (bt_real + bt_pad)) begin
                tail_keep_data[l*8 +: 8] = 8'h00;
                crc_payload[l*8 +: 8]    = 8'h00;
                tail_keep_mask[l]        = 1'b1;
                crc_data_mask[l]         = 1'b1;
            end else if (l < bt_total) begin
                // FCS 字节: lane 内序号 = l - bt_real - bt_pad
                tail_keep_data[l*8 +: 8] = fcs_use[((4 - fcs_rem) + (l - bt_real - bt_pad))*8 +: 8];
                tail_keep_mask[l]        = 1'b1;
            end
        end
    end

    // FCS 字节选择 (fcs_use) 已在上方声明, 此处不再重复
    // 装拍完成后剩余字节数
    logic [7:0] tail_rem_after;
    assign tail_rem_after = (tail_real - bt_real) + (pad_rem - bt_pad) + (fcs_rem - bt_fcs);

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
                // 满数据拍: 无效 lane 填 /T/ + /I/ (标准 XGMII lane 填充)
                xgmii_txd_o = xgmii_lane_fill(axis_tdata_i, axis_tkeep_i);
                xgmii_txc_o = ~axis_tkeep_i;
                xgmii_tx_valid_o = 1'b1;
            end
            ST_TAIL: begin
                // 尾拍装拍: 数据 + 补零 + FCS 连续放置, 不足 8 lane 时 /T/ 收尾
                xgmii_txd_o = xgmii_lane_fill(tail_keep_data, tail_keep_mask);
                xgmii_txc_o = ~tail_keep_mask;
                xgmii_tx_valid_o = 1'b1;
            end
            ST_TERM: begin
                // 装拍恰好满 8 lane: 单独一个 /T/ 收尾拍 (lane0=/T/, 其余 /I/)
                xgmii_txd_o = {56'h07070707070707, XGMII_CHAR_TERM};
                xgmii_txc_o = XGMII_TXC_IDLE;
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
                if (pre_cnt >= 0)  // MI-067: 前导只持续1拍 (IEEE 802.3 Clause 46)
                    next_state = ST_DATA;
            end
            ST_DATA: begin
                if (axis_tlast_i && axis_tvalid_i)
                    next_state = ST_TAIL;
            end
            ST_TAIL: begin
                if (bt_total < 4'd8)
                    next_state = ST_IFG;        // 本拍已含 /T/ 终止
                else if (tail_rem_after == 8'd0)
                    next_state = ST_TERM;       // 满拍结束, 需 /T/ 收尾拍
                else
                    next_state = ST_TAIL;       // 继续装拍
            end
            ST_TERM: next_state = ST_IFG;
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
            fcs_val         <= 0;
            pre_cnt         <= 0;
            tail_data       <= 64'h0;
            tail_real       <= 4'd0;
            pad_rem         <= 8'd0;
            fcs_rem         <= 3'd0;
            fcs_bytes       <= 3'd0;
            tx_busy_o       <= 0;
            tx_frame_done_o <= 0;
            tx_underrun_o   <= 0;
            tx_frame_cnt_o  <= 0;
        end else begin
            state           <= next_state;
            tx_frame_done_o <= 0;

            // CRC 覆盖 ST_DATA 的每个有效拍 (含 tlast 满拍, 尾拍在 ST_TAIL 装拍时逐拍累加)
            // MI-067: 移除 next_state==ST_DATA 条件, tlast 满拍也必须累加 CRC
            if (state == ST_DATA && axis_tvalid_i)
                crc_reg <= crc64k(crc_reg, axis_tdata_i, axis_tkeep_i);

            // 尾拍装拍: 每拍累加数据/补零字节 (FCS 不参与 CRC)
            if (state == ST_TAIL) begin
                crc_reg   <= crc_beat;
                tail_real <= tail_real - bt_real;
                pad_rem   <= pad_rem   - bt_pad;
                fcs_rem   <= fcs_rem   - bt_fcs;
                if ((bt_real + bt_pad) != 4'd0)
                    fcs_val <= ~crc_beat;
            end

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
                        tx_busy_o <= 1;
                    end
                    ST_TAIL: begin
                        // 记录真实尾拍并按 PAD_MIN 计算补零量
                        // MI-067: 满拍(tkeep=0xFF)数据已在ST_DATA输出, tail_real=0避免重复
                        tail_data <= axis_tdata_i;
                        tail_real <= (axis_tkeep_i == 8'hFF) ? 4'd0 : 4'($countones(axis_tkeep_i));
                        pad_rem   <= tail_pad_need[7:0];
                        fcs_bytes <= fcs_insert_i ? 3'd4 : 3'd0;
                        fcs_rem   <= fcs_insert_i ? 3'd4 : 3'd0;
                        byte_cnt  <= tail_data_total + tail_pad_need;
                        // 尾拍无数据字节时 (无补零), 直接沿用满拍后的 CRC 取反
                        // MI-067: 组合计算最后一拍 CRC, 避免用旧 crc_reg (NBA 延迟)
                        fcs_val   <= ~crc64k(crc_reg, axis_tdata_i, axis_tkeep_i);
                        tx_busy_o <= 1;
                    end
                    ST_TERM: begin
                        tx_busy_o <= 1;
                    end
                    ST_IFG: begin
                        // IFG 起点 = 终止拍中 /T/ 之后的空闲字节
                        ifg_bytes      <= (state == ST_TERM) ? 6'd7
                                                           : (6'd7 - bt_total[5:0]);
                        tx_frame_len_o <= byte_cnt + {13'd0, fcs_bytes};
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
                        if (axis_tvalid_i)
                            byte_cnt <= byte_cnt + {12'd0, 4'($countones(axis_tkeep_i))};
                    end
                    ST_TAIL: ; // 装拍计数在通用分支处理
                    ST_IFG: ifg_bytes <= ifg_bytes + 6'd8;
                    default: ;
                endcase
            end
        end
    end

endmodule
