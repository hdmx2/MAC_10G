// WBS-5-C.3 clock_monitor - GREEN
// Clock loss detector: monitors xgmii_clk, pcs_clk, s_axi_aclk
// Architecture: edge-detect on clk_i domain → period counter → loss counter → output
// Parameters: CLK_LOST_THRESH=100, MONITOR_PERIOD=1000

`timescale 1ns/1ps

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
    logic xgmii_d1, xgmii_d2;
    logic pcs_d1,   pcs_d2;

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
            end

            // Outputs (registered, 1-cycle delay from loss counters)
            clk_lost_o[0] <= (xgmii_lost_cnt >= CLK_LOST_THRESH);
            clk_lost_o[1] <= (pcs_lost_cnt >= CLK_LOST_THRESH);
            clk_lost_o[2] <= 1'b0;  // s_axi_aclk self-monitor N/A in single-clock sim
            failsafe_o     <= |{clk_lost_o[1:0], 1'b0};
        end
    end

endmodule
