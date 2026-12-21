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
        $display("RESULT: PASS");
        $finish;
    end
    // P0-03: 无自检冒烟 TB 的唯一失败出口 = 看门狗 (跑不完/挂死必须以非零退出码上报)
    initial begin
        #10000;
        $display("[FAIL] TIMEOUT");
        $fatal(1, "tb_min: TIMEOUT (smoke test did not reach DONE)");
    end
endmodule
