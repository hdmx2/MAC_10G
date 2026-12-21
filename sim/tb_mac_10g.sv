//=============================================================================
// tb_mac_10g.sv — MAC 10G Integration Testbench — RED phase (stub)
// WBS-2.8 | TDD RED: skeleton TB, tests expected to FAIL against integration
//
// Test Cases (6):
//   TC-1: Basic loopback 64B frame — data integrity
//   TC-2: 1518B max-size frame
//   TC-3: 64B min-size frame
//   TC-4: Back-to-back ×5 frames
//   TC-5: PAUSE flow control
//   TC-6: VLAN tagged frame pass-through
//
// Loopback: xgmii_txd → xgmii_rxd, xgmii_txc → xgmii_rxc
//=============================================================================

`timescale 1ns / 1ps

module tb_mac_10g;

    localparam CLK_PERIOD = 6.4;  // 156.25 MHz
    localparam HALF_CLK   = CLK_PERIOD / 2.0;
    localparam DW = 64;

    // ════════════════════════════════════════════════════════════════════
    // DUT signals
    // ════════════════════════════════════════════════════════════════════
    logic        clk;
    logic        rst_n;

    // TX AXI-S
    logic [DW-1:0] axis_tdata_i;
    logic [7:0]    axis_tkeep_i;
    logic          axis_tvalid_i;
    logic          axis_tready_o;
    logic          axis_tlast_i;
    logic          axis_tuser_i;

    // RX AXI-S
    logic [DW-1:0] axis_tdata_o;
    logic [7:0]    axis_tkeep_o;
    logic          axis_tvalid_o;
    logic          axis_tlast_o;
    logic          axis_tuser_o;
    logic          axis_tready_i;

    // XGMII loopback
    logic [DW-1:0] xgmii_txd_o;
    logic [7:0]    xgmii_txc_o;
    logic          xgmii_tx_valid_o;
    logic [DW-1:0] xgmii_rxd_i;
    logic [7:0]    xgmii_rxc_i;
    logic          xgmii_rx_valid_i;

    // Control
    logic          tx_enable;
    logic          rx_enable;
    logic          fcs_insert;
    logic          fcs_strip;
    logic          pad_enable;
    logic          promiscuous;
    logic [15:0]   max_frame_len;
    logic          jumbo_enable;
    logic [7:0]    ifg_delay;

    // VLAN (0016: VLAN_CTRL[0]=insert, [1]=strip, [2]=passthru / VLAN_TCI)
    logic          vlan_insert_en;
    logic          vlan_strip_en;
    logic          vlan_passthru_en;
    logic [15:0]   vlan_tci;

    // Address filter
    logic [47:0]   mac_addr;
    logic [63:0]   hash_table;
    logic          unicast_en;
    logic          multicast_en;
    logic          broadcast_en;

    // Stats
    logic          stats_snapshot;
    logic          stats_clear;
    logic [31:0]   tx_frame_cnt;
    logic [47:0]   tx_byte_cnt;
    logic [31:0]   tx_pause_cnt;
    logic [31:0]   rx_frame_cnt;
    logic [47:0]   rx_byte_cnt;
    logic [15:0]   rx_runt_cnt;
    logic [15:0]   rx_jabber_cnt;
    logic [15:0]   rx_fcs_err_cnt;
    logic [31:0]   rx_pause_cnt;
    logic [31:0]   rx_good_cnt;
    // MI-067: 统计计数器溢出(饱和)标志
    logic [10:0]   stats_ovf;

    // Status
    logic          pause_active;
    logic          tx_busy;
    logic          rx_busy;
    logic          rx_frame_err;
    logic          rx_fcs_err;
    logic [1:0]    addr_type;

    // ════════════════════════════════════════════════════════════════════
    // Test tracking
    // ════════════════════════════════════════════════════════════════════
    int pass_cnt, fail_cnt;
    string test_name;
    int test_num;

    // ════════════════════════════════════════════════════════════════════
    // DUT instantiation
    // ════════════════════════════════════════════════════════════════════
    // MI-060-G fix: TB port connections match mac_core_10g (XGMII/AXI-S +
    // stats/status pins). mac_10g_top has a totally different interface
    // (AXI4-Lite / GTY serial / multi-clock) — instantiating it caused 18
    // "cannot find port" elaboration errors. Use mac_core_10g instead.
    mac_core_10g #(
        .DATA_WIDTH(DW),
        .MIN_FRAME_LEN(64),
        .IFG_MIN(12),
        .PAD_MIN(60)
    ) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        // TX AXI-S
        .axis_tdata_i     (axis_tdata_i),
        .axis_tkeep_i     (axis_tkeep_i),
        .axis_tvalid_i    (axis_tvalid_i),
        .axis_tready_o    (axis_tready_o),
        .axis_tlast_i     (axis_tlast_i),
        .axis_tuser_i     (axis_tuser_i),
        // RX AXI-S
        .axis_tdata_o     (axis_tdata_o),
        .axis_tkeep_o     (axis_tkeep_o),
        .axis_tvalid_o    (axis_tvalid_o),
        .axis_tlast_o     (axis_tlast_o),
        .axis_tuser_o     (axis_tuser_o),
        .axis_tready_i    (axis_tready_i),
        // XGMII
        .xgmii_txd_o      (xgmii_txd_o),
        .xgmii_txc_o      (xgmii_txc_o),
        .xgmii_tx_valid_o (xgmii_tx_valid_o),
        .xgmii_rxd_i      (xgmii_rxd_i),
        .xgmii_rxc_i      (xgmii_rxc_i),
        .xgmii_rx_valid_i (xgmii_rx_valid_i),
        // Control
        .tx_enable_i      (tx_enable),
        .rx_enable_i      (rx_enable),
        .fcs_insert_i     (fcs_insert),
        .fcs_strip_i      (fcs_strip),
        .pad_enable_i     (pad_enable),
        .promiscuous_i    (promiscuous),
        .max_frame_len_i  (max_frame_len),
        .jumbo_enable_i   (jumbo_enable),
        .ifg_delay_i      (ifg_delay),
        // VLAN (0016)
        .vlan_insert_en_i   (vlan_insert_en),
        .vlan_strip_en_i    (vlan_strip_en),
        .vlan_passthru_en_i (vlan_passthru_en),
        .vlan_tci_i         (vlan_tci),
        // Address filter
        .mac_addr_i       (mac_addr),
        .hash_table_i     (hash_table),
        .unicast_en_i     (unicast_en),
        .multicast_en_i   (multicast_en),
        .broadcast_en_i   (broadcast_en),
        // Stats
        .stats_snapshot_i (stats_snapshot),
        .stats_clear_i    (stats_clear),
        .tx_frame_cnt_o   (tx_frame_cnt),
        .tx_byte_cnt_o    (tx_byte_cnt),
        .tx_pause_cnt_o   (tx_pause_cnt),
        .rx_frame_cnt_o   (rx_frame_cnt),
        .rx_byte_cnt_o    (rx_byte_cnt),
        .rx_runt_cnt_o    (rx_runt_cnt),
        .rx_jabber_cnt_o  (rx_jabber_cnt),
        .rx_fcs_err_cnt_o (rx_fcs_err_cnt),
        .rx_pause_cnt_o   (rx_pause_cnt),
        .rx_good_cnt_o    (rx_good_cnt),
        .stats_ovf_o      (stats_ovf),
        // Flow control
        .pause_active_o   (pause_active),
        // Status
        .tx_busy_o        (tx_busy),
        .rx_busy_o        (rx_busy),
        .rx_frame_err_o   (rx_frame_err),
        .rx_fcs_err_o     (rx_fcs_err),
        .addr_type_o      (addr_type)
    );

    // ════════════════════════════════════════════════════════════════════
    // Loopback: XGMII TX → RX
    // ════════════════════════════════════════════════════════════════════
    assign xgmii_rxd_i      = xgmii_txd_o;
    assign xgmii_rxc_i      = xgmii_txc_o;
    assign xgmii_rx_valid_i = xgmii_tx_valid_o;

    // RX always ready
    assign axis_tready_i = 1'b1;

    // ════════════════════════════════════════════════════════════════════
    // DEBUG: Track TX/RX state word and XGMII transitions
    // ════════════════════════════════════════════════════════════════════
    // Inline the state enum values for debug display
    function string tx_state_name(input int s);
        case (s)
            0: return "ST_IDLE";
            1: return "ST_PREAMBLE";
            2: return "ST_DATA";
            3: return "ST_FCS";
            4: return "ST_IFG";
            5: return "ST_PAD";
            default: return "???";
        endcase
    endfunction

    function string rx_state_name(input int s);
        case (s)
            0: return "ST_IDLE";
            1: return "ST_PREAMBLE";
            2: return "ST_DATA";
            3: return "ST_CHECK";
            4: return "ST_DROP";
            default: return "???";
        endcase
    endfunction

    // Monitor TX FSM transitions
    int tx_state_prev;
    always_ff @(posedge clk) begin
        tx_state_prev <= dut.u_tx_engine.state;
        if ($time > 0 && dut.u_tx_engine.state != tx_state_prev)
            // 0016: frame_valid 已在 tx_engine 中移除, 改为观测 s_tready 反压
            $display("[DBG-TX] %0t: %s → %s  (byte_cnt=%0d, tready=%0b)",
                     $time, tx_state_name(tx_state_prev),
                     tx_state_name(dut.u_tx_engine.state),
                     dut.u_tx_engine.byte_cnt, dut.u_tx_engine.axis_tready_o);
    end

    // Monitor RX FSM transitions
    int rx_state_prev;
    always_ff @(posedge clk) begin
        rx_state_prev <= dut.u_rx_engine.state;
        if ($time > 0 && dut.u_rx_engine.state != rx_state_prev)
            $display("[DBG-RX] %0t: %s → %s  (byte_cnt=%0d, rx_en=%0b, rxc=%02h, rx_valid=%0b)",
                     $time, rx_state_name(rx_state_prev),
                     rx_state_name(dut.u_rx_engine.state),
                     dut.u_rx_engine.byte_cnt,
                     dut.u_rx_engine.rx_enable_i,
                     xgmii_rxc_i,
                     xgmii_rx_valid_i);
    end

    // TEMP: XGMII-level trace
    always_ff @(posedge clk) begin
        if ($time > 440 && $time < 540)
            $display("[DBG-XG] %0t: TX s=%0d txc=%02h txd=%016h | RX s=%0d rxc=%02h rxd=%016h",
                     $time, dut.u_tx_engine.state, xgmii_txc_o, xgmii_txd_o,
                     dut.u_rx_engine.state, xgmii_rxc_i, xgmii_rxd_i);
    end

    // ════════════════════════════════════════════════════════════════════
    // Clock generation
    // ════════════════════════════════════════════════════════════════════
    initial begin
        clk = 1'b0;
        forever #HALF_CLK clk = ~clk;
    end

    // ════════════════════════════════════════════════════════════════════
    // Frame buffer (shared for TX send / RX compare)
    // ════════════════════════════════════════════════════════════════════
    localparam MAX_FRAME_BYTES = 2048;
    logic [7:0] tx_buf [0:MAX_FRAME_BYTES-1];
    logic [7:0] rx_buf [0:MAX_FRAME_BYTES-1];
    int          tx_len;
    int          rx_len;

    // ════════════════════════════════════════════════════════════════════
    // Utility: byte-popcount for keep
    // ════════════════════════════════════════════════════════════════════
    function automatic int popcount(input [7:0] v);
        int c;
        c = 0;
        for (int i = 0; i < 8; i++) c += v[i];
        return c;
    endfunction

    // ════════════════════════════════════════════════════════════════════
    // send_frame: drive a frame on TX AXI-S (no FCS, no preamble)
    //
    // Timing with 2-cycle TX preamble (IDLE→PRE→PRE→DATA):
    //   Beat1 appears on XGMII 3 edges after AXI-S drive.
    //   We pre-drive beat1, wait 3 edges for TX to output it,
    //   then 1 more edge for RX to capture it (NBA latency).
    //   Remaining beats use standard handshake.
    // ════════════════════════════════════════════════════════════════════
    task automatic send_frame(input logic [7:0] data [], input int len);
        int byte_idx, remaining;
        $display("[TB_SEND] Sending frame: %0d bytes", len);

        // MI-061-B1: 等待 TX 可发送 — pre-drive 段假设 TX 将在 4 拍内启动,
        //   若 PAUSE 激活 (tx_enable 被门控) 或前帧未完 (busy), 预推的首拍
        //   会被 TX 丢弃 (AXIS 无握手保护)。
        while (pause_active || tx_busy)
            @(posedge clk);

        byte_idx  = 0;
        remaining = len;

        // === Pre-drive beat1 + 4-edge pipeline stall ===
        begin
            int bytes_first;
            bytes_first = (remaining >= 8) ? 8 : remaining;
            for (int b = 0; b < 8; b++)
                axis_tkeep_i[b] <= (b < bytes_first) ? 1'b1 : 1'b0;
            for (int b = 0; b < bytes_first; b++)
                axis_tdata_i[b*8 +: 8] <= data[byte_idx + b];
            axis_tvalid_i <= 1'b1;
            axis_tlast_i  <= (remaining <= 8) ? 1'b1 : 1'b0;
            axis_tuser_i  <= 1'b0;

            @(posedge clk);  // Edge 1: TX IDLE→PRE
            @(posedge clk);  // Edge 2: TX PRE stabilized (2nd preamble cycle)
            @(posedge clk);  // Edge 3: TX PRE→DATA, beat1 on XGMII
            @(posedge clk);  // Edge 4: TX DATA captures beat1, RX captures beat1

            byte_idx  += bytes_first;
            remaining -= bytes_first;
        end

        // === Remaining beats with standard handshake ===
        while (remaining > 0) begin
            int bytes_this_beat;
            bytes_this_beat = (remaining >= 8) ? 8 : remaining;

            for (int b = 0; b < 8; b++)
                axis_tkeep_i[b] <= (b < bytes_this_beat) ? 1'b1 : 1'b0;
            for (int b = 0; b < bytes_this_beat; b++)
                axis_tdata_i[b*8 +: 8] <= data[byte_idx + b];
            axis_tvalid_i <= 1'b1;
            axis_tlast_i  <= (remaining <= 8) ? 1'b1 : 1'b0;

            @(posedge clk);
            #1ps;  // let DUT NBAs settle (TX may transition DATA→FCS)
            byte_idx  += bytes_this_beat;
            remaining -= bytes_this_beat;

            // Only wait for handshake if more beats remain,
            // otherwise TX transitions to FCS and tready drops
            if (remaining > 0) begin
                #1ps;
                while (!axis_tready_o) begin
                    @(posedge clk);
                    #1ps;
                end
            end
        end

        // Deassert — use blocking = to avoid fork-join NBA discard
        axis_tvalid_i = 1'b0;
        axis_tlast_i  = 1'b0;
        axis_tdata_i  = 64'h0;
        axis_tkeep_i  = 8'h00;
        axis_tuser_i  = 1'b0;
        @(posedge clk);
    endtask

    // ════════════════════════════════════════════════════════════════════
    // recv_frame: capture a frame from RX AXI-S, store in rx_buf
    // Returns: number of bytes received, or 0 on timeout
    // ════════════════════════════════════════════════════════════════════
    task automatic recv_frame(output int rlen, input int timeout_cycles);
        int byte_idx;
        int cycles;
        logic got_data;

        rlen     = 0;
        byte_idx = 0;
        cycles   = 0;
        got_data = 0;

        // Wait for first valid
        while (!axis_tvalid_o && cycles < timeout_cycles) begin
            @(posedge clk);
            #1ps;  // let DUT NBAs settle before reading tvalid
            cycles++;
        end

        if (cycles >= timeout_cycles) begin
            $display("[TB_RECV] TIMEOUT waiting for RX frame");
            rlen = -1;
            return;
        end

        // Receive beats until frame ends
        // Frame end: tlast, or tvalid deasserts after data was captured + rx_busy low
        while (1) begin
            // MI-061-B1 debug: dump every RX AXIS beat
            if (axis_tvalid_o)
                $display("[TB_RECV-BEAT] %0t: tdata=%016h tkeep=%02h tlast=%0b",
                         $time, axis_tdata_o, axis_tkeep_o, axis_tlast_o);
            if (axis_tvalid_o) begin
                got_data = 1;
                for (int b = 0; b < 8; b++) begin
                    if (axis_tkeep_o[b]) begin
                        if (byte_idx < MAX_FRAME_BYTES)
                            rx_buf[byte_idx] = axis_tdata_o[b*8 +: 8];
                        byte_idx++;
                    end
                end
                if (axis_tlast_o) break;
            end else if (got_data) begin
                break;  // tvalid fell after capturing data — frame done
            end
            @(posedge clk);
            #1ps;
        end

        rlen = byte_idx;
        $display("[TB_RECV] Received frame: %0d bytes", rlen);
    endtask

    // ════════════════════════════════════════════════════════════════════
    // build_frame: populate tx_buf with Ethernet frame
    //   dst_mac[0:5], src_mac[0:5], ethertype[0:1], payload
    // ════════════════════════════════════════════════════════════════════
    task automatic build_frame(
        input logic [47:0] dmac,
        input logic [47:0] smac,
        input logic [15:0] etype,
        input int          payload_len,
        input int          seed
    );
        int idx;
        idx = 0;

        // Destination MAC (big-endian: MSB first byte on wire)
        tx_buf[idx++] = dmac[47:40];
        tx_buf[idx++] = dmac[39:32];
        tx_buf[idx++] = dmac[31:24];
        tx_buf[idx++] = dmac[23:16];
        tx_buf[idx++] = dmac[15:8];
        tx_buf[idx++] = dmac[7:0];

        // Source MAC
        tx_buf[idx++] = smac[47:40];
        tx_buf[idx++] = smac[39:32];
        tx_buf[idx++] = smac[31:24];
        tx_buf[idx++] = smac[23:16];
        tx_buf[idx++] = smac[15:8];
        tx_buf[idx++] = smac[7:0];

        // EtherType
        tx_buf[idx++] = etype[15:8];
        tx_buf[idx++] = etype[7:0];

        // Payload (pseudo-random based on seed)
        for (int i = 0; i < payload_len; i++) begin
            tx_buf[idx++] = 8'((seed + i) & 8'hFF);
        end

        tx_len = idx;
    endtask

    // ════════════════════════════════════════════════════════════════════
    // compare_buffers: compare tx_buf[0:len-1] vs rx_buf[0:len-1]
    // ════════════════════════════════════════════════════════════════════
    function automatic int compare_buffers(input int len);
        for (int i = 0; i < len; i++) begin
            if (tx_buf[i] != rx_buf[i]) begin
                $display("[CMP] MISMATCH at byte %0d: tx=%02h rx=%02h",
                         i, tx_buf[i], rx_buf[i]);
                return 1;
            end
        end
        return 0;
    endfunction

    // ════════════════════════════════════════════════════════════════════
    // wait_idle: wait until both tx_busy and rx_busy are low
    // ════════════════════════════════════════════════════════════════════
    task automatic wait_idle(input int max_cycles);
        int c;
        c = 0;
        while ((tx_busy || rx_busy) && c < max_cycles) begin
            @(posedge clk);
            #1ps;  // let DUT NBAs settle before reading busy
            c++;
        end
        if (c >= max_cycles)
            $display("[WAIT] TIMEOUT waiting for idle (c=%0d, tx_busy=%b rx_busy=%b, tx_state=%0d rx_state=%0d)",
                     c, tx_busy, rx_busy, dut.u_tx_engine.state, dut.u_rx_engine.state);
    endtask

    // ════════════════════════════════════════════════════════════════════
    // tc_pass / tc_fail helpers
    // ════════════════════════════════════════════════════════════════════
    task automatic tc_pass();
        pass_cnt++;
        $display("[%s] TC-%0d: PASS", test_name, test_num);
    endtask

    task automatic tc_fail(input string reason);
        fail_cnt++;
        $display("[%s] TC-%0d: FAIL — %s", test_name, test_num, reason);
    endtask

    // ════════════════════════════════════════════════════════════════════
    // Test runner
    // ════════════════════════════════════════════════════════════════════
    initial begin
        pass_cnt  = 0;
        fail_cnt  = 0;
        test_num  = 0;

        // ── Init ─────────────────────────────────────────────────────────
        rst_n         = 1'b0;
        tx_enable     = 1'b0;
        rx_enable     = 1'b0;
        fcs_insert    = 1'b1;
        fcs_strip     = 1'b1;
        pad_enable    = 1'b1;
        promiscuous   = 1'b1;
        max_frame_len = 16'd1518;
        jumbo_enable  = 1'b0;
        ifg_delay     = 8'd12;
        vlan_insert_en  = 1'b0;   // 0016: VLAN 默认关闭 (透传)
        vlan_strip_en   = 1'b0;
        vlan_passthru_en = 1'b0;
        vlan_tci        = 16'h0;
        mac_addr      = 48'hDEAD_BEEF_CAFE;
        hash_table    = 64'hFFFF_FFFF_FFFF_FFFF;
        unicast_en    = 1'b1;
        multicast_en  = 1'b1;
        broadcast_en  = 1'b1;
        stats_snapshot = 1'b0;
        stats_clear    = 1'b0;
        axis_tvalid_i  = 1'b0;
        axis_tlast_i   = 1'b0;
        axis_tdata_i   = 64'h0;
        axis_tkeep_i   = 8'h00;
        axis_tuser_i   = 1'b0;

        #(50 * CLK_PERIOD);
        rst_n     = 1'b1;
        tx_enable = 1'b1;
        rx_enable = 1'b1;
        #(20 * CLK_PERIOD);

        // ── Run tests ────────────────────────────────────────────────────

        tc1_basic_64b();
        tc2_max_1518b();
        tc3_min_64b();
        tc4_back_to_back_5();
        tc5_pause_flow_ctrl();
        tc6_vlan_tagged();
        tc7_vlan_strip_stats();

        // ── Final report ─────────────────────────────────────────────────
        $display("╔══════════════════════════════════════════════╗");
        $display("║  MAC_10G Integration TB — GREEN Phase Summary ║");
        $display("╠══════════════════════════════════════════════╣");
        $display("║  PASS: %0d  |  FAIL: %0d                       ║", pass_cnt, fail_cnt);
        $display("╚══════════════════════════════════════════════╝");
        if (fail_cnt == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");

        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_mac_10g: %0d test(s) FAILED", fail_cnt);
        $finish;
    end

    // ════════════════════════════════════════════════════════════════════
    // TC-1: Basic loopback — 64-byte frame
    // ════════════════════════════════════════════════════════════════════
    task automatic tc1_basic_64b();
        int rlen;
        test_name = "TC1-basic-64B";
        test_num  = 1;
        $display("=== %s ===", test_name);

        // Build 64B frame: DA(6)+SA(6)+Type(2) = 14B, payload=50B
        build_frame(48'hFFFF_FFFF_FFFF, mac_addr, 16'h0800, 50, 100);

        fork
            send_frame(tx_buf, tx_len);
            recv_frame(rlen, 20000);
        join
        wait_idle(500);

        if (rlen <= 0) begin
            tc_fail("no RX frame received");
            return;
        end

        // RX includes FCS beat (8 bytes) — compare payload only
        if (rlen < tx_len) begin
            tc_fail($sformatf("length mismatch: tx=%0d rx=%0d", tx_len, rlen));
            return;
        end

        // DEBUG: dump last 24 bytes of rx_buf
        $write("[DBG-TC1] tx_len=%0d rlen=%0d | rx_buf[0:15] = ", tx_len, rlen);
        for (int j = 0; j < 16 && j < MAX_FRAME_BYTES; j++)
            $write("%02h ", rx_buf[j]);
        $display("");
        $write("[DBG-TC1] rx_buf[48:71] = ");
        for (int j = 48; j < 72 && j < MAX_FRAME_BYTES; j++)
            $write("%02h ", rx_buf[j]);
        $display("");
        $write("[DBG-TC1] tx_buf[0:15] = ");
        for (int j = 0; j < 16; j++)
            $write("%02h ", tx_buf[j]);
        $display("");

        if (compare_buffers(tx_len)) begin
            tc_fail("data mismatch");
            return;
        end

        tc_pass();
    endtask

    // ════════════════════════════════════════════════════════════════════
    // TC-2: 1518-byte max frame
    // ════════════════════════════════════════════════════════════════════
    task automatic tc2_max_1518b();
        int rlen;
        test_name = "TC2-max-1518B";
        test_num  = 2;
        $display("=== %s ===", test_name);

        // 1518B frame: 14B header + 1504B payload
        build_frame(48'hDEAD_BEEF_CAFE, 48'h000A_0B0C_0D0E,
                    16'h0800, 1504, 200);

        fork
            send_frame(tx_buf, tx_len);
            recv_frame(rlen, 20000);
        join
        wait_idle(1000);

        if (rlen <= 0) begin
            tc_fail("no RX frame received");
            return;
        end

        if (rlen < tx_len) begin
            tc_fail($sformatf("length mismatch: tx=%0d rx=%0d", tx_len, rlen));
            return;
        end

        if (compare_buffers(tx_len)) begin
            tc_fail("data mismatch");
            return;
        end

        tc_pass();
    endtask

    // ════════════════════════════════════════════════════════════════════
    // TC-3: 64-byte minimum frame
    // ════════════════════════════════════════════════════════════════════
    task automatic tc3_min_64b();
        int rlen;
        test_name = "TC3-min-64B";
        test_num  = 3;
        $display("=== %s ===", test_name);

        // Minimum 64B: 14B header + 46B payload, pad_enable handles <60B
        build_frame(48'h0102_0304_0506, 48'h0A0B_0C0D_0E0F,
                    16'h88B5, 46, 50);

        fork
            send_frame(tx_buf, tx_len);
            recv_frame(rlen, 20000);
        join
        wait_idle(500);

        // Note: pad may add padding bytes, so RX may be 60B without FCS strip
        // With fcs_strip=1, we check payload only
        if (rlen <= 0) begin
            tc_fail("no RX frame received");
            return;
        end

        if (compare_buffers(tx_len)) begin
            tc_fail("data mismatch");
            return;
        end

        tc_pass();
    endtask

    // ════════════════════════════════════════════════════════════════════
    // TC-4: Back-to-back 5 frames
    // ════════════════════════════════════════════════════════════════════
    task automatic tc4_back_to_back_5();
        int rlen;
        int mismatch_cnt;
        int missed_cnt;
        mismatch_cnt = 0;
        missed_cnt   = 0;
        test_name = "TC4-B2Bx5";
        test_num  = 4;
        $display("=== %s ===", test_name);

        for (int i = 0; i < 5; i++) begin
            // Vary frame sizes: 100, 200, 500, 800, 1200 bytes payload
            int plen;
            plen = 100 + (i * 275);
            if (plen > 1200) plen = 1200;

            build_frame(48'hAABB_CCDD_EE00 | i,
                        48'h0011_2233_4455,
                        16'h0800, plen, i * 50);

            fork
                send_frame(tx_buf, tx_len);
                recv_frame(rlen, 20000);
            join
            wait_idle(500);

            if (rlen <= 0) begin
                missed_cnt++;
                $display("[B2B] Frame %0d missed", i);
                continue;
            end

            if (rlen < tx_len) begin
                mismatch_cnt++;
                $display("[B2B] Frame %0d len mismatch: tx=%0d rx=%0d",
                         i, tx_len, rlen);
                continue;
            end

            if (compare_buffers(tx_len)) begin
                mismatch_cnt++;
                $display("[B2B] Frame %0d data mismatch", i);
                continue;
            end
        end

        if (missed_cnt > 0 || mismatch_cnt > 0)
            tc_fail($sformatf("missed=%0d mismatched=%0d", missed_cnt, mismatch_cnt));
        else
            tc_pass();
    endtask

    // ════════════════════════════════════════════════════════════════════
    // TC-5: PAUSE flow control
    // ════════════════════════════════════════════════════════════════════
    task automatic tc5_pause_flow_ctrl();
        int rlen;
        test_name = "TC5-PAUSE";
        test_num  = 5;
        $display("=== %s ===", test_name);

        // Reset stats to observe PAUSE counter
        // Hold clear for 2 cycles to ensure SVA passes
        stats_clear    = 1'b1;
        @(posedge clk);
        @(posedge clk);
        stats_clear    = 1'b0;
        @(posedge clk);
        @(posedge clk);

        // Build and send a PAUSE frame.
        // IEEE 802.3x PAUSE: DMAC=01-80-C2-00-00-01, EtherType=0x8808
        // Opcode=0x0001, Quanta=0x0100 (256 quanta = 256*512 bit-times)
        // PAUSE frame layout (excluding preamble):
        //   DA[0:5] SA[0:5] Type(0x8808) Opcode(0x0001) Quanta Timer Pad
        //
        // Build: DA=48'h0180C2000001, SA=dut's mac, EtherType=0x8808
        build_frame(48'h0180_C200_0001, mac_addr, 16'h8808, 42, 300);

        // Overwrite payload with PAUSE opcode + quanta
        // payload bytes: Opcode[15:8]=0x00, Opcode[7:0]=0x01,
        //                Quanta[15:8]=0x01, Quanta[7:0]=0x00, rest=0
        tx_buf[14] = 8'h00;  // Opcode[15:8]
        tx_buf[15] = 8'h01;  // Opcode[7:0]
        tx_buf[16] = 8'h01;  // Quanta[15:8]=1
        tx_buf[17] = 8'h00;  // Quanta[7:0]=0
        for (int i = 18; i < tx_len; i++)
            tx_buf[i] = 8'h00;

        send_frame(tx_buf, tx_len);
        wait_idle(500);

        // After PAUSE frame, snapshot stats
        #(100 * CLK_PERIOD);

        // Set snapshot at negedge, keep full cycle for DUT to sample
        @(negedge clk);
        stats_snapshot = 1'b1;
        @(posedge clk);
        @(posedge clk);
        stats_snapshot = 1'b0;
        @(posedge clk);

        $display("[PAUSE] rx_pause_cnt = %0d, pause_active = %0b",
                 rx_pause_cnt, pause_active);

        if (rx_pause_cnt != 32'h1)
            tc_fail($sformatf("rx_pause_cnt expected 1, got %0d", rx_pause_cnt));
        else
            tc_pass();
    endtask

    // ════════════════════════════════════════════════════════════════════
    // TC-6: VLAN tagged frame pass-through
    // ════════════════════════════════════════════════════════════════════
    task automatic tc6_vlan_tagged();
        int rlen;
        test_name = "TC6-VLAN";
        test_num  = 6;
        $display("=== %s ===", test_name);

        // 0016: VLAN 插入/剥离均关闭, 验证透传
        vlan_insert_en = 1'b0;
        vlan_strip_en  = 1'b0;

        // Build a regular frame (no VLAN tag)
        // VLAN tag itself would be between SA[5] and Type in real traffic
        build_frame(48'hFFFF_FFFF_FFFF, mac_addr, 16'h8100, 64, 400);

        fork
            send_frame(tx_buf, tx_len);
            recv_frame(rlen, 20000);
        join
        wait_idle(500);

        if (rlen <= 0) begin
            tc_fail("no RX frame received");
            return;
        end

        if (rlen < tx_len) begin
            tc_fail($sformatf("length mismatch: tx=%0d rx=%0d", tx_len, rlen));
            return;
        end

        if (compare_buffers(tx_len)) begin
            tc_fail("data mismatch");
            return;
        end

        tc_pass();
    endtask

    // ════════════════════════════════════════════════════════════════════
    // TC-7 (0017): VLAN 剥离 — AXI-S 长度 / 内容 / 统计字节数
    //   入帧: DA+SA+0x8100(字节 12,13)+payload (共 78B), 线上再加 4B FCS
    //   出帧: 剥离 4B 标签 → 74B
    //   统计: rx_frame_len_adj = 78 (82 - 4, 含 FCS) 与 AXI-S 帧长(不含 FCS)一致;
    //         rx_byte_cnt = 78 (不含标签); rx_frame_cnt = 1
    // ════════════════════════════════════════════════════════════════════
    task automatic tc7_vlan_strip_stats();
        int rlen;
        int i;
        int mism;
        test_name = "TC7-VLAN-STRIP-STATS";
        test_num  = 7;
        $display("=== %s ===", test_name);

        vlan_insert_en   = 1'b0;
        vlan_strip_en    = 1'b1;
        vlan_passthru_en = 1'b0;
        vlan_tci         = 16'h0000;

        // 统计清零, 使 rx_frame_cnt / rx_byte_cnt 从 0 起算
        stats_clear = 1'b1;
        @(posedge clk);
        #1ps;
        stats_clear = 1'b0;
        @(posedge clk);
        #1ps;

        // 带 TPID 的帧 (字节 12,13 = 0x81,0x00)
        build_frame(48'hFFFF_FFFF_FFFF, mac_addr, 16'h8100, 64, 400);

        fork
            send_frame(tx_buf, tx_len);
            recv_frame(rlen, 20000);
        join
        wait_idle(500);

        if (rlen <= 0) begin
            tc_fail("no RX frame received");
            return;
        end

        // 1) 长度: 剥离后少 4 字节
        if (rlen != tx_len - 4) begin
            tc_fail($sformatf("length mismatch: tx=%0d rx=%0d (期望 %0d)",
                              tx_len, rlen, tx_len - 4));
            return;
        end

        // 2) 内容: 字节 12..15 (标签) 被删除, 其余逐字节一致
        mism = 0;
        for (i = 0; i < rlen; i++) begin
            if (rx_buf[i] !== tx_buf[(i < 12) ? i : (i + 4)]) begin
                if (mism < 4)
                    $display("[TC7] byte %0d: rx=%02h exp=%02h", i, rx_buf[i],
                             tx_buf[(i < 12) ? i : (i + 4)]);
                mism++;
            end
        end
        if (mism != 0) begin
            tc_fail($sformatf("payload mismatch after strip (%0d bytes)", mism));
            return;
        end

        // 3) 统计: 快照后读取帧长修正值与字节计数
        stats_snapshot = 1'b1;
        @(posedge clk);
        #1ps;
        stats_snapshot = 1'b0;
        repeat (3) @(posedge clk);
        #1ps;

        if (dut.rx_frame_len_adj !== 16'(tx_len)) begin
            tc_fail($sformatf("rx_frame_len_adj=%0d 期望 %0d (含 FCS 82 - 标签 4)",
                              dut.rx_frame_len_adj, tx_len));
            return;
        end

        if (rx_byte_cnt !== 48'(tx_len)) begin
            tc_fail($sformatf("rx_byte_cnt=%0d 期望 %0d (不含 4B 标签)", rx_byte_cnt, tx_len));
            return;
        end

        if (rx_frame_cnt !== 32'd1) begin
            tc_fail($sformatf("rx_frame_cnt=%0d 期望 1", rx_frame_cnt));
            return;
        end

        // 恢复默认 (透传), 避免影响后续用例
        vlan_strip_en = 1'b0;
        tc_pass();
    endtask

endmodule
