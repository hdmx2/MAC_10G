`timescale 1ns / 1ps
// pcs_rx_elastic_buffer.sv — GREEN: dual-clock elastic FIFO (WBS-5-A.3, DD §8)
// MI-065-DP (本批): 去掉 drain_toggle 半速排水, 改为标准弹性缓冲语义
//   - rd_ptr 每个有效读拍推进 1 次, rd_valid_o 与指针推进一一对应 (不重复/不跳字)
//   - ±100ppm 时钟差只在 xgmii_clk 读侧对 IDLE 列做插入/删除:
//       插入: 读侧水位为 0 (写侧供数不足) → 输出一个 IDLE 列, 指针不动, 不丢数据
//       删除: 读侧水位 >= OVERFLOW_THRESHOLD 且队头是 IDLE 列 → 丢弃该列, 指针推进 1
//   - 只对 IDLE 列做补偿, 数据列一律按序输出
//   - overflow_o / underflow_o 上报保留 (真实水位事件, 不参与补偿决策)
// P1-03 (本批): 写指针跨域改为格雷码 (wr_ptr_gray → 3-FF → 读域 gray2bin),
//   并修正回绕水位算法 (模 2^PT_W 差); 插/删 IDLE 判据与水位上报逻辑不变。

import mac_10g_pkg::*;

module pcs_rx_elastic_buffer #(
    parameter FIFO_DEPTH            = 32,
    parameter HALF_FULL_THRESHOLD   = 16,
    parameter OVERFLOW_THRESHOLD    = 30,
    parameter UNDERFLOW_THRESHOLD   = 2
) (
    input  logic        wr_clk,
    input  logic        rd_clk,
    input  logic        rst_n,       // 写侧复位 (pcs_clk 域)
    input  logic        rd_rst_n,    // MI-065-CR: 读侧复位 (xgmii_clk 域), 不再跨域借用 pcs 复位
    input  logic [73:0] wr_data_i,
    input  logic        wr_valid_i,
    output logic [73:0] rd_data_o,
    output logic        rd_valid_o,
    output logic        half_full_o,
    output logic        overflow_o,
    output logic        underflow_o,
    output logic [5:0]  fifo_level_o
);

    localparam ADDR_W = $clog2(FIFO_DEPTH);
    localparam PT_W   = ADDR_W + 1;

    (* ram_style = "block" *) logic [73:0] fifo_mem [0:FIFO_DEPTH-1];

    logic [PT_W-1:0] wr_ptr_bin;
    logic [PT_W-1:0] wr_ptr_gray;   // P1-03: wr_clk 域, 与 wr_ptr_bin 同拍更新
    logic [PT_W-1:0] rd_ptr_bin;

    // P1-03: 跨域只搬格雷码 (每拍仅 1 bit 变化), 读域再还原成二进制。
    //   原实现把 wr_ptr_bin 多位二进制直接进 3-FF 同步链: 指针多次跳变时
    //   同步器可能采到不同位的混合值, 水位瞬时错值 → 误插/误删 IDLE。
    function automatic logic [PT_W-1:0] bin2gray(input logic [PT_W-1:0] b);
        bin2gray = (b >> 1) ^ b;
    endfunction

    function automatic logic [PT_W-1:0] gray2bin(input logic [PT_W-1:0] g);
        logic [PT_W-1:0] b;
        b[PT_W-1] = g[PT_W-1];
        for (int i = PT_W - 2; i >= 0; i--)
            b[i] = b[i+1] ^ g[i];
        gray2bin = b;
    endfunction

    // MI-054 (CRT-102) / P1-03: 3-FF 格雷码同步链 ASYNC_REG 标注
    //   wr_ptr_gray (wr_clk 域) → wr_gray_s1/s2/s3 → gray2bin → wr_ptr_synced (rd_clk 域)
    //   ASYNC_REG 防止综合器将同步链寄存器与源域逻辑合并 (GJB 7400 CDC 要求)
    (* ASYNC_REG = "TRUE" *) logic [PT_W-1:0] wr_gray_s1;
    (* ASYNC_REG = "TRUE" *) logic [PT_W-1:0] wr_gray_s2;
    (* ASYNC_REG = "TRUE" *) logic [PT_W-1:0] wr_gray_s3;
    logic [PT_W-1:0] wr_ptr_synced;   // 读域二进制写指针
    logic [7:0] settle_cnt;

    // ---- Write domain ----
    always_ff @(posedge wr_clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr_bin  <= '0;
            wr_ptr_gray <= '0;
        end else begin
            if (wr_valid_i) begin
                fifo_mem[wr_ptr_bin[ADDR_W-1:0]] <= wr_data_i;
                wr_ptr_bin  <= wr_ptr_bin + 1'b1;
                wr_ptr_gray <= bin2gray(wr_ptr_bin + 1'b1);
            end
        end
    end

    // ---- CDC sync (3-FF 格雷码同步 + 读域格雷→二进制) ----
    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_gray_s1    <= '0;
            wr_gray_s2    <= '0;
            wr_gray_s3    <= '0;
            wr_ptr_synced <= '0;
            settle_cnt    <= 8'd0;
        end else begin
            wr_gray_s1    <= wr_ptr_gray;
            wr_gray_s2    <= wr_gray_s1;
            wr_gray_s3    <= wr_gray_s2;
            wr_ptr_synced <= gray2bin(wr_gray_s3);
            if (settle_cnt < 8'd255)
                settle_cnt <= settle_cnt + 8'd1;
        end
    end

    // ---- Read domain ----
    // P1-03: 指针同为 PT_W 位模 2^PT_W 计数, 占用直接取模差 (原实现回绕分支加
    //   FIFO_DEPTH+1 而非 2^PT_W, 指针回绕后水位偏小, 插/删 IDLE 判据失效)。
    wire [PT_W-1:0] rd_level_wire;
    assign rd_level_wire = wr_ptr_synced - rd_ptr_bin;

    // 复位后同步链/存储建立期间的屏蔽窗口 (原 drain 延迟的替代, 只影响启动)
    localparam int SETTLE_CYCLES = 20;
    wire startup_done = (settle_cnt > SETTLE_CYCLES[7:0]);

    // XGMII IDLE 列 (8 字节全是 /I/, 无控制字符)
    localparam logic [73:0] EB_IDLE_ENTRY = {2'b00, XGMII_TXC_IDLE, 64'h0707070707070707};

    // 队头预取寄存器: 恒等于 fifo_mem[rd_ptr_bin] (插入 IDLE 的拍不推进指针, 保持不变)
    logic [73:0] head_r;

    wire head_is_idle = (head_r[71:64] == XGMII_TXC_IDLE);

    // 删除 IDLE 列: 读侧比写侧慢 (水位偏高) 且队头是 IDLE → 丢该列, 指针推进
    wire del_idle = startup_done && (rd_level_wire >= OVERFLOW_THRESHOLD) && head_is_idle;
    // 插入 IDLE 列: 读侧比写侧快 (水位为 0) → 输出 IDLE, 指针不动, 数据不丢
    wire ins_idle = startup_done && (rd_level_wire == 0);

    logic ins_idle_d;   // ins_idle 打一拍, 供 SVA 对齐 rd_valid_o

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_ptr_bin <= '0;
            head_r     <= 74'd0;
            rd_data_o  <= 74'd0;
            rd_valid_o <= 1'b0;
            ins_idle_d <= 1'b0;
        end else begin
            rd_valid_o <= 1'b0;
            ins_idle_d <= ins_idle;

            if (!startup_done) begin
                // 启动窗口: 只预取队头, 不输出
                head_r <= fifo_mem[rd_ptr_bin[ADDR_W-1:0]];
            end else if (del_idle) begin
                // 删除 IDLE 列: 不输出, 指针推进, 同沿预取下一列
                rd_ptr_bin <= rd_ptr_bin + 1'b1;
                head_r     <= fifo_mem[rd_ptr_bin[ADDR_W-1:0] + 1'b1];
            end else if (ins_idle) begin
                // 插入 IDLE 列: 指针不动, head_r 保持
                rd_valid_o <= 1'b1;
                rd_data_o  <= EB_IDLE_ENTRY;
            end else begin
                // 正常读拍: 输出队头并推进指针, 同沿预取下一列
                rd_valid_o <= 1'b1;
                rd_data_o  <= head_r;
                rd_ptr_bin <= rd_ptr_bin + 1'b1;
                head_r     <= fifo_mem[rd_ptr_bin[ADDR_W-1:0] + 1'b1];
            end
        end
    end

    assign half_full_o = (rd_level_wire >= HALF_FULL_THRESHOLD);
    assign underflow_o = startup_done && (rd_level_wire < UNDERFLOW_THRESHOLD);
    assign overflow_o  = startup_done && (rd_level_wire > OVERFLOW_THRESHOLD);
    assign fifo_level_o = rd_level_wire[5:0];

`ifdef XSIM
    // SVA-EB-01: overflow_o and underflow_o are mutually exclusive
    property p_overflow_underflow_mutex;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        !(overflow_o && underflow_o);
    endproperty
    a_overflow_underflow_mutex: assert property(p_overflow_underflow_mutex)
        else $error("SVA-EB-01 FAIL: overflow_o and underflow_o asserted simultaneously");

    // SVA-EB-02: rd_valid_o 与读指针推进一致
    //   正常读拍: 指针 +1; 插入 IDLE 拍: 指针不变 (不重复/不跳字)
    property p_valid_ptr_consistent;
        @(posedge rd_clk) disable iff(!rd_rst_n)
        rd_valid_o |-> (ins_idle_d ? (rd_ptr_bin == $past(rd_ptr_bin))
                                   : (rd_ptr_bin == $past(rd_ptr_bin) + 1'b1));
    endproperty
    a_valid_ptr_consistent: assert property(p_valid_ptr_consistent)
        else $error("SVA-EB-02 FAIL: rd_valid_o 与 rd_ptr 推进不一致");

    // COVER: overflow detected
    cover_overflow: cover property(@(posedge rd_clk) disable iff(!rd_rst_n)
        overflow_o);

    // COVER: 读侧插入 IDLE (时钟差补偿生效)
    cover_idle_insert: cover property(@(posedge rd_clk) disable iff(!rd_rst_n)
        ins_idle);
`endif

endmodule
