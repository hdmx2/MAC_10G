`timescale 1ns / 1ps
// pcs_rx_elastic_buffer.sv — GREEN: dual-clock elastic FIFO (WBS-5-A.3, DD §8)
// MI-065-DP (本批): 去掉 drain_toggle 半速排水, 改为标准弹性缓冲语义
//   - rd_ptr 每个有效读拍推进 1 次, rd_valid_o 与指针推进一一对应 (不重复/不跳字)
//   - ±100ppm 时钟差只在 xgmii_clk 读侧对 IDLE 列做插入/删除:
//       插入: 读侧水位为 0 (写侧供数不足) → 输出一个 IDLE 列, 指针不动, 不丢数据
//       删除: 读侧水位 >= OVERFLOW_THRESHOLD 且队头是 IDLE 列 → 丢弃该列, 指针推进 1
//   - 只对 IDLE 列做补偿, 数据列一律按序输出
//   - overflow_o / underflow_o 上报保留 (真实水位事件, 不参与补偿决策)
//
// PERF-RX-LAT-64NS (本轮): 压缩 RX 弹性缓冲驻留拍数
//   1) 深度/阈值 N=32 → N=8 (全部参数化, 默认 8), 水位回绕按 2^PT_W 计算
//      (原实现回绕分支用 FIFO_DEPTH+1 补偿, 与 PT_W 位指针空间不一致,
//       wr<rd 时水位恒被高估 ≥ FIFO_DEPTH+1, 导致误删/误报 overflow)
//   2) 启动屏蔽窗口 SETTLE_CYCLES 参数化, 默认 20 → 2 (本轮 4 → 2)
//      (只需覆盖 3-FF 写指针同步链 + 1 拍预取, 原 20 拍纯属余量, 直接计入延迟;
//       窗口内只预取不输出, 提前退出最坏后果是多插几个 IDLE 列, 不丢数据)
//   3) 删除 IDLE 拍改为「删除 + 同拍输出下一条目, 指针 +2」
//      原实现删除拍不输出、指针只 +1, 与普通读拍消耗的条目数相同, 对水位没有
//      任何收敛作用: 读侧恒速自由走时, +ppm 频偏下水位数只增不减, 最终溢出覆盖
//      未读数据 (drift 模型可复现)。修正后每次删除净排空 1 条, ±ppm 有界。
//
//   删除阈值约束: OVERFLOW_THRESHOLD + 3 (3-FF 同步滞后) + 1 <= FIFO_DEPTH
//     N=8  → OVERFLOW_THRESHOLD <= 4   (本轮取 2, 稳态驻留 ≈3 条)
//     N=16 → OVERFLOW_THRESHOLD <= 12
//   sim/latency/eb_drift_check.py 已按 ±100/±200 ppm、1e6 列核对。

import mac_10g_pkg::*;

module pcs_rx_elastic_buffer #(
    parameter FIFO_DEPTH            = 8,
    parameter HALF_FULL_THRESHOLD   = 4,
    parameter OVERFLOW_THRESHOLD    = 2,
    parameter UNDERFLOW_THRESHOLD   = 2,
    parameter SETTLE_CYCLES         = 2
) (
    input  logic        wr_clk,
    input  logic        rd_clk,
    input  logic        rst_n,       // 写侧复位 (pcs_clk 域)
    input  logic        rd_rst_n,    // MI-065-CR: 读侧复位 (xgmii_clk 域), 不再跨域借用 pcs 复位
    input  logic [73:0] wr_data_i,
    input  logic        wr_valid_i,
    output logic [73:0] rd_data_o,
    output logic        rd_valid_o,
    output logic        half_full_o,
    output logic        overflow_o,
    output logic        underflow_o,
    output logic [5:0]  fifo_level_o
);

    localparam ADDR_W = $clog2(FIFO_DEPTH);
    localparam PT_W   = ADDR_W + 1;

    (* ram_style = "block" *) logic [73:0] fifo_mem [0:FIFO_DEPTH-1];

    logic [PT_W-1:0] wr_ptr_bin;
    logic [PT_W-1:0] rd_ptr_bin;

    // MI-054 (CRT-102): 3-FF 同步器 ASYNC_REG 标注
    //   wr_ptr_bin (wr_clk 域) → wr_sync_1/wr_sync_2/wr_ptr_synced (rd_clk 域)
    //   ASYNC_REG 防止综合器将同步链寄存器与源域逻辑合并 (GJB 7400 CDC 要求)
    (* ASYNC_REG = "TRUE" *) logic [PT_W-1:0] wr_sync_1;
    (* ASYNC_REG = "TRUE" *) logic [PT_W-1:0] wr_sync_2;
    (* ASYNC_REG = "TRUE" *) logic [PT_W-1:0] wr_ptr_synced;
    logic [7:0] settle_cnt;

    // ---- Write domain ----
    always_ff @(posedge wr_clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr_bin <= '0;
        end else begin
            if (wr_valid_i) begin
                fifo_mem[wr_ptr_bin[ADDR_W-1:0]] <= wr_data_i;
                wr_ptr_bin <= wr_ptr_bin + 1'b1;
            end
        end
    end

    // ---- CDC sync (3-FF synchronizer) ----
    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_sync_1     <= '0;
            wr_sync_2     <= '0;
            wr_ptr_synced <= '0;
            settle_cnt    <= 8'd0;
        end else begin
            wr_sync_1 <= wr_ptr_bin;
            wr_sync_2 <= wr_sync_1;
            wr_ptr_synced <= wr_sync_2;
            if (settle_cnt < 8'd255)
                settle_cnt <= settle_cnt + 8'd1;
        end
    end

    // ---- Read domain ----
    // 水位 = 同步后写指针 - 读指针, 两者同为 PT_W 位、按 2^PT_W 回绕,
    // 直接相减即为模 2^PT_W 的差值 (PT_W 位宽天然截断)。
    // 原实现: (FIFO_DEPTH + 1) + wr_ptr_synced - rd_ptr_bin — 与 2^PT_W 空间不符。
    wire [PT_W-1:0] rd_level_wire;
    assign rd_level_wire = wr_ptr_synced - rd_ptr_bin;

    // 复位后同步链/存储建立期间的屏蔽窗口 (只影响启动)
    wire startup_done = (settle_cnt > SETTLE_CYCLES[7:0]);

    // XGMII IDLE 列 (8 字节全是 /I/, 无控制字符)
    localparam logic [73:0] EB_IDLE_ENTRY = {2'b00, XGMII_TXC_IDLE, 64'h0707070707070707};

    // 队头预取寄存器: 恒等于 fifo_mem[rd_ptr_bin] (插入 IDLE 的拍不推进指针, 保持不变)
    logic [73:0] head_r;

    wire head_is_idle = (head_r[71:64] == XGMII_TXC_IDLE);

    // 删除 IDLE 列: 读侧比写侧慢 (水位偏高) 且队头是 IDLE → 丢该列, 指针推进
    wire del_idle = startup_done && (rd_level_wire >= OVERFLOW_THRESHOLD) && head_is_idle;
    // 插入 IDLE 列: 读侧比写侧快 (水位为 0) → 输出 IDLE, 指针不动, 数据不丢
    wire ins_idle = startup_done && (rd_level_wire == 0);

    logic ins_idle_d;   // ins_idle 打一拍, 供 SVA 对齐 rd_valid_o
    logic del_idle_d;   // del_idle 打一拍, 供 SVA 对齐 rd_valid_o

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_ptr_bin <= '0;
            head_r     <= 74'd0;
            rd_data_o  <= 74'd0;
            rd_valid_o <= 1'b0;
            ins_idle_d <= 1'b0;
            del_idle_d <= 1'b0;
        end else begin
            rd_valid_o <= 1'b0;
            ins_idle_d <= ins_idle;
            del_idle_d <= del_idle;

            if (!startup_done) begin
                // 启动窗口: 只预取队头, 不输出
                head_r <= fifo_mem[rd_ptr_bin[ADDR_W-1:0]];
            end else if (del_idle) begin
                // 删除 IDLE 列: 丢弃队头 IDLE, 同拍把下一条目输出, 指针 +2
                //   (一次消耗 2 条 → 净排空 1 条; 原实现只 +1 不输出, 对水位无收敛)
                rd_valid_o <= 1'b1;
                rd_data_o  <= fifo_mem[rd_ptr_bin[ADDR_W-1:0] + 1'b1];
                rd_ptr_bin <= rd_ptr_bin + 2'd2;
                head_r     <= fifo_mem[rd_ptr_bin[ADDR_W-1:0] + 2'd2];
            end else if (ins_idle) begin
                // 插入 IDLE 列: 指针不动, head_r 保持
                rd_valid_o <= 1'b1;
                rd_data_o  <= EB_IDLE_ENTRY;
            end else begin
                // 正常读拍: 输出队头并推进指针, 同沿预取下一列
                rd_valid_o <= 1'b1;
                rd_data_o  <= head_r;
                rd_ptr_bin <= rd_ptr_bin + 1'b1;
                head_r     <= fifo_mem[rd_ptr_bin[ADDR_W-1:0] + 1'b1];
            end
        end
    end

    assign half_full_o = (rd_level_wire >= HALF_FULL_THRESHOLD);
    assign underflow_o = startup_done && (rd_level_wire < UNDERFLOW_THRESHOLD);
    assign overflow_o  = startup_done && (rd_level_wire > OVERFLOW_THRESHOLD);

    // 水位输出 6 bit: PT_W 随 FIFO_DEPTH 变化 (N=8 → PT_W=4), 高位补零
    generate
        if (PT_W >= 6) begin : g_level_wide
            assign fifo_level_o = rd_level_wire[5:0];
        end else begin : g_level_narrow
            assign fifo_level_o = {{(6-PT_W){1'b0}}, rd_level_wire};
        end
    endgenerate

`ifdef XSIM
    // SVA-EB-01: overflow_o and underflow_o are mutually exclusive
    property p_overflow_underflow_mutex;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        !(overflow_o && underflow_o);
    endproperty
    a_overflow_underflow_mutex: assert property(p_overflow_underflow_mutex)
        else $error("SVA-EB-01 FAIL: overflow_o and underflow_o asserted simultaneously");

    // SVA-EB-02: rd_valid_o 与读指针推进一致
    //   正常读拍: 指针 +1; 插入 IDLE 拍: 指针不变; 删除 IDLE 拍(同拍输出下一条): 指针 +2
    property p_valid_ptr_consistent;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        rd_valid_o |-> (del_idle_d ? (rd_ptr_bin == $past(rd_ptr_bin) + 2'd2) :
                        ins_idle_d ? (rd_ptr_bin == $past(rd_ptr_bin)) :
                                     (rd_ptr_bin == $past(rd_ptr_bin) + 1'b1));
    endproperty
    a_valid_ptr_consistent: assert property(p_valid_ptr_consistent)
        else $error("SVA-EB-02 FAIL: rd_valid_o 与 rd_ptr 推进不一致");

    // COVER: 读侧删除 IDLE (正频偏补偿生效)
    cover_idle_delete: cover property(@(posedge rd_clk) disable iff(!rd_rst_n)
        del_idle);

    // SVA-EB-04: 水位边界 —— 运行期读侧水位不得超过 FIFO 深度
    //   (指针按 2^PT_W 回绕, 读侧水位只可能 0..FIFO_DEPTH; 出现更大值说明
    //    读指针越过同步写指针, 即已读到未写数据)
    property p_level_bounded;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        startup_done |-> (rd_level_wire <= FIFO_DEPTH[PT_W-1:0]);
    endproperty
    a_level_bounded: assert property(p_level_bounded)
        else $error("SVA-EB-04 FAIL: 读侧水位超出 FIFO_DEPTH (读指针越界)");

    // SVA-EB-05: 删除 IDLE 拍必须同拍输出下一条目 (不丢数据, 不空转一拍)
    property p_del_outputs_data;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        del_idle_d |-> rd_valid_o;
    endproperty
    a_del_outputs_data: assert property(p_del_outputs_data)
        else $error("SVA-EB-05 FAIL: 删除 IDLE 拍没有同时输出下一条目");

    // SVA-EB-06: 插入 IDLE 拍输出必须是 IDLE 条目且读指针不动
    //   (指针不动由 SVA-EB-02 覆盖, 这里只查输出内容)
    property p_ins_outputs_idle;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        ins_idle_d |-> (rd_valid_o && (rd_data_o == EB_IDLE_ENTRY));
    endproperty
    a_ins_outputs_idle: assert property(p_ins_outputs_idle)
        else $error("SVA-EB-06 FAIL: 插入拍输出不是 IDLE 条目");

    // COVER: 水位触到删除阈值 (阈值是否过低/过高的覆盖证据)
    cover_ovf_threshold: cover property(@(posedge rd_clk) disable iff(!rd_rst_n)
        startup_done && (rd_level_wire >= OVERFLOW_THRESHOLD));

    // COVER: overflow detected
    cover_overflow: cover property(@(posedge rd_clk) disable iff(!rd_rst_n)
        overflow_o);

    // COVER: 读侧插入 IDLE (时钟差补偿生效)
    cover_idle_insert: cover property(@(posedge rd_clk) disable iff(!rd_rst_n)
        ins_idle);
`endif

endmodule
