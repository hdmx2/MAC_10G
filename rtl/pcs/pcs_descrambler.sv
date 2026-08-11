`timescale 1ns / 1ps
// ============================================================================
// pcs_descrambler — 自同步解扰器 (WBS-3.3)
// G(x) = x^58 + x^39 + 1, IEEE 802.3 Clause 49.2.6
// 64-bit 并行自同步解扰，同步头(bits[1:0])透传
// ============================================================================

module pcs_descrambler (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [65:0] block_i,
    input  wire        valid_i,
    input  wire        bypass_i,
    output reg  [65:0] block_o,
    output reg         valid_o
);

    localparam LFSR_W = 58;
    localparam DESC_W = 64;

    reg [LFSR_W-1:0] lfsr;

    // ── 64-bit 并行解扰预测 ──
    logic [DESC_W-1:0] descramble_bits;
    logic [LFSR_W-1:0] lfsr_next;

    always_comb begin
        logic [LFSR_W-1:0] s;
        s = lfsr;
        for (int i = 0; i < DESC_W; i++) begin
            descramble_bits[i] = s[57] ^ s[38];
            s = {s[56:0], block_i[2+i]};
        end
        lfsr_next = s;
    end

    // ── 输出 ──
    wire [DESC_W-1:0] descrambled_payload = bypass_i ? block_i[65:2] : (block_i[65:2] ^ descramble_bits);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr    <= {LFSR_W{1'b0}};
            block_o <= 66'h0;
            valid_o <= 1'b0;
        end else begin
            if (valid_i && !bypass_i) begin
                lfsr <= lfsr_next;
            end
            if (valid_i) begin
                block_o <= {descrambled_payload, block_i[1:0]};
            end else begin
                block_o <= 66'h0;
            end
            valid_o <= valid_i;
        end
    end

`ifdef XSIM
    // ── SVA 断言 ──
    // DS-01: bypass 直通 — 输入透传到输出（1 拍延迟）
    property ds_bypass;
        @(posedge clk) disable iff (!rst_n)
        bypass_i && valid_i |=> block_o == $past(block_i,,, @(posedge clk));
    endproperty
    assert_ds_bypass: assert property (ds_bypass)
        else $error("[DS-01] bypass not pass-through: block_o=%h block_i=%h",
                     block_o, $past(block_i,,, @(posedge clk)));

    // DS-02: 同步头透传 — bit[1:0] 不被解扰
    property ds_sh_transparent;
        @(posedge clk) disable iff (!rst_n)
        valid_i |=> block_o[1:0] == $past(block_i[1:0],,, @(posedge clk));
    endproperty
    assert_ds_sh_transparent: assert property (ds_sh_transparent)
        else $error("[DS-02] sync header not transparent: sh_out=%b sh_in=%b",
                     block_o[1:0], $past(block_i[1:0],,, @(posedge clk)));

    // DS-03: valid 握手 — valid_o 跟随 valid_i（1 拍延迟）
    property ds_valid_handshake;
        @(posedge clk) disable iff (!rst_n)
        valid_i |=> valid_o;
    endproperty
    assert_ds_valid_handshake: assert property (ds_valid_handshake)
        else $error("[DS-03] valid handshake broken: valid_i=%b valid_o=%b",
                     $past(valid_i,,, @(posedge clk)), valid_o);

    // DS-04: valid=0 时输出清零
    property ds_valid_zero_output;
        @(posedge clk) disable iff (!rst_n)
        !valid_i |=> block_o == 66'h0;
    endproperty
    assert_ds_valid_zero_output: assert property (ds_valid_zero_output)
        else $error("[DS-04] output not zero when valid=0: block_o=%h", block_o);

    // DS-05: bypass 时 LFSR 冻结
    property ds_bypass_lfsr_frozen;
        @(posedge clk) disable iff (!rst_n)
        bypass_i && valid_i |=> lfsr == $past(lfsr,,, @(posedge clk));
    endproperty
    assert_ds_bypass_lfsr_frozen: assert property (ds_bypass_lfsr_frozen)
        else $error("[DS-05] LFSR updated during bypass: lfsr=%h prev=%h",
                     lfsr, $past(lfsr,,, @(posedge clk)));

    // ── Cover 覆盖率点 ──
    // XSim 2020.2 does not support cover property in simulation;
    // these serve as coverage intent documentation for synthesis tool.
    // cover_normal_descramble:  cover property (@(posedge clk) !bypass_i && valid_i && block_o != 66'h0);
    // cover_bypass_active:      cover property (@(posedge clk) bypass_i && valid_i);
    // cover_valid_idle:         cover property (@(posedge clk) !valid_i && !valid_o);
    // cover_sh_01:              cover property (@(posedge clk) valid_i && block_i[1:0] == 2'b01);
    // cover_sh_10:              cover property (@(posedge clk) valid_i && block_i[1:0] == 2'b10);
    // cover_lfsr_nonzero:       cover property (@(posedge clk) lfsr != {LFSR_W{1'b0}});
    // cover_lfsr_zero:          cover property (@(posedge clk) lfsr == {LFSR_W{1'b0}});
`endif

endmodule
