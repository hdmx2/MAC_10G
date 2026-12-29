`timescale 1ns / 1ps
//=============================================================================
// stats_cdc_bridge.sv — 统计 CSR 读接口 CDC 握手桥
// 项目: MAC_10G MI-058-C5
//
// 功能: 在 csr_reg_map (s_axi_aclk) 与 stats_collector (pcs_clk) 之间提供
//       GJB 7400 合规的多比特读接口 CDC.
//
// 协议 (请求-应答握手):
//   s_axi_aclk 侧:
//     - rd_req_i: 读请求 (电平, 读期间保持, 来自 csr_reg_map stats 读选通)
//     - rd_addr_i: 读地址 (多比特, 读期间稳定)
//     - rd_data_o: 返回数据 (多比特, 握手完成后稳定)
//     - rd_ack_o: 读完成 (单周期, 数据有效)
//   pcs_clk 侧:
//     - stats_capture_o: 触发 stats_collector 影子寄存器捕获 (单周期)
//     - stats_addr_o: 读地址 (多比特, 捕获时稳定)
//     - stats_rd_data_i: 影子数据 (多比特, valid 期间稳定)
//     - stats_rd_valid_i: 数据有效 (单周期)
//
// 时序保证:
//   - rd_addr_i 在 s_axi_aclk 锁存后, 经同步到达 pcs_clk, 此时地址已稳定
//   - stats_rd_data_i 在 pcs_clk 锁存后, 经同步到达 s_axi_aclk, 此时数据已稳定
//   - 多比特跨域 (addr/data) 通过握手协议保证稳定性, 配合 set_max_delay -datapath_only
//=============================================================================

module stats_cdc_bridge (
    // s_axi_aclk 域 (CSR master)
    input  logic        s_axi_aclk,
    input  logic        s_axi_rst_n,
    input  logic        rd_req_i,       // 电平: 读期间保持
    input  logic [31:0] rd_addr_i,
    output logic [31:0] rd_data_o,
    output logic        rd_ack_o,       // 单周期脉冲

    // pcs_clk 域 (stats_collector)
    input  logic        pcs_clk,
    input  logic        pcs_rst_n,
    output logic        stats_capture_o,    // 单周期: 触发影子捕获
    output logic [31:0] stats_addr_o,
    input  logic [31:0] stats_rd_data_i,
    input  logic        stats_rd_valid_i    // 单周期: 数据有效
);

    //=========================================================================
    // s_axi_aclk 域 FSM
    //=========================================================================
    typedef enum logic [1:0] {
        AXI_IDLE,
        AXI_WAIT_VALID,    // 等待 pcs 域数据有效 (经同步)
        AXI_DONE
    } axi_state_t;

    axi_state_t axi_state, axi_next;

    // 锁存地址 (读期间稳定, 但锁存以断开组合路径)
    logic [31:0] rd_addr_lat;

    // 请求脉冲 (AXI_IDLE→AXI_WAIT_VALID 时产生 1 周期 req)
    logic req_pulse;

    // pcs→axi 的 valid 同步
    logic stats_valid_sync;
    cdc_pulse_sync u_valid_pulse_sync (
        .src_clk    (pcs_clk),
        .src_rst_n  (pcs_rst_n),
        .pulse_in   (stats_rd_valid_i),
        .dst_clk    (s_axi_aclk),
        .dst_rst_n  (s_axi_rst_n),
        .pulse_out  (stats_valid_sync)
    );

    // 数据保持寄存器 (pcs 域锁存, axi 域读) — 多比特跨域, 握手保证稳定
    logic [31:0] stats_data_hold;
    always_ff @(posedge pcs_clk or negedge pcs_rst_n) begin
        if (!pcs_rst_n)
            stats_data_hold <= 32'h0;
        else if (stats_rd_valid_i)
            stats_data_hold <= stats_rd_data_i;
    end

    always_ff @(posedge s_axi_aclk or negedge s_axi_rst_n) begin
        if (!s_axi_rst_n) begin
            axi_state   <= AXI_IDLE;
            rd_addr_lat <= 32'h0;
        end else begin
            axi_state <= axi_next;
            if (axi_state == AXI_IDLE && rd_req_i)
                rd_addr_lat <= rd_addr_i;
        end
    end

    always_comb begin
        axi_next  = axi_state;
        req_pulse = 1'b0;
        rd_ack_o  = 1'b0;
        case (axi_state)
            AXI_IDLE: begin
                if (rd_req_i) begin
                    req_pulse = 1'b1;
                    axi_next  = AXI_WAIT_VALID;
                end
            end
            AXI_WAIT_VALID: begin
                if (stats_valid_sync) begin
                    rd_ack_o = 1'b1;
                    axi_next = AXI_DONE;
                end
            end
            AXI_DONE: begin
                // 等待 rd_req_i 撤销, 防止重复触发
                if (!rd_req_i)
                    axi_next = AXI_IDLE;
            end
            default: axi_next = AXI_IDLE;
        endcase
    end

    // MI-065-DP: AXI 域数据锁存
    //   原 rd_data_o 直接组合引用 pcs 域 stats_data_hold (多比特组合跨域, GJB 7400 违例),
    //   且与 rd_ack_o 不在同拍稳定, STATS 回读易读到上一次值/恒 0。
    //   现改为握手完成 (stats_valid_sync) 时在 s_axi_aclk 域采样, 与 ack 同拍稳定。
    logic [31:0] rd_data_lat;
    always_ff @(posedge s_axi_aclk or negedge s_axi_rst_n) begin
        if (!s_axi_rst_n)
            rd_data_lat <= 32'h0;
        else if (axi_state == AXI_WAIT_VALID && stats_valid_sync)
            rd_data_lat <= stats_data_hold;
    end

    assign rd_data_o = rd_data_lat;

    //=========================================================================
    // pcs_clk 域: 请求同步 → 产生 capture 脉冲
    //=========================================================================
    logic req_sync_pulse;
    cdc_pulse_sync u_req_pulse_sync (
        .src_clk    (s_axi_aclk),
        .src_rst_n  (s_axi_rst_n),
        .pulse_in   (req_pulse),
        .dst_clk    (pcs_clk),
        .dst_rst_n  (pcs_rst_n),
        .pulse_out  (req_sync_pulse)
    );

    // 地址跨域: rd_addr_lat 在 axi 域锁存后保持稳定 (握手协议保证),
    //   当 req_sync_pulse 到达 pcs_clk 时地址已稳定 ≥3 axi 周期.
    //   多比特直接传递 + set_max_delay -datapath_only (GJB 7400 握手 CDC),
    //   不使用 2-FF 同步 (多比特 2-FF 仍会比特偏斜, 握手稳定性才是正确方案).
    // MI-067: 地址由 6-bit 拓宽为 12-bit
    //   原实现只传 [5:0], 0x400/0x500 区与 STATS_OVF(0x5F0) 全部折叠到同一
    //   6-bit 索引 (0x5F0→0x30), 与 link_up_duration_hi 冲突, 溢出状态无法回读.
    assign stats_capture_o = req_sync_pulse;
    assign stats_addr_o    = {20'h0, rd_addr_lat[11:0]};


    //=========================================================================
    // SVA 断言
    //=========================================================================
`ifdef XSIM
    // 请求最终得到应答
    property req_gets_ack;
        @(posedge s_axi_aclk) disable iff (!s_axi_rst_n)
        (axi_state == AXI_IDLE && rd_req_i) |-> ##[1:20] rd_ack_o;
    endproperty
    a_req_ack: assert property (req_gets_ack)
        else $error("[stats_cdc_bridge] 请求未在 20 周期内得到应答");

    // ack 为单周期
    a_ack_oneshot: assert property (@(posedge s_axi_aclk) disable iff (!s_axi_rst_n)
        rd_ack_o |=> !rd_ack_o)
        else $error("[stats_cdc_bridge] ack 非单周期");

    // 复位时 ack=0
    a_reset_ack: assert property (@(posedge s_axi_aclk)
        !s_axi_rst_n |-> rd_ack_o == 1'b0)
        else $error("[stats_cdc_bridge] 复位时 ack 非 0");

    // MI-065-DP: ack 后读数据保持 (AXI 域锁存, 供 CSR 组合采样)
    a_data_hold_after_ack: assert property (@(posedge s_axi_aclk) disable iff (!s_axi_rst_n)
        rd_ack_o |=> $stable(rd_data_o))
        else $error("[stats_cdc_bridge] ack 后读数据未保持");
`endif

endmodule
