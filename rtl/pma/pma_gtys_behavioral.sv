`timescale 1ns / 1ps
//==============================================================================
// pma_gtys_behavioral.sv — GTYE4 行为模型 (仿真用)
// MI-052-C | 从 pma_gtys_wrapper.sv 提取的行为模型
//
// 用途: XSim 仿真 (GTYE4 primitive 为加密 secureip, 仿真环境通常使用行为模型)
// 接口: 与 pma_gtys_wrapper 完全一致 (向后兼容)
//
// TX path:  tx_ready handshake → consume tx_data_i on tx_valid_i
// RX path:  generates periodic known-pattern data on rx_data_o
// Reset:    tx_reset → tx_resetdone, rx_reset → rx_resetdone
// PLL:      pll_locked after delay post-reset
//==============================================================================
module pma_gtys_behavioral #(
    parameter DATA_WIDTH = 32,
    parameter PLL_LOCK_DELAY    = 100,
    parameter RESET_DONE_DELAY  = 16,
    parameter RX_PATTERN_SEED   = 32'hA5A5_5A5A
) (
    input  logic                   clk,
    input  logic                   rst_n,

    input  logic                   tx_reset_i,
    input  logic                   rx_reset_i,
    input  logic                   tx_userrdy_i,
    input  logic                   rx_userrdy_i,

    input  logic [DATA_WIDTH-1:0]  tx_data_i,
    input  logic                   tx_valid_i,
    output logic                   tx_ready_o,

    output logic [DATA_WIDTH-1:0]  rx_data_o,
    output logic                   rx_valid_o,

    output logic                   tx_resetdone_o,
    output logic                   rx_resetdone_o,
    output logic                   pll_locked_o
);

    logic [7:0] pll_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pll_locked_o <= 1'b0;
            pll_cnt      <= '0;
        end else begin
            if (!pll_locked_o) begin
                if (pll_cnt < PLL_LOCK_DELAY)
                    pll_cnt <= pll_cnt + 1'd1;
                else
                    pll_locked_o <= 1'b1;
            end
        end
    end

    logic [7:0] tx_rstdone_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_resetdone_o <= 1'b0;
            tx_rstdone_cnt <= '0;
        end else begin
            if (tx_reset_i) begin
                tx_resetdone_o  <= 1'b0;
                tx_rstdone_cnt  <= '0;
            end else if (!tx_resetdone_o && pll_locked_o && tx_userrdy_i) begin
                if (tx_rstdone_cnt < RESET_DONE_DELAY)
                    tx_rstdone_cnt <= tx_rstdone_cnt + 1'd1;
                else
                    tx_resetdone_o <= 1'b1;
            end
        end
    end

    logic [7:0] rx_rstdone_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_resetdone_o <= 1'b0;
            rx_rstdone_cnt <= '0;
        end else begin
            if (rx_reset_i) begin
                rx_resetdone_o  <= 1'b0;
                rx_rstdone_cnt  <= '0;
            end else if (!rx_resetdone_o && pll_locked_o && rx_userrdy_i) begin
                if (rx_rstdone_cnt < RESET_DONE_DELAY)
                    rx_rstdone_cnt <= rx_rstdone_cnt + 1'd1;
                else
                    rx_resetdone_o <= 1'b1;
            end
        end
    end

    assign tx_ready_o = tx_resetdone_o;

    logic [DATA_WIDTH-1:0] rx_lfsr;
    logic [3:0]            rx_valid_interval;

    // MI-059-C3 / P2-015: 66B 同步头注入
    //   原纯 LFSR 输出无合法 66B 同步头 (bits[1:0] 应为 01/10), 非环回模式 block_sync 无法锁定
    //   修复: 33 字循环 (33*32=1056=16*66), 偶数字在对应比特位置注入 2'b01 同步头
    //   同步头位置: word 0→bits[1:0], word 2→bits[3:2], word 4→bits[5:4], ..., word 30→bits[31:30]
    logic [5:0]            rx_word_cnt;  // 0-32, 33-word 循环计数器
    logic [31:0]           sync_header_mask;
    logic [31:0]           sync_header_data;

    always_comb begin
        sync_header_mask = 32'h0;
        sync_header_data = 32'h0;
        if (rx_word_cnt[0] == 1'b0 && rx_word_cnt <= 6'd30) begin
            // 偶数字 (0,2,4,...,30): 在 rx_word_cnt 比特位置注入 2'b01 (数据块同步头)
            sync_header_mask = (32'h3 << rx_word_cnt);
            sync_header_data = (32'h1 << rx_word_cnt);  // 2'b01 at position rx_word_cnt
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_lfsr           <= RX_PATTERN_SEED;
            rx_valid_interval <= '0;
            rx_valid_o        <= 1'b0;
            rx_data_o         <= '0;
            rx_word_cnt       <= 6'd0;
        end else begin
            if (!rx_resetdone_o) begin
                rx_lfsr           <= RX_PATTERN_SEED;
                rx_valid_interval <= '0;
                rx_valid_o        <= 1'b0;
                rx_data_o         <= '0;
                rx_word_cnt       <= 6'd0;
            end else begin
                if (rx_valid_interval == 4'd7) begin
                    rx_valid_o        <= 1'b1;
                    // 注入同步头: 用 mask 清除对应位, 用 data 注入 2'b01
                    rx_data_o         <= (rx_lfsr & ~sync_header_mask) | sync_header_data;
                    rx_lfsr           <= {rx_lfsr[0], rx_lfsr[DATA_WIDTH-1:1]} ^
                                         (rx_lfsr[0] ? 32'h8020_0003 : '0);
                    rx_valid_interval <= '0;
                    rx_word_cnt       <= (rx_word_cnt == 6'd32) ? 6'd0 : rx_word_cnt + 6'd1;
                end else begin
                    rx_valid_o        <= 1'b0;
                    rx_valid_interval <= rx_valid_interval + 1'd1;
                end
            end
        end
    end

`ifdef XSIM
    // SVA-1: tx_resetdone is 1 only when not in reset and pll locked + userrdy
    assert property (@(posedge clk) disable iff (!rst_n)
        tx_resetdone_o |-> (pll_locked_o && tx_userrdy_i && !tx_reset_i));

    // SVA-2: rx_resetdone is 1 only when not in reset and pll locked + userrdy
    assert property (@(posedge clk) disable iff (!rst_n)
        rx_resetdone_o |-> (pll_locked_o && rx_userrdy_i && !rx_reset_i));

    // SVA-3: tx_ready_o asserted iff tx_resetdone_o
    assert property (@(posedge clk) disable iff (!rst_n)
        tx_ready_o == tx_resetdone_o);

    // SVA-4: rx_valid_o only when rx_resetdone_o
    assert property (@(posedge clk) disable iff (!rst_n)
        rx_valid_o |-> rx_resetdone_o);

    // SVA-5: pll_locked stable — once asserted, stays asserted until reset
    assert property (@(posedge clk) disable iff (!rst_n)
        !$past(pll_locked_o,,,@(posedge clk)) && pll_locked_o |=> pll_locked_o);

    // SVA-6: tx_resetdone reset clears it immediately
    assert property (@(posedge clk) disable iff (!rst_n)
        tx_reset_i |-> !tx_resetdone_o);

    // SVA-7: rx_reset_i clears rx_resetdone
    assert property (@(posedge clk) disable iff (!rst_n)
        rx_reset_i |-> !rx_resetdone_o);

    // COVER: TX handshake sequence (tx_ready & tx_valid in same cycle)
    cover property (@(posedge clk) disable iff (!rst_n)
        tx_resetdone_o ##1 tx_ready_o && tx_valid_i);

    // COVER: RX valid sequence (rx_valid pulsed at least twice)
    cover property (@(posedge clk) disable iff (!rst_n)
        rx_valid_o ##1 !rx_valid_o ##[0:10] rx_valid_o);

    // COVER: Full startup: pll lock → tx reset done → tx ready
    cover property (@(posedge clk) disable iff (!rst_n)
        !$past(pll_locked_o,,,@(posedge clk)) && pll_locked_o
        ##[1:50] !$past(tx_resetdone_o,,,@(posedge clk)) && tx_resetdone_o
        ##[1:10] tx_ready_o);
`endif

endmodule
