`timescale 1ns / 1ps
//=============================================================================

// cdc_handshake_sync.sv — 握手同步器 (多比特CDC，含req/ack协议)

// 项目: MAC_10G Phase 1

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



    logic src_ack_sync;  // 从dst域同步回来的ack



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

                if (src_ack_sync)

                    src_next = SRC_IDLE;

                else

                    src_next = SRC_WAIT_ACK;

            end

            default: src_next = SRC_IDLE;

        endcase

    end



    // src_req 信号

    logic src_req;

    assign src_req = (src_state == SRC_SEND);



    // ack 同步器 (dst→src)

    logic ack_from_dst;

    cdc_sync_2ff #(.N(1)) u_ack_sync (

        .clk_dst    (src_clk),

        .rst_n_dst  (src_rst_n),

        .signal_in  (ack_from_dst),

        .signal_out (src_ack_sync)

    );



    //=========================================================================

    // 目的时钟域

    //=========================================================================

    typedef enum logic [1:0] {

        DST_IDLE,

        DST_VALID

    } dst_state_t;



    dst_state_t dst_state, dst_next;



    // req同步器 (src→dst)

    logic req_sync;

    cdc_sync_2ff #(.N(1)) u_req_sync (

        .clk_dst    (dst_clk),

        .rst_n_dst  (dst_rst_n),

        .signal_in  (src_req),

        .signal_out (req_sync)

    );



    // 数据寄存器 (在src_valid期间锁存)

    logic [N-1:0] data_hold;

    logic         req_sync_d1;



    always_ff @(posedge src_clk or negedge src_rst_n) begin

        if (!src_rst_n)

            data_hold <= '0;

        else if (src_valid && src_state == SRC_IDLE)

            data_hold <= src_data;

    end



    always_ff @(posedge dst_clk or negedge dst_rst_n) begin

        if (!dst_rst_n) begin

            dst_state <= DST_IDLE;

            req_sync_d1 <= 1'b0;

        end else begin

            dst_state <= dst_next;

            req_sync_d1 <= req_sync;

        end

    end



    // req上升沿检测

    logic req_posedge;

    assign req_posedge = req_sync && !req_sync_d1;



    always_comb begin

        dst_next  = dst_state;

        dst_valid = 1'b0;

        case (dst_state)

            DST_IDLE: begin

                if (req_posedge)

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

    //       握手协议保证 data_hold 在 dst_valid 断言前已稳定, 但仍需约束跨域组合路径

    //       避免因布局布线导致 data_hold→dst_data 延迟超过 dst_clk 半个周期

    assign dst_data  = data_hold;

    assign ack_from_dst = (dst_state == DST_VALID);



    //=========================================================================
    // SVA 断言
    //=========================================================================
    // valid握手闭环
    // MI-063-F: disable iff 增加 !dst_rst_n 条件 — 握手需两时钟域都稳定
    //   原仅 !src_rst_n 在 dst_rst_n 无效时仍检查, 复位释放期 dst 域未响应
    //   req, 10 周期内无法闭合, 触发误报
    property handshake_closed;
        @(posedge src_clk) disable iff (!src_rst_n || !dst_rst_n)
        (src_state == SRC_SEND) |-> ##[1:10] (src_state == SRC_IDLE);
    endproperty
    handshake_check: assert property (handshake_closed)
        else $error("[cdc_handshake_sync] Handshake not closed within 10 cycles");



    // 数据在src_valid期间稳定
    // MI-063-F: disable iff 增加 !dst_rst_n 条件 (与 handshake_closed 同因)
    property data_stable_during_valid;
        @(posedge src_clk) disable iff (!src_rst_n || !dst_rst_n)
        (src_valid && src_state == SRC_IDLE) |-> $stable(src_data);
    endproperty
    data_stable_check: assert property (data_stable_during_valid);



endmodule

