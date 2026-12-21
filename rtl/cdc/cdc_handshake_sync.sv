`timescale 1ns / 1ps
//=============================================================================
// cdc_handshake_sync.sv — 多比特 CDC 握手同步器 (req/ack 翻转协议)
//
// 项目: MAC_10G Phase 1
//
// 0014 修复 (P1 死锁):
//   原实现 dst 侧 ack = (dst_state == DST_VALID), 仅保持 1 个 dst 周期。
//   当 dst_clk 快于 src_clk 时, src 侧 2FF 同步器可能整拍漏采该脉冲,
//   第二笔事务永久停在 WAIT_ACK。现改为电平/翻转 (toggle) 握手:
//     - src 每启动一笔事务翻转 src_toggle, 电平一直保持到事务完成
//     - dst 侧 req_sync != dst_ack_toggle 即表示有待处理事务, 输出 1 拍
//       dst_valid; 在 VALID 结束时把 dst_ack_toggle 更新为 req_sync
//       (电平保持, 不依赖脉冲宽度, 任意时钟比都不会漏采)
//     - ack 经 2FF 同步回 src, 与 src_toggle 相等才回 IDLE
//   单笔事务语义不变: data_hold 在 src_valid 期间锁存, 直到 ack 前保持不变。
//
// 复位要求: src/dst 两域应协调复位 (同一次复位释放)。单域复位时两域
//   toggle 可能失配, 会产生一次伪 dst_valid (数据为旧值), 使用方需丢弃
//   首笔或协调复位 —— 已列入遗留清单。
//=============================================================================

module cdc_handshake_sync #(
    parameter int N = 32  // 数据位宽
) (
    // 源时钟域
    input  logic             src_clk,
    input  logic             src_rst_n,
    input  logic [N-1:0]     src_data,
    input  logic             src_valid,
    output logic             src_ready,

    // 目的时钟域
    input  logic             dst_clk,
    input  logic             dst_rst_n,
    output logic [N-1:0]     dst_data,
    output logic             dst_valid
);

    //=========================================================================
    // 源时钟域
    //=========================================================================
    typedef enum logic [1:0] {
        SRC_IDLE,
        SRC_SEND,
        SRC_WAIT_ACK
    } src_state_t;

    src_state_t src_state, src_next;

    logic src_ack_sync;    // dst_ack_toggle 同步回 src 域
    logic src_toggle;      // 每笔事务翻转一次, 保持到事务完成
    logic src_start;       // 在 IDLE 且 src_valid: 启动一笔事务
    logic dst_ack_toggle;  // (dst 域) 已确认的 req 翻转值, 供 ack 同步器引用

    assign src_start = (src_state == SRC_IDLE) && src_valid;

    // toggle 只在启动事务时翻转, 其余时间保持 (dst 侧靠电平判定)
    always_ff @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n)
            src_toggle <= 1'b0;
        else if (src_start)
            src_toggle <= ~src_toggle;
    end

    always_ff @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n)
            src_state <= SRC_IDLE;
        else
            src_state <= src_next;
    end

    always_comb begin
        src_next  = src_state;
        src_ready = 1'b0;
        case (src_state)
            SRC_IDLE: begin
                if (src_valid)
                    src_next = SRC_SEND;
            end
            SRC_SEND: begin
                src_next = SRC_WAIT_ACK;
            end
            SRC_WAIT_ACK: begin
                // 0014: ack 为电平 (翻转值), 相等即本笔完成
                if (src_ack_sync == src_toggle)
                    src_next = SRC_IDLE;
                else
                    src_next = SRC_WAIT_ACK;
            end
            default: src_next = SRC_IDLE;
        endcase
    end

    // ack 同步器 (dst → src)
    cdc_sync_2ff #(.N(1)) u_ack_sync (
        .clk_dst    (src_clk),
        .rst_n_dst  (src_rst_n),
        .signal_in  (dst_ack_toggle),
        .signal_out (src_ack_sync)
    );

    // 数据寄存器 (src_valid 且 IDLE 时锁存, 事务期间保持稳定)
    logic [N-1:0] data_hold;

    always_ff @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n)
            data_hold <= '0;
        else if (src_valid && src_state == SRC_IDLE)
            data_hold <= src_data;
    end

    //=========================================================================
    // 目的时钟域
    //=========================================================================
    typedef enum logic [1:0] {
        DST_IDLE,
        DST_VALID
    } dst_state_t;

    dst_state_t dst_state, dst_next;

    logic req_sync;        // src_toggle 同步到 dst 域

    cdc_sync_2ff #(.N(1)) u_req_sync (
        .clk_dst    (dst_clk),
        .rst_n_dst  (dst_rst_n),
        .signal_in  (src_toggle),
        .signal_out (req_sync)
    );

    always_ff @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            dst_state     <= DST_IDLE;
            dst_ack_toggle <= 1'b0;
        end else begin
            dst_state <= dst_next;
            // VALID 结束才确认, 保证 VALID 期间 req_sync != ack_toggle 仍成立
            if (dst_state == DST_VALID)
                dst_ack_toggle <= req_sync;
        end
    end

    always_comb begin
        dst_next  = dst_state;
        dst_valid = 1'b0;
        case (dst_state)
            DST_IDLE: begin
                if (req_sync != dst_ack_toggle)
                    dst_next = DST_VALID;
            end
            DST_VALID: begin
                dst_valid = 1'b1;
                dst_next  = DST_IDLE;
            end
            default: dst_next = DST_IDLE;
        endcase
    end

    // SDC: set_max_delay -from [get_cells data_hold_reg*] -to [get_cells *dst_data*] -datapath_only 3.0
    // 说明: data_hold 在 src_clk 域锁存, dst_data 在 dst_clk 域被组合逻辑读出
    //       翻转握手保证 data_hold 在 dst_valid 断言前已稳定, 但仍需约束跨域组合路径
    assign dst_data = data_hold;

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 握手闭环 (隐式等待 dst_valid 回来)
    // MI-063-F: disable iff 增加 !dst_rst_n — 两域都稳定才检查
    // 0014: 窗口 10 拍覆盖 TB 的 7ns/10ns 极端比 (2 dst + 2 src 同步)
    property handshake_closed;
        @(posedge src_clk) disable iff (!src_rst_n || !dst_rst_n)
        (src_state == SRC_SEND) |-> ##[1:10] (src_state == SRC_IDLE);
    endproperty
    handshake_check: assert property (handshake_closed)
        else $error("[cdc_handshake_sync] Handshake not closed within 10 cycles");

    // ack 不重复: 看到匹配 ack 后下一拍必须回 IDLE, 不允许重复消耗同一笔
    property ack_single_use;
        @(posedge src_clk) disable iff (!src_rst_n || !dst_rst_n)
        ((src_state == SRC_WAIT_ACK) && (src_ack_sync == src_toggle))
            |-> ##1 (src_state == SRC_IDLE);
    endproperty
    ack_single_check: assert property (ack_single_use)
        else $error("[cdc_handshake_sync] ack observed but FSM did not return to IDLE");

    // 数据在 src_valid 期间稳定
    property data_stable_during_valid;
        @(posedge src_clk) disable iff (!src_rst_n || !dst_rst_n)
        (src_valid && src_state == SRC_IDLE) |-> $stable(src_data);
    endproperty
    data_stable_check: assert property (data_stable_during_valid);

    // 每笔 req 只对应一次 dst_valid (VALID 只持续 1 拍)
    property one_valid_per_req;
        @(posedge dst_clk) disable iff (!dst_rst_n)
        (dst_state == DST_VALID) |=> (dst_state == DST_IDLE);
    endproperty
    one_valid_check: assert property (one_valid_per_req)
        else $error("[cdc_handshake_sync] dst_valid held more than one cycle");

    // dst_valid 只在存在未确认 req 时出现
    property valid_needs_req;
        @(posedge dst_clk) disable iff (!dst_rst_n)
        dst_valid |-> (req_sync != dst_ack_toggle);
    endproperty
    valid_req_check: assert property (valid_needs_req)
        else $error("[cdc_handshake_sync] dst_valid without pending req");

    // 写数据在 dst_valid 期间稳定 (无重复写/半更新)
    property dst_data_stable;
        @(posedge dst_clk) disable iff (!dst_rst_n)
        dst_valid |-> $stable(dst_data);
    endproperty
    dst_data_check: assert property (dst_data_stable)
        else $error("[cdc_handshake_sync] dst_data changed during dst_valid");

endmodule
