`timescale 1ns / 1ps
// WBS-5-C.3 clock_monitor - GREEN
// Clock loss detector: monitors xgmii_clk, pcs_clk, s_axi_aclk
// Architecture: edge-detect on clk_i domain → period counter → loss counter → output
// Parameters: CLK_LOST_THRESH=100, MONITOR_PERIOD=1000

module clock_monitor #(
    parameter CLK_LOST_THRESH = 100,
    parameter MONITOR_PERIOD  = 1000
) (
    input  logic        clk_i,          // monitor clock (s_axi_aclk)
    input  logic        xgmii_clk_i,
    input  logic        pcs_clk_i,
    input  logic        rst_n,
    input  logic        enable_i,
    output logic [2:0]  clk_lost_o,     // [0]=xgmii, [1]=pcs, [2]=axi (reserved)
    output logic        failsafe_o
);

    // Edge detection registers (2-FF for clean sampling)
    // MI-051-B: 添加 ASYNC_REG 属性 (clock-as-data CDC, GJB 7400 defense-in-depth)
    (* ASYNC_REG = "TRUE" *) logic xgmii_d1;
    (* ASYNC_REG = "TRUE" *) logic xgmii_d2;
    (* ASYNC_REG = "TRUE" *) logic pcs_d1;
    (* ASYNC_REG = "TRUE" *) logic pcs_d2;

    // Period counter and toggle detection flags
    logic [31:0] period_cnt;
    logic        xgmii_toggle_seen;
    logic        pcs_toggle_seen;

    // Loss counters (incremented each period without toggle)
    logic [7:0]  xgmii_lost_cnt;
    logic [7:0]  pcs_lost_cnt;

    always_ff @(posedge clk_i or negedge rst_n) begin
        if (!rst_n) begin
            xgmii_d1          <= 1'b0;
            xgmii_d2          <= 1'b0;
            pcs_d1            <= 1'b0;
            pcs_d2            <= 1'b0;
            period_cnt        <= 32'd0;
            xgmii_toggle_seen <= 1'b0;
            pcs_toggle_seen   <= 1'b0;
            xgmii_lost_cnt    <= 8'd0;
            pcs_lost_cnt      <= 8'd0;
            clk_lost_o        <= 3'b000;
            failsafe_o        <= 1'b0;
        end else begin
            // 2-FF edge detection pipeline
            xgmii_d1 <= xgmii_clk_i;
            xgmii_d2 <= xgmii_d1;
            pcs_d1   <= pcs_clk_i;
            pcs_d2   <= pcs_d1;

            if (enable_i) begin
                // Detect edges (d1 ^ d2 = 1 when clock toggled since last clk_i sample)
                if (xgmii_d1 ^ xgmii_d2)
                    xgmii_toggle_seen <= 1'b1;
                if (pcs_d1 ^ pcs_d2)
                    pcs_toggle_seen <= 1'b1;

                // Period counter
                if (period_cnt >= MONITOR_PERIOD - 1) begin
                    period_cnt <= 32'd0;

                    // Check xgmii: no toggle seen → increment loss counter
                    if (!xgmii_toggle_seen) begin
                        if (xgmii_lost_cnt < CLK_LOST_THRESH)
                            xgmii_lost_cnt <= xgmii_lost_cnt + 8'd1;
                    end else begin
                        xgmii_lost_cnt <= 8'd0;
                    end

                    // Check pcs
                    if (!pcs_toggle_seen) begin
                        if (pcs_lost_cnt < CLK_LOST_THRESH)
                            pcs_lost_cnt <= pcs_lost_cnt + 8'd1;
                    end else begin
                        pcs_lost_cnt <= 8'd0;
                    end

                    // Clear toggle flags for next period
                    xgmii_toggle_seen <= 1'b0;
                    pcs_toggle_seen   <= 1'b0;
                end else begin
                    period_cnt <= period_cnt + 32'd1;
                end
            end else begin
                // Disabled: hold in reset state
                period_cnt        <= 32'd0;
                xgmii_toggle_seen <= 1'b0;
                pcs_toggle_seen   <= 1'b0;
                xgmii_lost_cnt    <= 8'd0;
                pcs_lost_cnt      <= 8'd0;
                clk_lost_o        <= 3'b000;
                failsafe_o        <= 1'b0;
            end

            // Outputs (registered) - only update when enabled
            if (enable_i) begin
                clk_lost_o[0] <= (xgmii_lost_cnt >= CLK_LOST_THRESH);
                clk_lost_o[1] <= (pcs_lost_cnt >= CLK_LOST_THRESH);
                clk_lost_o[2] <= 1'b0;  // s_axi_aclk self-monitor N/A in single-clock sim
                failsafe_o     <= |{clk_lost_o[1:0], 1'b0};
            end
        end
    end

`ifdef XSIM
    // ============================================================
    // SVA Assertions
    // ============================================================

    // SVA-01: xgmii loss rises only when loss counter at threshold
    property a_xgmii_loss_rise;
        @(posedge clk_i) disable iff(!rst_n)
        $rose(clk_lost_o[0]) |-> xgmii_lost_cnt >= CLK_LOST_THRESH;
    endproperty
    sva_xgmii_loss_rise: assert property(a_xgmii_loss_rise);

    // SVA-02: pcs loss rises only when loss counter at threshold
    property a_pcs_loss_rise;
        @(posedge clk_i) disable iff(!rst_n)
        $rose(clk_lost_o[1]) |-> pcs_lost_cnt >= CLK_LOST_THRESH;
    endproperty
    sva_pcs_loss_rise: assert property(a_pcs_loss_rise);

    // SVA-03: xgmii loss falls only when counter reset (toggle seen)
    property a_xgmii_loss_fall;
        @(posedge clk_i) disable iff(!rst_n)
        $fell(clk_lost_o[0]) |-> xgmii_lost_cnt == 0;
    endproperty
    sva_xgmii_loss_fall: assert property(a_xgmii_loss_fall);

    // SVA-04: pcs loss falls only when counter reset (toggle seen)
    property a_pcs_loss_fall;
        @(posedge clk_i) disable iff(!rst_n)
        $fell(clk_lost_o[1]) |-> pcs_lost_cnt == 0;
    endproperty
    sva_pcs_loss_fall: assert property(a_pcs_loss_fall);

    // SVA-05: failsafe_o tracks clk_lost (1-cycle pipeline delay)
    property a_failsafe_or;
        @(posedge clk_i) disable iff(!rst_n)
        failsafe_o == $past(clk_lost_o[0] || clk_lost_o[1]);
    endproperty
    sva_failsafe_or: assert property(a_failsafe_or);

    // SVA-06: disabled → clk_lost cleared next cycle
    property a_disabled_clear;
        @(posedge clk_i) disable iff(!rst_n)
        !enable_i |=> clk_lost_o == 3'b000;
    endproperty
    sva_disabled_clear: assert property(a_disabled_clear);

    // SVA-07: toggle seen → loss won't rise in next period boundary
    property a_xgmii_no_false;
        @(posedge clk_i) disable iff(!rst_n)
        xgmii_toggle_seen |=> !$rose(clk_lost_o[0]);
    endproperty
    sva_xgmii_no_false: assert property(a_xgmii_no_false);

    // ============================================================
    // Cover Properties
    // ============================================================
    c_xgmii_lost:  cover property(@(posedge clk_i) clk_lost_o[0]);
    c_pcs_lost:    cover property(@(posedge clk_i) clk_lost_o[1]);
    c_recovery:    cover property(@(posedge clk_i) $fell(clk_lost_o[0]) || $fell(clk_lost_o[1]));
    c_failsafe:    cover property(@(posedge clk_i) failsafe_o);
    c_disabled:    cover property(@(posedge clk_i) !enable_i && !clk_lost_o[0] && !clk_lost_o[1]);
`endif

endmodule
