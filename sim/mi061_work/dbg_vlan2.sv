// 临时调试 2: 复现 tb_vlan_tag TC2 的精确驱动 (80B pkt, insert)
`timescale 1ns/1ps
module dbg_vlan2;
    logic clk, rst_n, data_valid_i, data_valid_o;
    logic [63:0] data_i, data_o;
    logic [7:0] keep_i, keep_o;
    logic [1:0] vlan_mode_i;
    logic [15:0] vlan_tag_i;

    vlan_tag_10g dut (.*);

    always #3.2 clk = ~clk;

    function automatic void gen_pkt(ref byte pkt[], input int dlen);
        pkt = new[dlen];
        pkt[0]=8'h00; pkt[1]=8'h11; pkt[2]=8'h22; pkt[3]=8'h33; pkt[4]=8'h44; pkt[5]=8'h55;
        pkt[6]=8'hAA; pkt[7]=8'hBB; pkt[8]=8'hCC; pkt[9]=8'hDD; pkt[10]=8'hEE; pkt[11]=8'hFF;
        pkt[12]=8'h08; pkt[13]=8'h00;
        for (int i=14;i<dlen;i++) pkt[i]=i[7:0];
    endfunction

    int collected = 0;
    always_ff @(posedge clk) begin
        if (data_valid_o) begin
            for (int j=0;j<8;j++) if (!keep_o[j]) collected++;
            $display("[%0t] OUT d=%h k=%h (cum=%0d)", $time, data_o, keep_o, collected);
        end
    end

    byte pkt[];
    initial begin
        clk=0; rst_n=0; data_valid_i=0; data_i=0; keep_i=0;
        vlan_mode_i=2'b01; vlan_tag_i=16'h2037;
        repeat(5) @(posedge clk); rst_n<=1; @(posedge clk);
        gen_pkt(pkt, 80);
        vlan_mode_i<=2'b01; vlan_tag_i<=16'h2037;
        for (int idx=0; idx<80; idx+=8) begin
            automatic logic [63:0] beat = '0;
            for (int j=0;j<8;j++) beat[j*8+:8] = pkt[idx+j];
            @(posedge clk);
            data_valid_i<=1; data_i<=beat; keep_i<=8'h00;
        end
        @(posedge clk); data_valid_i<=0; data_i<=0; keep_i<=8'hFF;
        repeat(6) @(posedge clk);
        $display("TOTAL collected=%0d (expect 84)", collected);
        $finish;
    end
endmodule
