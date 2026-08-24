`timescale 1ns / 1ps
// ============================================================================
// pcs_scrambler — 自同步加扰器 GREEN (WBS-3.4)
// G(x) = x^58 + x^39 + 1, IEEE 802.3 Clause 49.2.6
// 64-bit 并行预测加扰，同步头(bits[1:0])透传
// ============================================================================

module pcs_scrambler (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] block_i,
    input  wire        valid_i,
    input  wire        bypass_i,
    output reg  [65:0] block_o,
    output reg         valid_o
);

    localparam LFSR_WIDTH = 58;
    localparam SCRAMBLE_WIDTH = 64;

    reg [LFSR_WIDTH-1:0] lfsr;

    // ── 64-bit 并行加扰预测 ──
    logic [SCRAMBLE_WIDTH-1:0] scramble_bits;
    logic [LFSR_WIDTH-1:0]     lfsr_next;

    always_comb begin
        logic [LFSR_WIDTH-1:0] s;
        s = lfsr;
        for (int i = 0; i < SCRAMBLE_WIDTH; i++) begin
            scramble_bits[i] = s[57] ^ s[38];
            s = {s[56:0], block_i[2+i] ^ scramble_bits[i]};
        end
        lfsr_next = s;
    end

    // ── 输出 ──
    wire [SCRAMBLE_WIDTH-1:0] scrambled_payload = bypass_i ? block_i[65:2] : (block_i[65:2] ^ scramble_bits);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr    <= {LFSR_WIDTH{1'b0}};
            block_o <= 66'h0;
            valid_o <= 1'b0;
        end else begin
            if (valid_i && !bypass_i) begin
                lfsr <= lfsr_next;
            end
            if (valid_i) begin
                block_o <= {scrambled_payload, block_i[1:0]};
            end else begin
                block_o <= 66'h0;
            end
            valid_o <= valid_i;
        end
    end

endmodule

`ifdef XSIM
// ── SVA 断言与功能覆盖 (REFACTOR) ──
// MI-059-C / P2-006: SVA 模块定义在 endmodule 后, 非死代码 — 在 tb_pcs_scrambler.sv 中实例化。
// 设计决策: 仿真专用断言与 RTL 分离, 避免综合时引入额外逻辑 (XSIM 宏保护)。
module pcs_scrambler_sva (
    input wire clk, rst_n, bypass_i, valid_i, valid_o,
    input wire [65:0] block_i, block_o,
    input wire [57:0] lfsr
);
    // SC-01: bypass 模式输出等于输入 (延迟 1 拍，排除断言周期误报)
    property p_bypass_passthrough;
        @(posedge clk) bypass_i && valid_i |=> block_o == $past(block_i);
    endproperty
    a_bypass_passthrough: assert property(p_bypass_passthrough)
        else $error("[SVA-SC-01 FAIL] bypass mode: block_o != block_i");

    // SC-02: 非bypass模式同步头透传 (输出延迟1拍)
    property p_sh_preserved;
        @(posedge clk) !bypass_i && valid_i |=> block_o[1:0] == $past(block_i[1:0]);
    endproperty
    a_sh_preserved: assert property(p_sh_preserved)
        else $error("[SVA-SC-02 FAIL] sync header not preserved");

    // SC-03: valid 握手延迟 1 拍
    property p_valid_handshake;
        @(posedge clk) valid_i |=> valid_o;
    endproperty
    a_valid_handshake: assert property(p_valid_handshake)
        else $error("[SVA-SC-03 FAIL] valid handshake broken");

    // SC-04: bypass=1 时 LFSR 不更新
    property p_lfsr_frozen;
        @(posedge clk) bypass_i && valid_i |=> $stable(lfsr);
    endproperty
    a_lfsr_frozen: assert property(p_lfsr_frozen)
        else $error("[SVA-SC-04 FAIL] LFSR updated during bypass");

    // SC-05: 非 bypass 且 valid 时输出数据不同于输入 (仅当 LFSR 非零, 输出延迟1拍)
    property p_scramble_active;
        @(posedge clk) !bypass_i && valid_i && ($past(lfsr) != 58'h0) |=> block_o[65:2] != $past(block_i[65:2]);
    endproperty
    a_scramble_active: assert property(p_scramble_active)
        else $error("[SVA-SC-05 FAIL] scramble not active with non-zero LFSR");

    // ── Cover 功能点 ──
    c_bypass_active:   cover property(@(posedge clk) bypass_i);
    c_bypass_inactive: cover property(@(posedge clk) !bypass_i);
    c_lfsr_all_zero:   cover property(@(posedge clk) lfsr == 58'h0);
    c_lfsr_nonzero:    cover property(@(posedge clk) lfsr != 58'h0);
    c_valid_active:    cover property(@(posedge clk) valid_i);
    c_data_change:     cover property(@(posedge clk) valid_i && block_o != block_i);
    c_back_to_back:    cover property(@(posedge clk) valid_i ##1 valid_i);
endmodule
`endif
