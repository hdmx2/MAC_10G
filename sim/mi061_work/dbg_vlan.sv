// 临时调试: 监视 vlan_tag_10g 输入输出 (仅 TC2 场景)
`timescale 1ns/1ps
module dbg_vlan;
    logic clk, rst_n, data_valid_i, data_valid_o;
    logic [63:0] data_i, data_o;
    logic [7:0] keep_i, keep_o;
    logic [1:0] vlan_mode_i;
    logic [15:0] vlan_tag_i;

    vlan_tag_10g dut (.*);

    always #3.2 clk = ~clk;

    always_ff @(posedge clk) begin
        if (data_valid_i)
            $display("[%0t] IN  d=%h k=%h mode=%b cnt=?", $time, data_i, keep_i, vlan_mode_i);
        if (data_valid_o)
            $display("[%0t] OUT d=%h k=%h", $time, data_o, keep_o);
    end

    initial begin
        clk=0; rst_n=0; data_valid_i=0; data_i=0; keep_i=0;
        vlan_mode_i=2'b01; vlan_tag_i=16'h2037;
        repeat(5) @(posedge clk); rst_n<=1; @(posedge clk);
        // 80B 帧: 10 拍全数据 (控制语义 keep=0)
        for (int b=0;b<10;b++) begin
            @(posedge clk);
            data_valid_i<=1; data_i<=64'h1111111100000000 + b; keep_i<=8'h00;
        end
        @(posedge clk); data_valid_i<=0; data_i<=0; keep_i<=8'hFF;
        repeat(6) @(posedge clk);
        $finish;
    end
endmodule
