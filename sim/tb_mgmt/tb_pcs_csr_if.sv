//==============================================================================
// tb_pcs_csr_if — Testbench for pcs_csr_if (AXI4-Lite CSR Register Aggregation)
// WBS-4-C.1  |  Phase 4 Batch 3  |  RED — Expect all TC FAIL (stub outputs=0)
//==============================================================================
`timescale 1ns / 1ps

module tb_pcs_csr_if;

    localparam ADDR_WIDTH = 12;
    localparam DATA_WIDTH = 32;
    localparam CLK_PERIOD = 10;  // 100 MHz

    //--------------------------------------------------------------------------
    // DUT Signals
    //--------------------------------------------------------------------------
    logic                       clk;
    logic                       rst_n;

    // AXI4-Lite
    logic [ADDR_WIDTH-1:0]      awaddr;
    logic                       awvalid;
    logic                       awready;
    logic [DATA_WIDTH-1:0]      wdata;
    logic [DATA_WIDTH/8-1:0]    wstrb;
    logic                       wvalid;
    logic                       wready;
    logic [1:0]                 bresp;
    logic                       bvalid;
    logic                       bready;

    logic [ADDR_WIDTH-1:0]      araddr;
    logic                       arvalid;
    logic                       arready;
    logic [DATA_WIDTH-1:0]      rdata;
    logic [1:0]                 rresp;
    logic                       rvalid;
    logic                       rready;

    // PCS Status Inputs
    logic                       block_lock;
    logic                       hi_ber;
    logic                       pcs_ready;
    logic                       rx_valid;

    // PMA Status Inputs
    logic                       pll_locked;
    logic                       tx_resetdone;
    logic                       rx_resetdone;
    logic                       tx_userrdy_done;
    logic                       rx_userrdy_done;
    logic                       link_up;
    logic                       link_down_pulse;
    logic [31:0]                ber_err_cnt;
    logic [15:0]                lock_loss_cnt;
    logic [2:0]                 reset_fsm_state;

    // PCS/PMA Control Outputs
    logic                       tx_enable;
    logic                       bypass_scrambler;
    logic                       bypass_descrambler;
    logic                       bypass_gearbox;
    logic                       force_hi_ber;
    logic                       sw_reset_pcs;
    logic [1:0]                 loopback_mode;

    // PMA Control Outputs
    logic                       soft_reset_pma;
    logic                       tx_invert;
    logic                       rx_invert;
    logic                       tx_disable;
    logic                       rx_disable;

    // MDIO
    logic                       mdio_cmd_start;
    logic [1:0]                 mdio_op;
    logic                       mdio_clause45_en;
    logic [4:0]                 mdio_phy_addr;
    logic [4:0]                 mdio_devad;
    logic [15:0]                mdio_reg_addr;
    logic [15:0]                mdio_wr_data;
    logic                       mdio_busy;
    logic                       mdio_done;
    logic                       mdio_err;
    logic [15:0]                mdio_rd_data;

    // Interrupt
    logic [31:0]                intr_status;
    logic [31:0]                intr_enable;
    logic [31:0]                intr_set;
    logic [31:0]                intr_clear;

    // Statistics
    logic                       stats_snapshot;
    logic [31:0]                stats_shadow [0:13];
    logic [31:0]                stats_overflow;

    //--------------------------------------------------------------------------
    // DUT Instantiation
    //--------------------------------------------------------------------------
    pcs_csr_if #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_dut (
        .s_axi_aclk         (clk),
        .s_axi_aresetn      (rst_n),
        .s_axi_awaddr       (awaddr),
        .s_axi_awvalid      (awvalid),
        .s_axi_awready      (awready),
        .s_axi_wdata         (wdata),
        .s_axi_wstrb         (wstrb),
        .s_axi_wvalid        (wvalid),
        .s_axi_wready        (wready),
        .s_axi_bresp         (bresp),
        .s_axi_bvalid        (bvalid),
        .s_axi_bready        (bready),
        .s_axi_araddr       (araddr),
        .s_axi_arvalid      (arvalid),
        .s_axi_arready      (arready),
        .s_axi_rdata         (rdata),
        .s_axi_rresp         (rresp),
        .s_axi_rvalid        (rvalid),
        .s_axi_rready        (rready),
        .block_lock_i        (block_lock),
        .hi_ber_i            (hi_ber),
        .pcs_ready_i         (pcs_ready),
        .rx_valid_i          (rx_valid),
        .pll_locked_i        (pll_locked),
        .tx_resetdone_i      (tx_resetdone),
        .rx_resetdone_i      (rx_resetdone),
        .tx_userrdy_done_i   (tx_userrdy_done),
        .rx_userrdy_done_i   (rx_userrdy_done),
        .link_up_i           (link_up),
        .link_down_pulse_i   (link_down_pulse),
        .ber_err_cnt_i       (ber_err_cnt),
        .lock_loss_cnt_i     (lock_loss_cnt),
        .reset_fsm_state_i   (reset_fsm_state),
        .tx_enable_o         (tx_enable),
        .bypass_scrambler_o  (bypass_scrambler),
        .bypass_descrambler_o(bypass_descrambler),
        .bypass_gearbox_o    (bypass_gearbox),
        .force_hi_ber_o      (force_hi_ber),
        .sw_reset_pcs_o      (sw_reset_pcs),
        .loopback_mode_o     (loopback_mode),
        .soft_reset_pma_o    (soft_reset_pma),
        .tx_invert_o         (tx_invert),
        .rx_invert_o         (rx_invert),
        .tx_disable_o        (tx_disable),
        .rx_disable_o        (rx_disable),
        .mdio_cmd_start_o    (mdio_cmd_start),
        .mdio_op_o           (mdio_op),
        .mdio_clause45_en_o  (mdio_clause45_en),
        .mdio_phy_addr_o     (mdio_phy_addr),
        .mdio_devad_o        (mdio_devad),
        .mdio_reg_addr_o     (mdio_reg_addr),
        .mdio_wr_data_o      (mdio_wr_data),
        .mdio_busy_i         (mdio_busy),
        .mdio_done_i         (mdio_done),
        .mdio_err_i          (mdio_err),
        .mdio_rd_data_i      (mdio_rd_data),
        .intr_status_o       (intr_status),
        .intr_enable_o       (intr_enable),
        .intr_set_o          (intr_set),
        .intr_clear_o        (intr_clear),
        .stats_snapshot_o    (stats_snapshot),
        .stats_shadow_data_i (stats_shadow),
        .stats_overflow_i    (stats_overflow)
    );

    //--------------------------------------------------------------------------
    // Clock & Reset
    //--------------------------------------------------------------------------
    always #(CLK_PERIOD/2) clk = ~clk;

    initial begin
        clk   = 0;
        rst_n = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
    end

    //--------------------------------------------------------------------------
    // AXI-Lite Write Task
    //--------------------------------------------------------------------------
    task axi_write(input logic [ADDR_WIDTH-1:0] addr,
                   input logic [DATA_WIDTH-1:0] data);
        awaddr  = addr;
        awvalid = 1;
        wdata   = data;
        wstrb   = 4'hF;
        wvalid  = 1;
        bready  = 1;

        // Wait for AW handshake
        fork
            begin
                repeat(20) @(posedge clk);
                $display("  [TIMEOUT] AW handshake timed out at addr=0x%03h", addr);
            end
            begin
                @(posedge clk);
                while (!awready) @(posedge clk);
                $display("  AW handshake OK at addr=0x%03h", addr);
            end
        join_any
        disable fork;

        awvalid = 0;
        awaddr  = 'x;

        // Wait for W handshake
        fork
            begin
                repeat(20) @(posedge clk);
                $display("  [TIMEOUT] W handshake timed out");
            end
            begin
                @(posedge clk);
                while (!wready) @(posedge clk);
                $display("  W handshake OK data=0x%08h", data);
            end
        join_any
        disable fork;

        wvalid = 0;
        wdata  = 'x;
        wstrb  = 'x;

        // Wait for B response
        fork
            begin
                repeat(20) @(posedge clk);
                $display("  [TIMEOUT] B response timed out");
            end
            begin
                @(posedge clk);
                while (!bvalid) @(posedge clk);
                $display("  B response OK resp=%0d", bresp);
            end
        join_any
        disable fork;

        bready = 0;
    endtask

    //--------------------------------------------------------------------------
    // AXI-Lite Read Task
    //--------------------------------------------------------------------------
    task axi_read(input  logic [ADDR_WIDTH-1:0] addr,
                  output logic [DATA_WIDTH-1:0] data);
        araddr  = addr;
        arvalid = 1;
        rready  = 1;

        // Wait for AR handshake
        fork
            begin
                repeat(20) @(posedge clk);
                $display("  [TIMEOUT] AR handshake timed out at addr=0x%03h", addr);
            end
            begin
                @(posedge clk);
                while (!arready) @(posedge clk);
                $display("  AR handshake OK at addr=0x%03h", addr);
            end
        join_any
        disable fork;

        arvalid = 0;
        araddr  = 'x;

        // Wait for R response
        fork
            begin
                repeat(20) @(posedge clk);
                $display("  [TIMEOUT] R response timed out");
            end
            begin
                @(posedge clk);
                while (!rvalid) @(posedge clk);
                data = rdata;
                $display("  R response OK data=0x%08h resp=%0d", rdata, rresp);
            end
        join_any
        disable fork;

        rready = 0;
    endtask

    //--------------------------------------------------------------------------
    // Test Cases
    //--------------------------------------------------------------------------
    logic [31:0] rd_data;
    integer      tc_pass, tc_fail;
    integer      i;

    //--------------------------------------------------------------------------
    // Check Task
    //--------------------------------------------------------------------------
    function automatic void check(logic condition, string msg);
        if (condition) begin
            tc_pass++;
            $display("  [TC PASS] %s", msg);
        end else begin
            tc_fail++;
            $display("  [TC FAIL] %s", msg);
        end
    endfunction

    function automatic void tc_header(string name);
        $display("\n========================================");
        $display("  %s", name);
        $display("========================================");
        // 0013: 不再按 TC 清零 tc_pass/tc_fail, 累计值供末尾统一 RESULT 汇总使用
    endfunction

    initial begin
        // Initialize
        tc_pass  = 0; tc_fail  = 0;
        awvalid  = 0; wvalid   = 0; bready  = 0;
        arvalid  = 0; rready   = 0;
        block_lock = 1; hi_ber  = 0; pcs_ready = 1; rx_valid = 1;
        pll_locked = 1; tx_resetdone = 1; rx_resetdone = 1;
        tx_userrdy_done = 1; rx_userrdy_done = 1;
        link_up = 1; link_down_pulse = 0;
        ber_err_cnt = 32'd5; lock_loss_cnt = 16'd2;
        reset_fsm_state = 3'd5;
        mdio_busy = 0; mdio_done = 0; mdio_err = 0; mdio_rd_data = 16'hABCD;
        for (i = 0; i < 14; i++) stats_shadow[i] = 32'hDEAD0000 + i;
        stats_overflow = 32'd0;

        wait(rst_n);

        //----------------------------------------------------------------------
        // TC01: Write PCS_CTRL register (0x000)
        //----------------------------------------------------------------------
        tc_header("TC01: Write PCS_CTRL (0x000) = 0x00000001 (tx_enable)");
        axi_write(12'h000, 32'h0000_0001);
        @(posedge clk); #1;
        check(tx_enable == 1'b1, "tx_enable should be 1");
        check(bypass_scrambler == 1'b0, "bypass_scrambler should be 0");

        //----------------------------------------------------------------------
        // TC02: Read PCS_STATUS register (0x004) — should reflect block_lock=1
        //----------------------------------------------------------------------
        tc_header("TC02: Read PCS_STATUS (0x004)");
        axi_read(12'h004, rd_data);
        check(rd_data[0] == 1'b1, "block_lock bit should be 1");

        //----------------------------------------------------------------------
        // TC03: Write MDIO_CTRL register (0x200)
        //----------------------------------------------------------------------
        tc_header("TC03: Write MDIO_CTRL (0x200) = cmd_start + op=Read");
        axi_write(12'h200, {28'd0, 1'b0, 2'b10, 1'b1});  // clause45=0, op=Read, start=1
        @(posedge clk); #1;
        check(mdio_cmd_start == 1'b1, "mdio_cmd_start should pulse");

        //----------------------------------------------------------------------
        // TC04: Read INTR_STATUS register (0x300)
        //----------------------------------------------------------------------
        tc_header("TC04: Read INTR_STATUS (0x300)");
        axi_read(12'h300, rd_data);
        @(posedge clk); #1;
        check(rd_data == 32'd0, "INTR_STATUS should be 0 (no interrupts)");

        //----------------------------------------------------------------------
        // TC05: Write INTR_ENABLE (0x304) then write INTR_SET (0x308)
        //----------------------------------------------------------------------
        tc_header("TC05: Configure Interrupts");
        axi_write(12'h304, 32'h0000_000F);  // enable bits 0-3
        @(posedge clk); #1;
        check(intr_enable == 32'h0000_000F, "intr_enable should be 0x0000000F");

        axi_write(12'h308, 32'h0000_0001);  // set bit 0
        @(posedge clk); #1;
        check(intr_set == 32'h0000_0001, "intr_set should be 0x00000001");

        //----------------------------------------------------------------------
        // TC06: Write STATS_SNAPSHOT (0x5FC)
        //----------------------------------------------------------------------
        tc_header("TC06: Write STATS_SNAPSHOT (0x5FC)");
        axi_write(12'h5FC, 32'h0000_0001);
        @(posedge clk); #1;
        check(stats_snapshot == 1'b1, "stats_snapshot should pulse");

        //----------------------------------------------------------------------
        // TC07: Read RX_BLOCK_CNT_LO (0x400)
        //----------------------------------------------------------------------
        tc_header("TC07: Read RX_BLOCK_CNT_LO (0x400)");
        axi_read(12'h400, rd_data);
        check(rd_data == 32'hDEAD0000, "RX_BLOCK_CNT_LO should be 0xDEAD0000");

        //----------------------------------------------------------------------
        // TC08: Read PCS_VERSION (0x008)
        //----------------------------------------------------------------------
        tc_header("TC08: Read PCS_VERSION (0x008)");
        axi_read(12'h008, rd_data);
        check(rd_data[7:0] == 8'h01, "minor_ver should be 0x01");

        //----------------------------------------------------------------------
        // TC09: Write PMA_CTRL (0x100) — soft reset
        //----------------------------------------------------------------------
        tc_header("TC09: Write PMA_CTRL (0x100) soft_reset_pma");
        axi_write(12'h100, 32'h0000_0001);
        @(posedge clk); #1;
        check(soft_reset_pma == 1'b1, "soft_reset_pma should pulse");

        //----------------------------------------------------------------------
        // TC10: Read unmapped address (0xFF0) → should return 0
        //----------------------------------------------------------------------
        tc_header("TC10: Read unmapped address (0xFF0)");
        axi_read(12'hFF0, rd_data);
        check(rd_data == 32'd0, "Unmapped read should return 0");

        //----------------------------------------------------------------------
        // Final Report — 统一汇总 (0013: RESULT: PASS / RESULT: FAIL + 非零退出)
        //----------------------------------------------------------------------
        $display("\n========================================");
        $display("  SUMMARY: PASS=%0d / FAIL=%0d / TOTAL=%0d", tc_pass, tc_fail, tc_pass + tc_fail);
        $display("========================================");
        if (tc_fail == 0 && tc_pass > 0) begin
            $display("RESULT: PASS");
        end else begin
            $display("RESULT: FAIL");
            $fatal(1, "tb_pcs_csr_if failed");
        end
        $finish;
    end

endmodule
