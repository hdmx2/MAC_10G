`timescale 1ns / 1ps
//=============================================================================
// vlan_tag_10g.sv 鈥?IEEE 802.1Q VLAN Tag Insert/Remove (64-bit XGMII)
// WBS-2.5 | Phase 2 | TDD GREEN
//
// XGMII: data_i[7:0]=first byte on wire, data_i[63:56]=last byte on wire
//
// INSERT mode: VLAN tag (4B) inserted after SRC MAC (byte 12)
//   Beat 0 (bytes 0-7):    pass through
//   Beat 1 (bytes 8-15):   output {VLAN, SRC[31:0]}, hold={PL[1:0],ET[1:0]}
//   Beat N (shifted):      output {hold, input[31:0]}, hold=input[63:32]
//   Tail: flush remaining hold bytes after EOF
//
// REMOVE mode: detect TPID=0x8100 at byte 12, skip 4 bytes
//   Beat 1: output SRC[31:0] + borrow from next beat
//   Beat 2: fill 4-byte gap with held bytes
//=============================================================================

module vlan_tag_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        data_valid_i,
    input  logic [63:0] data_i,
    input  logic [7:0]  keep_i,
    input  logic [1:0]  vlan_mode_i,
    input  logic [15:0] vlan_tag_i,
    output logic        data_valid_o,
    output logic [63:0] data_o,
    output logic [7:0]  keep_o
);

    //===================================================
    // VLAN tag word (for insert): {TCI[7:0], TCI[15:8], 0x00, 0x81}
    // placed at data_o[63:32] of insert beat
    //===================================================
    logic [31:0] vlan_word;
    assign vlan_word = {vlan_tag_i[7:0], vlan_tag_i[15:8], 8'h00, 8'h81};

    //===================================================
    // popcount helper
    //===================================================
    function automatic int popcnt(input logic [7:0] v);
        int c = 0;
        for (int i = 0; i < 8; i++) if (v[i]) c++;
        return c;
    endfunction

    //===================================================
    // Byte counter (monitor input side)
    //===================================================
    logic [13:0] byte_cnt;
    logic        in_frame;

    // XGMII keep (control): 0x00=data, 0xFF=idle, 0x01=preamble
    // Use ~keep_i as "byte valid" mask for popcnt
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            byte_cnt <= 14'h0;
            in_frame <= 1'b0;
        end else begin
            if (data_valid_i && keep_i != 8'hFF) begin
                byte_cnt <= in_frame
                    ? byte_cnt + {10'h0, 4'(popcnt(~keep_i))}
                    : {10'h0, 4'(popcnt(~keep_i))};
                in_frame <= 1'b1;
            end else begin
                in_frame <= 1'b0;
                byte_cnt <= 14'h0;
            end
        end
    end

    //===================================================
    // Phase determination
    //===================================================
    // insert_ph: 0=header (pass through), 1=transition beat, 2=shifting
    // remove_ph: 0=before detect, 1=detect beat (skip), 2=gap-fill beat
    logic [1:0] insert_ph;   // 0:header, 1:transition, 2:shifting
    logic [1:0] remove_ph;   // 0:before, 1:skip, 2:gap-fill

    // MI-061-B6 / CRT-201: 相位边界修正 — 原 hdr/pre 条件 byte_cnt < 12 与
    //   trans/det 条件 byte_cnt == 8 重叠, 组合逻辑 hdr 优先使 trans/det 永不
    //   激活 → VLAN 插入/移除数据通路失效 (输出=直通)
    //   正确相位 (按当拍 byte_cnt): 0=首拍(0-7B), 8=转换拍(插入/检测), >=16=移位拍
    wire insert_hdr   = (vlan_mode_i == 2'b01) && byte_cnt < 8;
    wire insert_trans = (vlan_mode_i == 2'b01) && byte_cnt == 8 && data_valid_i && keep_i != 8'hFF;
    wire insert_shift = (vlan_mode_i == 2'b01) && byte_cnt >= 16;

    wire remove_pre   = (vlan_mode_i == 2'b10) && byte_cnt < 8;
    wire remove_det   = (vlan_mode_i == 2'b10) && byte_cnt == 8
                        && data_valid_i && !keep_i[4] && !keep_i[5]
                        && data_i[39:32] == 8'h81 && data_i[47:40] == 8'h00;
    wire remove_post  = (vlan_mode_i == 2'b10) && byte_cnt >= 16;

    //===================================================
    // Hold register (32-bit) + valid (4-bit)
    //===================================================
    logic [31:0] hold;
    logic [3:0]  hold_val;     // per-byte valid in hold
    logic        hold_flush;   // need to flush hold at EOF

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hold       <= 32'h0;
            hold_val   <= 4'h0;
            hold_flush <= 1'b0;
            insert_ph  <= 2'd0;
            remove_ph  <= 2'd0;
        end else begin
            // --- Phase tracking ---
            if (!data_valid_i || keep_i == 8'hFF) begin
                insert_ph  <= 2'd0;
                remove_ph  <= 2'd0;
            end else begin
                if (insert_hdr)
                    insert_ph <= 2'd0;
                else if (insert_trans) begin
                    insert_ph <= 2'd1;
                    // Capture displaced bytes from this beat
                    // bytes 12-15 = data_i[63:32]
                    // MI-061-B6 / CRT-201: hold_val 与 keep 同为控制语义 (0=数据)
                    //   直接传递 keep_i[7:4], 无效判断 = != 4'hF (任一 bit=0 即有数据)
                    hold[31:0] <= data_i[63:32];
                    hold_val   <= keep_i[7:4];
                    hold_flush <= (keep_i[7:4] != 4'hF);
                end
                else if (insert_shift && insert_ph != 2'd0) begin
                    insert_ph <= 2'd2;
                    // Shifting: hold = this beat's upper 4 bytes
                    hold[31:0] <= data_i[63:32];
                    // MI-061-B6 / CRT-201: 控制语义, 任一 bit=0 即有有效字节
                    hold_val   <= keep_i[7:4];
                    hold_flush <= (keep_i[7:4] != 4'hF);
                end

                if (remove_pre)
                    remove_ph <= 2'd0;
                else if (remove_det) begin
                    remove_ph <= 2'd1;
                    // Borrow: save bytes from next beat for gap filling
                end
                else if (remove_ph == 2'd1)
                    remove_ph <= 2'd2;
                else if (remove_post && remove_ph != 2'd0)
                    remove_ph <= 2'd0;
            end

            // EOF: clear hold_flush when hold was drained
            if (!data_valid_i || keep_i == 8'hFF) begin
                if (hold_flush && !data_valid_o)
                    hold_flush <= 1'b0;
            end
        end
    end

    //===================================================
    // Combinatorial output logic
    //===================================================
    logic        out_valid;
    logic [63:0] out_data;
    logic [7:0]  out_keep;

    always_comb begin
        out_valid = 1'b0;
        out_data  = 64'h0;
        out_keep  = 8'h0;

        if (!data_valid_i || keep_i == 8'hFF) begin
            // EOF / idle: flush hold buffer
            if (hold_flush && (insert_ph >= 2'd1)) begin
                out_valid = 1'b1;
                out_data[31:0]  = hold[31:0];
                out_keep[3:0]   = hold_val;
                out_data[63:32] = 32'h0;
                // MI-061-B6 / CRT-201: 控制语义 — 上半拍无效 = 控制 (4'hF)
                //   原 4'h0 (0=数据) 使 4 个虚假零字节被当作数据输出
                out_keep[7:4]   = 4'hF;
            end
        end
        else begin
            case (vlan_mode_i)
                2'b00: begin  // Pass-through
                    out_valid = 1'b1;
                    out_data  = data_i;
                    out_keep  = keep_i;
                end

                2'b01: begin  // Insert
                    if (insert_hdr) begin
                        // Header: pass through (bytes 0-11)
                        out_valid = 1'b1;
                        out_data  = data_i;
                        out_keep  = keep_i;
                    end
                    else if (insert_trans) begin
                        // Transition beat: {VLAN, SRC[3:0]}
                        out_valid = 1'b1;
                        out_data[31:0]  = data_i[31:0];    // SRC bytes 8-11
                        out_data[63:32] = vlan_word;        // VLAN tag
                        out_keep[3:0]   = keep_i[3:0];
                        // MI-061-B6 / CRT-201: 控制语义 — VLAN 4 字节为数据 (4'h0)
                        //   原 4'hF (1=有效, tkeep 语义) 使 VLAN 标签字节被丢弃
                        out_keep[7:4]   = 4'h0;
                    end
                    else if (insert_shift) begin
                        // Shifted output: {hold, data_i[31:0]}
                        out_valid = 1'b1;
                        out_data[31:0]  = hold;
                        out_data[63:32] = data_i[31:0];
                        out_keep[3:0]   = hold_val;
                        out_keep[7:4]   = keep_i[3:0];
                    end
                end

                2'b10: begin  // Remove
                    if (remove_det) begin
                        // VLAN detected at byte 12: skip bytes 12-15
                        // MI-061-B6 / CRT-201: 4B 移除在 8B beat 上由本拍仅输出
                        //   低 4 字节 (bytes 8-11) 吸收, 后续拍直通即可 —
                        //   原 gap-fill 半拍交换逻辑导致输出字节流错位
                        out_valid = 1'b1;
                        out_data[31:0]  = data_i[31:0];    // SRC bytes 8-11
                        out_data[63:32] = 32'h0;            // skipped VLAN bytes
                        out_keep[3:0]   = keep_i[3:0];
                        // MI-061-B6 / CRT-201: 控制语义 — 被移除字节 = 控制 (4'hF)
                        out_keep[7:4]   = 4'hF;
                    end
                    else begin
                        // Normal: pass through (含 det 后续拍, 无需移位)
                        out_valid = 1'b1;
                        out_data  = data_i;
                        out_keep  = keep_i;
                    end
                end

                default: begin
                    out_valid = 1'b1;
                    out_data  = data_i;
                    out_keep  = keep_i;
                end
            endcase
        end
    end

    //===================================================
    // Registered output
    //===================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_valid_o <= 1'b0;
            data_o       <= 64'h0;
            keep_o       <= 8'h0;
        end else begin
            data_valid_o <= out_valid;
            data_o       <= out_data;
            keep_o       <= out_keep;
        end
    end

endmodule
