//=============================================================================
// cdc_async_fifo.sv — 异步FIFO (Gray码指针，64-bit位宽，可配深度)
// 项目: MAC_10G Phase 1
// 遵循: IEEE 1800-2017 SystemVerilog
// TDD: RED→GREEN (cocotb tb_cdc_async_fifo.py)
//=============================================================================

module cdc_async_fifo #(
    parameter int DATA_WIDTH           = 72,    // 数据位宽 (64 data + 8 keep)
    parameter int FIFO_DEPTH           = 16,    // FIFO深度 (必须2的幂)
    parameter int ALMOST_FULL_THRESH   = 2,     // almost_full 阈值
    parameter int ALMOST_EMPTY_THRESH  = 2,     // almost_empty 阈值
    parameter bit FWFT                 = 1      // First Word Fall Through
) (
    // 写时钟域
    input  logic                     wr_clk,
    input  logic                     wr_rst_n,
    input  logic                     wr_en,
    input  logic [DATA_WIDTH-1:0]    wr_data,
    output logic                     full,
    output logic                     almost_full,
    output logic                     prog_full,

    // 读时钟域
    input  logic                     rd_clk,
    input  logic                     rd_rst_n,
    input  logic                     rd_en,
    output logic [DATA_WIDTH-1:0]    rd_data,
    output logic                     empty,
    output logic                     almost_empty,
    output logic                     prog_empty,

    // 计数值 (保守估计，跨时钟域)
    output logic [$clog2(FIFO_DEPTH):0] rd_count,
    output logic [$clog2(FIFO_DEPTH):0] wr_count
);

    //=========================================================================
    // 本地参数
    //=========================================================================
    localparam int ADDR_WIDTH = $clog2(FIFO_DEPTH);
    localparam int PTR_WIDTH  = ADDR_WIDTH + 1;  // 多1位用于检测回绕

    //=========================================================================
    // 存储器
    //=========================================================================
    logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];

    //=========================================================================
    // 写指针 (二进制 + Gray码)
    //=========================================================================
    logic [PTR_WIDTH-1:0] wptr_bin;
    logic [PTR_WIDTH-1:0] wptr_gray;
    logic [PTR_WIDTH-1:0] wptr_gray_next;

    //=========================================================================
    // 读指针 (二进制 + Gray码)
    //=========================================================================
    logic [PTR_WIDTH-1:0] rptr_bin;
    logic [PTR_WIDTH-1:0] rptr_gray;
    logic [PTR_WIDTH-1:0] rptr_gray_next;

    //=========================================================================
    // 同步后的对侧指针
    //=========================================================================
    logic [PTR_WIDTH-1:0] wptr_sync_to_rd;  // 写指针同步到读域
    logic [PTR_WIDTH-1:0] rptr_sync_to_wr;  // 读指针同步到写域

    //=========================================================================
    // Gray码转换函数
    //=========================================================================
    function automatic logic [PTR_WIDTH-1:0] bin2gray(
        input logic [PTR_WIDTH-1:0] bin
    );
        return bin ^ (bin >> 1);
    endfunction

    function automatic logic [PTR_WIDTH-1:0] gray2bin(
        input logic [PTR_WIDTH-1:0] gray
    );
        logic [PTR_WIDTH-1:0] bin_val;
        bin_val[PTR_WIDTH-1] = gray[PTR_WIDTH-1];
        for (int i = PTR_WIDTH-2; i >= 0; i--) begin
            bin_val[i] = bin_val[i+1] ^ gray[i];
        end
        return bin_val;
    endfunction

    //=========================================================================
    // 写时钟域逻辑
    //=========================================================================
    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wptr_bin  <= '0;
            wptr_gray <= '0;
        end else begin
            wptr_gray <= wptr_gray_next;
            if (wr_en && !full) begin
                mem[wptr_bin[ADDR_WIDTH-1:0]] <= wr_data;
                wptr_bin <= wptr_bin + 1'b1;
            end
        end
    end

    assign wptr_gray_next = bin2gray(wptr_bin + (wr_en && !full));

    //=========================================================================
    // 读时钟域逻辑
    //=========================================================================
    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rptr_bin  <= '0;
            rptr_gray <= '0;
        end else begin
            rptr_gray <= rptr_gray_next;
            if (rd_en && !empty) begin
                rptr_bin <= rptr_bin + 1'b1;
            end
        end
    end

    assign rptr_gray_next = bin2gray(rptr_bin + (rd_en && !empty));

    //=========================================================================
    // 2-FF同步器：写指针Gray码 → 读时钟域
    //=========================================================================
    logic [PTR_WIDTH-1:0] wptr_sync_ff1;
    logic [PTR_WIDTH-1:0] wptr_sync_ff2;

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wptr_sync_ff1   <= '0;
            wptr_sync_ff2   <= '0;
            wptr_sync_to_rd <= '0;
        end else begin
            wptr_sync_ff1   <= wptr_gray;
            wptr_sync_ff2   <= wptr_sync_ff1;
            wptr_sync_to_rd <= wptr_sync_ff2;
        end
    end

    //=========================================================================
    // 2-FF同步器：读指针Gray码 → 写时钟域
    //=========================================================================
    logic [PTR_WIDTH-1:0] rptr_sync_ff1;
    logic [PTR_WIDTH-1:0] rptr_sync_ff2;

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            rptr_sync_ff1   <= '0;
            rptr_sync_ff2   <= '0;
            rptr_sync_to_wr <= '0;
        end else begin
            rptr_sync_ff1   <= rptr_gray;
            rptr_sync_ff2   <= rptr_sync_ff1;
            rptr_sync_to_wr <= rptr_sync_ff2;
        end
    end

    //=========================================================================
    // 满/空 标志 (Gray码直接比较)
    //=========================================================================
    // 满: wptr_gray 追上 rptr_sync_to_wr, 最高两位相反、其余相同
    assign full = (wptr_gray_next[PTR_WIDTH-1:PTR_WIDTH-2] ==
                   ~rptr_sync_to_wr[PTR_WIDTH-1:PTR_WIDTH-2]) &&
                  (wptr_gray_next[PTR_WIDTH-3:0] ==
                   rptr_sync_to_wr[PTR_WIDTH-3:0]);

    // 空: rptr_gray 追上 wptr_sync_to_rd, 所有位相同
    assign empty = (rptr_gray_next == wptr_sync_to_rd);

    //=========================================================================
    // almost_full / almost_empty (基于计数)
    //=========================================================================
    logic [PTR_WIDTH-1:0] wr_used_words;

    // 写侧可用空间计算
    always_comb begin
        logic [PTR_WIDTH-1:0] rptr_sync_bin;
        rptr_sync_bin = gray2bin(rptr_sync_to_wr);
        if (wptr_bin[PTR_WIDTH-1] == rptr_sync_bin[PTR_WIDTH-1]) begin
            wr_used_words = wptr_bin - rptr_sync_bin;
        end else begin
            wr_used_words = (FIFO_DEPTH - rptr_sync_bin[ADDR_WIDTH-1:0]) +
                            wptr_bin[ADDR_WIDTH-1:0];
        end
    end

    assign almost_full  = ((FIFO_DEPTH - wr_used_words) <= ALMOST_FULL_THRESH);
    assign prog_full    = ((FIFO_DEPTH - wr_used_words) <= (ALMOST_FULL_THRESH * 2));

    // 读侧可读数据计数
    logic [PTR_WIDTH-1:0] rd_avail_words;

    always_comb begin
        logic [PTR_WIDTH-1:0] wptr_sync_bin;
        wptr_sync_bin = gray2bin(wptr_sync_to_rd);
        if (wptr_sync_bin[PTR_WIDTH-1] == rptr_bin[PTR_WIDTH-1]) begin
            rd_avail_words = wptr_sync_bin - rptr_bin;
        end else begin
            rd_avail_words = (FIFO_DEPTH - rptr_bin[ADDR_WIDTH-1:0]) +
                             wptr_sync_bin[ADDR_WIDTH-1:0];
        end
    end

    assign almost_empty = (rd_avail_words <= ALMOST_EMPTY_THRESH);
    assign prog_empty   = (rd_avail_words <= (ALMOST_EMPTY_THRESH * 2));

    assign rd_count = rd_avail_words;
    assign wr_count = wr_used_words;

    //=========================================================================
    // FWFT 读数据输出
    //=========================================================================
    generate
        if (FWFT) begin : gen_fwft
            // 预取下一个数据
            logic [ADDR_WIDTH-1:0] rd_addr_prefetch;
            assign rd_addr_prefetch = (rd_en && !empty) ?
                                      rptr_bin[ADDR_WIDTH-1:0] + 1'b1 :
                                      rptr_bin[ADDR_WIDTH-1:0];
            always_ff @(posedge rd_clk) begin
                if (!rd_rst_n) begin
                    rd_data <= '0;
                end else begin
                    rd_data <= mem[rd_addr_prefetch];
                end
            end
        end else begin : gen_no_fwft
            always_comb begin
                rd_data = mem[rptr_bin[ADDR_WIDTH-1:0]];
            end
        end
    endgenerate

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 不溢出
    property no_overflow;
        @(posedge wr_clk) disable iff (!wr_rst_n)
        full |-> !wr_en;
    endproperty
    no_overflow_check: assert property (no_overflow)
        else $error("[cdc_async_fifo] OVERFLOW: write while full");

    // 不空读
    property no_underflow;
        @(posedge rd_clk) disable iff (!rd_rst_n)
        empty |-> !rd_en;
    endproperty
    no_underflow_check: assert property (no_underflow)
        else $error("[cdc_async_fifo] UNDERFLOW: read while empty");

    // Gray码单bit翻转 (跨时钟域)
    property gray_single_bit_change;
        @(posedge wr_clk) disable iff (!wr_rst_n)
        (|wptr_bin) |-> ($onehot(wptr_gray_next ^ wptr_gray) ||
                          (wptr_gray_next == wptr_gray));
    endproperty
    gray_single_bit_check: assert property (gray_single_bit_change)
        else $error("[cdc_async_fifo] Gray code violation: multi-bit change");

    // 复位后 empty
    property reset_empty_holds;
        @(posedge rd_clk) disable iff (!rd_rst_n)
        $fell(rd_rst_n) ##1 (rd_rst_n) |-> empty;
    endproperty

endmodule
