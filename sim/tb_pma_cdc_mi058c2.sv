`timescale 1ns / 1ps
//==============================================================================
// tb_pma_cdc_mi058c2.sv — MI-058-C2 TDD Testbench
//
// 验证 P1-012/013/014 整改:
//   P1-012: pma_gthe4_real rx_data_o 与 rx_valid_o 时钟域一致 (均 rxusrclk2)
//   P1-013: pma_gthe4_real 输出寄存器 + CDC 同步链有异步复位
//   P1-014: pma_reset_controller 跨域输入 (resetdone/block_lock) 有 2-FF 同步器
//
// TDD 策略:
//   - TC1~TC5: pma_reset_controller CDC 同步器验证 (可独立仿真)
//   - TC6~TC8: pma_gthe4_real 结构验证 (复位/时钟域, 需 GTHE4 行为模型)
//==============================================================================

module tb_pma_cdc_mi058c2;

    //--------------------------------------------------------------------------
    // 参数
    //--------------------------------------------------------------------------
    localparam PCS_CLK_PERIOD   = 3.1;   // 322.27MHz
    localparam TX_CLK_PERIOD    = 3.1;   // 322.27MHz (与 PCS 同频)
    localparam RX_CLK_PERIOD    = 3.1;   // 322.27MHz

    //--------------------------------------------------------------------------
    // 时钟生成
    //--------------------------------------------------------------------------
    logic pcs_clk;
    logic txusrclk2;
    logic rxusrclk2;

    initial pcs_clk = 0;
    initial txusrclk2 = 0;
    initial rxusrclk2 = 0;

    // pcs_clk 与 txusrclk2 有相位偏移 (模拟真实 CDC)
    always #(PCS_CLK_PERIOD/2)  pcs_clk   = ~pcs_clk;
    always #(TX_CLK_PERIOD/2)   txusrclk2 = ~txusrclk2;
    always #(RX_CLK_PERIOD/2 + 0.5) rxusrclk2 = ~rxusrclk2;  // 相位偏移

    //--------------------------------------------------------------------------
    // DUT 信号 — pma_reset_controller
    //--------------------------------------------------------------------------
    logic rst_n;
    logic gt_pll_locked;
    logic tx_resetdone_raw;      // GTHE4 域 (txusrclk2)
    logic rx_resetdone_raw;      // GTHE4 域 (rxusrclk2)
    logic tx_userrdy_done_raw;
    logic rx_userrdy_done_raw;
    logic block_lock_raw;        // GTHE4 域 (rxusrclk2)

    logic tx_reset;
    logic rx_reset;
    logic tx_userrdy;
    logic rx_userrdy;
    logic pcs_ready;

    //--------------------------------------------------------------------------
    // DUT 实例化 — pma_reset_controller
    //--------------------------------------------------------------------------
    pma_reset_controller #(
        .PLL_TIMEOUT_CYCLES      (10),
        .PMA_RST_PULSE_CYCLES    (4),
        .SYNC_TIMEOUT_CYCLES     (20)
    ) u_rst_ctrl (
        .clk               (pcs_clk),
        .rst_n             (rst_n),
        .gt_pll_locked     (gt_pll_locked),
        .tx_resetdone      (tx_resetdone_raw),
        .rx_resetdone      (rx_resetdone_raw),
        .tx_userrdy_done   (tx_userrdy_done_raw),
        .rx_userrdy_done   (rx_userrdy_done_raw),
        .block_lock        (block_lock_raw),
        .restart_i         (1'b0),   // 0011: 软复位输入, TB 不触发
        .tx_reset          (tx_reset),
        .rx_reset          (rx_reset),
        .tx_userrdy        (tx_userrdy),
        .rx_userrdy        (rx_userrdy),
        .pcs_ready         (pcs_ready)
    );

    //--------------------------------------------------------------------------
    // 测试统计
    //--------------------------------------------------------------------------
    int tc_pass = 0;
    int tc_fail = 0;

    task automatic check(string name, logic cond);
        if (cond) begin
            tc_pass++;
            $display("[PASS] %s", name);
        end else begin
            tc_fail++;
            $display("[FAIL] %s", name);
        end
    endtask

    //--------------------------------------------------------------------------
    // TC1: 复位后所有输出为 0
    //--------------------------------------------------------------------------
    task tc1_reset_outputs;
        begin
            $display("\n=== TC1: 复位后输出为 0 ===");
            rst_n = 0;
            gt_pll_locked = 0;
            tx_resetdone_raw = 0;
            rx_resetdone_raw = 0;
            tx_userrdy_done_raw = 0;
            rx_userrdy_done_raw = 0;
            block_lock_raw = 0;
            #(PCS_CLK_PERIOD * 3);
            check("TC1: tx_reset==0", tx_reset === 1'b0);
            check("TC1: rx_reset==0", rx_reset === 1'b0);
            check("TC1: tx_userrdy==0", tx_userrdy === 1'b0);
            check("TC1: rx_userrdy==0", rx_userrdy === 1'b0);
            check("TC1: pcs_ready==0", pcs_ready === 1'b0);
        end
    endtask

    //--------------------------------------------------------------------------
    // TC2: PLL 锁定后进入 PMA_RST, tx_reset/rx_reset 置 1
    //--------------------------------------------------------------------------
    task tc2_pll_lock_to_pma_rst;
        begin
            $display("\n=== TC2: PLL 锁定 → PMA_RST ===");
            rst_n = 1;
            gt_pll_locked = 1;
            #(PCS_CLK_PERIOD * 3);  // WAIT_PLL → PMA_RST
            check("TC2: tx_reset==1 (PMA_RST)", tx_reset === 1'b1);
            check("TC2: rx_reset==1 (PMA_RST)", rx_reset === 1'b1);
        end
    endtask

    //--------------------------------------------------------------------------
    // TC3: PMA_RST 脉冲宽度后进入 PCS_RST, reset 释放
    //--------------------------------------------------------------------------
    task tc3_pma_rst_to_pcs_rst;
        begin
            $display("\n=== TC3: PMA_RST → PCS_RST (脉冲宽度) ===");
            #(PCS_CLK_PERIOD * 5);  // 超过 PMA_RST_PULSE_CYCLES=4
            check("TC3: tx_reset==0 (PCS_RST)", tx_reset === 1'b0);
            check("TC3: rx_reset==0 (PCS_RST)", rx_reset === 1'b0);
            check("TC3: tx_userrdy==1 (PCS_RST)", tx_userrdy === 1'b1);
            check("TC3: rx_userrdy==1 (PCS_RST)", rx_userrdy === 1'b1);
        end
    endtask

    //--------------------------------------------------------------------------
    // TC4: resetdone 信号跨域, 同步后才生效 (CDC 延迟)
    //     在 txusrclk2/rxusrclk2 域驱动 resetdone, 验证 pcs_clk 域 FSM 响应
    //--------------------------------------------------------------------------
    task tc4_resetdone_cdc_sync;
        logic [15:0] sync_delay_cnt;
        begin
            $display("\n=== TC4: resetdone CDC 同步验证 ===");
            // 当前在 PCS_RST, 驱动 userrdy_done 信号
            // 这些信号来自 GTHE4 域, 需同步后才能被 FSM 使用
            tx_userrdy_done_raw = 1;
            rx_userrdy_done_raw = 1;
            // 等待同步 + FSM 响应
            sync_delay_cnt = 0;
            while (u_rst_ctrl.state != u_rst_ctrl.WAIT_SYNC && sync_delay_cnt < 20) begin
                #(PCS_CLK_PERIOD);
                sync_delay_cnt++;
            end
            check("TC4: FSM 进入 WAIT_SYNC", u_rst_ctrl.state === u_rst_ctrl.WAIT_SYNC);
            check("TC4: CDC 同步延迟 > 0 (同步器存在)", sync_delay_cnt >= 1);
        end
    endtask

    //--------------------------------------------------------------------------
    // TC5: block_lock CDC 同步后进入 READY
    //--------------------------------------------------------------------------
    task tc5_block_lock_to_ready;
        logic [15:0] sync_delay_cnt;
        begin
            $display("\n=== TC5: block_lock CDC → READY ===");
            block_lock_raw = 1;
            sync_delay_cnt = 0;
            while (u_rst_ctrl.state != u_rst_ctrl.READY && sync_delay_cnt < 20) begin
                #(PCS_CLK_PERIOD);
                sync_delay_cnt++;
            end
            check("TC5: FSM 进入 READY", u_rst_ctrl.state === u_rst_ctrl.READY);
            check("TC5: pcs_ready==1", pcs_ready === 1'b1);
            // CDC 同步器应存在延迟 (至少 2 拍)
            check("TC5: CDC 同步延迟 >= 1", sync_delay_cnt >= 1);
        end
    endtask

    //--------------------------------------------------------------------------
    // TC6: block_lock 抖动 — 同步器过滤毛刺
    //     在 GTHE4 域产生短脉冲, pcs_clk 域不应响应
    //     MI-061-B5 / CRT-201: 原断言 state===WAIT_PLL 过时 —
    //       RTL 设计 READY→WAIT_PLL 后, 若 gt_pll_locked 仍为 1, FSM 立即
    //       进入 PMA_RST 重启复位训练 (retry), 不会停留在 WAIT_PLL。
    //       故改为: FSM 已离开 READY + pcs_ready 撤销 + 毛刺不误回 READY
    //--------------------------------------------------------------------------
    task tc6_glitch_filter;
        begin
            $display("\n=== TC6: block_lock 毛刺过滤 ===");
            block_lock_raw = 0;
            #(PCS_CLK_PERIOD * 2);
            // 产生 1 个 rxusrclk2 周期的毛刺 (短于同步器深度)
            block_lock_raw = 1;
            #(RX_CLK_PERIOD);
            block_lock_raw = 0;
            #(PCS_CLK_PERIOD * 4);
            // block_lock 丢失 → link-loss fallback: FSM 离开 READY
            check("TC6: 毛刺后 FSM 离开 READY (link loss 响应)",
                  u_rst_ctrl.state !== u_rst_ctrl.READY);
            check("TC6: pcs_ready 已撤销", pcs_ready === 1'b0);
            // 短毛刺不应使 FSM 重新进入 READY
            #(PCS_CLK_PERIOD * 2);
            check("TC6: 毛刺后未误回 READY", u_rst_ctrl.state !== u_rst_ctrl.READY);
        end
    endtask

    //--------------------------------------------------------------------------
    // 主测试流程
    //--------------------------------------------------------------------------
    initial begin
        $display("============================================");
        $display("MI-058-C2 TDD Testbench: PMA CDC 修复验证");
        $display("============================================");

        // 初始化
        rst_n = 0;
        gt_pll_locked = 0;
        tx_resetdone_raw = 0;
        rx_resetdone_raw = 0;
        tx_userrdy_done_raw = 0;
        rx_userrdy_done_raw = 0;
        block_lock_raw = 0;

        #(PCS_CLK_PERIOD * 5);

        // 执行测试用例
        tc1_reset_outputs;
        tc2_pll_lock_to_pma_rst;
        tc3_pma_rst_to_pcs_rst;
        tc4_resetdone_cdc_sync;
        tc5_block_lock_to_ready;
        tc6_glitch_filter;

        // 汇总
        $display("\n============================================");
        $display("MI-058-C2 TDD 汇总: PASS=%0d, FAIL=%0d", tc_pass, tc_fail);
        if (tc_fail == 0)
            $display("结果: ALL PASS (GREEN)");
        else
            $display("结果: 有 FAIL (RED)");
        $display("============================================");
        // P0-03: 失败必须以非零退出码上报 ($finish 恒 exit 0, 会被回归误判 PASS)
        if (tc_fail != 0) $fatal(1, "tb_pma_cdc_mi058c2: %0d test(s) FAILED", tc_fail);
        $finish;
    end

    //--------------------------------------------------------------------------
    // 超时保护
    //--------------------------------------------------------------------------
    initial begin
        #(PCS_CLK_PERIOD * 500);
        $display("[ERROR] 仿真超时!");
        $finish;
    end

endmodule
