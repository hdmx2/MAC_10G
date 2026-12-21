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
// P1-05 (2026-12-21): axis_tready_i 不再是悬空输入 — 本帧任一输出拍未被下游接收
//   (tvalid=1 && tready=0) 即置 bp_err, 帧尾空拍强制 tuser=1, 下游按"整帧丢弃"处理。
//   MAC RX 数据面由 XGMII 线速驱动 (PCS 弹性缓冲无 ready), 本模块不做停顿保持,
//   丢拍语义因此必须显式上报, 而不是静默覆盖输出寄存器。
//=============================================================================

import mac_10g_pkg::*;

module rx_engine_10g #(
    parameter int DATA_WIDTH        = mac_10g_pkg::XGMII_DATA_W,
    parameter int MIN_FRAME_LEN     = 64,
    // MI-061-B3 / CRT-201: 残差魔数修正 0x6904BB59→0xC704DD7B (= pkg CRC32_MAGIC)
    //   独立参考实现证实: M + FCS(大端补码序) 残差恒为 0xC704DD7B
    parameter int CRC_MAGIC         = mac_10g_pkg::CRC32_MAGIC  // 0015: 统一取 pkg 魔数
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
    // P1-05: 本帧已发生"输出拍未被接收"(tready=0) → 帧尾强制 tuser 错误位
    logic        bp_err;

    //=========================================================================
    // 第九批 R-FCS: 多 TERM 尾拍 FCS 拼齐与剥离
    //   旧实现只把独立 txc=0xF0 (4 data + /T/ at lane4) 当 FCS 拍, 0xF8/0xFC/0xFE
    //   (3/2/1 数据字节 + /T/) 被当普通数据转发, 且跨拍 FCS 无法扣留。
    //   现以 4 字节尾缓冲把数据流整体延后 4 字节:
    //     - 每拍按 TERM 所在 lane 得到有效字节数 n = popcount(~txc)
    //     - 缓冲内保留最近 ≤4 字节, 每拍输出 (buf_cnt+n-4) 字节
    //     - 帧结束 (idle) 时缓冲恰好剩最后 4 字节 = FCS, 直接丢弃, 完成跨拍拼齐
    //   fcs_strip_i=0 时旁路该缓冲, 保持旧行为 (仅 0xF0 拍不转发)。
    //=========================================================================
    logic [31:0] fcs_buf;
    logic [2:0]  fcs_buf_cnt;     // 0..4

    function automatic logic [7:0] keep_mask(input logic [3:0] n);
        logic [7:0] m;
        begin
            m = 8'h00;
            for (int i = 0; i < 8; i++)
                if (i < n) m[i] = 1'b1;
            keep_mask = m;
        end
    endfunction

    // 尾缓冲有效字节掩码 (buf_cnt 个字节)
    function automatic logic [31:0] buf_mask(input logic [2:0] cnt);
        begin
            case (cnt)
                3'd0:    buf_mask = 32'h0000_0000;
                3'd1:    buf_mask = 32'h0000_00FF;
                3'd2:    buf_mask = 32'h0000_FFFF;
                3'd3:    buf_mask = 32'h00FF_FFFF;
                default: buf_mask = 32'hFFFF_FFFF;
            endcase
        end
    endfunction

    // 当前 XGMII 拍 (TERM 拍只取 /T/ 之前的有效 lane)
    logic [3:0]  dl_n, dl_total, dl_emit;
    logic [95:0] dl_comb;
    logic [63:0] dl_out_data;
    logic [7:0]  dl_out_keep;
    logic [31:0] dl_next_buf;
    logic [2:0]  dl_next_cnt;
    assign dl_n       = 4'($countones(~xgmii_rxc_i));
    // 缓冲右对齐: 旧缓冲有效字节在低端, 新字节从第 buf_cnt 个字节起插入
    assign dl_comb    = ({32'h0, xgmii_rxd_i} << (8 * fcs_buf_cnt)) |
                        {64'h0, (fcs_buf & buf_mask(fcs_buf_cnt))};
    assign dl_total   = {1'b0, fcs_buf_cnt} + dl_n;
    assign dl_emit    = (dl_total > 4) ? (dl_total - 4) : 4'd0;
    assign dl_out_data = dl_comb[63:0];
    assign dl_out_keep = keep_mask(dl_emit);
    assign dl_next_buf = dl_comb[8*dl_emit +: 32];
    assign dl_next_cnt = dl_total - dl_emit;

    // 帧首拍 (缓冲为空) 的延迟输出
    logic [3:0]  pre_n, pre_emit;
    logic [95:0] pre_comb;
    logic [7:0]  pre_out_keep;
    logic [31:0] pre_next_buf;
    logic [2:0]  pre_next_cnt;
    assign pre_n       = 4'($countones(pre_keep));
    assign pre_comb    = {32'h0, pre_data};   // 帧首拍缓冲为空, 有效字节自 lane0
    assign pre_emit    = (pre_n > 4) ? (pre_n - 4) : 4'd0;
    assign pre_out_keep = keep_mask(pre_emit);
    assign pre_next_buf = pre_comb[8*pre_emit +: 32];
    assign pre_next_cnt = pre_n - pre_emit;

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
            fcs_buf        <= 32'h0;
            fcs_buf_cnt    <= 3'd0;
            bp_err         <= 1'b0;
        end else begin
            state <= next_state;

            // P1-05: 输出拍 (含帧尾空拍) 未被下游接收 → 本帧已丢拍, 置错误标记
            if (axis_tvalid_o && !axis_tready_i)
                bp_err <= 1'b1;

            if (next_state != state) begin
                // === Transition: first cycle in new state ===
                case (next_state)
                    ST_IDLE: begin
                        axis_tvalid_o <= 0; axis_tlast_o <= 0; axis_tuser_o <= 0;
                        rx_busy_o <= 0; byte_cnt <= 0; crc_reg <= 32'hFFFFFFFF;
                        // 帧间清空 FCS 尾缓冲 (上一帧最后 4 字节已作为 FCS 丢弃)
                        fcs_buf <= 32'h0; fcs_buf_cnt <= 3'd0;
                        bp_err  <= 1'b0;
                    end

                    ST_PREAMBLE: begin
                        axis_tvalid_o <= 0;
                        rx_busy_o <= 1;
                        bp_err <= 1'b0;
                    end

                    ST_DATA: begin
                    rx_busy_o <= 1;
                    pre_valid <= 1'b0;
                    if (pre_valid) begin
                        // MI-061-B1: 第一拍 DA 捕获 (PAUSE 检测)
                        pause_da_match <= (pre_data[47:0] == PAUSE_DA);
                        if (fcs_strip_i) begin
                            // 帧首拍进入 4 字节尾缓冲: 先扣留 4 字节, 仅输出 emit 字节
                            axis_tdata_o  <= pre_data;
                            axis_tkeep_o  <= pre_out_keep;
                            axis_tvalid_o <= (pre_emit != 0);
                            fcs_buf       <= pre_next_buf;
                            fcs_buf_cnt   <= pre_next_cnt;
                        end else begin
                            axis_tdata_o  <= pre_data;
                            axis_tkeep_o  <= pre_keep;
                            axis_tvalid_o <= 1;
                            fcs_buf_cnt   <= 3'd0;
                        end
                        axis_tlast_o  <= 0;
                        axis_tuser_o  <= 0;
                        byte_cnt      <= 16'($countones(pre_keep));
                        // MI-061-B3: keep 感知 CRC (pre_keep: 1=数据 lane)
                        crc_reg       <= crc64k(32'hFFFFFFFF, pre_data, pre_keep);
                    end else if (xgmii_rx_valid_i && xgmii_rxc_i != XGMII_TXC_IDLE &&
                                 !xgmii_is_term(xgmii_rxc_i)) begin
                        // MI-061-B1: 第一拍 DA 捕获 (PAUSE 检测)
                        pause_da_match <= (xgmii_rxd_i[47:0] == PAUSE_DA);
                        // MI-061-B3 / CRT-201: keep 感知 CRC — 仅数据 lane (~rxc=1)
                        //   参与 CRC; 旧实现全 64 位喂入, FCS beat 的 lanes4-7
                        //   (0x07 idle 字符) 被当作数据污染残差
                        if (fcs_strip_i) begin
                            axis_tdata_o  <= dl_out_data;
                            axis_tkeep_o  <= dl_out_keep;
                            axis_tvalid_o <= (dl_emit != 0);
                            fcs_buf       <= dl_next_buf;
                            fcs_buf_cnt   <= dl_next_cnt;
                        end else begin
                            axis_tdata_o  <= xgmii_rxd_i;
                            axis_tkeep_o  <= ~xgmii_rxc_i;
                            axis_tvalid_o <= 1;
                            fcs_buf_cnt   <= 3'd0;
                        end
                        axis_tlast_o  <= 0;
                        axis_tuser_o  <= 0;
                        byte_cnt      <= 16'($countones(~xgmii_rxc_i));
                        crc_reg       <= crc64k(32'hFFFFFFFF, xgmii_rxd_i, ~xgmii_rxc_i);
                    end else begin
                            axis_tvalid_o <= 0;
                            byte_cnt      <= 0;
                            crc_reg       <= 32'hFFFFFFFF;
                            pause_da_match <= 1'b0;
                            fcs_buf        <= 32'h0;
                            fcs_buf_cnt    <= 3'd0;
                        end
                    end

                    ST_CHECK: begin
                        // MI-055 (CRT-106 P0-021): 输出空 last beat 标记帧边界
                        //   原: tvalid=0, tlast=0 — 帧边界丢失
                        //   修: tvalid=1, tlast=1, tuser=CRC错误标志 — 标记帧结束
                        // R3: 该空尾拍 (tlast=1, tkeep=0) 必须透传到 AXI-S,
                        //   mac_core 侧不再用 addr_pass 门控帧结束拍 (见 axis_tvalid_o),
                        //   保证 tlast 不因地址过滤结论提前清零而丢失。
                        axis_tvalid_o  <= 1;
                        axis_tlast_o   <= 1;
                        // P1-05: tuser = FCS 错误 或 本帧发生过丢拍 (下游据此整帧丢弃)
                        axis_tuser_o   <= ((crc32_reverse(crc_reg) != CRC_MAGIC) | bp_err) ? 1'b1 : 1'b0;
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
                        bp_err <= 1'b0;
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
                            if (fcs_strip_i) begin
                                // 第九批 R-FCS: 按 TERM lane 得到有效字节数, 全部进入 4 字节
                                //   尾缓冲; 跨拍 FCS (0xF0/0xF8/0xFC/0xFE) 在帧尾统一切除。
                                axis_tdata_o  <= dl_out_data;
                                axis_tkeep_o  <= dl_out_keep;
                                axis_tvalid_o <= (dl_emit != 0);
                                axis_tlast_o  <= 0;
                                axis_tuser_o  <= 0;
                                fcs_buf       <= dl_next_buf;
                                fcs_buf_cnt   <= dl_next_cnt;
                            end else if (xgmii_rxc_i == XGMII_TXC_TERM_4B) begin
                                // 兼容旧行为 (fcs_strip_i=0): 独立 0xF0 FCS 拍不转发
                                crc_reg       <= crc64k(crc_reg, xgmii_rxd_i, ~xgmii_rxc_i);
                                byte_cnt      <= byte_cnt + 16'($countones(~xgmii_rxc_i));
                                axis_tvalid_o <= 1'b0;
                            end else begin
                                // MI-061-B3 / CRT-201: keep 感知 CRC — 仅数据 lane 参与
                                axis_tdata_o  <= xgmii_rxd_i;
                                axis_tkeep_o  <= ~xgmii_rxc_i;
                                axis_tvalid_o <= 1;
                                axis_tlast_o  <= 0;
                                axis_tuser_o  <= 0;
                                byte_cnt      <= byte_cnt + 16'($countones(~xgmii_rxc_i));
                                crc_reg       <= crc64k(crc_reg, xgmii_rxd_i, ~xgmii_rxc_i);
                            end
                            // fcs_strip_i=1 分支的帧长/CRC 统一在此累加
                            if (fcs_strip_i) begin
                                byte_cnt <= byte_cnt + 16'($countones(~xgmii_rxc_i));
                                crc_reg  <= crc64k(crc_reg, xgmii_rxd_i, ~xgmii_rxc_i);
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
