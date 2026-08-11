// WBS-5-C.3 clock_monitor - RED stub
// Clock loss detector: monitors xgmii_clk, pcs_clk, s_axi_aclk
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
    output logic [2:0]  clk_lost_o,     // [0]=xgmii, [1]=pcs, [2]=axi
    output logic        failsafe_o
);

    always_ff @(posedge clk_i or negedge rst_n) begin
        if (!rst_n) begin
            clk_lost_o <= 3'b000;
            failsafe_o <= 1'b0;
        end else begin
            clk_lost_o <= 3'b000;
            failsafe_o <= 1'b0;
        end
    end

endmodule
