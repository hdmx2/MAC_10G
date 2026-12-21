`timescale 1ns / 1ps
//=============================================================================
// vlan_tag_10g.sv — IEEE 802.1Q VLAN Tag 插入 / 剥离 (AXI-Stream 64-bit 字节流)
//
// 0016 (P0 遗留闭环): 按 DD §5.2 `vlan_processor_10g` 重写。DD 的 tx_/rx_ 双路径
//   在本实现中由同一个 AXI-Stream 变换引擎例化两次完成 (TX=插入 / RX=剥离),
//   端口对应关系:
//     tx_data_i / tx_byte_en_i / tx_eof_i   ↔ s_tdata / s_tkeep / s_tlast
//     tx_sof_i                              ↔ 帧内字节偏移 0 的拍 (隐式, 见下)
//     tx_vlan_insert_en_i / tx_vlan_tci_i   ↔ insert_en_i / tci_i
//     rx_vlan_strip_en_i                    ↔ strip_en_i
//     rx_vlan_detected_o / rx_vlan_tci_o    ↔ rx_vlan_detected_o / rx_vlan_tci_o
//   DD §5.2 的 sof/eof 是 XGMII 侧"帧首/帧尾"指示; 本模块位于 AXI-Stream 数据通路,
//   帧首由帧内字节偏移 (s_pos==0) 隐含表达, 帧尾即 s_tlast/m_tlast.
//
// 数据通路位置 (mac_core_10g):
//   TX: tx_engine 之前 → 插入标签后由 tx_engine 计算 FCS, FCS 自动覆盖标签 (帧长 +4)
//   RX: rx_engine 之后 → 在 FCS 校验/剥离之后处理, TCI 由 sideband 输出
//
// 插入 (insert_en_i=1, TPID=VLAN_TPID=0x8100):
//   在帧内字节偏移 12 (源 MAC 之后) 插入 4 字节 {0x81,0x00,TCI[15:8],TCI[7:0]},
//   帧长 +4。若 passthru_en_i=1 且该帧已带 TPID, 则不重复插入 (原样透传)。
// 剥离 (strip_en_i=1):
//   仅当 pos==8 的拍 (字节 8..15) 满足 TPID=0x8100 时删除字节 12..15,
//   只剥一层 (Q-in-Q 内层标签保持原样); TPID 不匹配则整帧原样透传, 不误剥。
//   注意: 外层 TPID=0x88A8 的 QinQ 帧不剥离 (DD §5.2 只定义 0x8100)。
// 透传 (insert_en_i=0 且 strip_en_i=0, CSR 复位默认):
//   数据/keep/last 原样输出, 只增加固定的 1 拍流水延迟, 行为与未接入等价。
//
// 无气泡设计 (DD §5.2.4 "需内部缓冲 1 拍实现字节移位"):
//   - 单级流水 r0 (s 直接进入 r0, s_tready 恒随 m_tready): 每个输入拍对应一个
//     输出拍, 帧内吞吐恒为 1 拍/周期。
//   - 4 字节前转寄存器 r0_ff: 插入时把被挤出的后半拍在"下一拍"随同发射,
//     而不是等到下一拍再处理 → 插入拍不必等下一拍数据, 无空拍。
//   - 剥离拍删除字节 12..15 后仅剩 4 字节, 把这 4 字节暂存到 r0_ff, 与下一拍的
//     低半拍拼成一个满 8 字节拍输出 → 无半拍气泡; 帧尾拍则直接以 keep=0x0F 收尾。
//   - 帧尾溢出 8 字节窗口的字节追加 1 拍 tail (位于帧尾之后, 帧内不留空拍)。
//
// 假设 (AXI-Stream 标准): 只有帧尾拍 (tlast) 允许 tkeep 非全 1; 因此帧内字节
//   偏移 12 恒位于 pos==8 的拍的 lane 4..5。SVA 在 XSIM 下检查该前提与
//   "帧内输出拍 tkeep 全 1"(即无气泡的半拍)。
//   P1-01: 该前提只对 TX 插入路径成立。RX 侧上游 rx_engine_10g 在 fcs_strip_i=1
//   时以 4 字节 FCS 尾缓冲整体后移数据流, 帧首拍恒为 4 字节 (keep=0x0F, tlast=0),
//   本模块的 pos==8 定位在该流下无法命中 (Q-in-Q/0x88A8 之外的 VLAN 剥离失效),
//   列为遗留 P1-01-R1, 需架构决策 (rx_engine 输出 8 字节对齐 vs 本模块支持任意
//   lane 偏移) 后整改; 因此两条整拍 SVA 已限定为 ins_mode。
//
// 验证状态: 静态审查 (PySlang) + 修复后 Verilator 5.055 C++ 模型实跑
//   (tb_vlan_tag_10g 13 TC 全通过; 修复前同一 TB 在 TC2/TC3/TC9/TC11~TC13 失败);
//   XSim 仿真仍属 NOT RUN, 需回 Vivado 2020.2 环境执行
//   `cd sim && make test_vlan`。
//=============================================================================
module vlan_tag_10g (
    input  logic        clk,
    input  logic        rst_n,

    //------------------------------------------------------------------
    // 配置 (准静态, 来自 CSR VLAN_CTRL / VLAN_TCI, 经 CDC 同步到本域)
    //------------------------------------------------------------------
    input  logic        insert_en_i,      // TX: 插入 802.1Q 标签
    input  logic        strip_en_i,       // RX: 剥离 802.1Q 标签
    input  logic        passthru_en_i,    // TX: 已带标签的帧不重复插入
    input  logic [15:0] tci_i,            // {PCP[2:0], DEI, VID[11:0]}

    //------------------------------------------------------------------
    // 输入 AXI-Stream
    //------------------------------------------------------------------
    input  logic [63:0] s_tdata,
    input  logic [7:0]  s_tkeep,
    input  logic        s_tvalid,
    input  logic        s_tlast,
    output logic        s_tready,

    //------------------------------------------------------------------
    // 输出 AXI-Stream
    //------------------------------------------------------------------
    output logic [63:0] m_tdata,
    output logic [7:0]  m_tkeep,
    output logic        m_tvalid,
    output logic        m_tlast,
    input  logic        m_tready,

    //------------------------------------------------------------------
    // 观测 / 统计
    //------------------------------------------------------------------
    output logic        rx_vlan_detected_o,  // 检测到 TPID 的单拍脉冲
    output logic [15:0] rx_vlan_tci_o,       // 最近一次检测到的 TCI
    output logic        ins_evt_o,           // 本拍插入了一个标签
    output logic        strip_evt_o,         // 本拍剥离了一个标签
    output logic        short_evt_o,         // 请求插入但帧过短, 未插入
    output logic [15:0] ins_cnt_o,           // 插入计数 (饱和)
    output logic [15:0] strip_cnt_o          // 剥离计数 (饱和)
);

    //==================================================================
    // 常量 (DD §5.2.3 关键参数)
    //==================================================================
    localparam logic [15:0] VLAN_TPID = 16'h8100;  // VLAN Tag Protocol ID
    localparam logic [15:0] VLAN_BEAT = 16'd8;     // 含字节 8..15 的拍
    localparam logic [15:0] VLAN_OFF  = 16'd12;    // 帧内 TPID 首字节偏移

    //==================================================================
    // 组合辅助函数
    //==================================================================
    function automatic logic [3:0] popc8(input logic [7:0] k);
        integer i;
        begin
            popc8 = 4'd0;
            for (i = 0; i < 8; i++) popc8 = popc8 + k[i];
        end
    endfunction

    // n 个有效字节的 tkeep 掩码 (n=0 → 8'h00, n>=8 → 8'hFF)
    function automatic logic [7:0] mask8(input logic [4:0] n);
        begin
            mask8 = (n >= 5'd8) ? 8'hFF : (8'hFF >> (5'd8 - n));
        end
    endfunction

    //==================================================================
    // 流水线状态
    //   r0: 已寄存的当前输入拍 (s 直接进入 r0, 输出由 r0 + carry 组合形成)
    //   s_pos / r0_pos: 该拍首字节在帧内的偏移 (帧首=0)
    //==================================================================
    logic        r0_v;
    logic [63:0] r0_data;
    logic [7:0]  r0_keep;
    logic        r0_last;
    logic [15:0] r0_pos;
    logic [15:0] s_pos;

    logic [31:0] r0_ff;      // 插入方向上一拍被挤出的后半拍 (下一拍 lane 0..3)
    logic        ins_ff_v;   // r0_ff 有效 (帧内持续到帧尾)
    logic        ins_ff;     // 后转态: 本拍 lane 0..3 由 r0_ff 提供

    logic        tail_v;     // 帧尾剩余字节拍 (插入方向)
    logic [63:0] tail_data;
    logic [7:0]  tail_keep;

    logic        det_pulse;
    logic [15:0] det_tci;
    logic        ins_pulse, strip_pulse, short_pulse;
    logic [15:0] ins_cnt, strip_cnt;

    // 下一状态
    logic        r0_v_d;
    logic [63:0] r0_data_d;
    logic [7:0]  r0_keep_d;
    logic        r0_last_d;
    logic [15:0] r0_pos_d, s_pos_d;
    logic [31:0] r0_ff_d;
    logic        ins_ff_v_d, ins_ff_d;
    logic        tail_v_d;
    logic [63:0] tail_data_d;
    logic [7:0]  tail_keep_d;
    logic        det_pulse_d;
    logic [15:0] det_tci_d;
    logic        ins_pulse_d, strip_pulse_d, short_pulse_d;
    logic [15:0] ins_cnt_d, strip_cnt_d;

    wire [4:0] s_nb  = {1'b0, popc8(s_tkeep)};
    wire [4:0] r0_nb = {1'b0, popc8(r0_keep)};

    // 模式: 插入优先; 两者同时置位属配置错误 (SVA 拦截)
    wire ins_mode = insert_en_i;
    wire str_mode = strip_en_i && !insert_en_i;

    // 字节 12..15 位于 pos==VLAN_BEAT 的拍 (lane 4..7)
    wire r0_at_tag = r0_v && (r0_pos == VLAN_BEAT);
    wire r0_tagged = r0_at_tag && (r0_nb >= 5'd6) &&
                     (r0_data[39:32] == VLAN_TPID[15:8]) &&
                     (r0_data[47:40] == VLAN_TPID[7:0]);
    // 插入动作: 帧内字节 12..15 的拍 (pos==8) 且尚未插入过
    //   passthru_en_i=1 且该帧已带 TPID → 不重复插入, 整帧原样透传
    wire ins_fire  = ins_mode && r0_at_tag && !ins_ff && (r0_nb >= 5'd4) &&
                     !(passthru_en_i && r0_tagged);
    // 后转态: 上一拍把 4 字节暂存到 r0_ff, 本拍 lane 0..3 由 r0_ff 提供 (帧内持续)
    wire carry_mode = ins_ff;
    wire str_here  = str_mode && r0_at_tag && (r0_nb == 5'd8) && r0_tagged;
    // 本拍需要把溢出字节写入 r0_ff (插入拍 / 剥离拍 / 后转态每拍)
    wire ff_fire   = ins_fire || str_here || carry_mode;

    // 帧在 TPID 位置之前就结束 (帧 < 12 字节) → 无法插入
    wire ins_short = ins_mode && r0_v && r0_last && (r0_nb != 5'd0) &&
                     ((r0_pos + {11'd0, r0_nb}) < VLAN_OFF);

    //==================================================================
    // 装配 / 跨拍溢出 (组合, 无气泡的核心)
    //   sliced : 本拍输出数据 (插入时含标签, 剥离时删除标签)
    //   tot    : 窗口内有效字节数;  ov : 超出 8 字节需跨拍保持的字节数
    //==================================================================
    // P1-01: 原 `wire [2:0] nb3 = (r0_nb>=8)?3'd8:r0_nb[2:0]` 把 3'd8 截断成 0,
    //   使 carry_mode 下 tot=4+0=4、sh=4、m_keep=0x0F, 而 b0 实际含 8 字节有效数据
    //   → 每个后转拍丢掉 r0_data[63:32] 的 4 字节 (>20B 帧必然触发)。
    //   r0_nb 由 popc8(r0_keep) 产生, 天然 ≤8, 直接用 5 bit 承载即可。
    wire [4:0]  nb3    = r0_nb;
    wire [63:0] b0     = {r0_data[31:0], r0_ff};   // 后转态: r0_ff 在前
    wire [63:0] b1     = {tci_i[7:0], tci_i[15:8], VLAN_TPID[7:0], VLAN_TPID[15:8],
                          r0_data[31:0]};          // 插入拍: {TAG, 原字节 8..11}
    wire [63:0] sliced = ins_fire ? b1
                       : (carry_mode ? b0
                         : (str_here ? {16'h0, r0_data[31:0]} : r0_data));
    wire [4:0]  tot    = ins_fire   ? 5'd8
                       : (str_here  ? 5'd4
                         : (carry_mode ? (5'd4 + nb3) : nb3));
    // 溢出字节数: 插入拍 / 后转态把本拍高半拍 (nb-4) 挤到下一拍; 其余无溢出
    wire        ff_mode = ins_fire || carry_mode;
    wire [4:0]  ov     = (ff_mode && (r0_nb > 5'd4)) ? (r0_nb - 5'd4) : 5'd0;
    wire [4:0]  sh     = (tot > 5'd8) ? 5'd8 : tot;
    wire [63:0] spill  = (ov == 5'd0) ? r0_data
                                     : (r0_data >> {1'b0, (r0_nb - ov), 3'b000});

    // s 到达插入点判断 (r0 空闲, 组合直插一拍, 避免流水气泡)
    wire        s_tagged   = (s_nb >= 5'd6) && (s_tdata[39:32] == VLAN_TPID[15:8]) &&
                             (s_tdata[47:40] == VLAN_TPID[7:0]);
    wire        ins_here_s = ins_mode && !ins_ff_v && (s_pos == VLAN_BEAT) &&
                             (s_nb >= 5'd4) && !(passthru_en_i && s_tagged);
    // 剥离点是否已被接受 (进入 r0 后置后转态, 使下一拍从 r0_ff 取前半拍)
    wire        str_here_s = str_mode && !ins_ff_v && (s_pos == VLAN_BEAT) &&
                             (s_nb == 5'd8) && s_tagged;

    //==================================================================
    // 输出选择 (组合, 无气泡)
    //==================================================================
    logic        m_valid_c, m_last_c;
    logic [63:0] m_data_c;
    logic [7:0]  m_keep_c;
    logic        do_ins, do_str, pair;

    always_comb begin
        m_valid_c = 1'b0;
        m_data_c  = r0_data;
        m_keep_c  = r0_keep;
        m_last_c  = r0_last;
        do_ins    = 1'b0;
        do_str    = 1'b0;
        pair      = 1'b0;

        if (tail_v) begin
            // 帧尾被挤出 8 字节窗口的剩余字节, 单独 1 拍收尾
            m_valid_c = 1'b1;
            m_data_c  = tail_data;
            m_keep_c  = tail_keep;
            m_last_c  = 1'b1;
        end else if (r0_v) begin
            if (ins_fire) begin
                // 插入拍: {TAG, 原字节 8..11}, 原字节 12.. 由 r0_ff 顺延
                m_valid_c = 1'b1;
                m_data_c  = sliced;
                m_keep_c  = (sh >= 5'd8) ? 8'hFF : mask8(sh);
                m_last_c  = r0_last && (ov == 5'd0);
                do_ins    = 1'b1;
            end else if (str_here) begin
                if (r0_last) begin
                    // 帧在剥离拍结束: 删除 4 字节后仅剩低半拍
                    m_valid_c = 1'b1;
                    m_data_c  = {32'h0, r0_data[31:0]};
                    m_keep_c  = 8'h0F;
                    m_last_c  = 1'b1;
                    do_str    = 1'b1;
                end else if (s_tvalid) begin
                    // 剥离拍: r0 低半拍 (字节 8..11) + 下一拍低半拍 (16..19)
                    // 直接用 s 组合拼拍, 一次消费 r0+s, 不产生半拍气泡
                    m_valid_c = 1'b1;
                    m_data_c  = {s_tdata[31:0], r0_data[31:0]};
                    m_keep_c  = (s_nb >= 5'd4) ? 8'hFF : mask8(s_nb + 5'd4);
                    m_last_c  = s_tlast && (s_nb <= 5'd4);
                    do_str    = 1'b1;
                    pair      = 1'b1;
                end
                // else: 等下一拍到达 (上游断流, 不输出空拍)
            end else if (carry_mode) begin
                // 后转态: lane 0..3 为 r0_ff, 其余为 r0 的低半拍
                m_valid_c = 1'b1;
                m_data_c  = sliced;
                m_keep_c  = (sh >= 5'd8) ? 8'hFF : mask8(sh);
                m_last_c  = r0_last && (ov == 5'd0);
            end else begin
                // 透传 / 帧首拍
                m_valid_c = 1'b1;
                m_data_c  = r0_data;
                m_keep_c  = r0_keep;
                m_last_c  = r0_last;
            end
        end else if (s_tvalid && ins_here_s) begin
            // 插入点恰在 s 上 (r0 空闲): 组合直插, 不插入空拍
            m_valid_c = 1'b1;
            m_data_c  = {tci_i[7:0], tci_i[15:8], VLAN_TPID[7:0], VLAN_TPID[15:8],
                         s_tdata[31:0]};
            m_keep_c  = 8'hFF;
            m_last_c  = s_tlast && (s_nb <= 5'd4);
            do_ins    = 1'b1;
        end else if (s_tvalid && carry_mode) begin
            // 后转态且 r0 空闲: 直接从 s 拼拍, 保持 1 拍/周期
            m_valid_c = 1'b1;
            m_data_c  = {s_tdata[31:0], r0_ff};
            m_keep_c  = (s_nb >= 5'd4) ? 8'hFF : mask8(s_nb + 5'd4);
            m_last_c  = s_tlast && (s_nb <= 5'd4);
        end
    end

    assign m_tdata  = m_data_c;
    assign m_tkeep  = m_keep_c;
    assign m_tvalid = m_valid_c;
    assign m_tlast  = m_last_c;

    //==================================================================
    // 握手: s_tready 恒随 m_tready; 发射拍可以来自 r0, 也可以直接来自 s
    //   (直插 / 剥离拼拍 / 后转直发) → 帧内 1 拍/周期, 无气泡
    //==================================================================
    wire m_fire  = m_valid_c && m_tready;
    wire cons_t  = tail_v && m_tready;                    // 帧尾 tail 拍弹出
    wire cons_r0 = m_fire && !tail_v && r0_v;             // 发射已寄存的 r0 拍
    wire direct  = m_fire && !tail_v && !r0_v;            // 直接从 s 发射
    wire cons_s  = direct || (m_fire && !tail_v && pair); // 本拍 s 参与拼拍
    wire r0_free = !r0_v || cons_r0;                      // r0 可接收新拍

    assign s_tready = m_tready && r0_free;

    //==================================================================
    // 次态 / 输出寄存器
    //==================================================================
    always_comb begin
        // ---- 默认保持 ----
        r0_v_d      = r0_v;      r0_data_d = r0_data;  r0_keep_d = r0_keep;
        r0_last_d   = r0_last;   r0_pos_d  = r0_pos;
        s_pos_d     = s_pos;
        r0_ff_d     = r0_ff;
        ins_ff_v_d  = ins_ff_v;  ins_ff_d  = ins_ff;
        tail_v_d    = tail_v;    tail_data_d = tail_data; tail_keep_d = tail_keep;
        det_pulse_d = 1'b0;      det_tci_d = det_tci;
        ins_pulse_d = 1'b0;      strip_pulse_d = 1'b0; short_pulse_d = 1'b0;
        ins_cnt_d   = ins_cnt;   strip_cnt_d   = strip_cnt;

        // ---- 1. 帧尾 tail 拍弹出 ----
        if (cons_t) begin
            tail_v_d = 1'b0;
        end

        // ---- 2. 发射一个 r0 拍: 帧内状态推进 + 溢出字节保持 ----
        if (cons_r0) begin
            r0_v_d = 1'b0;
            // 本拍插入/剥离/后转的溢出字节 → r0_ff, 供下一拍装配使用
            if (ff_fire) begin
                r0_ff_d = spill[31:0];
            end
            // 帧内 (r0_ff 承载跨拍字节) 持续到帧尾
            if (ins_ff_v) begin
                ins_ff_d = 1'b1;
            end
            // 帧尾仍溢出 8 字节窗口 → 追加 tail 拍 (帧间, 不占帧内带宽)
            if (r0_last && (ov != 5'd0)) begin
                tail_v_d    = 1'b1;
                tail_data_d = spill;
                tail_keep_d = mask8(ov);
            end
            if (r0_last) begin
                ins_ff_v_d = 1'b0;
                ins_ff_d   = 1'b0;
            end
        end

        // ---- 3. 输入接收 / 帧内偏移推进 (最高优先级) ----
        if (s_tvalid && s_tready) begin
            s_pos_d = s_tlast ? 16'd0 : (s_pos + {11'd0, s_nb});
            if (ins_here_s || str_here_s) begin
                ins_ff_v_d = 1'b1;
                // 直插 (本拍 s 已组合发射) → 下一拍立即进入后转态
                ins_ff_d   = (cons_s) ? 1'b1 : 1'b0;
            end
            if (cons_s) begin
                // 本拍 s 已并入输出拍: 不再进 r0, 只保留跨拍字节
                if (s_tlast) begin
                    ins_ff_v_d = 1'b0;
                    ins_ff_d   = 1'b0;
                end
                if (s_nb > 5'd4) begin
                    r0_ff_d = s_tdata[63:32];
                end
                if (s_tlast && (s_nb > 5'd4)) begin
                    tail_v_d    = 1'b1;
                    tail_data_d = {32'h0, s_tdata[63:32]};
                    tail_keep_d = mask8(s_nb - 5'd4);
                end
            end else begin
                // 正常接收: s 打入 r0
                r0_v_d    = 1'b1;
                r0_data_d = s_tdata;
                r0_keep_d = s_tkeep;
                r0_last_d = s_tlast;
                r0_pos_d  = s_pos;
            end
        end

        // ---- 4. 事件 / 计数 ----
        if (m_fire) begin
            if (do_ins) begin
                ins_pulse_d = 1'b1;
                if (ins_cnt != 16'hFFFF) ins_cnt_d = ins_cnt + 16'd1;
            end
            if (do_str) begin
                strip_pulse_d = 1'b1;
                if (strip_cnt != 16'hFFFF) strip_cnt_d = strip_cnt + 16'd1;
            end
            if (r0_tagged && !tail_v) begin
                det_pulse_d = 1'b1;
                det_tci_d   = {r0_data[55:48], r0_data[63:56]};
            end
            if (ins_short) begin
                short_pulse_d = 1'b1;
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r0_v     <= 1'b0;
            r0_data  <= 64'h0;
            r0_keep  <= 8'h0;
            r0_last  <= 1'b0;
            r0_pos   <= 16'h0;
            s_pos    <= 16'h0;
            r0_ff    <= 32'h0;
            ins_ff_v <= 1'b0;
            ins_ff   <= 1'b0;
            tail_v   <= 1'b0;
            tail_data <= 64'h0;
            tail_keep <= 8'h0;
            det_pulse <= 1'b0;
            det_tci   <= 16'h0;
            ins_pulse <= 1'b0;
            strip_pulse <= 1'b0;
            short_pulse <= 1'b0;
            ins_cnt   <= 16'h0;
            strip_cnt <= 16'h0;
        end else begin
            r0_v     <= r0_v_d;
            r0_data  <= r0_data_d;
            r0_keep  <= r0_keep_d;
            r0_last  <= r0_last_d;
            r0_pos   <= r0_pos_d;
            s_pos    <= s_pos_d;
            r0_ff    <= r0_ff_d;
            ins_ff_v <= ins_ff_v_d;
            ins_ff   <= ins_ff_d;
            tail_v   <= tail_v_d;
            tail_data <= tail_data_d;
            tail_keep <= tail_keep_d;
            det_pulse <= det_pulse_d;
            det_tci   <= det_tci_d;
            ins_pulse <= ins_pulse_d;
            strip_pulse <= strip_pulse_d;
            short_pulse <= short_pulse_d;
            ins_cnt   <= ins_cnt_d;
            strip_cnt <= strip_cnt_d;
        end
    end

    assign rx_vlan_detected_o = det_pulse;
    assign rx_vlan_tci_o      = det_tci;
    assign ins_evt_o          = ins_pulse;
    assign strip_evt_o        = strip_pulse;
    assign short_evt_o        = short_pulse;
    assign ins_cnt_o          = ins_cnt;
    assign strip_cnt_o        = strip_cnt;

`ifdef XSIM
    //==================================================================
    // SVA: 输入前提 / 无气泡不变量 / 配置合法性
    //==================================================================
    // 帧内拍必须满 8 字节 (AXI-Stream 标准: 只有 tlast 拍允许 tkeep 非全 1)
    // P1-01: 该前提只对 TX 插入路径成立 (上游为用户 AXI-S 主设备, 遵守
    //   "仅 last 拍可稀疏 keep")。RX 路径的上游 rx_engine_10g 在 fcs_strip_i=1
    //   时用 4 字节 FCS 尾缓冲把数据流整体后移 4 字节, 帧首拍固定输出
    //   4 字节 (keep=0x0F) 且 tlast=0 —— 属该级固有行为, 不是本模块的气泡,
    //   故输入/输出整拍断言限定在 ins_mode。RX 侧的拍对齐问题见 P1-01-R1
    //   (剥离路径按 frame 内字节偏移==8 定位 TPID, 4 字节偏移流下无法命中),
    //   需架构决策后单独整改, 不在本断言范围内掩盖。
    property p_s_full_beat;
        @(posedge clk) disable iff (!rst_n)
        (ins_mode && s_tvalid && !s_tlast) |-> (&s_tkeep);
    endproperty
    assert property (p_s_full_beat)
        else $error("SVA FAIL: 帧内输入拍 tkeep 非全 1 (pos=%0d)", s_pos);

    // 帧内输出拍必须满 8 字节 → 数据通路不产生半拍/空拍 (无气泡)
    // 同上: 仅对 TX 插入路径 (本模块自己产生拍边界) 成立。
    property p_m_full_beat;
        @(posedge clk) disable iff (!rst_n)
        (ins_mode && m_tvalid && !m_tlast) |-> (&m_tkeep);
    endproperty
    assert property (p_m_full_beat)
        else $error("SVA FAIL: 帧内输出拍 tkeep 非全 1 (半拍气泡)");

    // 插入/剥离使能互斥
    property p_mode_onehot;
        @(posedge clk) disable iff (!rst_n)
        $onehot0({insert_en_i, strip_en_i});
    endproperty
    assert property (p_mode_onehot)
        else $error("SVA FAIL: insert_en_i 与 strip_en_i 同时置位");

    // 事件计数与事件脉冲一致
    property p_ins_cnt_inc;
        @(posedge clk) disable iff (!rst_n)
        ins_evt_o |-> (ins_cnt_o == ($past(ins_cnt_o) + 16'd1)) || ($past(ins_cnt_o) == 16'hFFFF);
    endproperty
    assert property (p_ins_cnt_inc)
        else $error("SVA FAIL: ins_cnt 未随插入事件递增");
`endif

endmodule
