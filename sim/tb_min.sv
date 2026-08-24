`timescale 1ns / 1ps
//=============================================================================
// tb_min.sv — Minimal smoke testbench (MI-060-G fix: repaired syntax error)
// Original single-line file had malformed escapes ('\(\" "DONE\)') causing
// VRFC 10-4982 syntax error near '"'. Replaced with a clean, compilable TB.
//=============================================================================
module tb_min;
    logic clk = 1'b0;
    always #5 clk = ~clk;
    initial begin
        repeat(100) @(posedge clk);
        $display("DONE");
        $finish;
    end
endmodule
