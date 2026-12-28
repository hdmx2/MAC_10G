`timescale 1ns / 1ps
//=============================================================================
// crc32_gen_10g.sv 鈥?10G MAC TX CRC32 Generator (TDD REFACTOR: SVA+r)
// WBS-2.3 | Phase 2 | IEEE 802.3 CRC32 with 64-bit parallel input
//
// Architecture: 2-state FSM (IDLE 鈫?ACTIVE), frame-end detected by
//   data_valid_i falling edge. Single always_ff block to avoid XSim
//   cross-block NBA issues (per LL-008 experience).
//
// CRC algorithm: reflected CRC-32 (LSB-first) via mac_10g_pkg::crc64k()
//   poly=0xEDB88320 (CRC32_POLY), init=0xFFFFFFFF, data+FCS 残差=0xC704DD7B
//   (CRC32_MAGIC, 比较前经 crc32_reverse)。
//   第九批: 统一为包内实现约定 — fcs_o[7:0]=~crc[7:0] 为线上 lane0 (小端),
//     fcs_o = {~crc[31:24], ~crc[23:16], ~crc[15:8], ~crc[7:0]}
//     旧注释/旧实现为"大端补码"(lane0=~crc[31:24]), 与 tx_engine 的
//     fcs_val=~crc 小端输出相反, 已修正。
//   keep 感知: crc64k 仅处理 keep_i=1 的 lane (keep=8'hFF 时等价 crc64b)
//
// 用途: TX 方向 FCS 预计算/监视模块。当前由 mac_core_10g 例化 (u_crc32_gen),
//   但 fcs_o/fcs_valid_o 未被消费 (TX FCS 由 tx_engine ST_TAIL 内部自算),
//   顶层 mac_10g_top 未接入该模块; 保留用于统计/调试与后续独立 FCS 通路。
//
// SVA (REFACTOR):
//   - fcs_valid_o is one-shot (no back-to-back assertions without frame)
//   - No CRC spill-over between frames (crc_reg reset to INIT in IDLE)
//=============================================================================

module crc32_gen_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        data_valid_i,
    input  logic [63:0] data_i,
    input  logic [7:0]  keep_i,
    output logic [31:0] fcs_o,
    output logic        fcs_valid_o
);

    import mac_10g_pkg::*;

    typedef enum logic {IDLE = 1'b0, ACTIVE = 1'b1} state_t;
    state_t     state;
    logic [31:0] crc_reg;

    // MI-061-B3 / CRT-201: keep 感知 CRC (tkeep: 1=valid)
    //   旧实现将无效 lane 零填充后喂 crc64b — 0 字节污染 CRC;
    //   新实现 crc64k 仅处理 keep_i=1 的 lane, keep=8'hFF 时与 crc64b 等价

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= IDLE;
            crc_reg     <= CRC32_INIT;
            fcs_o       <= 32'h0;
            fcs_valid_o <= 1'b0;
        end else begin
            fcs_valid_o <= 1'b0;
            case (state)
                IDLE: begin
                    fcs_o <= 32'h0;
                    if (data_valid_i) begin
                        crc_reg <= crc64k(CRC32_INIT, data_i, keep_i);
                        state   <= ACTIVE;
                    end
                end
                ACTIVE: begin
                    if (data_valid_i) begin
                        crc_reg <= crc64k(crc_reg, data_i, keep_i);
                    end else begin
                        // 第九批: 与 mac_10g_pkg/tx_engine 统一为小端输出
                        //   fcs_o[7:0] = ~crc[7:0] = 线上 lane0 (LSB 先发)
                        fcs_o <= {~crc_reg[31:24], ~crc_reg[23:16],
                                  ~crc_reg[15:8],  ~crc_reg[7:0]};
                        fcs_valid_o <= 1'b1;
                        crc_reg <= CRC32_INIT;
                        state   <= IDLE;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end

    //=========================================================================
    // SVA 鈥?REFACTOR phase assertions
    //=========================================================================

    // fcs_valid_o must be a single-cycle pulse
    property p_fcs_valid_one_shot;
        @(posedge clk) disable iff (!rst_n)
        $rose(fcs_valid_o) |=> !fcs_valid_o;
    endproperty
    a_fcs_valid_one_shot: assert property(p_fcs_valid_one_shot)
        else $warning("[SVA] crc32_gen: fcs_valid_o not a one-shot pulse");

    // No frame data should be accepted when fcs_valid_o is active
    property p_no_data_during_fcs_out;
        @(posedge clk) disable iff (!rst_n)
        fcs_valid_o |-> !data_valid_i;
    endproperty
    a_no_data_during_fcs_out: assert property(p_no_data_during_fcs_out)
        else $warning("[SVA] crc32_gen: data_valid_i asserted during fcs_valid_o");

endmodule
