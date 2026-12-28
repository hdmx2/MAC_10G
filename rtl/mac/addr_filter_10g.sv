`timescale 1ns / 1ps
//=============================================================================
// addr_filter_10g.sv 鈥?MAC Address Filter (64-bit XGMII)
// WBS-2.4 | Phase 2 | TDD REFACTOR 鈥?SVA assertions + code polish
//
// Specification:
//   - Unicast/Multicast/Broadcast frame classification
//   - Promiscuous bypass mode
//   - MAC exact match against mac_addr_i
//   - 64-bit hash filter (dst_mac[5:0] indexes hash_table_i)
//   - Enable controls: unicast_en_i / multicast_en_i / broadcast_en_i
//   - addr_type_o: 2'b00=unicast, 2'b01=multicast, 2'b10=broadcast
//
// XGMII byte layout (first beat of frame):
//   data_i[ 7: 0] = lane 0 = dst_mac[47:40]  (first byte on wire, MSB)
//   data_i[15: 8] = lane 1 = dst_mac[39:32]
//   data_i[23:16] = lane 2 = dst_mac[31:24]
//   data_i[31:24] = lane 3 = dst_mac[23:16]
//   data_i[39:32] = lane 4 = dst_mac[15: 8]
//   data_i[47:40] = lane 5 = dst_mac[ 7: 0]  (sixth byte, LSB)
//
// Group bit (I/G): MAC[40] = data_i[0]
// Broadcast check:  data_i[47:0] == 48'hFFFF_FFFF_FFFF
// Hash index:        dst_mac[5:0] = data_i[45:40]
//
// Filter priority: broadcast > unicast/multicast > promiscuous bypass
//=============================================================================

module addr_filter_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        rx_enable_i,
    input  logic        data_valid_i,
    input  logic [63:0] data_i,
    input  logic [47:0] mac_addr_i,
    input  logic        promiscuous_i,
    input  logic [63:0] hash_table_i,
    input  logic        unicast_en_i,
    input  logic        multicast_en_i,
    input  logic        broadcast_en_i,
    output logic        pass_o,
    output logic        addr_hit_o,
    output logic [1:0]  addr_type_o    // 00=unicast, 01=multicast, 10=broadcast
);

    // 鈹€鈹€ Frame boundary detection 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
    // in_frame: asserted when we've seen data_valid_i and haven't seen it
    // deassert yet. first_beat: pulsed on the first data_valid_i cycle
    // after not being in a frame.

    logic in_frame;
    logic first_beat;
    // R3: data_valid_i 下降沿后再保持一拍 pass_o, 使帧尾空拍 (tlast=1,
    //   tkeep=0, 在 rx_engine ST_CHECK 拍输出) 仍能看到本帧过滤结论,
    //   避免 addr_pass 在帧边界提前清零导致 tlast 被门控吞掉。
    logic data_valid_d;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) data_valid_d <= 1'b0;
        else        data_valid_d <= data_valid_i;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_frame <= 1'b0;
        end else if (!rx_enable_i) begin
            in_frame <= 1'b0;
        end else if (data_valid_i && !in_frame) begin
            in_frame <= 1'b1;
        end else if (!data_valid_i) begin
            in_frame <= 1'b0;
        end
    end

    assign first_beat = rx_enable_i && data_valid_i && !in_frame;

    // 鈹€鈹€ Address classification (combinational from data_i[47:0]) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€

    logic        group_bit;
    logic        is_broadcast;
    logic [5:0]  hash_idx;
    logic        mac_match;
    logic        hash_hit;

    // Group bit: LSB of first byte = data_i[0] = MAC[40]
    assign group_bit = data_i[0];

    // Broadcast: all 48 bits of data_i[47:0] are 1
    assign is_broadcast = &data_i[47:0];

    // Hash index: low 6 bits of MAC = data_i[45:40]
    assign hash_idx = data_i[45:40];

    // Exact MAC match: byte-reversed comparison
    //   mac_addr_i[47:40] vs data_i[ 7: 0]
    //   mac_addr_i[39:32] vs data_i[15: 8]
    //   mac_addr_i[31:24] vs data_i[23:16]
    //   mac_addr_i[23:16] vs data_i[31:24]
    //   mac_addr_i[15: 8] vs data_i[39:32]
    //   mac_addr_i[ 7: 0] vs data_i[47:40]
    assign mac_match = (mac_addr_i[47:40] == data_i[7:0])   &&
                       (mac_addr_i[39:32] == data_i[15:8])  &&
                       (mac_addr_i[31:24] == data_i[23:16]) &&
                       (mac_addr_i[23:16] == data_i[31:24]) &&
                       (mac_addr_i[15:8]  == data_i[39:32]) &&
                       (mac_addr_i[7:0]   == data_i[47:40]);

    // Hash table lookup: hash_idx selects the bit
    assign hash_hit = hash_table_i[hash_idx];

    // 鈹€鈹€ Filter decision (registered on first_beat) 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pass_o      <= 1'b0;
            addr_hit_o  <= 1'b0;
            addr_type_o <= 2'b00;
        end else if (!rx_enable_i) begin
            // When rx is disabled, clear outputs
            pass_o      <= 1'b0;
            addr_hit_o  <= 1'b0;
            addr_type_o <= 2'b00;
        end else if (first_beat) begin
            // 鈹€鈹€ Priority-based filter decision 鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€鈹€
            // promiscuous bypass has highest priority:
            //   any frame passes, addr_type reflects actual type, no hit flag
            if (promiscuous_i) begin
                pass_o      <= 1'b1;
                addr_hit_o  <= 1'b0;
                if (is_broadcast)
                    addr_type_o <= 2'b10;
                else if (group_bit)
                    addr_type_o <= 2'b01;
                else
                    addr_type_o <= 2'b00;
            end
            // Broadcast: checked before unicast/multicast (all-ones is
            //   technically "multicast" by I/G bit, but treated specially)
            else if (is_broadcast && broadcast_en_i) begin
                pass_o      <= 1'b1;
                addr_hit_o  <= 1'b1;
                addr_type_o <= 2'b10;
            end
            // Unicast: group_bit=0, exact match required
            else if (!group_bit && unicast_en_i && mac_match) begin
                pass_o      <= 1'b1;
                addr_hit_o  <= 1'b1;
                addr_type_o <= 2'b00;
            end
            // Multicast: group_bit=1 (but not broadcast), hash match
            else if (group_bit && !is_broadcast && multicast_en_i && hash_hit) begin
                pass_o      <= 1'b1;
                addr_hit_o  <= 1'b1;
                addr_type_o <= 2'b01;
            end
            // No match: drop the frame
            else begin
                pass_o      <= 1'b0;
                addr_hit_o  <= 1'b0;
                addr_type_o <= 2'b00;
            end
        end else if (!data_valid_i && !data_valid_d) begin
            // End of frame (已保持一拍): clear outputs
            pass_o      <= 1'b0;
            addr_hit_o  <= 1'b0;
            addr_type_o <= 2'b00;
        end
        // else: data_valid_i && !first_beat 鈥?hold previous decision
    end

    // =====================================================================
    //  SVA Assertions
    // =====================================================================

    `ifdef XSIM
    // addr_type_o must never be 2'b11 (reserved encoding)
    assert_type_valid: assert property (@(posedge clk) disable iff (!rst_n)
        addr_type_o != 2'b11)
    else $error("[SVA] addr_type_o == 2'b11 (reserved) at %t", $time);

    // When pass_o is high and not in promiscuous mode, addr_hit_o must match
    assert_hit_pass_uni: assert property (@(posedge clk) disable iff (!rst_n)
        (pass_o && addr_hit_o && addr_type_o == 2'b00) |-> !promiscuous_i)
    else $error("[SVA] addr_hit_o set in promiscuous mode at %t", $time);

    // When rx_enable_i is low, pass_o and addr_hit_o must be low (1-cycle delay)
    assert_rx_disable: assert property (@(posedge clk) disable iff (!rst_n)
        !rx_enable_i |=> (!pass_o && !addr_hit_o))
    else $error("[SVA] pass_o/addr_hit_o asserted while rx_enable_i=0 at %t", $time);

    // first_beat must be a single-cycle pulse (no back-to-back without gap)
    assert_first_beat_pulse: assert property (@(posedge clk) disable iff (!rst_n)
        first_beat |=> !first_beat)
    else $error("[SVA] first_beat asserted for consecutive cycles at %t", $time);

    // Cover points for functional coverage
    cover_unicast_pass:   cover property (@(posedge clk) pass_o && addr_type_o == 2'b00);
    cover_multicast_pass: cover property (@(posedge clk) pass_o && addr_type_o == 2'b01);
    cover_broadcast_pass: cover property (@(posedge clk) pass_o && addr_type_o == 2'b10);
    cover_promiscuous:    cover property (@(posedge clk) pass_o && promiscuous_i);
    cover_frame_drop:     cover property (@(posedge clk) first_beat ##1 !pass_o);
    `endif

endmodule
