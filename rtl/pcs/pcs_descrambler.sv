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

endmodule
