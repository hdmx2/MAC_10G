`timescale 1ns / 1ps
// OBSOLETE (0013): 未被顶层例化，仅自身 TB 使用；已从回归清单移除，勿新增引用。
// phy_adapt_10g.sv — WBS-5-B.2 XGMII DDR↔SDR adapter
// REFACTOR: SVA assertions + cover properties for data integrity, txc mapping,
//           valid/ready handshake, and rx_ready timing

module phy_adapt_10g #(
    parameter DDR_DATA_WIDTH  = 32,
    parameter SDR_DATA_WIDTH  = 64,
    parameter CTRL_WIDTH      = 4,
    parameter CTRL_SDR_WIDTH  = 8
) (
    // Clocks and reset
    input  wire                      xgmii_clk,
    input  wire                      mac_clk,
    input  wire                      rst_n,

    // XGMII TX DDR interface (→ PHY/PCS)
    output reg  [DDR_DATA_WIDTH-1:0] xgmii_txd_o,
    output reg  [CTRL_WIDTH-1:0]     xgmii_txc_o,

    // XGMII RX DDR interface (← PHY/PCS)
    input  wire [DDR_DATA_WIDTH-1:0] xgmii_rxd_i,
    input  wire [CTRL_WIDTH-1:0]     xgmii_rxc_i,

    // MAC 64-bit SDR TX interface
    output reg  [SDR_DATA_WIDTH-1:0] tx_data_o,
    output reg  [CTRL_SDR_WIDTH-1:0] tx_ctrl_o,
    output reg                       tx_valid_o,
    input  wire                      tx_ready_i,

    // MAC 64-bit SDR RX interface
    input  wire [SDR_DATA_WIDTH-1:0] rx_data_i,
    input  wire [CTRL_SDR_WIDTH-1:0] rx_ctrl_i,
    input  wire                      rx_valid_i,
    output reg                       rx_ready_o
);

    //==========================================================================
    // MAC → XGMII (RX Path): rx_data_i (64b SDR) → xgmii_txd_o (32b DDR)
    //==========================================================================

    // Stage 0: capture on mac_clk
    reg [SDR_DATA_WIDTH-1:0] mac_rx_data;
    reg [CTRL_SDR_WIDTH-1:0] mac_rx_ctrl;
    reg                      mac_rx_valid;

    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            mac_rx_data  <= 0;
            mac_rx_ctrl  <= 0;
            mac_rx_valid <= 0;
        end else begin
            mac_rx_data  <= rx_data_i;
            mac_rx_ctrl  <= rx_ctrl_i;
            mac_rx_valid <= rx_valid_i;
        end
    end

    // Stage 1: CDC to xgmii_clk
    reg [SDR_DATA_WIDTH-1:0] xgmii_tx_data_s1;
    reg [CTRL_SDR_WIDTH-1:0] xgmii_tx_ctrl_s1;
    reg                      xgmii_tx_valid_s1;

    always @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_tx_data_s1  <= 0;
            xgmii_tx_ctrl_s1  <= 0;
            xgmii_tx_valid_s1 <= 0;
        end else begin
            xgmii_tx_data_s1  <= mac_rx_data;
            xgmii_tx_ctrl_s1  <= mac_rx_ctrl;
            xgmii_tx_valid_s1 <= mac_rx_valid;
        end
    end

    // Stage 2: output register on xgmii_clk
    reg [SDR_DATA_WIDTH-1:0] xgmii_tx_data_s2;
    reg [CTRL_SDR_WIDTH-1:0] xgmii_tx_ctrl_s2;
    reg                      xgmii_tx_valid_s2;

    always @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_tx_data_s2  <= 0;
            xgmii_tx_ctrl_s2  <= 0;
            xgmii_tx_valid_s2 <= 0;
        end else begin
            xgmii_tx_data_s2  <= xgmii_tx_data_s1;
            xgmii_tx_ctrl_s2  <= xgmii_tx_ctrl_s1;
            xgmii_tx_valid_s2 <= xgmii_tx_valid_s1;
        end
    end

    // DDR output: posedge drives low 32, negedge drives high 32
    always @(posedge xgmii_clk) begin
        xgmii_txd_o <= xgmii_tx_data_s2[31:0];
        xgmii_txc_o <= xgmii_tx_ctrl_s2[3:0];
    end

    always @(negedge xgmii_clk) begin
        xgmii_txd_o <= xgmii_tx_data_s2[63:32];
        xgmii_txc_o <= xgmii_tx_ctrl_s2[7:4];
    end

    //==========================================================================
    // XGMII → MAC (TX Path): xgmii_rxd_i (32b DDR) → tx_data_o (64b SDR)
    //==========================================================================

    // Capture on xgmii_clk edges
    reg [DDR_DATA_WIDTH-1:0] xgmii_rx_pos_cap;
    reg [CTRL_WIDTH-1:0]     xgmii_rxc_pos_cap;
    reg [DDR_DATA_WIDTH-1:0] xgmii_rx_neg_cap;
    reg [CTRL_WIDTH-1:0]     xgmii_rxc_neg_cap;

    always @(posedge xgmii_clk) begin
        xgmii_rx_pos_cap  <= xgmii_rxd_i;
        xgmii_rxc_pos_cap <= xgmii_rxc_i;
    end

    always @(negedge xgmii_clk) begin
        xgmii_rx_neg_cap  <= xgmii_rxd_i;
        xgmii_rxc_neg_cap <= xgmii_rxc_i;
    end

    // Delay pos_cap by 1 to align {pos_N, neg_N} on posedge N+1.
    // MI-059-C3 / P2-012: 原代码在同一时序块内混用 blocking (pos_dly) + NBA (combined),
    //   依赖求值顺序, 存在仿真/综合语义不一致风险。修复: 将 pos_dly 提取为连续赋值 (wire),
    //   时序块仅保留 NBA 赋值, 分离组合/时序逻辑 (GJB 7400 编码规范)。
    wire [DDR_DATA_WIDTH-1:0] xgmii_rx_pos_dly  = xgmii_rx_pos_cap;
    wire [CTRL_WIDTH-1:0]     xgmii_rxc_pos_dly = xgmii_rxc_pos_cap;

    // Combine pos+neg into 64-bit SDR on xgmii_clk posedge
    reg [SDR_DATA_WIDTH-1:0] xgmii_rx_combined;
    reg [CTRL_SDR_WIDTH-1:0] xgmii_rxc_combined;
    reg                      xgmii_rx_captured;

    // MI-061-B7 / CRT-201: captured 按"非 idle beat"门控
    //   原实现 <= 1'b1 粘滞置位, tx_valid_o 首拍后永不清零 (idle 仍为 1)
    //   XGMII idle 判据: 该 DDR 半拍 rxc=4'hF (全控制/idle 字符);
    //   组合 SDR beat 两个半拍均 idle 时 captured=0 → tx_valid_o 撤销
    wire xgmii_rx_beat_active = (xgmii_rxc_pos_dly != CTRL_WIDTH'(4'hF))
                             || (xgmii_rxc_neg_cap != CTRL_WIDTH'(4'hF));

    always @(posedge xgmii_clk or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_rx_combined  <= 0;
            xgmii_rxc_combined <= 0;
            xgmii_rx_captured  <= 0;
        end else begin
            xgmii_rx_combined  <= {xgmii_rx_pos_dly, xgmii_rx_neg_cap};   // NBA reads wire (同周期 pos_cap)
            xgmii_rxc_combined <= {xgmii_rxc_pos_dly, xgmii_rxc_neg_cap};
            xgmii_rx_captured  <= xgmii_rx_beat_active;
        end
    end

    // CDC 2FF synchronizer: xgmii_clk → mac_clk
    // Stage 1: sample from xgmii domain (no reset — avoids metastability reset race)
    reg [SDR_DATA_WIDTH-1:0] mac_tx_data_s1;
    reg [CTRL_SDR_WIDTH-1:0] mac_tx_ctrl_s1;
    reg                      mac_tx_valid_s1;

    always @(posedge mac_clk) begin
        mac_tx_data_s1  <= xgmii_rx_combined;
        mac_tx_ctrl_s1  <= xgmii_rxc_combined;
        mac_tx_valid_s1 <= xgmii_rx_captured;
    end

    // Stage 2: synchronizer output (with reset)
    reg [SDR_DATA_WIDTH-1:0] mac_tx_data_s2;
    reg [CTRL_SDR_WIDTH-1:0] mac_tx_ctrl_s2;
    reg                      mac_tx_valid_s2;

    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            mac_tx_data_s2  <= 0;
            mac_tx_ctrl_s2  <= 0;
            mac_tx_valid_s2 <= 0;
        end else begin
            mac_tx_data_s2  <= mac_tx_data_s1;
            mac_tx_ctrl_s2  <= mac_tx_ctrl_s1;
            mac_tx_valid_s2 <= mac_tx_valid_s1;
        end
    end

    // Output: gated by tx_ready_i (MAC back-pressure)
    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_data_o  <= 0;
            tx_ctrl_o  <= 0;
            tx_valid_o <= 0;
        end else begin
            tx_data_o  <= mac_tx_data_s2;
            tx_ctrl_o  <= mac_tx_ctrl_s2;
            tx_valid_o <= mac_tx_valid_s2 && tx_ready_i;
        end
    end

    //==========================================================================
    // rx_ready_o: 3-cycle post-reset delay before asserting ready
    //==========================================================================
    reg [2:0] ready_cnt;

    always @(posedge mac_clk or negedge rst_n) begin
        if (!rst_n) begin
            ready_cnt  <= 0;
            rx_ready_o <= 0;
        end else begin
            if (ready_cnt < 3) begin
                ready_cnt  <= ready_cnt + 1;
                rx_ready_o <= 0;
            end else begin
                rx_ready_o <= 1'b1;
            end
        end
    end

`ifdef XSIM
    //==========================================================================
    // SVA: Formal assertions and cover properties
    //==========================================================================

    //----------------------------------------------------------------------
    // SVA-AD-01: TX pipeline — xgmii_tx_data_s2 follows xgmii_tx_data_s1
    //   Both registers are on xgmii_clk domain, simple one-cycle delay.
    //----------------------------------------------------------------------
    property p_tx_pipe;
        @(posedge xgmii_clk) disable iff(!rst_n)
        1'b1 |-> (xgmii_tx_data_s2 == $past(xgmii_tx_data_s1));
    endproperty
    a_tx_pipe: assert property(p_tx_pipe)
        else $error("SVA-AD-01: xgmii_tx_data_s2 != $past(xgmii_tx_data_s1)");

    //----------------------------------------------------------------------
    // SVA-AD-02: TX DDR high-half data integrity (posedge preponed)
    //   At posedge, xgmii_txd_o holds the previous negedge-driven high half.
    //----------------------------------------------------------------------
    property p_tx_ddr_hi;
        @(posedge xgmii_clk) disable iff(!rst_n)
        xgmii_tx_valid_s2 |-> (xgmii_txd_o == xgmii_tx_data_s2[63:32]);
    endproperty
    a_tx_ddr_hi: assert property(p_tx_ddr_hi)
        else $error("SVA-AD-02: TX DDR hi-half != SDR[63:32]");

    //----------------------------------------------------------------------
    // SVA-AD-03: TX txc high-half mapping
    //----------------------------------------------------------------------
    property p_tx_txc_hi;
        @(posedge xgmii_clk) disable iff(!rst_n)
        xgmii_tx_valid_s2 |-> (xgmii_txc_o == xgmii_tx_ctrl_s2[7:4]);
    endproperty
    a_tx_txc_hi: assert property(p_tx_txc_hi)
        else $error("SVA-AD-03: TX txc hi-half != ctrl[7:4]");

    //----------------------------------------------------------------------
    // SVA-AD-04: RX DDR→SDR combine integrity
    //   $rose+1 delay avoids active-region blocking-assignment race on pos_dly.
    //----------------------------------------------------------------------
    property p_rx_ddr_combine;
        @(posedge xgmii_clk) disable iff(!rst_n)
        $rose(xgmii_rx_captured) |=> (xgmii_rx_combined == {xgmii_rx_pos_dly, xgmii_rx_neg_cap});
    endproperty
    a_rx_ddr_combine: assert property(p_rx_ddr_combine)
        else $error("SVA-AD-04: RX combined != {pos_dly, neg_cap}");

    //----------------------------------------------------------------------
    // SVA-AD-05: RX rxc combine integrity
    //----------------------------------------------------------------------
    property p_rx_rxc_combine;
        @(posedge xgmii_clk) disable iff(!rst_n)
        $rose(xgmii_rx_captured) |=> (xgmii_rxc_combined == {xgmii_rxc_pos_dly, xgmii_rxc_neg_cap});
    endproperty
    a_rx_rxc_combine: assert property(p_rx_rxc_combine)
        else $error("SVA-AD-05: RX rxc combined != {rxc_pos_dly, rxc_neg_cap}");

    //----------------------------------------------------------------------
    // SVA-AD-06: tx_valid_o gated — $past(tx_valid_o) guards first post-rst cycle
    //   tx_valid_o <= $past(mac_tx_valid_s2) && $past(tx_ready_i)
    //   Only checks after pipeline is stable (tx_valid_o was also 1 last cycle).
    //----------------------------------------------------------------------
    property p_tx_valid_gate;
        @(posedge mac_clk) disable iff(!rst_n)
        tx_valid_o && $past(tx_valid_o) |-> $past(tx_ready_i);
    endproperty
    a_tx_valid_gate: assert property(p_tx_valid_gate)
        else $error("SVA-AD-06: tx_valid_o=1 but tx_ready_i was 0");

    //----------------------------------------------------------------------
    // SVA-AD-07: rx_ready_o asserted 4 cycles after rst_n release
    //----------------------------------------------------------------------
    property p_rx_ready_timing;
        @(posedge mac_clk) disable iff(!rst_n)
        ready_cnt == 3 |=> rx_ready_o;
    endproperty
    a_rx_ready_timing: assert property(p_rx_ready_timing)
        else $error("SVA-AD-07: rx_ready_o not asserted after 3 cycles");

    //----------------------------------------------------------------------
    // Cover properties (XSim 2020.2 warns but keeps for lint/formal)
    //----------------------------------------------------------------------
    c_tx_ddr_lo:  cover property(@(negedge xgmii_clk) xgmii_tx_valid_s2 && (xgmii_txd_o != 0));
    c_tx_ddr_hi:  cover property(@(posedge xgmii_clk) xgmii_tx_valid_s2 && (xgmii_txd_o != 0));
    c_rx_ddr_cap: cover property(@(posedge xgmii_clk) $rose(xgmii_rx_captured));
    c_valid_gate: cover property(@(posedge mac_clk) tx_ready_i && tx_valid_o);
    c_rx_ready:   cover property(@(posedge mac_clk) rx_ready_o);

`endif

endmodule
