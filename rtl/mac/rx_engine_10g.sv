`timescale 1ns / 1ps
//=============================================================================
// rx_engine_10g.sv 鈥?10G MAC RX Engine (IEEE 802.3 Clause 4/46) 鈥?REFACTOR
// WBS-2.2 | Phase 2 Batch 1
//
// Changes from GREEN:
// - Parameterize MIN_FRAME_LEN, CRC_MAGIC for easy tuning
// - Add SVA AS-01~07 (Phase 1 audit compliance)
// - Add PREAMBLE timeout (return to IDLE if valid lost)
// - Add ST_DATA valid-loss watchdog
// - Code style: explicit case states, improved readability
// Audit Fix (2026-08-08):
// - SEC-XGMII-01: Add jabber/giant frame detection (byte_cnt > max_frame_len && !jumbo_enable 鈫?ST_DROP)
// - QA-STYLE-01: Replace embedded crc8b/crc64b with import mac_10g_pkg::*
// - SEC-XGMII-02: ST_DROP rx_busy_o=0; send empty beat with tuser=1 on DROP exit
// - QA-SVA-02: Fix as_05 disable iff (!$past(rst_n)) to avoid post-reset false fail
// - PM-ISS-02: Add ports axis_tready_i, rx_runt_cnt_o, rx_jabber_cnt_o, rx_fcs_err_cnt_o, rx_good_cnt_o
//=============================================================================

import mac_10g_pkg::*;

module rx_engine_10g #(
    parameter int DATA_WIDTH        = 64,
    parameter int MIN_FRAME_LEN     = 64,
    // MI-061-B3 / CRT-201: 残差魔数修正 0x6904BB59→0xC704DD7B (= pkg CRC32_MAGIC)
    //   独立参考实现证实: M + FCS(大端补码序) 残差恒为 0xC704DD7B
    parameter int CRC_MAGIC         = 32'hC704DD7B
) (
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic [DATA_WIDTH-1:0]    xgmii_rxd_i,
    input  logic [7:0]               xgmii_rxc_i,
    input  logic                     xgmii_rx_valid_i,
    output logic [DATA_WIDTH-1:0]    axis_tdata_o,
    (* DONT_TOUCH = "true" *) output logic [7:0]               axis_tkeep_o,
    output logic                     axis_tvalid_o,
    output logic                     axis_tlast_o,
    output logic                     axis_tuser_o,
    input  logic                     axis_tready_i,
    input  logic                     rx_enable_i,
    input  logic                     promiscuous_i,
    input  logic                     fcs_strip_i,
    input  logic [15:0]              max_frame_len_i,
    input  logic                     jumbo_enable_i,
    output logic                     rx_busy_o,
    output logic                     rx_frame_err_o,
    output logic                     rx_fcs_err_o,
    output logic [31:0]              rx_frame_cnt_o,
    output logic [31:0]              rx_runt_cnt_o,
    output logic [31:0]              rx_jabber_cnt_o,
    output logic [31:0]              rx_fcs_err_cnt_o,
    output logic [31:0]              rx_good_cnt_o,
    // MI-061-B1 / CRT-201: IEEE 802.3x PAUSE 帧检测 (原 mac_core 恒接 0, 检测缺失)
    output logic                     rx_pause_req_o,     // 单拍脉冲
    output logic [15:0]              rx_pause_quanta_o,  // pause_time 字段
    // MI-065-DP: 本帧接收字节数 (含 FCS, 不含前导/SFD/IFG), 与帧计数更新同拍有效
    output logic [15:0]              rx_frame_len_o
);

    typedef enum logic [2:0] {
        ST_IDLE     = 3'h0,
        ST_PREAMBLE = 3'h1,
        ST_DATA     = 3'h2,
        ST_CHECK    = 3'h3,
        ST_DROP     = 3'h4
    } state_t;

    state_t state, next_state;
    logic [15:0] byte_cnt;
    logic [31:0] crc_reg;
    // MI-065-DP: 帧长按真实字节累计 (原每拍固定 +8)
    //   byte_cnt 只累计数据字节 (FCS 拍单独 +4), 因此数据相上限 =
    //   max_frame_len + 802.1Q tag(4) - FCS(4): 1518 字节标准帧与 1522 字节
    //   VLAN 帧均合法, >1522 才判 jabber
    localparam logic [15:0] VLAN_TAG_BYTES = 16'd4;
    // 数据相帧长上限 (含 802.1Q tag, 不含 FCS): 1518-byte 标准帧与 1522-byte VLAN 帧合法
    wire [15:0] data_max_w = max_frame_len_i + VLAN_TAG_BYTES - 16'd4;
    logic [63:0] pre_data;
    logic [7:0]  pre_keep;
    logic        pre_valid;

    //=========================================================================
    // MI-061-B1 / CRT-201: IEEE 802.3x PAUSE 帧检测
    //   帧格式: DA=01:80:C2:00:00:01, EtherType=0x8808 (bytes12-13),
    //           Opcode=0x0001 (bytes14-15), pause_time (bytes16-17)
    //   检测: 第一拍 DA 匹配 + 第二拍 Type/Opcode 匹配 → 第三拍发脉冲 + quanta
    //   (原实现 PAUSE 检测整体缺失, mac_core flow_ctrl 恒接 0)
    //=========================================================================
    logic pause_da_match;    // 第一拍 DA=01-80-C2-00-00-01
    logic pause_pending;     // 第二拍 Type/Opcode 已匹配
    localparam logic [47:0] PAUSE_DA = 48'h0100_00C2_8001; // lane 序 (byte5..byte0)

    //=========================================================================
    // SVA Assertions (Phase 1 audit AS-01~07)
    //   MI-061-B3 / CRT-201: as_01/as_05/as_07 语义对齐 MI-055 行为
    //   (MI-055 在 ST_CHECK/ST_DROP 末拍输出空 last beat: tvalid=1, tlast=1,
    //    busy=0 — 原 as_01/as_07 要求 tvalid→busy 与 CHECK∈busy 集合过时;
    //    as_05 帧计数在进入 ST_CHECK 拍同拍更新, |=> 检查错位一拍)
    //=========================================================================
    as_01: assert property(@(posedge clk) disable iff(!rst_n)
        axis_tvalid_o |-> (rx_busy_o || axis_tlast_o));
    as_02: assert property(@(posedge clk) disable iff(!rst_n)
        axis_tlast_o |-> axis_tvalid_o);
    as_03: assert property(@(posedge clk) disable iff(!rst_n)
        axis_tuser_o |-> axis_tvalid_o);
    as_04: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_IDLE) |-> !axis_tvalid_o);
    as_05: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_CHECK) |-> rx_frame_cnt_o == $past(rx_frame_cnt_o) + 1);
    as_06: assert property(@(posedge clk) disable iff(!rst_n)
        (state == ST_IDLE) |-> (crc_reg == 32'hFFFFFFFF));
    as_07: assert property(@(posedge clk) disable iff(!rst_n)
        (state inside {ST_PREAMBLE, ST_DATA}) |-> rx_busy_o);

    // CRC32 functions imported from mac_10g_pkg (QA-STYLE-01 fix)

    //=========================================================================
    // FSM + Data Path (transition block captures first beat)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= ST_IDLE;
            byte_cnt         <= 0;
            rx_frame_cnt_o   <= 0;
            rx_runt_cnt_o    <= 0;
            rx_jabber_cnt_o  <= 0;
            rx_fcs_err_cnt_o <= 0;
            rx_good_cnt_o    <= 0;
            rx_busy_o        <= 0;
            rx_frame_err_o <= 0;
            rx_fcs_err_o   <= 0;
            axis_tdata_o   <= 0;
            axis_tkeep_o   <= 0;
            axis_tvalid_o  <= 0;
            axis_tlast_o   <= 0;
            axis_tuser_o   <= 0;
            crc_reg        <= 32'hFFFFFFFF;
            pre_valid      <= 1'b0;
            // MI-061-B1: PAUSE 检测状态复位
            pause_da_match <= 1'b0;
            pause_pending  <= 1'b0;
            rx_pause_req_o <= 1'b0;
            rx_pause_quanta_o <= 16'h0;
            rx_frame_len_o <= 16'h0;
        end else begin
            state <= next_state;

            if (next_state != state) begin
                // === Transition: first cycle in new state ===
                case (next_state)
                    ST_IDLE: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o <= 0; byte_cnt <= 0; crc_reg <= 32'hFFFFFFFF;
                    end

                    ST_PREAMBLE: begin
                        axis_tvalid_o <= 0;
                        rx_busy_o <= 1;
                    end

                    ST_DATA: begin
                    rx_busy_o <= 1;
                    pre_valid <= 1'b0;
                    if (pre_valid) begin
                        $display("[DBG-RX-TRANS] %0t: using pre_data=%016h, state=%0d", $time, pre_data, state);
                        // MI-061-B1: 第一拍 DA 捕获 (PAUSE 检测)
                        pause_da_match <= (pre_data[47:0] == PAUSE_DA);
                        axis_tdata_o  <= pre_data;
                        axis_tkeep_o  <= pre_keep;
                        axis_tvalid_o <= 1;
                        axis_tlast_o  <= 0;
                        axis_tuser_o  <= 0;
                        byte_cnt      <= 16'($countones(pre_keep));
                        // MI-061-B3: keep 感知 CRC (pre_keep: 1=数据 lane)
                        crc_reg       <= crc64k(32'hFFFFFFFF, pre_data, pre_keep);
                    end else if (xgmii_rx_valid_i && xgmii_rxc_i != XGMII_TXC_IDLE &&
                                 !xgmii_is_term(xgmii_rxc_i)) begin
                        $display("[DBG-RX-TRANS] %0t: direct rxd=%016h rxc=%02h state=%0d", $time, xgmii_rxd_i, xgmii_rxc_i, state);
                        // MI-061-B1: 第一拍 DA 捕获 (PAUSE 检测)
                        pause_da_match <= (xgmii_rxd_i[47:0] == PAUSE_DA);
                        // MI-061-B3 / CRT-201: keep 感知 CRC — 仅数据 lane (~rxc=1)
                        //   参与 CRC; 旧实现全 64 位喂入, FCS beat 的 lanes4-7
                        //   (0x07 idle 字符) 被当作数据污染残差
                        axis_tdata_o  <= xgmii_rxd_i;
                        axis_tkeep_o  <= ~xgmii_rxc_i;
                        axis_tvalid_o <= 1;
                        axis_tlast_o  <= 0;
                        axis_tuser_o  <= 0;
                        byte_cnt      <= 16'($countones(~xgmii_rxc_i));
                        crc_reg       <= crc64k(32'hFFFFFFFF, xgmii_rxd_i, ~xgmii_rxc_i);
                    end else begin
                            axis_tvalid_o <= 0;
                            byte_cnt      <= 0;
                            crc_reg       <= 32'hFFFFFFFF;
                            pause_da_match <= 1'b0;
                        end
                    end

                    ST_CHECK: begin
                        // MI-055 (CRT-106 P0-021): 输出空 last beat 标记帧边界
                        //   原: tvalid=0, tlast=0 — 帧边界丢失
                        //   修: tvalid=1, tlast=1, tuser=CRC错误标志 — 标记帧结束
                        axis_tvalid_o  <= 1;
                        axis_tlast_o   <= 1;
                        axis_tuser_o   <= (crc32_reverse(crc_reg) != CRC_MAGIC) ? 1'b1 : 1'b0;
                        axis_tdata_o   <= '0;
                        axis_tkeep_o   <= '0;
                        rx_busy_o      <= 0;
                        rx_fcs_err_o   <= (crc32_reverse(crc_reg) != CRC_MAGIC);
                        rx_frame_err_o <= (byte_cnt < MIN_FRAME_LEN[15:0]);
                        // MI-065-DP: 本帧接收字节数 (含 FCS), 供 MAC 统计累加
                        rx_frame_len_o <= byte_cnt;
                        rx_frame_cnt_o <= rx_frame_cnt_o + 1;
                        crc_reg        <= 32'hFFFFFFFF;
                        // MI-047-D: Frame classification counters
                        // MI-065-DP: byte_cnt 已含 FCS, 直接与最小帧长 64 比较
                        //   (原 (byte_cnt-4) 在精确计数下会把 64 字节合法帧误判 runt)
                        if (byte_cnt < MIN_FRAME_LEN[15:0]) begin
                            rx_runt_cnt_o    <= rx_runt_cnt_o + 1;
                        end else if (crc32_reverse(crc_reg) != CRC_MAGIC) begin
                            rx_fcs_err_cnt_o <= rx_fcs_err_cnt_o + 1;
                        end else begin
                            rx_good_cnt_o    <= rx_good_cnt_o + 1;
                        end
                    end

                    ST_DROP: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o <= 0; crc_reg <= 32'hFFFFFFFF;
                        // MI-047-D: Jabber counter (only if due to size overflow)
                        if (byte_cnt > data_max_w && !jumbo_enable_i) begin
                            rx_jabber_cnt_o <= rx_jabber_cnt_o + 1;
                        end
                    end

                    default: ;
                endcase
            end else begin
                // === Stabilized state ===
                case (state)
                    ST_IDLE: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o <= 0;
                    end

                    ST_PREAMBLE: begin
                        axis_tvalid_o <= 0;
                        rx_busy_o <= 1;
                        // Pre-capture first data beat arriving one cycle
                        // ahead of the ST_DATA transition
                        if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00) begin
                            pre_data  <= xgmii_rxd_i;
                            pre_keep  <= ~xgmii_rxc_i;
                            pre_valid <= 1'b1;
                        end
                    end

                    ST_DATA: begin
                        rx_busy_o <= 1;
                        // MI-061-B1 / CRT-201: PAUSE 检测 (帧头三拍流水判别)
                        rx_pause_req_o <= 1'b0;  // 单拍脉冲自恢复
                        if (byte_cnt == 8 && xgmii_rx_valid_i) begin
                            // 第二拍 (bytes8-15): Type@bytes12-13, Opcode@bytes14-15
                            pause_pending <= pause_da_match &&
                                             (xgmii_rxd_i[47:32] == 16'h0888) &&
                                             (xgmii_rxd_i[63:48] == 16'h0100);
                        end else if (byte_cnt == 16 && xgmii_rx_valid_i && pause_pending) begin
                            // 第三拍 (bytes16-17): pause_time → 单拍脉冲 + quanta
                            rx_pause_req_o    <= 1'b1;
                            rx_pause_quanta_o <= {xgmii_rxd_i[7:0], xgmii_rxd_i[15:8]};
                            pause_pending     <= 1'b0;
                        end
                        if (xgmii_rx_valid_i && xgmii_rxc_i != XGMII_TXC_IDLE) begin
                            // FCS 拍: lane0-3=FCS, lane4=/T/, lanes5-7=/I/
                            //   (tx_engine ST_FCS → txc=0xF0)
                            if (xgmii_rxc_i == XGMII_TXC_TERM_4B) begin
                                crc_reg       <= crc64k(crc_reg, xgmii_rxd_i, ~xgmii_rxc_i);
                                // FCS 拍只有 lane0-3 是数据, 计 4 字节 (原固定 +8 多算 4)
                                byte_cnt      <= byte_cnt + 16'($countones(~xgmii_rxc_i));
                                axis_tvalid_o <= 1'b0;
                            end else begin
                                // MI-061-B3 / CRT-201: keep 感知 CRC — 仅数据 lane 参与
                                axis_tdata_o  <= xgmii_rxd_i;
                                axis_tkeep_o  <= ~xgmii_rxc_i;
                                axis_tvalid_o <= 1;
                                axis_tlast_o  <= 0;
                                axis_tuser_o  <= 0;
                                // 按有效 lane 数累计 (尾拍 keep 不足 8 时不再多算)
                                byte_cnt      <= byte_cnt + 16'($countones(~xgmii_rxc_i));
                                crc_reg       <= crc64k(crc_reg, xgmii_rxd_i, ~xgmii_rxc_i);
                            end
                        end else begin
                            axis_tvalid_o <= 0;
                        end
                    end

                    ST_CHECK: begin
                        // MI-055: ST_CHECK 仅持续 1 拍 (next_state=ST_IDLE), 此分支为安全冗余
                        axis_tvalid_o  <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o      <= 0;
                        rx_fcs_err_o   <= (crc32_reverse(crc_reg) != CRC_MAGIC);
                        rx_frame_err_o <= (byte_cnt < MIN_FRAME_LEN[15:0]);
                    end

                    ST_DROP: begin
                        if (xgmii_rx_valid_i && xgmii_rxc_i == 8'hFF) begin
                            // Last DROP cycle: send empty beat with tuser=1
                            axis_tvalid_o <= 1; axis_tlast_o <= 1; axis_tuser_o <= 1;
                            axis_tdata_o  <= 0; axis_tkeep_o  <= 0;
                            rx_busy_o     <= 0;
                        end else begin
                            axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                            rx_busy_o     <= 0;
                            if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00)
                                byte_cnt <= byte_cnt + 8;
                        end
                    end

                    default: ;
                endcase
            end
        end
    end

    //=========================================================================
    // Next-state logic (with valid-loss watchdog)
    //=========================================================================
    always_comb begin
        next_state = state;
        case (state)
            ST_IDLE: begin
                if (rx_enable_i && xgmii_rx_valid_i) begin
                    if (xgmii_rxc_i == 8'h01)
                        next_state = ST_PREAMBLE;
                end
            end

            ST_PREAMBLE: begin
                if (xgmii_rx_valid_i && xgmii_rxc_i == 8'h00)
                    next_state = ST_DATA;
                else if (!xgmii_rx_valid_i)
                    next_state = ST_IDLE;
            end

            ST_DATA: begin
                // MI-065-DP: 超长帧判定按字节, 并预留 802.1Q 的 4 字节 tag
                //   原阈值 max_frame_len 未计入 VLAN tag 且 byte_cnt 每拍 +8 虚增,
                //   使 1513~1518 字节的合法帧被误判 jabber
                if (byte_cnt > data_max_w && !jumbo_enable_i)
                    next_state = ST_DROP;
                else if (xgmii_rx_valid_i && xgmii_rxc_i == XGMII_TXC_IDLE)
                    next_state = ST_CHECK;
                else if (!xgmii_rx_valid_i)
                    next_state = ST_IDLE;
            end

            ST_CHECK:  next_state = ST_IDLE;
            ST_DROP:   if ((xgmii_rx_valid_i && xgmii_rxc_i == 8'hFF) || !xgmii_rx_valid_i) next_state = ST_IDLE;
            default:   next_state = ST_IDLE;
        endcase
    end

endmodule
