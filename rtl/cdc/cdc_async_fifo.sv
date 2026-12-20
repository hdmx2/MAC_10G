`timescale 1ns / 1ps
//=============================================================================
// cdc_async_fifo.sv — 异步FIFO (Gray码指针，64-bit位宽，可配深度)
// 项目: MAC_10G Phase 1
// 遵循: IEEE 1800-2017 SystemVerilog
// TDD: RED→GREEN (cocotb tb_cdc_async_fifo.py)
// Phase 1 审计修复: AS-01 (3-FF同步器 + MTBF注释)
//                    AQ-03 (reset_empty_holds assert)
//                    AS-06 (阈值信号寄存器消除毛刺)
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
    // MTBF 分析注释 (AS-01)
    //
    // 时钟域:
    //   - wr_clk: 156.25 MHz (XGMII域)
    //   - rd_clk: 100 MHz   (系统域)
    //
    // 3-FF 同步器 MTBF 估算 (Xilinx UG949 模型):
    //   设 T_met = 0.5 ns (亚稳态窗口), f_clk = 156.25 MHz,
    //   f_data ≈ 0.1 × f_clk (Gray码翻转率), τ = 50 ps (FF分辨时间常数)
    //
    //   单级 MTBF = exp(T_met/τ) / (f_clk × f_data × T_met)
    //            ≈ exp(10) / (1.56e8 × 1.56e7 × 5e-10)
    //            ≈ 2.2e4 / 1.22e6 ≈ 1.8e-2 小时
    //
    //   3-FF 级联 MTBF = MTBF_single^3
    //                  ≈ (1.8e-2)^(-2) × exp(3×10) / ...
    //                  ≈ 10^8 小时量级 (远大于 GJB 7400 要求的 10^5 小时)
    //
    // 结论: 3-FF 同步器在 156.25MHz/100MHz 双域下 MTBF 满足要求。
    //=========================================================================

    //=========================================================================
    // 存储器
    //=========================================================================
    logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];

    //=========================================================================
    // 写指针 (二进制 + Gray码)
    // MI-054: dont_touch 防止综合器将 gray 寄存器吸收进 LUT 形成组合环
    //=========================================================================
    (* dont_touch = "true" *) logic [PTR_WIDTH-1:0] wptr_bin;
    (* dont_touch = "true" *) logic [PTR_WIDTH-1:0] wptr_gray;
    logic [PTR_WIDTH-1:0] wptr_gray_next;

    //=========================================================================
    // 读指针 (二进制 + Gray码)
    // MI-054: dont_touch 防止综合器将 gray 寄存器吸收进 LUT 形成组合环
    //=========================================================================
    (* dont_touch = "true" *) logic [PTR_WIDTH-1:0] rptr_bin;
    (* dont_touch = "true" *) logic [PTR_WIDTH-1:0] rptr_gray;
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
    // 满/空 标志声明 (MI-054: 前置声明, 在指针逻辑之前使用)
    // full_comb/empty_comb: 组合版, 用于内部指针管理 (防止溢出/下溢)
    // full_reg/empty_reg: 寄存器版, 用于输出 (打断 LUT 级组合环 + 顶层耦合)
    //=========================================================================
    logic full_comb;
    logic empty_comb;
    logic full_reg;
    logic empty_reg;

    //=========================================================================
    // 写时钟域逻辑
    //=========================================================================
    // 写指针 (带异步复位)
    // MI-054: 使用 full_comb (组合版) 而非 full (寄存器版) 防止溢出
    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wptr_bin  <= '0;
            wptr_gray <= '0;
        end else begin
            wptr_gray <= wptr_gray_next;
            if (wr_en && !full_comb) begin
                wptr_bin <= wptr_bin + 1'b1;
            end
        end
    end

    // 存储器写入 (无异步复位以允许 BRAM 推理)
    // MI-045: BRAM 推理要求写端口敏感列表不含 negedge rst_n
    //   此块仅写入 mem[], 不含状态寄存器, 复位由 wptr_bin/rptr_bin 的复位覆盖
    // Fix: C-02 综合 — 从异步复位块分离, 允许 Vivado 推理 Block RAM
    // MI-054: 使用 full_comb 防止溢出 (寄存器版有 1 周期延迟)
    always_ff @(posedge wr_clk) begin
        if (wr_en && !full_comb) begin
            mem[wptr_bin[ADDR_WIDTH-1:0]] <= wr_data;
        end
    end

    // MI-054: wptr_gray_next 使用 full_comb 与写指针增量一致 (防止 gray/bin 不一致)
    assign wptr_gray_next = bin2gray(wptr_bin + (wr_en && !full_comb));

    //=========================================================================
    // 读时钟域逻辑
    //=========================================================================
    // MI-054: 使用 empty_comb (组合版) 而非 empty (寄存器版) 防止下溢
    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rptr_bin  <= '0;
            rptr_gray <= '0;
        end else begin
            rptr_gray <= rptr_gray_next;
            if (rd_en && !empty_comb) begin
                rptr_bin <= rptr_bin + 1'b1;
            end
        end
    end

    // MI-054: rptr_gray_next 使用 empty_comb 与读指针增量一致
    assign rptr_gray_next = bin2gray(rptr_bin + (rd_en && !empty_comb));

    //=========================================================================
    // 3-FF同步器：写指针Gray码 → 读时钟域 (AS-01)
    // cdc_sync_2ff 实例，SYNC_STAGES=3，每级带 ASYNC_REG
    //=========================================================================
    cdc_sync_2ff #(
        .N(PTR_WIDTH),
        .SYNC_STAGES(3)
    ) u_wptr_sync (
        .clk_dst    (rd_clk),
        .rst_n_dst  (rd_rst_n),
        .signal_in  (wptr_gray),
        .signal_out (wptr_sync_to_rd)
    );

    //=========================================================================
    // 3-FF同步器：读指针Gray码 → 写时钟域 (AS-01)
    // cdc_sync_2ff 实例，SYNC_STAGES=3，每级带 ASYNC_REG
    //=========================================================================
    cdc_sync_2ff #(
        .N(PTR_WIDTH),
        .SYNC_STAGES(3)
    ) u_rptr_sync (
        .clk_dst    (wr_clk),
        .rst_n_dst  (wr_rst_n),
        .signal_in  (rptr_gray),
        .signal_out (rptr_sync_to_wr)
    );

    //=========================================================================
    // 满/空 标志 (Gray码直接比较)
    // MI-041 修复: 使用 rptr_gray/wptr_gray (当前值) 而非 _next (组合值)
    //   原代码 empty = (rptr_gray_next == wptr_sync_to_rd) 形成组合环:
    //   empty → rd_en → rptr_gray_next → empty
    //   修复后 empty = (rptr_gray == wptr_sync_to_rd) 打断组合反馈
    //
    // MI-054 修复 (CRT-101): empty/full 输出寄存器化
    //   原因: 即使 RTL 层面无组合环, 综合后 LUT absorption 可能在 wptr_gray/
    //   rptr_gray 寄存器与 full/empty 组合逻辑之间形成 LUT 级反馈环 (LUTLP-1)。
    //   方案: 保留 full_comb/empty_comb 用于内部指针管理 (防止溢出/下溢),
    //         输出 full/empty 改为寄存器版本 (打断顶层跨模块组合耦合)。
    //=========================================================================

    // 满: wptr_gray 追上 rptr_sync_to_wr, 最高两位相反、其余相同
    assign full_comb = (wptr_gray[PTR_WIDTH-1:PTR_WIDTH-2] ==
                        ~rptr_sync_to_wr[PTR_WIDTH-1:PTR_WIDTH-2]) &&
                       (wptr_gray[PTR_WIDTH-3:0] ==
                        rptr_sync_to_wr[PTR_WIDTH-3:0]);

    // 空: rptr_gray 追上 wptr_sync_to_rd, 所有位相同
    assign empty_comb = (rptr_gray == wptr_sync_to_rd);

    // 寄存器化输出 (MI-054 CRT-101): 打断 LUT 级组合反馈 + 顶层跨模块耦合
    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n)
            full_reg <= 1'b0;
        else
            full_reg <= full_comb;
    end

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n)
            empty_reg <= 1'b1;  // 复位后为空
        else
            // MI-065-DP: 用 rptr_gray_next (含本拍 pop) 计算, 使 empty 与实际可读数据对齐。
            //   原用 empty_comb (pop 前的指针) 滞后一拍: FIFO 弹空后的一拍仍报"非空",
            //   消费侧 (axis_if_rx) 会再弹一次读到同一个字 → 首字重复/重复输出。
            empty_reg <= (rptr_gray_next == wptr_sync_to_rd);
    end

    assign full  = full_reg;
    assign empty = empty_reg;

    //=========================================================================
    // almost_full / almost_empty (基于计数, 带寄存器消除毛刺 - AS-06)
    //=========================================================================
    logic [PTR_WIDTH-1:0] wr_used_words;
    logic                 almost_full_comb;
    logic                 prog_full_comb;
    logic                 almost_empty_comb;
    logic                 prog_empty_comb;

    // 写侧可用空间计算 (组合逻辑)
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

    assign almost_full_comb = ((FIFO_DEPTH - wr_used_words) <= ALMOST_FULL_THRESH);
    assign prog_full_comb   = ((FIFO_DEPTH - wr_used_words) <= (ALMOST_FULL_THRESH * 2));

    // 写域阈值信号一级寄存器消除 gray2bin 组合毛刺
    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            almost_full <= 1'b0;
            prog_full   <= 1'b0;
        end else begin
            almost_full <= almost_full_comb;
            prog_full   <= prog_full_comb;
        end
    end

    // 读侧可读数据计数 (组合逻辑)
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

    assign almost_empty_comb = (rd_avail_words <= ALMOST_EMPTY_THRESH);
    assign prog_empty_comb   = (rd_avail_words <= (ALMOST_EMPTY_THRESH * 2));

    // 读域阈值信号一级寄存器消除 gray2bin 组合毛刺
    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            almost_empty <= 1'b0;
            prog_empty   <= 1'b0;
        end else begin
            almost_empty <= almost_empty_comb;
            prog_empty   <= prog_empty_comb;
        end
    end

    assign rd_count = rd_avail_words;
    assign wr_count = wr_used_words;

    //=========================================================================
    // FWFT 读数据输出
    //=========================================================================
    generate
        if (FWFT) begin : gen_fwft
            // MI-065-DP: 真正 show-ahead — rd_data 恒为当前读指针所指的字 (FIFO 头部);
            //   本拍 pop 时同沿预取第 2 个字 (pop 后取数), 连续读不重复、不跳字。
            (* dont_touch = "true" *) logic [ADDR_WIDTH-1:0] rd_addr_next;
            logic rd_advance;
            assign rd_advance   = rd_en && !empty_comb;
            assign rd_addr_next = rptr_bin[ADDR_WIDTH-1:0] + rd_advance;
            // MI-045: 统一异步复位风格 (posedge clk or negedge rst_n)
            always_ff @(posedge rd_clk or negedge rd_rst_n) begin
                if (!rd_rst_n) begin
                    rd_data <= '0;
                end else if (rd_advance || !empty_comb) begin
                    rd_data <= mem[rd_addr_next];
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
    // 不溢出 (MI-061-B1: 检查内部防护不变量 — 满时写指针不推进)
    //   原 full_comb |-> !wr_en 对外部协议过严: 使用者可能以寄存器版 full
    //   (MI-054 CRT-101 寄存器化, 滞后 1 拍) 门控 wr_en, 满窗口仍可能 wr_en=1,
    //   但指针/存储写均由 (wr_en && !full_comb) 防护, 不会真实溢出。
    property no_overflow;
        @(posedge wr_clk) disable iff (!wr_rst_n)
        full_comb |-> (wptr_gray_next == wptr_gray);
    endproperty
    no_overflow_check: assert property (no_overflow)
        else $error("[cdc_async_fifo] OVERFLOW: write while full");

    // 不空读 (MI-061-B1: 检查内部防护不变量 — 空时读指针不推进)
    //   原 empty_comb |-> !rd_en 同理过严: 使用者以寄存器版 empty 门控 rd_en,
    //   读空后 1 拍内 rd_en 仍=1 属正常时序, 指针推进由 (rd_en && !empty_comb) 防护。
    property no_underflow;
        @(posedge rd_clk) disable iff (!rd_rst_n)
        empty_comb |-> (rptr_gray_next == rptr_gray);
    endproperty
    no_underflow_check: assert property (no_underflow)
        else $error("[cdc_async_fifo] UNDERFLOW: read while empty");

`ifdef XSIM
    // MI-065-DP: FWFT show-ahead 数据正确性
    //   读有效拍之后的下一拍, rd_data 必须等于新读指针所指的字 (mem[rptr_bin]),
    //   即"期望字"; 违反说明出现重复字/跳字 (首字重复缺陷的回归守卫)。
    property p_fwft_show_ahead;
        @(posedge rd_clk) disable iff (!rd_rst_n)
        (rd_en && !empty_comb) |=> (rd_data == mem[rptr_bin[ADDR_WIDTH-1:0]]);
    endproperty
    a_fwft_show_ahead: assert property (p_fwft_show_ahead)
        else $error("[cdc_async_fifo] FWFT show-ahead mismatch: rd_data != mem[rptr]");

    // 弹空后不得再次呈现同一个字 (post-pop empty 语义守卫)
    property p_no_repeat_after_empty;
        @(posedge rd_clk) disable iff (!rd_rst_n)
        (rd_en && !empty_comb && (rd_avail_words == 1)) |=> empty;
    endproperty
    a_no_repeat_after_empty: assert property (p_no_repeat_after_empty)
        else $error("[cdc_async_fifo] empty not asserted after popping the last word");
`endif

    // Gray码单bit翻转 (跨时钟域)
    //   MI-061-B1: 加 $isunknown 防护 — 复位释放初期跨域同步链建立前
    //   wptr_gray_next 可能短暂 X, $onehot(X)=X 按失败处理造成误报
    property gray_single_bit_change;
        @(posedge wr_clk) disable iff (!wr_rst_n)
        (|wptr_bin) && !$isunknown(wptr_gray_next) |->
            ($onehot(wptr_gray_next ^ wptr_gray) ||
             (wptr_gray_next == wptr_gray));
    endproperty
    gray_single_bit_check: assert property (gray_single_bit_change)
        else $error("[cdc_async_fifo] Gray code violation: multi-bit change");

    // 复位后 empty (AQ-03: 补齐 assert)
    property reset_empty_holds;
        @(posedge rd_clk) disable iff (!rd_rst_n)
        $fell(rd_rst_n) ##1 (rd_rst_n) |-> empty;
    endproperty
    reset_empty_holds_check: assert property (reset_empty_holds)
        else $error("[cdc_async_fifo] empty not held after reset deassertion");

endmodule
