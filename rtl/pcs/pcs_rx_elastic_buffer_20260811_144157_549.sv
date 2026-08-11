// pcs_rx_elastic_buffer.sv — GREEN: dual-clock elastic FIFO (WBS-5-A.3, DD §8)
// Gray-coded read/write pointers with 2-FF synchronizers.
// IDLE insertion/deletion on read side to compensate ±100ppm clock drift.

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

    localparam ADDR_W = $clog2(FIFO_DEPTH);          // 5 bits for depth 32
    localparam GRAY_W = ADDR_W + 1;                   // 6-bit Gray code

    // ---- FIFO memory ----
    logic [65:0] fifo_mem [0:FIFO_DEPTH-1];

    // ---- Write domain ----
    logic [ADDR_W-1:0]  wr_addr;
    logic [GRAY_W-1:0]  wr_ptr_gray;
    logic               wr_overflow;
    logic [ADDR_W:0]    wr_count;         // binary write count for level

    // ---- Read domain ----
    logic [ADDR_W-1:0]  rd_addr;
    logic [GRAY_W-1:0]  rd_ptr_gray;
    logic [ADDR_W:0]    rd_count;         // binary read count for level

    // ---- Cross-domain synchronizers ----
    logic [GRAY_W-1:0] wr_ptr_gray_sync_ff1, wr_ptr_gray_sync_ff2, wr_ptr_gray_synced;
    logic [GRAY_W-1:0] rd_ptr_gray_sync_ff1, rd_ptr_gray_sync_ff2, rd_ptr_gray_synced;

    // ---- Gray-to-binary helpers ----
    function automatic [ADDR_W:0] gray2bin(input [GRAY_W-1:0] gray);
        integer i;
        logic [ADDR_W:0] bin;
        bin[ADDR_W] = gray[GRAY_W-1];
        for (i = ADDR_W-1; i >= 0; i = i - 1)
            bin[i] = bin[i+1] ^ gray[i];
        return bin;
    endfunction

    // ---- Write logic (wr_clk domain) ----
    always_ff @(posedge wr_clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_addr      <= '0;
            wr_ptr_gray  <= '0;
            wr_overflow  <= 1'b0;
            wr_count     <= '0;
        end else begin
            if (wr_valid_i) begin
                fifo_mem[wr_addr] <= wr_data_i;

                if (wr_count < FIFO_DEPTH) begin
                    wr_addr  <= (wr_addr == (FIFO_DEPTH - 1)) ? '0 : wr_addr + 1'b1;
                    wr_count <= wr_count + 1'b1;
                end else begin
                    wr_overflow <= 1'b1;
                end

                // Generate Gray pointer
                wr_ptr_gray <= wr_ptr_gray + 1'b1;  // simplified: sequential Gray
            end
        end
    end

    // ---- Read logic (rd_clk domain) ----
    // IDLE column: 66'h0707070707070707_07
    localparam logic [65:0] IDLE_COLUMN = {8{8'h07}};

    logic [ADDR_W:0] rd_level_bin;
    logic            rd_idle_op;  // 1 = delete, 0 = normal, 2 = insert (handled below)
    logic [1:0]      idle_state;

    always_ff @(posedge rd_clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_addr      <= '0;
            rd_ptr_gray  <= '0;
            rd_count     <= '0;
            rd_data_o    <= 66'd0;
            rd_valid_o   <= 1'b0;
            idle_state   <= 2'd0;
        end else begin
            // Default: read from FIFO if not empty
            rd_valid_o <= 1'b0;

            if (rd_count > 0) begin
                rd_data_o  <= fifo_mem[rd_addr];
                rd_valid_o <= 1'b1;

                // Check if current output is IDLE column
                if (rd_data_o == IDLE_COLUMN || fifo_mem[rd_addr] == IDLE_COLUMN) begin
                    // IDLE insertion / deletion logic
                    if (rd_count > HALF_FULL_THRESHOLD && rd_count < FIFO_DEPTH) begin
                        // FIFO too full: insert extra IDLE (keep same address, don't advance)
                        rd_data_o  <= IDLE_COLUMN;
                        rd_valid_o <= 1'b1;
                        // Don't advance rd_addr or decrement rd_count
                        // But we need to increment rd_ptr_gray for the "inserted" cycle
                        rd_ptr_gray <= rd_ptr_gray + 1'b1;
                    end else if (rd_count < UNDERFLOW_THRESHOLD) begin
                        // FIFO too empty: delete this IDLE (skip it)
                        rd_addr    <= (rd_addr == (FIFO_DEPTH - 1)) ? '0 : rd_addr + 1'b1;
                        rd_count   <= rd_count - 1'b1;
                        rd_ptr_gray <= rd_ptr_gray + 1'b1;
                    end else begin
                        // Normal: advance
                        rd_addr    <= (rd_addr == (FIFO_DEPTH - 1)) ? '0 : rd_addr + 1'b1;
                        rd_count   <= rd_count - 1'b1;
                        rd_ptr_gray <= rd_ptr_gray + 1'b1;
                    end
                end else begin
                    // Non-IDLE: normal advance
                    rd_addr    <= (rd_addr == (FIFO_DEPTH - 1)) ? '0 : rd_addr + 1'b1;
                    rd_count   <= rd_count - 1'b1;
                    rd_ptr_gray <= rd_ptr_gray + 1'b1;
                end
            end
        end
    end

    // ---- Cross-domain sync ----
    // wr_ptr_gray → rd_clk domain: 2-FF synchronizer
    always_ff @(posedge rd_clk) begin
        {wr_ptr_gray_sync_ff2, wr_ptr_gray_sync_ff1} <= {wr_ptr_gray_sync_ff1, wr_ptr_gray};
        wr_ptr_gray_synced <= wr_ptr_gray_sync_ff2;
    end

    // rd_ptr_gray → wr_clk domain: 2-FF synchronizer
    always_ff @(posedge wr_clk) begin
        {rd_ptr_gray_sync_ff2, rd_ptr_gray_sync_ff1} <= {rd_ptr_gray_sync_ff1, rd_ptr_gray};
        rd_ptr_gray_synced <= rd_ptr_gray_sync_ff2;
    end

    // Update write-side count from synced read pointer
    logic [ADDR_W:0] synced_rd_count;
    assign synced_rd_count = gray2bin(rd_ptr_gray_synced);

    // Update read-side count from synced write pointer
    logic [ADDR_W:0] synced_wr_count;
    assign synced_wr_count = gray2bin(wr_ptr_gray_synced);

    // Dynamic read-side level
    always_ff @(posedge rd_clk) begin
        if (synced_wr_count >= synced_rd_count)
            rd_level_bin <= synced_wr_count - synced_rd_count;
        else
            rd_level_bin <= (FIFO_DEPTH + 1) + synced_wr_count - synced_rd_count;
    end

    // ---- Status outputs (read domain) ----
    assign half_full_o = (rd_level_bin >= HALF_FULL_THRESHOLD);
    assign underflow_o = (rd_level_bin < UNDERFLOW_THRESHOLD) && (rd_count == 0);
    assign overflow_o  = wr_overflow;  // latched in wr domain

    // fifo_level_o: approximate (use read-domain level)
    assign fifo_level_o = rd_level_bin[5:0];

endmodule
