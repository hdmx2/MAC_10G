`timescale 1ns / 1ps
//=============================================================================
// tb_stats_cdc_bridge_mi058c5.sv — MI-058-C5 TDD RED
//   验证 stats_cdc_bridge (CSR 读接口 CDC 握手桥):
//     TC1: 读请求 → 握手完成 → 返回正确数据
//     TC2: 读请求期间 addr 稳定, 数据一致
//     TC3: 连续两次读返回不同快照
//     TC4: 非读期间 ack=0
//     TC5: 复位清零
//   P1-031: stats_collector(pcs_clk) ↔ csr_reg_map(s_axi_aclk) 读接口 CDC
//=============================================================================
module tb_stats_cdc_bridge_mi058c5;

    localparam AXI_CLK_PERIOD = 10.0;  // s_axi_aclk 100 MHz
    localparam PCS_CLK_PERIOD = 3.1;   // pcs_clk 322 MHz

    logic s_axi_aclk, pcs_clk, rst_n;

    // s_axi_aclk 侧 (CSR master 侧)
    logic        rd_req;       // 读请求 (电平, 读期间保持)
    logic [31:0] rd_addr;
    logic [31:0] rd_data;      // 返回数据
    logic        rd_ack;       // 读完成

    // pcs_clk 侧 (stats_collector 侧)
    logic        stats_capture;   // 触发 stats_collector 影子捕获
    logic [31:0] stats_addr;
    logic [31:0] stats_rd_data;   // stats_collector 返回的影子数据
    logic        stats_rd_valid;  // stats_collector 数据有效

    integer pass = 0;
    integer fail = 0;

    task check(input cond, input [255:0] msg);
        begin
            if (cond) pass = pass + 1;
            else begin fail = fail + 1; $error("FAIL: %0s", msg); end
        end
    endtask

    // 时钟
    initial s_axi_aclk = 0;
    initial pcs_clk = 0;
    always #(AXI_CLK_PERIOD/2) s_axi_aclk = ~s_axi_aclk;
    always #(PCS_CLK_PERIOD/2) pcs_clk = ~pcs_clk;

    // DUT
    stats_cdc_bridge u_dut (
        .s_axi_aclk     (s_axi_aclk),
        .s_axi_rst_n    (rst_n),
        .rd_req_i       (rd_req),
        .rd_addr_i      (rd_addr),
        .rd_data_o      (rd_data),
        .rd_ack_o       (rd_ack),

        .pcs_clk        (pcs_clk),
        .pcs_rst_n      (rst_n),
        .stats_capture_o(stats_capture),
        .stats_addr_o   (stats_addr),
        .stats_rd_data_i(stats_rd_data),
        .stats_rd_valid_i(stats_rd_valid)
    );

    // 模拟 stats_collector 响应: 收到 capture → 1 周期后返回数据 + valid
    // MI-067: 地址按 12-bit 全地址译码 (原只比较 [5:0], 0x400/0x500/0x5F0 会被折叠)
    always @(posedge pcs_clk or negedge rst_n) begin
        if (!rst_n) begin
            stats_rd_data  <= 32'h0;
            stats_rd_valid <= 1'b0;
        end else begin
            stats_rd_valid <= 1'b0;
            if (stats_capture) begin
                // 模拟影子寄存器: 根据 12-bit 地址返回不同数据
                case (stats_addr[11:0])
                    12'h400: stats_rd_data <= 32'hDEAD_BEEF;
                    12'h408: stats_rd_data <= 32'h1234_5678;
                    12'h410: stats_rd_data <= 32'hAAAA_BBBB;
                    12'h5F0: stats_rd_data <= 32'h0000_00A5;  // 溢出状态
                    default: stats_rd_data <= 32'h0000_0000;
                endcase
                stats_rd_valid <= 1'b1;
            end
        end
    end

    // 复位
    initial begin
        rst_n = 0;
        rd_req = 0;
        rd_addr = 0;
        #(AXI_CLK_PERIOD*5);
        rst_n = 1;
        #(AXI_CLK_PERIOD*3);
    end

    // 测试序列
    initial begin
        @(posedge rst_n);
        #(AXI_CLK_PERIOD*3);

        // === TC1: 读 0x400 → 返回 0xDEAD_BEEF ===
        $display("\n=== TC1: 读 0x400 → 0xDEAD_BEEF ===");
        @(posedge s_axi_aclk);
        rd_addr = 32'h0000_0400;
        rd_req  = 1;
        // 等待 ack
        wait(rd_ack);
        @(posedge s_axi_aclk);
        check(rd_data == 32'hDEAD_BEEF, "TC1: 数据 = 0xDEAD_BEEF");
        rd_req = 0;
        #(AXI_CLK_PERIOD*3);
        check(rd_ack == 1'b0, "TC1: ack 复位");

        // === TC2: 读 0x408 → 返回 0x1234_5678 ===
        $display("\n=== TC2: 读 0x408 → 0x1234_5678 ===");
        @(posedge s_axi_aclk);
        rd_addr = 32'h0000_0408;
        rd_req  = 1;
        wait(rd_ack);
        @(posedge s_axi_aclk);
        check(rd_data == 32'h1234_5678, "TC2: 数据 = 0x1234_5678");
        rd_req = 0;
        #(AXI_CLK_PERIOD*3);

        // === TC3: 连续两次读 ===
        $display("\n=== TC3: 连续两次读 ===");
        @(posedge s_axi_aclk);
        rd_addr = 32'h0000_0400;
        rd_req  = 1;
        wait(rd_ack);
        @(posedge s_axi_aclk);
        check(rd_data == 32'hDEAD_BEEF, "TC3a: 第一次读 = 0xDEAD_BEEF");
        rd_req = 0;
        #(AXI_CLK_PERIOD*2);
        @(posedge s_axi_aclk);
        rd_addr = 32'h0000_0410;
        rd_req  = 1;
        wait(rd_ack);
        @(posedge s_axi_aclk);
        check(rd_data == 32'hAAAA_BBBB, "TC3b: 第二次读 = 0xAAAA_BBBB");
        rd_req = 0;
        #(AXI_CLK_PERIOD*3);

        // === TC6: 12-bit 全地址 (0x5F0 与 0x430 不再折叠) ===
        $display("\n=== TC6: 12-bit 全地址 0x5F0 ===");
        @(posedge s_axi_aclk);
        rd_addr = 32'h0000_05F0;
        rd_req  = 1;
        wait(rd_ack);
        @(posedge s_axi_aclk);
        check(rd_data == 32'h0000_00A5, "TC6: 0x5F0 读回溢出状态");
        rd_req = 0;
        #(AXI_CLK_PERIOD*3);

        // === TC4: 非读期间 ack=0 ===
        $display("\n=== TC4: 非读期间 ack=0 ===");
        check(rd_ack == 1'b0, "TC4: 非读期间 ack=0");

        // === TC5: 复位清零 ===
        $display("\n=== TC5: 复位清零 ===");
        rst_n = 0;
        #(AXI_CLK_PERIOD*3);
        check(rd_ack == 1'b0, "TC5: 复位后 ack=0");
        check(rd_data == 32'h0, "TC5: 复位后 data=0");
        rst_n = 1;
        #(AXI_CLK_PERIOD*3);

        $display("\n========================================");
        $display("stats_cdc_bridge TB: PASS=%0d FAIL=%0d", pass, fail);
        $display("========================================");
        if (fail == 0) $display("ALL TESTS PASSED");
        else begin
            $display("SOME TESTS FAILED");
            $fatal(1, "stats_cdc_bridge TB: %0d failure(s)", fail);
        end
        $finish;
    end

    // 超时保护
    initial begin
        #(AXI_CLK_PERIOD*500);
        $display("[FAIL] TIMEOUT");
        $fatal(1, "tb_stats_cdc_bridge_mi058c5: TIMEOUT");
    end

endmodule
