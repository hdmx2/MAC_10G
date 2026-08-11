// pcs_ber_monitor.sv — RED stub
// WBS-5-A.2: Sliding-window BER monitor
// DD §7

module pcs_ber_monitor #(
    parameter WINDOW_GRANULARITY = 21'd1048576,   // 2^20
    parameter WINDOW_DEPTH       = 17'd65536       // 2^16
) (
    input  logic        clk,
    input  logic        rst_n,

    // Error inputs
    input  logic        sh_invalid_i,
    input  logic        block_lock_i,
    input  logic        ctrl_err_i,
    input  logic        block_format_err_i,

    // Control
    input  logic        ber_mon_en_i,
    input  logic [15:0] ber_threshold_i,

    // Outputs
    output logic        hi_ber_o,
    output logic [31:0] window_err_cnt_o
);

    // RED stub: all outputs = 0
    assign hi_ber_o         = 1'b0;
    assign window_err_cnt_o = 32'd0;

endmodule
