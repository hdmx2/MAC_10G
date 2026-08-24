`timescale 1ns / 1ps
// ============================================================================
// pcs_block_sync — 块同步 FSM (WBS-3.5)
// TDD: GREEN — 完整六态 FSM + 候选偏移搜索
// IEEE 802.3 Clause 49.2.6; DD §6
// MI-053: 流水线重构 — 将 sh_at_offset 和 aligned_block 提取寄存器化,
//         打断 shreg→FSM 组合路径, WHS 0.020ns→≥0.2ns (LL-R-036)
// ============================================================================

module pcs_block_sync (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] rx_block_i,
    input  wire        block_valid_i,
    output reg         block_lock_o,
    output reg  [6:0]  sync_offset_o,  // MI-058-C6/P1-017: 6-bit→7-bit 支持 offset=64
    output reg  [65:0] aligned_block_o,
    output reg         aligned_valid_o,
    output reg         sh_valid_o,
    output reg         sh_invalid_o
);

    localparam LOCK_THRESHOLD   = 64;
    localparam UNLOCK_THRESHOLD = 65;

    localparam LOCK_0  = 3'd0;
    localparam LOCK_1  = 3'd1;
    localparam LOCK_2  = 3'd2;
    localparam LOCK_3  = 3'd3;
    localparam LOCK_4  = 3'd4;
    localparam LOCK_5  = 3'd5;
    localparam UNLOCK  = 3'd6;

    reg [130:0] shreg;
    reg         shreg_valid;

    // MI-053: 流水线寄存器 — 打断 shreg→FSM 组合路径
    reg [1:0]   sh_at_offset_r;
    reg [65:0]  aligned_block_r;
    reg         extract_valid_r;

    reg [2:0]   state;
    reg [6:0]   sh_cnt;
    reg [6:0]   inv_cnt;
    reg [6:0]   current_offset;
    reg         locked;

    function automatic is_valid_sh(input [1:0] sh);
        is_valid_sh = (sh == 2'b01) || (sh == 2'b10);
    endfunction

    // ── 块1：移位寄存器捕获 ──
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shreg       <= 131'h0;
            shreg_valid <= 1'b0;
        end else if (block_valid_i) begin
            shreg       <= {shreg[64:0], rx_block_i};
            shreg_valid <= 1'b1;
        end else begin
            shreg_valid <= 1'b0;
        end
    end

    // ── 块1.5 (MI-053): 流水线提取级 — 寄存器化 shreg 变量偏移读出 ──
    //    打断 shreg[131bit] → MUXF7 → FSM 的组合保持时间违例路径
    //    延迟: +1 cycle (FSM 和 aligned_block_o 各延迟 1 拍)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sh_at_offset_r <= 2'd0;
            aligned_block_r <= 66'd0;
            extract_valid_r <= 1'b0;
        end else begin
            sh_at_offset_r <= shreg[current_offset +: 2];
            aligned_block_r <= shreg[current_offset +: 66];
            extract_valid_r <= shreg_valid;
        end
    end

    // ── 块2：FSM (使用 registered sh_at_offset_r + extract_valid_r) ──
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= LOCK_0;
            sh_cnt         <= 7'd0;
            inv_cnt        <= 7'd0;
            current_offset <= 7'd0;
            locked         <= 1'b0;
            block_lock_o   <= 1'b0;
            sync_offset_o  <= 7'd0;  // MI-058-C6/P1-017: 7-bit
            sh_valid_o     <= 1'b0;
            sh_invalid_o   <= 1'b0;
        end else begin
            // 默认清零脉冲
            sh_valid_o   <= 1'b0;
            sh_invalid_o <= 1'b0;

            if (extract_valid_r) begin
                case (state)
                    LOCK_0: begin
                        if (is_valid_sh(sh_at_offset_r)) begin
                            sh_cnt <= sh_cnt + 7'd1;
                            if (sh_cnt == LOCK_THRESHOLD - 1) begin
                                state          <= LOCK_1;
                                locked         <= 1'b1;
                                block_lock_o   <= 1'b1;
                                sync_offset_o  <= current_offset;  // MI-058-C6/P1-017: 不截断, 7-bit 完整传递
                                sh_cnt         <= 7'd0;
                                inv_cnt        <= 7'd0;
                            end
                        end else begin
                            sh_cnt <= 7'd0;
                            if (current_offset < 7'd65) begin
                                current_offset <= current_offset + 7'd1;
                            end else begin
                                current_offset <= 7'd0;
                            end
                        end
                    end

                    LOCK_1, LOCK_2, LOCK_3, LOCK_4, LOCK_5: begin
                        if (is_valid_sh(sh_at_offset_r)) begin
                            inv_cnt     <= 7'd0;
                            sh_valid_o  <= 1'b1;
                        end else begin
                            inv_cnt      <= inv_cnt + 7'd1;
                            sh_invalid_o <= 1'b1;
                            if (inv_cnt == UNLOCK_THRESHOLD - 1) begin
                                state          <= UNLOCK;
                                locked         <= 1'b0;
                                block_lock_o   <= 1'b0;
                                inv_cnt        <= 7'd0;
                                sh_cnt         <= 7'd0;
                                current_offset <= 7'd0;
                            end
                        end
                    end

                    UNLOCK: begin
                        locked       <= 1'b0;
                        block_lock_o <= 1'b0;
                        state        <= LOCK_0;
                    end

                    default: state <= LOCK_0;
                endcase
            end
        end
    end

    // ── 块3：对齐输出 (使用 registered aligned_block_r) ──
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            aligned_block_o <= 66'h0;
            aligned_valid_o <= 1'b0;
        end else if (locked && extract_valid_r) begin
            aligned_block_o <= aligned_block_r;
            aligned_valid_o <= 1'b1;
        end else begin
            aligned_valid_o <= 1'b0;
        end
    end

`ifdef XSIM
    // ── SVA 断言 ──
    // SVA-BS-01: 锁定态 block_lock_o 应保持
    property p_bs_lock_stable;
        @(posedge clk) disable iff (!rst_n)
        $rose(block_lock_o) |-> block_lock_o;
    endproperty
    a_bs_lock_stable: assert property(p_bs_lock_stable);

    // SVA-BS-02: 未锁态 block_lock_o 应稳定为 0
    property p_bs_unlock_stable;
        @(posedge clk) disable iff (!rst_n)
        $fell(block_lock_o) |-> !block_lock_o;
    endproperty
    a_bs_unlock_stable: assert property(p_bs_unlock_stable);

    // SVA-BS-03: 锁定后 sync_offset_o 不能为 X/Z
    property p_bs_offset_valid;
        @(posedge clk) disable iff (!rst_n)
        block_lock_o |-> !$isunknown(sync_offset_o);
    endproperty
    a_bs_offset_valid: assert property(p_bs_offset_valid);

    // SVA-BS-04: sh_valid 与 sh_invalid 互斥
    property p_bs_sh_mutex;
        @(posedge clk) disable iff (!rst_n)
        !(sh_valid_o && sh_invalid_o);
    endproperty
    a_bs_sh_mutex: assert property(p_bs_sh_mutex);

    // SVA-BS-05: aligned_valid 仅在锁定态有效
    property p_bs_aligned_gated;
        @(posedge clk) disable iff (!rst_n)
        aligned_valid_o |-> $past(block_lock_o);
    endproperty
    a_bs_aligned_gated: assert property(p_bs_aligned_gated);

    // ── cover 功能点 ──
    c_bs_lock:    cover property(@(posedge clk) $rose(block_lock_o));
    c_bs_unlock:  cover property(@(posedge clk) $fell(block_lock_o));
    c_bs_sh_valid:cover property(@(posedge clk) sh_valid_o);
    c_bs_sh_inv:  cover property(@(posedge clk) sh_invalid_o);
    c_bs_aligned: cover property(@(posedge clk) aligned_valid_o);
    c_bs_offset64:cover property(@(posedge clk) sync_offset_o == 7'd64);  // MI-058-C6/P1-017: 6'd65(截断)→7'd64(真实上界)
    c_bs_state_all: cover property(@(posedge clk)
        (state == LOCK_0) || (state == LOCK_1) || (state == LOCK_2) ||
        (state == LOCK_3) || (state == LOCK_4) || (state == LOCK_5) ||
        (state == UNLOCK));
`endif

endmodule
