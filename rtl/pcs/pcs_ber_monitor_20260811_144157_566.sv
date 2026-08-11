// pcs_ber_monitor.sv — GREEN: sliding-window BER monitor (WBS-5-A.2, DD §7)
// Aggregates errors over WINDOW_GRANULARITY cycles, writes into circular FIFO.
// Sums WINDOW_DEPTH entries; hi_ber_o asserted when sum > threshold.

module pcs_ber_monitor #(
    parameter WINDOW_GRANULARITY = 21'd1048576,   // 2^20
    parameter WINDOW_DEPTH       = 17'd65536       // 2^16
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

    // ---- Aggregation counter (per granularity cycle) ----
    localparam GRAN_CNT_W = $clog2(WINDOW_GRANULARITY);
    logic [GRAN_CNT_W-1:0] gran_cnt;
    logic                  per_cycle_err;
    logic [19:0]           agg_err_cnt;        // accumulated errors in current granularity window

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

    // ---- Circular FIFO for window entries ----
    localparam FIFO_ADDR_W = $clog2(WINDOW_DEPTH);
    logic [FIFO_ADDR_W-1:0] wr_ptr, rd_ptr;
    logic [19:0]            fifo_mem [0:WINDOW_DEPTH-1];
    logic                   wr_en;
    logic [19:0]            new_entry;      // snapshot of agg_err_cnt at gran boundary
    logic [19:0]            old_entry;      // value being evicted from window

    // Snapshot at end of granularity period
    assign wr_en = (gran_cnt == (WINDOW_GRANULARITY - 1));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            new_entry <= 20'd0;
        end else begin
            if (wr_en)
                new_entry <= agg_err_cnt + (per_cycle_err ? 20'd1 : 20'd0);
        end
    end

    // Write port
    always_ff @(posedge clk) begin
        if (wr_en)
            fifo_mem[wr_ptr] <= new_entry;
    end

    // Read port (old entry being evicted)
    always_ff @(posedge clk) begin
        old_entry <= fifo_mem[rd_ptr];
    end

    // Write pointer
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wr_ptr <= '0;
        else if (wr_en)
            wr_ptr <= (wr_ptr == (WINDOW_DEPTH - 1)) ? '0 : wr_ptr + 1'b1;
    end

    // Read pointer (trails wr_ptr by WINDOW_DEPTH)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rd_ptr <= '0;
        else if (wr_en)
            rd_ptr <= (rd_ptr == (WINDOW_DEPTH - 1)) ? '0 : rd_ptr + 1'b1;
    end

    // ---- Window sum accumulator ----
    logic [35:0] window_sum;  // max: 65536 * (2^20) ≈ 6.8e10, fits in 36 bits
    logic        window_ready; // true when WINDOW_DEPTH entries have been written

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            window_sum   <= 36'd0;
            window_ready <= 1'b0;
        end else begin
            if (wr_en) begin
                window_sum <= window_sum + 36'(new_entry) - 36'(old_entry);
                // window_ready after first full WINDOW_DEPTH entries
                if (wr_ptr == (WINDOW_DEPTH - 1) || window_ready)
                    window_ready <= 1'b1;
            end
        end
    end

    // ---- BER comparison ----
    // threshold scaled to match window size: threshold is per-million-errors
    // Compare window_sum against scaled threshold
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            hi_ber_o <= 1'b0;
        else if (!ber_mon_en_i)
            hi_ber_o <= 1'b0;
        else if (window_ready)
            hi_ber_o <= (window_sum > {20'd0, ber_threshold_i});
    end

    // ---- CSR-readable window error count ----
    assign window_err_cnt_o = window_sum[31:0];

endmodule
