// MI-064: 补齐时间精度声明 (与其他 TB 一致), 避免混合 timescale 报错
`timescale 1ns / 1ps
//===========================================================================
// Testbench:  tb_csr_reg_map
// Phase:      REFACTOR — SVA + cover properties, regression verify
//===========================================================================
module tb_csr_reg_map;

    // Address map from CSR_Register_Map.md
    localparam ADDR_PCS_CTRL       = 12'h000;
    localparam ADDR_PCS_STATUS     = 12'h004;
    localparam ADDR_PCS_VERSION    = 12'h008;
    localparam ADDR_PCS_BER_CONFIG = 12'h00C;
    localparam ADDR_PCS_BER_STATUS = 12'h010;
    localparam ADDR_PMA_CTRL       = 12'h100;
    localparam ADDR_PMA_STATUS     = 12'h104;
    localparam ADDR_MDIO_CTRL      = 12'h200;
    localparam ADDR_MDIO_DATA      = 12'h204;
    localparam ADDR_MDIO_STATUS    = 12'h208;
    localparam ADDR_INTR_STATUS    = 12'h300;
    localparam ADDR_INTR_ENABLE    = 12'h304;
    localparam ADDR_INTR_SET       = 12'h308;
    localparam ADDR_INTR_CLEAR     = 12'h30C;
    localparam ADDR_STATS_BASE     = 12'h400;
    // MI-059-C3 / P2-017: MAC 区域寄存器 (0x600-0x60F)
    localparam ADDR_MAC_ADDR_LOW   = 12'h600;  // mac_addr[31:0]
    localparam ADDR_MAC_ADDR_HIGH  = 12'h604;  // mac_addr[47:32] in bits[15:0]
    localparam ADDR_HASH_TABLE_LOW = 12'h608;  // hash_table[31:0]
    localparam ADDR_HASH_TABLE_HIGH= 12'h60C;  // hash_table[63:32]

    logic         clk, rst_n;
    logic         bus_wr_en, bus_rd_en;
    logic [11:0]  bus_addr;
    logic [31:0]  bus_wr_data, bus_rd_data;

    // Status mirror inputs
    logic         block_lock, hi_ber, pcs_ready, pll_locked;
    logic         tx_resetdone, rx_resetdone, link_up;
    logic [2:0]   reset_fsm_state;

    // Stats interface
    logic         stats_csr_rd_en;
    logic [31:0]  stats_csr_addr, stats_csr_rd_data;

    // Intr interface
    logic         intr_csr_wr_en, intr_csr_rd_en;
    logic [31:0]  intr_csr_addr, intr_csr_wr_data, intr_csr_rd_data;

    // MDIO interface
    logic         mdio_start, mdio_busy, mdio_done, mdio_err;
    logic [1:0]   mdio_op;
    logic [4:0]   mdio_phy_addr, mdio_devad;
    logic [15:0]  mdio_reg_addr, mdio_wr_data, mdio_rd_data;

    // MI-059-C3 / P2-017: MAC address filter config outputs
    logic [47:0]  mac_addr_o;
    logic [63:0]  hash_table_o;

    csr_reg_map u_dut (
        .clk(clk), .rst_n(rst_n),
        .bus_wr_en(bus_wr_en), .bus_rd_en(bus_rd_en),
        .bus_addr(bus_addr), .bus_wr_data(bus_wr_data),
        .bus_rd_data(bus_rd_data),
        .block_lock_i(block_lock), .hi_ber_i(hi_ber),
        .pcs_ready_i(pcs_ready), .pll_locked_i(pll_locked),
        .tx_resetdone_i(tx_resetdone), .rx_resetdone_i(rx_resetdone),
        .link_up_i(link_up), .reset_fsm_state_i(reset_fsm_state),
        .stats_csr_rd_en_o(stats_csr_rd_en),
        .stats_csr_addr_o(stats_csr_addr),
        .stats_csr_rd_data_i(stats_csr_rd_data),
        .intr_csr_wr_en_o(intr_csr_wr_en),
        .intr_csr_rd_en_o(intr_csr_rd_en),
        .intr_csr_addr_o(intr_csr_addr),
        .intr_csr_wr_data_o(intr_csr_wr_data),
        .intr_csr_rd_data_i(intr_csr_rd_data),
        .mdio_start_o(mdio_start), .mdio_op_o(mdio_op),
        .mdio_phy_addr_o(mdio_phy_addr), .mdio_devad_o(mdio_devad),
        .mdio_reg_addr_o(mdio_reg_addr), .mdio_wr_data_o(mdio_wr_data),
        .mdio_busy_i(mdio_busy), .mdio_done_i(mdio_done),
        .mdio_err_i(mdio_err), .mdio_rd_data_i(mdio_rd_data),
        // MI-059-C3 / P2-017
        .mac_addr_o(mac_addr_o),
        .hash_table_o(hash_table_o)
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

    task automatic bus_read(input logic [11:0] addr, output logic [31:0] data);
        // MI-059-C3d / LL-R-017: 在 posedge 后加 #1, 使 blocking 赋值离开
        //   always_ff 的 active region, 避免 DUT 在同一 posedge 看到混合旧/新值
        @(posedge clk); #1;
        bus_addr  = addr;
        bus_rd_en = 1'b1;
        @(posedge clk); #1;
        data      = bus_rd_data;
        bus_rd_en = 1'b0;
    endtask

    task automatic bus_write(input logic [11:0] addr, input logic [31:0] data);
        // MI-059-C3d / LL-R-017: 在 posedge 后加 #1, 使 blocking 赋值离开
        //   always_ff 的 active region, 避免 DUT 在同一 posedge 看到新 wr_en +
        //   旧 addr 的竞争条件 (曾导致写 MAC_ADDR_LOW 时误写 PCS_CTRL)
        @(posedge clk); #1;
        bus_addr    = addr;
        bus_wr_data = data;
        bus_wr_en   = 1'b1;
        @(posedge clk); #1;
        bus_wr_en   = 1'b0;
    endtask

    initial begin
        clk = 0; rst_n = 0;
        {bus_wr_en, bus_rd_en} = '0;
        bus_addr = '0; bus_wr_data = '0;
        {block_lock, hi_ber, pcs_ready, pll_locked} = '0;
        {tx_resetdone, rx_resetdone, link_up} = '0;
        reset_fsm_state = '0;
        stats_csr_rd_data = '0;
        intr_csr_rd_data  = '0;
        {mdio_busy, mdio_done, mdio_err} = '0;
        mdio_rd_data = '0;
        pass_cnt = 0; fail_cnt = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        $display("=== GREEN PHASE: All TC should PASS ===");

        // ---------------------------------------------------
        // TC01: Reset — all registers return 0
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_read(ADDR_PCS_CTRL, rdata);
            check("TC01", rdata == 32'h0, "PCS_CTRL = 0 after reset");
            bus_read(ADDR_PCS_VERSION, rdata);
            check("TC01", rdata == 32'h0101_0001, "PCS_VERSION = 0x0101_0001");
            bus_read(ADDR_PMA_STATUS, rdata);
            check("TC01", rdata == 32'h0, "PMA_STATUS = 0 after reset");
        end

        // ---------------------------------------------------
        // TC02: Write-Read — PCS_CTRL write preserves value
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_write(ADDR_PCS_CTRL, 32'h0000_0005);
            bus_read(ADDR_PCS_CTRL, rdata);
            check("TC02", rdata == 32'h0000_0005, "PCS_CTRL R/W round-trip");
        end

        // ---------------------------------------------------
        // TC02b (0011): sw_reset_pcs (bit5) 自清 — 写 1 后读回 0
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_write(ADDR_PCS_CTRL, 32'h0000_0020);
            bus_read(ADDR_PCS_CTRL, rdata);
            check("TC02b", rdata[5] == 1'b0, "PCS_CTRL[5] sw_reset self-clears");
        end

        // ---------------------------------------------------
        // TC03: PCS_STATUS mirrors live inputs
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            @(posedge clk);
            block_lock = 1'b1;
            pll_locked = 1'b1;
            link_up    = 1'b1;
            repeat(2) @(posedge clk);
            bus_read(ADDR_PCS_STATUS, rdata);
            check("TC03", rdata[0] == 1'b1, "block_lock=1");
            check("TC03", rdata[4] == 1'b1, "pll_locked=1");
            check("TC03", rdata[7] == 1'b1, "link_up=1");
        end

        // ---------------------------------------------------
        // TC04: PCS_VERSION returns V1.1 (0x0101_0001)
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_read(ADDR_PCS_VERSION, rdata);
            check("TC04", rdata == 32'h0101_0001, "VERSION = 0x0101_0001");
        end

        // ---------------------------------------------------
        // TC05: PMA_CTRL Write-Read
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_write(ADDR_PMA_CTRL, 32'h0000_000F);
            bus_read(ADDR_PMA_CTRL, rdata);
            check("TC05", rdata == 32'h0000_000F, "PMA_CTRL R/W round-trip");
        end

        // ---------------------------------------------------
        // TC06: MDIO — write CTRL triggers mdio_start
        // ---------------------------------------------------
        begin
            bus_write(ADDR_MDIO_CTRL, 32'h9000_0001);
            repeat(2) @(posedge clk);
            check("TC06", mdio_start == 1'b1, "mdio_start pulsed");
            check("TC06", mdio_op == 2'b01, "mdio_op = C22 Read");
        end

        // ---------------------------------------------------
        // TC07: MDIO — read STATUS reflects busy/done/err
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            @(posedge clk);
            mdio_busy = 1'b1;
            mdio_done = 1'b0;
            repeat(2) @(posedge clk);
            bus_read(ADDR_MDIO_STATUS, rdata);
            check("TC07", rdata[0] == 1'b1, "busy=1");
            check("TC07", rdata[1] == 1'b0, "done=0");
        end

        // ---------------------------------------------------
        // TC08: INTR — write ENABLE, read back
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_write(ADDR_INTR_ENABLE, 32'hAAAA_5555);
            bus_read(ADDR_INTR_ENABLE, rdata);
            check("TC08", rdata == 32'hAAAA_5555, "INTR_ENABLE = 0xAAAA5555");
        end

        // ---------------------------------------------------
        // TC09: INTR — SET/CLEAR masks
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_write(ADDR_INTR_SET, 32'h0000_0001);
            bus_read(ADDR_INTR_STATUS, rdata);
            check("TC09", rdata[0] == 1'b1, "bit0 set");
            bus_write(ADDR_INTR_CLEAR, 32'h0000_0001);
            bus_read(ADDR_INTR_STATUS, rdata);
            check("TC09", rdata[0] == 1'b0, "bit0 cleared");
        end

        // ---------------------------------------------------
        // TC10: STATS — read routes to stats sub-module
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            stats_csr_rd_data = 32'hDEAD_BEEF;
            bus_read(ADDR_STATS_BASE, rdata);
            check("TC10", stats_csr_rd_en == 1'b1, "stats rd_en asserted");
            check("TC10", rdata == 32'hDEAD_BEEF, "rd_data routed from stats");
        end

        // ---------------------------------------------------
        // MI-059-C3 / P2-017: MAC address / hash table config
        // ---------------------------------------------------
        // TC11: MAC_ADDR_LOW/HIGH write-read + output port aggregation
        begin
            logic [31:0] rdata;
            // Reset 后 mac_addr_o 应为 0
            check("TC11", mac_addr_o == 48'h0, "mac_addr_o = 0 after reset");
            // 写 MAC_ADDR_LOW = 0xDEAD_BEEF (mac_addr[31:0])
            bus_write(ADDR_MAC_ADDR_LOW, 32'hDEAD_BEEF);
            bus_read(ADDR_MAC_ADDR_LOW, rdata);
            check("TC11", rdata == 32'hDEAD_BEEF, "MAC_ADDR_LOW R/W round-trip");
            // 写 MAC_ADDR_HIGH = 0x0000_1234 (mac_addr[47:32]=0x1234)
            bus_write(ADDR_MAC_ADDR_HIGH, 32'h0000_1234);
            bus_read(ADDR_MAC_ADDR_HIGH, rdata);
            check("TC11", rdata == 32'h0000_1234, "MAC_ADDR_HIGH R/W round-trip");
            // mac_addr_o 应聚合为 {MAC_ADDR_HIGH[15:0], MAC_ADDR_LOW}
            check("TC11", mac_addr_o == 48'h1234_DEAD_BEEF, "mac_addr_o aggregate = 0x1234_DEADBEEF");
        end

        // TC12: HASH_TABLE_LOW/HIGH write-read + output port aggregation
        begin
            logic [31:0] rdata;
            // Reset 后 hash_table_o 应为 0
            check("TC12", hash_table_o == 64'h0, "hash_table_o = 0 after reset");
            // 写 HASH_TABLE_LOW = 0x1122_3344
            bus_write(ADDR_HASH_TABLE_LOW, 32'h1122_3344);
            bus_read(ADDR_HASH_TABLE_LOW, rdata);
            check("TC12", rdata == 32'h1122_3344, "HASH_TABLE_LOW R/W round-trip");
            // 写 HASH_TABLE_HIGH = 0x5566_7788
            bus_write(ADDR_HASH_TABLE_HIGH, 32'h5566_7788);
            bus_read(ADDR_HASH_TABLE_HIGH, rdata);
            check("TC12", rdata == 32'h5566_7788, "HASH_TABLE_HIGH R/W round-trip");
            // hash_table_o 应聚合为 {HASH_TABLE_HIGH, HASH_TABLE_LOW}
            check("TC12", hash_table_o == 64'h5566_7788_1122_3344, "hash_table_o aggregate = 0x55667788_11223344");
        end

        // TC13: MAC_ADDR_HIGH 高 16 位保留位忽略写入 (只保留 [15:0])
        begin
            logic [31:0] rdata;
            bus_write(ADDR_MAC_ADDR_HIGH, 32'hFFFF_5678);
            bus_read(ADDR_MAC_ADDR_HIGH, rdata);
            // 高 16 位写入应被屏蔽 (保留位读为 0)
            check("TC13", rdata == 32'h0000_5678, "MAC_ADDR_HIGH upper 16 bits masked");
            // mac_addr_o 高 16 位应为 0x5678
            check("TC13", mac_addr_o[47:32] == 16'h5678, "mac_addr_o[47:32] = 0x5678");
        end

        // TC14: MAC 区域地址译码互斥 (不污染其他区域)
        //   MI-059-C3d / LL-R-017: 验证写 MAC 区域不影响 PCS 区域
        //   (曾因 TB 竞争条件导致误写, 已在 bus_write/bus_read 加 #1 修复)
        begin
            logic [31:0] rdata;
            bus_write(ADDR_PCS_CTRL, 32'h0);
            bus_write(ADDR_MAC_ADDR_LOW, 32'hCAFE_BABE);
            bus_read(ADDR_PCS_CTRL, rdata);
            check("TC14", rdata == 32'h0, "PCS_CTRL unaffected by MAC write");
        end

        $display("=== RESULT: %0d PASS, %0d FAIL ===", pass_cnt, fail_cnt);
        $display("GREEN PHASE: All tests should PASS");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (fail_cnt != 0) $fatal(1, "tb_csr_reg_map: %0d check(s) FAILED", fail_cnt);
        $finish;
    end

endmodule
