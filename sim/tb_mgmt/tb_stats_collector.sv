`timescale 1ns / 1ps
//===========================================================================
// Testbench:  tb_stats_collector
// Phase:      REFACTOR — MI-067 后按 12-bit 全地址与清零/溢出接口更新
//   - 地址窗口: STATS 区 0x400-0x5FF (原 0x00-0x3F 的 6-bit 索引已废弃)
//   - 新增端口: clr_all_i / clr_ovf_i / csr_rd_valid_o
//   - 新增 TC: 软件清零、溢出状态回读(0x5F0 不再与 0x430 折叠)
//===========================================================================
module tb_stats_collector;

    // Register addresses (MI-067: 全 12-bit 地址, 与 csr_reg_map STATS 区对齐)
    localparam ADDR_RX_BLOCK_CNT_LO  = 12'h400;
    localparam ADDR_RX_BLOCK_CNT_HI  = 12'h404;
    localparam ADDR_RX_VALID_CNT_LO  = 12'h408;
    localparam ADDR_RX_VALID_CNT_HI  = 12'h40C;
    localparam ADDR_RX_INVALID_CNT_LO = 12'h410;
    localparam ADDR_RX_INVALID_CNT_HI = 12'h414;
    localparam ADDR_HI_BER_CNT_LO    = 12'h418;
    localparam ADDR_HI_BER_CNT_HI    = 12'h41C;
    localparam ADDR_LOCK_LOSS_CNT_LO = 12'h420;
    localparam ADDR_LOCK_LOSS_CNT_HI = 12'h424;
    localparam ADDR_RESET_CNT        = 12'h428;
    localparam ADDR_LINK_UP_DUR_LO   = 12'h42C;
    localparam ADDR_LINK_UP_DUR_HI   = 12'h430;
    localparam ADDR_RX_BYTES_LO      = 12'h434;
    localparam ADDR_RX_BYTES_HI      = 12'h438;
    localparam ADDR_STATS_OVF        = 12'h5F0;

    logic         clk, rst_n;
    logic         rx_block_valid, rx_block_invalid;
    logic         hi_ber_event, lock_loss_event, reset_event;
    logic         link_up;
    logic [5:0]   rx_block_bytes;
    logic         clr_all_i, clr_ovf_i;
    logic         csr_wr_en, csr_rd_en;
    logic [31:0]  csr_addr, csr_wr_data, csr_rd_data;
    logic         csr_rd_valid;

    stats_collector u_dut (
        .clk(clk), .rst_n(rst_n),
        .rx_block_valid(rx_block_valid),
        .rx_block_invalid(rx_block_invalid),
        .hi_ber_event(hi_ber_event),
        .lock_loss_event(lock_loss_event),
        .reset_event(reset_event),
        .link_up(link_up),
        .rx_block_bytes(rx_block_bytes),
        .clr_all_i(clr_all_i),
        .clr_ovf_i(clr_ovf_i),
        .csr_wr_en(csr_wr_en), .csr_rd_en(csr_rd_en),
        .csr_addr(csr_addr), .csr_wr_data(csr_wr_data),
        .csr_rd_data(csr_rd_data),
        .csr_rd_valid_o(csr_rd_valid)
    );

    always #5 clk = ~clk;

    integer pass_cnt, fail_cnt;

    task automatic check(input string tc, input logic cond, input string msg);
        if (cond) begin
            $display("  [TC PASS] %s — %s", tc, msg);
            pass_cnt++;
        end else begin
            $display("  [TC FAIL] %s — %s", tc, msg);
            fail_cnt++;
        end
    endtask

    task automatic csr_read(input logic [31:0] addr, output logic [31:0] data);
        @(posedge clk);
        csr_rd_en = 1'b1;
        csr_addr  = addr;
        @(posedge clk); #1;
        data      = csr_rd_data;
        csr_rd_en = 1'b0;
    endtask

    // Read a 64-bit counter pair (lo first, then hi)
    task automatic read64(input logic [31:0] addr_lo, output logic [63:0] data);
        logic [31:0] lo, hi;
        csr_read(addr_lo, lo);
        csr_read(addr_lo + 4, hi);
        data = {hi, lo};
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        {rx_block_valid, rx_block_invalid, hi_ber_event, lock_loss_event, reset_event, link_up} = '0;
        rx_block_bytes = '0;
        clr_all_i = 0; clr_ovf_i = 0;
        csr_wr_en = 0; csr_rd_en = 0; csr_addr = '0; csr_wr_data = '0;
        pass_cnt = 0; fail_cnt = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        $display("=== GREEN PHASE: All TC should PASS ===");

        // ---------------------------------------------------
        // TC01: Reset clears all counters
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            csr_read(ADDR_RX_BLOCK_CNT_LO, rdata);
            check("TC01", rdata == 32'h0, "rx_block_cnt_lo = 0 after reset");
            csr_read(ADDR_RESET_CNT, rdata);
            check("TC01", rdata == 32'h0, "reset_cnt = 0 after reset");
        end

        // ---------------------------------------------------
        // TC02: rx_block_valid increments rx_block_cnt + rx_valid_block_cnt + rx_total_bytes
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            // Pulse valid + bytes (6-bit port max 63, use 32)
            rx_block_bytes = 6'd32;
            repeat(3) begin
                @(posedge clk); #1;
                rx_block_valid  = 1'b1;
                @(posedge clk); #1;
                rx_block_valid  = 1'b0;
            end
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC02", val == 3, "rx_block_cnt = 3");
            read64(ADDR_RX_VALID_CNT_LO, val);
            check("TC02", val == 3, "rx_valid_block_cnt = 3");
            read64(ADDR_RX_BYTES_LO, val);
            check("TC02", val == 96, "rx_total_bytes = 3*32=96");
        end

        // ---------------------------------------------------
        // TC03: rx_block_invalid increments rx_block_cnt + rx_invalid_block_cnt
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            repeat(2) begin
                @(posedge clk); #1;
                rx_block_invalid = 1'b1;
                @(posedge clk); #1;
                rx_block_invalid = 1'b0;
            end
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC03", val == 5, "rx_block_cnt = 3+2=5 (accumulated)");
            read64(ADDR_RX_INVALID_CNT_LO, val);
            check("TC03", val == 2, "rx_invalid_block_cnt = 2");
        end

        // ---------------------------------------------------
        // TC04: hi_ber_event increments hi_ber_cnt
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            @(posedge clk); #1; hi_ber_event = 1'b1;
            @(posedge clk); #1; hi_ber_event = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_HI_BER_CNT_LO, val);
            check("TC04", val == 1, "hi_ber_cnt = 1");
        end

        // ---------------------------------------------------
        // TC05: Event between reads → subsequent capture reflects increment
        // ---------------------------------------------------
        begin
            logic [63:0] val1, val2;
            read64(ADDR_RX_BLOCK_CNT_LO, val1);
            // Pulse one more valid block between reads
            @(posedge clk); #1; rx_block_valid = 1'b1;
            @(posedge clk); #1; rx_block_valid = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val2);
            check("TC05", val2 == val1 + 1, "counter incremented on re-read after event");
        end

        // ---------------------------------------------------
        // TC06: lock_loss_event increments lock_loss_cnt
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            @(posedge clk); #1; lock_loss_event = 1'b1;
            @(posedge clk); #1; lock_loss_event = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_LOCK_LOSS_CNT_LO, val);
            check("TC06", val == 1, "lock_loss_cnt = 1");
        end

        // ---------------------------------------------------
        // TC07: reset_event increments reset_cnt
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            @(posedge clk); #1; reset_event = 1'b1;
            @(posedge clk); #1; reset_event = 1'b0;
            repeat(2) @(posedge clk);
            csr_read(ADDR_RESET_CNT, rdata);
            check("TC07", rdata == 1, "reset_cnt = 1");
        end

        // ---------------------------------------------------
        // TC08: link_up_duration counter increments when link_up=1
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            // Align to posedge, then pulse link_up for 5 full cycles
            @(posedge clk);
            link_up = 1'b1;
            repeat(5) @(posedge clk);
            link_up = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_LINK_UP_DUR_LO, val);
            check("TC08", val == 5, "link_up_duration = 5");
        end

        // ---------------------------------------------------
        // TC09: 溢出状态寄存器 0x5F0 独立寻址 (不再与 6-bit 折叠地址混叠)
        //   MI-067 前只比较 csr_addr[5:0]: 0x5F0→0x30 与 link_up_duration_hi
        //   同址, 溢出状态无法回读。现按 12-bit 译码, 0x5F0 只返回 ovf_flags。
        // ---------------------------------------------------
        begin
            logic [31:0] ovf_rd, hi_rd, hole_rd;
            csr_read(ADDR_STATS_OVF, ovf_rd);
            csr_read(ADDR_LINK_UP_DUR_HI, hi_rd);
            check("TC09", ovf_rd == 32'h0, "0x5F0 未溢出时读 0");
            // 0x530 在 STATS 区但未定义 → 必须读 0 (不是被截断成 0x30 的计数器)
            csr_read(12'h530, hole_rd);
            check("TC09", hole_rd == 32'h0, "0x530 未定义地址读 0 (无地址折叠)");
            check("TC09", ovf_rd[31:8] == 24'h0, "0x5F0 高位补 0 (只低 8 位为标志)");
            $display("  0x5F0=0x%08x 0x430=0x%08x 0x530=0x%08x", ovf_rd, hi_rd, hole_rd);
        end

        // ---------------------------------------------------
        // TC10: clr_all_i 清零全部计数器与影子
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            @(posedge clk); #1; clr_all_i = 1'b1;
            @(posedge clk); #1; clr_all_i = 1'b0;
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC10", val == 64'h0, "clr_all_i 后 rx_block_cnt=0");
            read64(ADDR_RX_VALID_CNT_LO, val);
            check("TC10", val == 64'h0, "clr_all_i 后 rx_valid_block_cnt=0");
            read64(ADDR_RX_BYTES_LO, val);
            check("TC10", val == 64'h0, "clr_all_i 后 rx_total_bytes=0");
            read64(ADDR_LINK_UP_DUR_LO, val);
            check("TC10", val == 64'h0, "clr_all_i 后 link_up_duration=0");
        end

        // ---------------------------------------------------
        // TC11: clr_ovf_i 只清溢出标志, 不影响计数器
        // ---------------------------------------------------
        begin
            logic [63:0] val;
            logic [31:0] ovf_rd;
            rx_block_bytes = 6'd8;
            repeat(2) begin
                @(posedge clk); #1; rx_block_valid = 1'b1;
                @(posedge clk); #1; rx_block_valid = 1'b0;
            end
            repeat(2) @(posedge clk);
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC11", val == 64'd2, "clr_ovf 前 rx_block_cnt=2");
            @(posedge clk); #1; clr_ovf_i = 1'b1;
            @(posedge clk); #1; clr_ovf_i = 1'b0;
            repeat(2) @(posedge clk);
            csr_read(ADDR_STATS_OVF, ovf_rd);
            check("TC11", ovf_rd == 32'h0, "clr_ovf_i 后溢出标志=0");
            read64(ADDR_RX_BLOCK_CNT_LO, val);
            check("TC11", val == 64'd2, "clr_ovf_i 不清计数器 (rx_block_cnt 保持 2)");
        end

        // ---------------------------------------------------
        // TC12: 读有效脉冲 csr_rd_valid_o 覆盖整个 STATS 区 (含 0x5F0)
        //   桥依赖该脉冲, 只覆盖 0x400-0x43F 会让 0x5F0 读挂死
        // ---------------------------------------------------
        begin
            logic v1, v2;
            @(posedge clk); #1; csr_rd_en = 1'b1; csr_addr = ADDR_RX_BLOCK_CNT_LO;
            @(posedge clk); #1; v1 = csr_rd_valid; csr_rd_en = 1'b0;
            @(posedge clk); #1;                                 // 读脉冲撤销
            @(posedge clk); #1; csr_rd_en = 1'b1; csr_addr = ADDR_STATS_OVF;
            @(posedge clk); #1; v2 = csr_rd_valid; csr_rd_en = 1'b0;
            repeat(2) @(posedge clk);
            check("TC12", v1 == 1'b1, "0x400 读返回 rd_valid");
            check("TC12", v2 == 1'b1, "0x5F0 读返回 rd_valid");
        end

        $display("=== RESULT: %0d PASS, %0d FAIL ===", pass_cnt, fail_cnt);
        if (fail_cnt != 0) $display("GREEN PHASE: SOME TESTS FAILED");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_stats_collector: %0d check(s) FAILED", fail_cnt);
        $finish;
    end

endmodule
