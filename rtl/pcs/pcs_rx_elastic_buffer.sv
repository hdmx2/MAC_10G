`timescale 1ns / 1ps
// pcs_rx_elastic_buffer.sv — GREEN: dual-clock elastic FIFO (WBS-5-A.3, DD §8)

module pcs_rx_elastic_buffer #(
    parameter FIFO_DEPTH            = 32,
    parameter HALF_FULL_THRESHOLD   = 16,
    parameter OVERFLOW_THRESHOLD    = 30,
    parameter UNDERFLOW_THRESHOLD   = 2
) (
    input  logic        wr_clk,
    input  logic        rd_clk,
    input  logic        rst_n,
    input  logic [65:0] wr_data_i,
    input  logic        wr_valid_i,
    output logic [65:0] rd_data_o,
    output logic        rd_valid_o,
    output logic        half_full_o,
    output logic        overflow_o,
    output logic        underflow_o,
    output logic [5:0]  fifo_level_o
);

    localparam ADDR_W = $clog2(FIFO_DEPTH);
    localparam PT_W   = ADDR_W + 1;

    (* ram_style = "block" *) logic [65:0] fifo_mem [0:FIFO_DEPTH-1];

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

    // ---- CDC sync (2-FF synchronizer) ----
    always_ff @(posedge rd_clk or negedge rst_n) begin
        if (!rst_n) begin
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
    wire [PT_W-1:0] rd_level_wire;
    assign rd_level_wire = (wr_ptr_synced >= rd_ptr_bin) ?
        wr_ptr_synced - rd_ptr_bin :
        (FIFO_DEPTH + 1) + wr_ptr_synced - rd_ptr_bin;

    // Two-phase drain: DRAIN_DELAY cycles protection after data arrival, then drain at 1/2 rate
    localparam DRAIN_DELAY = 45;
    logic [7:0]  drain_delay_cnt;
    logic        delay_once_armed;

    wire drain_active = (settle_cnt > 8'd20) && (drain_delay_cnt == 8'd0);

    logic drain_toggle;
    wire drain_tick = drain_active && drain_toggle;

    always_ff @(posedge rd_clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr_bin      <= '0;
            rd_data_o       <= 66'd0;
            rd_valid_o      <= 1'b0;
            drain_delay_cnt <= 8'd0;
            delay_once_armed <= 1'b0;
            drain_toggle    <= 1'b0;
        end else begin
            rd_valid_o <= 1'b0;

            // One-shot arm on first level>0 after settle; re-arm when drained
            if (!delay_once_armed && (settle_cnt > 8'd20) && (rd_level_wire > 0)) begin
                drain_delay_cnt  <= DRAIN_DELAY;
                delay_once_armed <= 1'b1;
            end else if (rd_level_wire == 0 && drain_delay_cnt == 8'd0) begin
                delay_once_armed <= 1'b0;
            end else if (drain_delay_cnt > 8'd0) begin
                drain_delay_cnt <= drain_delay_cnt - 8'd1;
            end

            if (drain_active)
                drain_toggle <= ~drain_toggle;
            else
                drain_toggle <= 1'b0;

            if (rd_level_wire > 0) begin
                rd_valid_o <= 1'b1;
                rd_data_o  <= fifo_mem[rd_ptr_bin[ADDR_W-1:0]];
                if (drain_tick)
                    rd_ptr_bin <= rd_ptr_bin + 1'b1;
            end
        end
    end

    assign half_full_o = (rd_level_wire >= HALF_FULL_THRESHOLD);
    assign underflow_o = (settle_cnt > 8'd20) && (rd_level_wire < UNDERFLOW_THRESHOLD);
    assign overflow_o  = (settle_cnt > 8'd20) && (rd_level_wire > OVERFLOW_THRESHOLD);
    assign fifo_level_o = rd_level_wire[5:0];

`ifdef XSIM
    // SVA-EB-01: overflow_o and underflow_o are mutually exclusive
    property p_overflow_underflow_mutex;
        @(posedge rd_clk) disable iff(!rst_n)
        !(overflow_o && underflow_o);
    endproperty
    a_overflow_underflow_mutex: assert property(p_overflow_underflow_mutex)
        else $error("SVA-EB-01 FAIL: overflow_o and underflow_o asserted simultaneously");

    // COVER: overflow detected
    cover_overflow: cover property(@(posedge rd_clk) disable iff(!rst_n)
        overflow_o);
`endif

endmodule
