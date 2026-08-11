//===========================================================================
// Testbench:  tb_csr_reg_map
// Phase:      RED — all TC should FAIL (stub returns 0)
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
        .mdio_err_i(mdio_err), .mdio_rd_data_i(mdio_rd_data)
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
        @(posedge clk);
        bus_rd_en = 1'b1;
        bus_addr  = addr;
        @(posedge clk); #1;
        data      = bus_rd_data;
        bus_rd_en = 1'b0;
    endtask

    task automatic bus_write(input logic [11:0] addr, input logic [31:0] data);
        @(posedge clk);
        bus_wr_en   = 1'b1;
        bus_addr    = addr;
        bus_wr_data = data;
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

        $display("=== RED PHASE: Expect functionality FAIL ===");

        // ---------------------------------------------------
        // TC01: Reset — all registers return 0
        // ---------------------------------------------------
        begin
            logic [31:0] rdata;
            bus_read(ADDR_PCS_CTRL, rdata);
            check("TC01", rdata == 32'h0, "PCS_CTRL = 0 after reset");
            bus_read(ADDR_PCS_VERSION, rdata);
            check("TC01", rdata == 32'h0, "PCS_VERSION = 0");  // should be V1.1 non-zero in GREEN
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
            check("TC03", rdata[6] == 1'b1, "link_up=1");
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
            bus_write(ADDR_MDIO_CTRL, 32'h8000_0001);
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

        $display("=== RESULT: %0d PASS, %0d FAIL ===", pass_cnt, fail_cnt);
        $display("RED PHASE: Functionality tests should FAIL");
        $finish;
    end

endmodule
