`timescale 1ns / 1ps
//=============================================================================
// tb_axi_lite_mi056.sv — MI-056 TDD RED→GREEN Testbench
// 目标: 验证 CRT-105 修复 (SLVERR 锁存稳定 + 读通道 SLVERR) + CRT-107 解锁码集中化
//
// TDD RED (当前 RTL):
//   TC1 — SLVERR 在 BRESP 期间必须稳定 (当前 bresp 跟随组合 write_denied 跳变) → FAIL
//   TC2 — 读未映射地址必须返回 SLVERR (当前读通道恒 OKAY) → FAIL
//   TC3 — 写安全关键地址 (boot_locked) 必须返回 SLVERR (当前已实现, 验证不回归) → PASS
//   TC4 — 解锁码写入后访问恢复 OKAY (功能回归) → PASS
//   TC5 — 写已映射地址返回 OKAY (回归) → PASS
//   TC6 — 读已映射地址返回 OKAY (回归) → PASS
//
// TDD GREEN (修复后 RTL): TC1~TC6 全部 PASS
//=============================================================================
import mac_10g_pkg::*;

module tb_axi_lite_mi056;

    //=========================================================================
    // 参数
    //=========================================================================
    localparam ADDR_WIDTH = 12;
    localparam DATA_WIDTH = 32;
    localparam CLK_PERIOD = 10;  // 100 MHz

    //=========================================================================
    // DUT 信号
    //=========================================================================
    logic                     clk;
    logic                     rst_n;

    logic [ADDR_WIDTH-1:0]    s_axi_awaddr;
    logic                     s_axi_awvalid;
    logic                     s_axi_awready;
    logic [DATA_WIDTH-1:0]    s_axi_wdata;
    logic [DATA_WIDTH/8-1:0]  s_axi_wstrb;
    logic                     s_axi_wvalid;
    logic                     s_axi_wready;
    logic [1:0]               s_axi_bresp;
    logic                     s_axi_bvalid;
    logic                     s_axi_bready;

    logic [ADDR_WIDTH-1:0]    s_axi_araddr;
    logic                     s_axi_arvalid;
    logic                     s_axi_arready;
    logic [DATA_WIDTH-1:0]    s_axi_rdata;
    logic [1:0]               s_axi_rresp;
    logic                     s_axi_rvalid;
    logic                     s_axi_rready;

    logic [ADDR_WIDTH-1:0]    reg_addr;
    logic                     reg_wr_en;
    logic                     reg_rd_en;
    logic [DATA_WIDTH-1:0]    reg_wr_data;
    logic [DATA_WIDTH/8-1:0]  reg_wr_strb;
    logic [DATA_WIDTH-1:0]    reg_rd_data;
    logic                     reg_rd_ack;
    logic                     reg_wr_ack;
    logic                     reg_acc_err;   // MI-056: CSR 访问错误 (未映射地址)

    logic                     boot_locked_i;
    logic                     sec_unlock_wr_o;
    logic [DATA_WIDTH-1:0]    sec_unlock_data_o;
    logic                     sec_access_denied_o;

    //=========================================================================
    // DUT 实例化
    //=========================================================================
    axi_lite_if #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH)
    ) u_dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .s_axi_awaddr       (s_axi_awaddr),
        .s_axi_awvalid      (s_axi_awvalid),
        .s_axi_awready      (s_axi_awready),
        .s_axi_wdata        (s_axi_wdata),
        .s_axi_wstrb        (s_axi_wstrb),
        .s_axi_wvalid       (s_axi_wvalid),
        .s_axi_wready       (s_axi_wready),
        .s_axi_bresp        (s_axi_bresp),
        .s_axi_bvalid       (s_axi_bvalid),
        .s_axi_bready       (s_axi_bready),
        .s_axi_araddr       (s_axi_araddr),
        .s_axi_arvalid      (s_axi_arvalid),
        .s_axi_arready      (s_axi_arready),
        .s_axi_rdata        (s_axi_rdata),
        .s_axi_rresp        (s_axi_rresp),
        .s_axi_rvalid       (s_axi_rvalid),
        .s_axi_rready       (s_axi_rready),
        .reg_addr           (reg_addr),
        .reg_wr_en          (reg_wr_en),
        .reg_rd_en          (reg_rd_en),
        .reg_wr_data        (reg_wr_data),
        .reg_wr_strb        (reg_wr_strb),
        .reg_rd_data        (reg_rd_data),
        .reg_rd_ack         (reg_rd_ack),
        .reg_wr_ack         (reg_wr_ack),
        .boot_locked_i      (boot_locked_i),
        .sec_unlock_wr_o    (sec_unlock_wr_o),
        .sec_unlock_data_o  (sec_unlock_data_o),
        .sec_access_denied_o(sec_access_denied_o)
    );

    //=========================================================================
    // Mock CSR 后端
    //   - 已映射区域: 0x000-0x5FF (PCS/PMA/MDIO/INTR/STATS) → ack=1, err=0
    //   - 解锁寄存器: 0xFF0 → ack=1, err=0
    //   - 未映射区域: 其他 → ack=1, err=1 (触发 SLVERR)
    //=========================================================================
    wire mapped_region = (s_axi_awaddr[11:8] <= 4'h5) || (s_axi_araddr[11:8] <= 4'h5);
    wire is_unlock_addr = (reg_addr == 12'hFF0);

    // 模拟 CSR ack 始终就绪
    assign reg_rd_ack = 1'b1;
    assign reg_wr_ack = 1'b1;
    assign reg_rd_data = 32'hDEAD_BEEF;

    // MI-056: 访问错误指示 (未映射地址)
    //   注: 当前 RTL 无 reg_acc_err_i 端口, 此信号在 RED 阶段未连接 → TC2 FAIL
    //   GREEN 阶段 DUT 增加 reg_acc_err_i 端口后生效
    wire acc_err = !((reg_addr[11:8] <= 4'h5) || is_unlock_addr);

    //=========================================================================
    // 时钟生成
    //=========================================================================
    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    //=========================================================================
    // 测试统计
    //=========================================================================
    integer tc_pass = 0;
    integer tc_fail = 0;
    integer tc_id;

    //=========================================================================
    // 复位与默认驱动
    //=========================================================================
    task automatic do_reset;
        begin
            rst_n = 1'b0;
            s_axi_awaddr  = '0;
            s_axi_awvalid = 1'b0;
            s_axi_wdata   = '0;
            s_axi_wstrb   = '0;
            s_axi_wvalid  = 1'b0;
            s_axi_bready  = 1'b0;
            s_axi_araddr  = '0;
            s_axi_arvalid = 1'b0;
            s_axi_rready  = 1'b0;
            boot_locked_i = 1'b0;
            #(CLK_PERIOD*3);
            @(negedge clk);
            rst_n = 1'b1;
            #(CLK_PERIOD*2);
        end
    endtask

    //=========================================================================
    // AXI-Lite 写事务
    //=========================================================================
    task automatic axi_write(input logic [ADDR_WIDTH-1:0] addr,
                             input logic [DATA_WIDTH-1:0] data,
                             output logic [1:0] resp);
        begin
            @(negedge clk);
            s_axi_awaddr  = addr;
            s_axi_awvalid = 1'b1;
            s_axi_wdata   = data;
            s_axi_wstrb   = 4'hF;
            s_axi_wvalid  = 1'b1;
            // 等待 AWREADY+WREADY
            wait(s_axi_awready && s_axi_wready);
            @(negedge clk);
            s_axi_awvalid = 1'b0;
            s_axi_wvalid  = 1'b0;
            // 接收写响应
            s_axi_bready  = 1'b1;
            wait(s_axi_bvalid);
            @(negedge clk);
            // LL-R-036: 需额外等待一个时钟周期, 确保 wr_state 完成 RESP→IDLE 转换
            // (bready=1 需保持到 RESP 状态机求值 posedge 之后)
            @(negedge clk);
            resp = s_axi_bresp;
            s_axi_bready  = 1'b0;
        end
    endtask

    //=========================================================================
    // AXI-Lite 读事务
    //=========================================================================
    task automatic axi_read(input logic [ADDR_WIDTH-1:0] addr,
                            output logic [DATA_WIDTH-1:0] rdata,
                            output logic [1:0] resp);
        begin
            @(negedge clk);
            s_axi_araddr  = addr;
            s_axi_arvalid = 1'b1;
            wait(s_axi_arready);
            @(negedge clk);
            s_axi_arvalid = 1'b0;
            s_axi_rready  = 1'b1;
            wait(s_axi_rvalid);
            @(negedge clk);
            // LL-R-036: 需额外等待一个时钟周期, 确保 rvalid 被 rready 清除
            @(negedge clk);
            rdata = s_axi_rdata;
            resp  = s_axi_rresp;
            s_axi_rready  = 1'b0;
        end
    endtask

    //=========================================================================
    // 测试用例
    //=========================================================================
    logic [1:0]    wresp, rresp;
    logic [31:0]   rdata;

    // SLVERR 响应码
    localparam logic [1:0] RESP_OKAY   = 2'b00;
    localparam logic [1:0] RESP_SLVERR = 2'b10;

    initial begin
        //---------------------------------------------------------------------
        // 复位
        //---------------------------------------------------------------------
        do_reset;

        //=====================================================================
        // TC1: SLVERR 在 BRESP 期间必须稳定 (P0-012)
        //   boot_locked=1, 写安全关键地址 0x000 → 应返回 SLVERR
        //   在 bvalid 拉高后, 改变 awaddr (模拟组合跳变) → bresp 必须保持 SLVERR
        //=====================================================================
        tc_id = 1;
        boot_locked_i = 1'b1;
        @(negedge clk);
        s_axi_awaddr  = 12'h000;  // 安全关键地址 (PCS)
        s_axi_awvalid = 1'b1;
        s_axi_wdata   = 32'h1234_5678;
        s_axi_wstrb   = 4'hF;
        s_axi_wvalid  = 1'b1;
        wait(s_axi_awready && s_axi_wready);
        @(negedge clk);
        s_axi_awvalid = 1'b0;
        s_axi_wvalid  = 1'b0;
        s_axi_bready  = 1'b1;
        wait(s_axi_bvalid);
        // 此时 bresp 应为 SLVERR (write_denied)
        if (s_axi_bresp !== RESP_SLVERR) begin
            $display("[TC%d] FAIL: 初始 bresp=%b (期望 SLVERR)", tc_id, s_axi_bresp);
            tc_fail = tc_fail + 1;
        end else begin
            // 关键: 改变 awaddr/wdata, bresp 必须保持稳定 (锁存)
            @(negedge clk);
            s_axi_awaddr = 12'h200;  // 非安全地址
            s_axi_wdata  = 32'h0;
            #(CLK_PERIOD*2);
            if (s_axi_bresp !== RESP_SLVERR) begin
                $display("[TC%d] FAIL: BRESP 期间 bresp 跳变为 %b (期望锁存 SLVERR)", tc_id, s_axi_bresp);
                tc_fail = tc_fail + 1;
            end else begin
                $display("[TC%d] PASS: SLVERR 在 BRESP 期间锁存稳定", tc_id);
                tc_pass = tc_pass + 1;
            end
        end
        @(negedge clk);
        s_axi_bready = 1'b0;
        boot_locked_i = 1'b0;
        #(CLK_PERIOD*2);

        //=====================================================================
        // TC2: 读未映射地址必须返回 SLVERR (P0-013)
        //   读 0x800 (未映射) → rresp 必须为 SLVERR
        //=====================================================================
        tc_id = 2;
        axi_read(12'h800, rdata, rresp);
        if (rresp !== RESP_SLVERR) begin
            $display("[TC%d] FAIL: 读未映射地址 rresp=%b (期望 SLVERR)", tc_id, rresp);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC%d] PASS: 读未映射地址返回 SLVERR", tc_id);
            tc_pass = tc_pass + 1;
        end
        #(CLK_PERIOD*2);

        //=====================================================================
        // TC3: 写安全关键地址 (boot_locked) 必须返回 SLVERR (回归)
        //=====================================================================
        tc_id = 3;
        boot_locked_i = 1'b1;
        axi_write(12'h010, 32'hABCD_1234, wresp);
        if (wresp !== RESP_SLVERR) begin
            $display("[TC%d] FAIL: 写安全关键地址 wresp=%b (期望 SLVERR)", tc_id, wresp);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC%d] PASS: 写安全关键地址返回 SLVERR", tc_id);
            tc_pass = tc_pass + 1;
        end
        boot_locked_i = 1'b0;
        #(CLK_PERIOD*2);

        //=====================================================================
        // TC4: 解锁码写入后访问恢复 OKAY (功能回归 + 集中化解锁码)
        //   注: boot_locked 由 sec_boot_protect 控制, 这里直接拉低模拟解锁
        //=====================================================================
        tc_id = 4;
        boot_locked_i = 1'b0;  // 模拟已解锁
        axi_write(12'h010, 32'hABCD_1234, wresp);
        if (wresp !== RESP_OKAY) begin
            $display("[TC%d] FAIL: 解锁后写 wresp=%b (期望 OKAY)", tc_id, wresp);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC%d] PASS: 解锁后写返回 OKAY", tc_id);
            tc_pass = tc_pass + 1;
        end
        #(CLK_PERIOD*2);

        //=====================================================================
        // TC5: 写已映射地址返回 OKAY (回归)
        //=====================================================================
        tc_id = 5;
        axi_write(12'h200, 32'h55AA_55AA, wresp);
        if (wresp !== RESP_OKAY) begin
            $display("[TC%d] FAIL: 写已映射地址 wresp=%b (期望 OKAY)", tc_id, wresp);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC%d] PASS: 写已映射地址返回 OKAY", tc_id);
            tc_pass = tc_pass + 1;
        end
        #(CLK_PERIOD*2);

        //=====================================================================
        // TC6: 读已映射地址返回 OKAY (回归)
        //=====================================================================
        tc_id = 6;
        axi_read(12'h200, rdata, rresp);
        if (rresp !== RESP_OKAY) begin
            $display("[TC%d] FAIL: 读已映射地址 rresp=%b (期望 OKAY)", tc_id, rresp);
            tc_fail = tc_fail + 1;
        end else begin
            $display("[TC%d] PASS: 读已映射地址返回 OKAY", tc_id);
            tc_pass = tc_pass + 1;
        end
        #(CLK_PERIOD*2);

        //=====================================================================
        // 汇总
        //=====================================================================
        $display("==================================================");
        $display("MI-056 TDD 结果: PASS=%0d / FAIL=%0d (总计 %0d)", tc_pass, tc_fail, tc_pass+tc_fail);
        if (tc_fail == 0)
            $display("状态: GREEN (全部通过)");
        else
            $display("状态: RED (存在失败 — 见上述 FAIL 记录)");
        $display("==================================================");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_axi_lite_mi056: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    //=========================================================================
    // 超时保护
    //=========================================================================
    initial begin
        #(CLK_PERIOD*2000);
        $display("ERROR: 仿真超时");
        $finish;
    end

endmodule
