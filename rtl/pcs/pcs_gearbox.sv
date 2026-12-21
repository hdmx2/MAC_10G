`timescale 1ns / 1ps
// pcs_gearbox.sv — GREEN: 66-bit↔32-bit gearbox (WBS-5-A.1, DD §5)
// TX: 66-bit → 32-bit word stream (ratio 33:16)
// RX: 32-bit word stream → 66-bit block extraction
//
// P1-02(b): 删除 block_sync_offset_i / block_lock_i 与失锁自由计数 offset_cnt。
//   对齐职责唯一化在 pcs_block_sync: 本模块只做"位连续"的 32→66 重组, 输出
//   66-bit 字的字边界与真实块边界无关, pcs_block_sync 在其 131-bit 窗口上做
//   0..65 偏移搜索并锁定真实块边界 (见 pcs_block_sync.sv 块1/1.5/3)。
//   把 block_sync_offset 反灌回本模块会造成"二次纠偏": block_sync 锁定态仍按
//   原偏移校验, 一旦本模块整体滑位, 校验必然失败并反复失锁/重锁。
//   原端口无功能 (offset_cnt 仅在 !block_lock 时 0..31 循环), 属误导性死逻辑。

module pcs_gearbox #(
    parameter TX_FIFO_DEPTH = 16,
    parameter RX_FIFO_DEPTH = 33
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [65:0] tx_block_i,
    input  logic        tx_valid_i,
    output logic        tx_ready_o,
    output logic [31:0] tx_data_o,
    output logic        tx_valid_o,
    output logic        tx_overflow_o,   // 0012: 窗口满时输入被丢弃 → 单拍脉冲
    output logic [15:0] tx_ovf_cnt_o,     // 0012: 溢出累计数 (饱和)
    input  logic [31:0] rx_data_i,
    input  logic        rx_valid_i,
    output logic [65:0] rx_block_o,
    output logic        rx_valid_o
);

    // ==================== TX: 66→32 ====================
    logic [131:0] tx_sr;
    logic [7:0]   tx_bits;

    wire tx_can_accept = (tx_bits <= 8'd100);
    assign tx_ready_o = tx_can_accept;

    // 0012: 窗口满 (tx_bits>100) 时输入被丟弃 — 原实现静默丢失, 现上报
    wire tx_drop = tx_valid_i && !tx_can_accept;

    logic [15:0] tx_ovf_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_overflow_o <= 1'b0;
            tx_ovf_cnt    <= 16'd0;
        end else begin
            tx_overflow_o <= tx_drop;
            if (tx_drop && tx_ovf_cnt != 16'hFFFF)
                tx_ovf_cnt <= tx_ovf_cnt + 16'd1;
        end
    end

    assign tx_ovf_cnt_o = tx_ovf_cnt;

    wire [131:0] tx_sr_loaded;
    wire [7:0]   tx_bits_loaded;
    assign tx_sr_loaded   = (tx_valid_i && tx_can_accept) ?
                             (tx_sr | ({66'd0, tx_block_i} << tx_bits)) : tx_sr;
    assign tx_bits_loaded = (tx_valid_i && tx_can_accept) ?
                             tx_bits + 8'd66 : tx_bits;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_sr      <= 132'd0;
            tx_bits    <= 8'd0;
            tx_data_o  <= 32'd0;
            tx_valid_o <= 1'b0;
        end else begin
            if (tx_bits_loaded >= 8'd32) begin
                tx_data_o  <= tx_sr_loaded[31:0];
                tx_valid_o <= 1'b1;
                tx_sr      <= {66'd0, tx_sr_loaded[131:32]};
                tx_bits    <= tx_bits_loaded - 8'd32;
            end else begin
                tx_valid_o <= 1'b0;
                tx_sr      <= tx_sr_loaded;
                tx_bits    <= tx_bits_loaded;
            end
        end
    end

    // ==================== RX: 32→66 ====================
    logic [131:0] rx_sr;
    logic [7:0]   rx_bits;

    wire [131:0] rx_sr_loaded;
    wire [7:0]   rx_bits_loaded;
    assign rx_sr_loaded   = (rx_valid_i && (rx_bits + 8'd32 <= 9'd132)) ?
                             (rx_sr | ({104'd0, rx_data_i} << rx_bits)) : rx_sr;
    assign rx_bits_loaded = (rx_valid_i && (rx_bits + 8'd32 <= 9'd132)) ?
                             rx_bits + 8'd32 : rx_bits;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sr      <= 132'd0;
            rx_bits    <= 8'd0;
            rx_block_o <= 66'd0;
            rx_valid_o <= 1'b0;
        end else begin
            rx_valid_o <= 1'b0;

            if (rx_bits_loaded >= 8'd66) begin
                rx_block_o <= rx_sr_loaded[65:0];
                rx_valid_o <= 1'b1;
                rx_sr      <= rx_sr_loaded >> 8'd66;
                rx_bits    <= rx_bits_loaded - 8'd66;

            end else begin
                rx_sr   <= rx_sr_loaded;
                rx_bits <= rx_bits_loaded;
            end
        end
    end


`ifdef XSIM
    // SVA-GB-01: TX valid_o implies recent data inflow (valid_i or buffer active)
    // MI-059-C / P2-014: tx_valid_o 为寄存器输出 (反映上一拍 tx_bits_loaded>=32 的决策),
    // $past 采样上一拍的寄存器值 tx_bits 与 tx_valid_i, 与 tx_valid_o 的决策周期一致, 逻辑正确。
    // 移除冗余 $past 第二参数 (默认值=1)。
    property p_tx_active;
        @(posedge clk) disable iff(!rst_n)
        tx_valid_o |-> $past(tx_valid_i || tx_bits >= 32);
    endproperty
    a_tx_active: assert property(p_tx_active) else $error("SVA-GB-01 FAIL: tx_valid_o without prior data");

    // COVER: TX→RX active simultaneously
    cov_tx_rx_active: cover property(@(posedge clk) disable iff(!rst_n)
        tx_valid_o && rx_valid_o);
`endif
endmodule
