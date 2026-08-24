`timescale 1ns / 1ps
// pcs_ber_monitor.sv — GREEN: sliding-window BER monitor (WBS-5-A.2, DD §7)

module pcs_ber_monitor #(
    parameter WINDOW_GRANULARITY = 21'd1048576,
    parameter WINDOW_DEPTH       = 17'd65536
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        sh_invalid_i,
    input  logic        block_lock_i,
    input  logic        ctrl_err_i,
    input  logic        block_format_err_i,
    input  logic        ber_mon_en_i,
    input  logic [15:0] ber_threshold_i,
    output logic        hi_ber_o,
    output logic [31:0] window_err_cnt_o
);

    localparam GRAN_CNT_W = $clog2(WINDOW_GRANULARITY);
    logic [GRAN_CNT_W-1:0] gran_cnt;
    logic                  per_cycle_err;
    logic [19:0]           agg_err_cnt;

    assign per_cycle_err = sh_invalid_i | ctrl_err_i | block_format_err_i;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            gran_cnt    <= '0;
            agg_err_cnt <= 20'd0;
        end else begin
            if (per_cycle_err)
                agg_err_cnt <= agg_err_cnt + 20'd1;
            if (gran_cnt == (WINDOW_GRANULARITY - 1)) begin
                gran_cnt    <= '0;
                agg_err_cnt <= 20'd0;
            end else begin
                gran_cnt <= gran_cnt + 1'b1;
            end
        end
    end

    localparam FIFO_ADDR_W = $clog2(WINDOW_DEPTH);
    logic [FIFO_ADDR_W-1:0] wr_ptr, rd_ptr;
    (* ram_style = "block" *) logic [19:0] fifo_mem [0:WINDOW_DEPTH-1];
    logic                   wr_en;
    logic [19:0]            new_entry;
    (* DONT_TOUCH = "true" *) logic [19:0]            old_entry;

    assign wr_en = (gran_cnt == (WINDOW_GRANULARITY - 1));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            new_entry <= 20'd0;
        else if (wr_en)
            new_entry <= agg_err_cnt + (per_cycle_err ? 20'd1 : 20'd0);
    end

    // MI-045: 存储器写入无异步复位 — 允许 Vivado 推理 Block RAM
    //   (BRAM 推理要求写端口敏感列表不含 negedge rst_n)
    always_ff @(posedge clk) begin
        if (wr_en) fifo_mem[wr_ptr] <= new_entry;
    end

    // MI-045: 统一异步复位风格 (old_entry 是普通寄存器, 非 BRAM)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            old_entry <= '0;
        else
            old_entry <= fifo_mem[rd_ptr];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wr_ptr <= '0;
        else if (wr_en)
            wr_ptr <= (wr_ptr == (WINDOW_DEPTH - 1)) ? '0 : wr_ptr + 1'b1;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rd_ptr <= '0;
        else if (wr_en)
            rd_ptr <= (rd_ptr == (WINDOW_DEPTH - 1)) ? '0 : rd_ptr + 1'b1;
    end

    logic rd_ptr_valid;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rd_ptr_valid <= 1'b0;
        else if (wr_en && wr_ptr == (WINDOW_DEPTH - 1))
            rd_ptr_valid <= 1'b1;
    end

    logic [35:0] window_sum;
    logic        window_has_data;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            window_sum     <= 36'd0;
            window_has_data <= 1'b0;
        end else if (wr_en) begin
            window_has_data <= 1'b1;
            if (rd_ptr_valid)
                window_sum <= window_sum + 36'(new_entry) - 36'(old_entry);
            else
                window_sum <= window_sum + 36'(new_entry);
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            hi_ber_o <= 1'b0;
        else if (!ber_mon_en_i)
            hi_ber_o <= 1'b0;
        else if (window_has_data)
            hi_ber_o <= (window_sum >= {20'd0, ber_threshold_i});
        else
            hi_ber_o <= 1'b0;
    end

    assign window_err_cnt_o = window_sum[31:0];


`ifdef XSIM
    // SVA-BER-01: hi_ber_o only when ber_mon_en_i=1
    property p_hi_ber_en_gated;
        @(posedge clk) disable iff(!rst_n)
        (hi_ber_o) |-> ber_mon_en_i;
    endproperty
    a_hi_ber_en_gated: assert property(p_hi_ber_en_gated) else $error("SVA-BER-01 FAIL: hi_ber without enable");

    // COVER: hi_ber trigger and clear
    cover_hi_ber_life: cover property(@(posedge clk) disable iff(!rst_n)
        hi_ber_o ##[1:100] !hi_ber_o);
`endif
endmodule
