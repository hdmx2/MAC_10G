//=============================================================================
// vlan_tag_10g.sv — IEEE 802.1Q VLAN Tag Insert/Remove/Pass-through
// WBS-2.5 | Phase 2 | TDD GREEN
//
// vlan_mode_i: 2'b00=pass-through, 2'b01=insert, 2'b10=remove
// Insert: inserts 4B {0x81,0x00,TCI[15:8],TCI[7:0]} after src MAC (byte 12)
// Remove: detects 0x8100 at byte 12-13, removes 4B VLAN tag
// Pass-through: registered 1-cycle delay
//=============================================================================

`timescale 1ns / 1ps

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

    localparam [1:0] MODE_PASS   = 2'b00;
    localparam [1:0] MODE_INSERT = 2'b01;
    localparam [1:0] MODE_REMOVE = 2'b10;

    //=========================================================================
    // Pipeline registers
    //=========================================================================
    logic        p_valid;
    logic [63:0] p_data;
    logic [7:0]  p_keep;
    logic [1:0]  p_mode;
    logic [15:0] p_tag;

    // Frame tracking
    logic        in_frame;
    logic [13:0] byte_cnt;

    // INSERT mode
    logic        ins_do_tag;       // current beat should output tag
    logic        ins_shift;        // shift mode active
    logic [31:0] ins_hold_s1;      // saved low-32, 1-cycle delay (for S2)
    logic [31:0] ins_hold_s0;      // immediate save from data_i (this cycle)
    logic        ins_extra;        // pending extra beat after frame end
    logic [31:0] ins_extra_data;
    logic [3:0]  ins_extra_keep;

    // REMOVE mode
    logic        rem_detect;    // TPID 0x8100 detected in this beat
    logic        rem_gap;       // suppress this output beat
    logic        rem_merge;     // first merge beat (output {save,cur_high})
    logic [31:0] rem_save;      // saved high-32 from tag beat
    logic        rem_shift;     // shift mode active
    logic [31:0] rem_hold_s0;   // immediate save from data_i (S1)
    logic [31:0] rem_hold_s1;   // 1-cycle delayed hold (S2 reads this)
    logic        rem_extra;     // pending extra beat after frame end (like ins_extra)

    //=========================================================================
    // Stage 1: capture input and track frame
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            p_valid    <= 1'b0;
            p_data     <= 64'h0;
            p_keep     <= 8'h0;
            p_mode     <= MODE_PASS;
            p_tag      <= 16'h0;
            in_frame   <= 1'b0;
            byte_cnt   <= 14'h0;
            ins_do_tag <= 1'b0;
            ins_shift  <= 1'b0;
            ins_hold_s1 <= 32'h0;
            ins_hold_s0 <= 32'h0;
            ins_extra  <= 1'b0;
            ins_extra_data <= 32'h0;
            ins_extra_keep <= 4'h0;
            rem_detect <= 1'b0;
            rem_gap    <= 1'b0;
            rem_merge  <= 1'b0;
            rem_save   <= 32'h0;
            rem_shift  <= 1'b0;
            rem_hold_s0 <= 32'h0;
            rem_hold_s1 <= 32'h0;
            rem_extra  <= 1'b0;
        end else begin
            // Register inputs
            p_valid <= data_valid_i;
            p_data  <= data_i;
            p_keep  <= keep_i;
            p_mode  <= vlan_mode_i;
            p_tag   <= vlan_tag_i;

            // Defaults
            ins_do_tag <= 1'b0;
            rem_detect <= 1'b0;
            rem_gap     <= 1'b0;
            rem_merge   <= 1'b0;

            //-------------------------------------------------------------------------
            // SOF detection + Byte counting
            //-------------------------------------------------------------------------
            if (data_valid_i) begin
                int bb;
                bb = 0;
                for (int k = 0; k < 8; k++) if (keep_i[k]) bb++;

                if (!p_valid) begin
                    // SOF: start a new frame
                    in_frame  <= 1'b1;
                    byte_cnt  <= bb;
                    ins_shift <= 1'b0;
                    rem_shift <= 1'b0;
                end else begin
                    byte_cnt <= byte_cnt + bb;
                end
            end

            // End-of-frame: clear in_frame and byte_cnt when data_valid_i drops
            if (!data_valid_i && in_frame) begin
                in_frame <= 1'b0;
                byte_cnt <= 14'h0;
            end

            //-------------------------------------------------------------------------
            // INSERT logic
            //   ins_hold_s0: saved low-32 THIS cycle (for next cycle's S2 output)
            //   ins_hold_s1: delayed one cycle — what S2 actually reads
            //-------------------------------------------------------------------------
            // Pipeline: ins_hold_s1 <= ins_hold_s0, rem_hold_s1 <= rem_hold_s0
            ins_hold_s1 <= ins_hold_s0;
            rem_hold_s1 <= rem_hold_s0;

            if (in_frame && data_valid_i && vlan_mode_i == MODE_INSERT && p_mode == MODE_INSERT) begin
                int bb;
                bb = 0;
                for (int k = 0; k < 8; k++) if (keep_i[k]) bb++;

                if (byte_cnt < 14'd12 && (byte_cnt + bb) >= 14'd12) begin
                    // Tag beat: save low-32, set flags
                    ins_do_tag   <= 1'b1;
                    ins_hold_s0  <= data_i[31:0];
                    ins_shift    <= 1'b1;
                end else if (ins_shift) begin
                    // Shift beats: save low-32 for next cycle's shift
                    ins_do_tag   <= 1'b0;
                    ins_hold_s0  <= data_i[31:0];
                end
            end

            //-------------------------------------------------------------------------
            // Frame end — clears shift/merge flags, then handles INSERT extra beat
            //-------------------------------------------------------------------------
            if (in_frame && !data_valid_i) begin
                in_frame   <= 1'b0;
                ins_shift  <= 1'b0;
                ins_extra  <= 1'b0;
                rem_shift  <= 1'b0;
                rem_gap    <= 1'b0;
                rem_merge  <= 1'b0;
                rem_detect <= 1'b0;
                rem_extra  <= 1'b0;
            end

            // INSERT extra beat: must come AFTER frame-end to override ins_extra
            if (in_frame && !data_valid_i && vlan_mode_i == MODE_INSERT && ins_shift) begin
                $display("DEBUG EXTRA: setting ins_extra=1 at time %0t, ins_hold_s0=%08X", $time, ins_hold_s0);
                ins_extra      <= 1'b1;
                ins_extra_data <= ins_hold_s0;
                ins_extra_keep <= p_keep[3:0];
            end

            // REMOVE extra beat: needed only when (byte_cnt-4) mod 8 == 4
            // 64B -> 60B: 60%8=4 needs extra. 68B -> 64B: 64%8=0 no extra.
            if (in_frame && !data_valid_i && vlan_mode_i == MODE_REMOVE && rem_shift && (byte_cnt % 8 == 0)) begin
                rem_extra <= 1'b1;
            end

            if (in_frame && data_valid_i && vlan_mode_i == MODE_REMOVE && !rem_shift) begin
                int bb, pos12;
                bb = 0;
                for (int k = 0; k < 8; k++) if (keep_i[k]) bb++;
                if (byte_cnt <= 14'd12 && (byte_cnt + bb) > 14'd12) begin
                    pos12 = 14'd12 - byte_cnt;
                    if (data_i[((7-pos12)*8) +: 8] == 8'h81 &&
                        data_i[((6-pos12)*8) +: 8] == 8'h00) begin
                        rem_detect <= 1'b1;
                        rem_save   <= data_i[63:32];
                        rem_gap    <= 1'b1;
                        rem_shift  <= 1'b1;
                    end
                end
            end else if (in_frame && data_valid_i && vlan_mode_i == MODE_REMOVE && rem_shift) begin
                // After gap: first valid beat is merge, subsequent are shift
                if (rem_gap) begin
                    // This is the first post-gap beat: merge and clear gap
                    rem_merge   <= 1'b1;
                    rem_hold_s0 <= data_i[31:0];
                    rem_gap     <= 1'b0;
                end else begin
                    // Subsequent shift beats
                    rem_hold_s0 <= data_i[31:0];
                    rem_merge   <= 1'b0;
                end
            end

            // CRITICAL: if mode changes mid-frame, revert to pass-through
            if (in_frame && data_valid_i && vlan_mode_i != p_mode) begin
                ins_shift <= 1'b0;
                rem_shift <= 1'b0;
            end
        end
    end

    //=========================================================================
    // Stage 2: Registered output
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_valid_o <= 1'b0;
            data_o       <= 64'h0;
            keep_o       <= 8'h0;
        end else begin
            // Priority 1: Extra beat (insert shift leftover after frame end)
            if (ins_extra) begin
                $display("DEBUG S2_EXTRA: time %0t data=%08X keep=%04b%04b", $time, ins_extra_data, ins_extra_keep, 4'h0);
                data_valid_o <= 1'b1;
                data_o       <= {ins_extra_data, 32'h0};
                keep_o       <= {ins_extra_keep, 4'h0};
                ins_extra    <= 1'b0;
            end
            // Priority 1b: REMOVE extra beat
            else if (rem_extra) begin
                data_valid_o <= 1'b1;
                data_o       <= {rem_hold_s1, 32'h0};
                keep_o       <= 8'hF0;
                rem_extra    <= 1'b0;
            end
            // Priority 2: Normal pipeline data
            else if (p_valid) begin
                case (p_mode)
                    MODE_PASS: begin
                        data_valid_o <= 1'b1;
                        data_o       <= p_data;
                        keep_o       <= p_keep;
                    end

                    MODE_INSERT: begin
                        if (ins_do_tag) begin
                            data_valid_o <= 1'b1;
                            data_o       <= {p_data[63:32], 8'h81, 8'h00, p_tag[15:8], p_tag[7:0]};
                            keep_o       <= 8'hFF;
                        end else if (ins_shift) begin
                            data_valid_o <= 1'b1;
                            data_o       <= {ins_hold_s1, p_data[63:32]};
                            keep_o       <= 8'hFF;
                        end else begin
                            data_valid_o <= 1'b1;
                            data_o       <= p_data;
                            keep_o       <= p_keep;
                        end
                    end

                    MODE_REMOVE: begin
                        if (rem_gap) begin
                            data_valid_o <= 1'b0;
                            data_o       <= p_data;
                            keep_o       <= p_keep;
                        end else if (rem_merge) begin
                            data_valid_o <= 1'b1;
                            data_o       <= {rem_save, p_data[63:32]};
                            keep_o       <= 8'hFF;
                        end else if (rem_shift) begin
                            data_valid_o <= 1'b1;
                            data_o       <= {rem_hold_s1, p_data[63:32]};
                            keep_o       <= 8'hFF;
                        end else begin
                            data_valid_o <= 1'b1;
                            data_o       <= p_data;
                            keep_o       <= p_keep;
                        end
                    end

                    default: begin
                        data_valid_o <= 1'b1;
                        data_o       <= p_data;
                        keep_o       <= p_keep;
                    end
                endcase
            end
            // Priority 3: No valid data
            else begin
                data_valid_o <= 1'b0;
            end
        end
    end

endmodule
