module tb_min;
    logic clk = 0;
    always #5 clk = ~clk;
    initial begin
        repeat(100) @(posedge clk);
        $display("DONE");
        $finish;
    end
endmodule
