`timescale 1ns / 1ps
//=============================================================================
// tb_cdc_handshake_sync.sv — cdc_handshake_sync 可判定 PASS/FAIL 测试平台
// DUT: rtl/cdc/cdc_handshake_sync.sv (N = 32)
//
// 用例:
//   a) 多比特握手: src 侧连续送 8 笔不同数据 (0x00000000 / 0xFFFFFFFF /
//      0xAAAAAAAA / 0x55555555 / 0x12345678 / 0x9ABCDEF0 / 0x00FF00FF /
//      0xFF00FF00), dst 侧 dst_ready 间歇为 0, 逐笔比对 dst_data 与发送顺序,
//      校验"无丢无重"(笔数 + 逐笔数值 + 相邻两拍 dst_valid 监测)。
//   b) 复位中断: 传输中途 (src 已把数据交给 dst、仍在等 ack) 拉低 src_rst_n /
//      dst_rst_n, 释放后重新发送; 断言无 X、无错误数据、新传输可正常完成。
//   c) 背压: dst_ready 长时间为 0, 断言 src_ready 恒为 0 (握手不完成),
//      且背压窗口内不出现重复/超前投递; 恢复后数据仍正确。
//
// 实现说明 (重要):
//   1. DUT 端口只有 src_clk/src_rst_n/src_data/src_valid/src_ready 与
//      dst_clk/dst_rst_n/dst_data/dst_valid — 没有 dst_ready 输入, 也没有
//      下游反压通路 (dst_valid 为单拍脉冲 + 隐式 ack)。因此本 TB 中的
//      dst_ready 是"下游就绪"观测信号, 不能真正反压 DUT; 用例 c 检查的是
//      DUT 自身可保证的性质: 背压窗口内 src_ready 恒 0、握手不完成、
//      无重复/超前投递, 以及背压解除后顺序与数值仍正确。
//   2. 主用例时钟 src_clk = 9.5ns (~105MHz), dst_clk = 10ns (100MHz)。
//      0014 起 DUT 改为 req/ack 翻转 (toggle) 握手, ack 以电平保持, 不再依赖
//      脉冲宽度, 任意时钟比都不会漏采。本 TB 另加两组极端比 (src 10ns/dst 7ns、
//      src 7ns/dst 10ns) 做背靠背事务, 覆盖原 1 拍 ack 会漏采的两个方向。
//   3. 激励在"看到 dst_valid 之后"才更新下一笔 src_data: 此时 src 域 FSM
//      仍在 WAIT_ACK, 距离下一次 IDLE 采样沿 >= 1 拍, 不丢数据也不重复发送。
//=============================================================================

module tb_cdc_handshake_sync;

    localparam int  N        = 32;
    localparam real SRC_HALF = 4.75;  // src_clk 半周期 → 9.5ns
    localparam real DST_HALF = 5.0;   // dst_clk 半周期 → 10ns
    // 0014 极端比: A = src 10ns / dst 7ns, B = src 7ns / dst 10ns
    localparam real A_SRC_HALF = 5.0;
    localparam real A_DST_HALF = 3.5;
    localparam real B_SRC_HALF = 3.5;
    localparam real B_DST_HALF = 5.0;

    //---------------------------------------------------------------
    // DUT 接口
    //---------------------------------------------------------------
    logic          src_clk;
    logic          dst_clk;
    logic          src_rst_n;
    logic          dst_rst_n;
    logic [N-1:0]  src_data;
    logic          src_valid;
    wire           src_ready;
    wire  [N-1:0]  dst_data;
    wire           dst_valid;

    logic          dst_ready = 1'b1;  // TB 下游就绪观测信号 (DUT 无该端口)

    //---------------------------------------------------------------
    // 计分/监测
    //---------------------------------------------------------------
    int            tc_pass = 0;
    int            tc_fail = 0;
    int            tc_total = 0;

    int            x_err          = 0;  // 复位释放期间输出为 X
    int            dup_err        = 0;  // 相邻两拍 dst_valid (重复投递)
    int            sr_ready_viol  = 0;  // src_ready != 0
    int            bp_low_cycles  = 0;  // dst_ready=0 的周期数
    int            bp_valid_cnt   = 0;  // dst_ready=0 期间仍投递的次数 (仅统计)
    int            dst_word_cnt   = 0;  // 已收到的 dst_valid 笔数
    int            exp_hi         = 0;  // 已登记的期望笔数 (绝对索引上界)

    logic [N-1:0]  got  [0:63];
    logic [N-1:0]  exp_q[0:63];
    logic [N-1:0]  wr_data [0:15];

    logic          prev_dst_valid = 1'b0;
    int            bp_cnt = 0;
    bit            bp_hold = 1'b0;

    `define TC_CHECK(cond, msg) \
        begin \
            tc_total = tc_total + 1; \
            if (cond) begin \
                $display("[CASE-%0d] PASS: %s", tc_total, msg); \
                tc_pass = tc_pass + 1; \
            end else begin \
                $display("[CASE-%0d] FAIL: %s", tc_total, msg); \
                tc_fail = tc_fail + 1; \
            end \
        end

    //---------------------------------------------------------------
    // DUT
    //---------------------------------------------------------------
    cdc_handshake_sync #(
        .N (N)
    ) dut (
        .src_clk   (src_clk),
        .src_rst_n (src_rst_n),
        .src_data  (src_data),
        .src_valid (src_valid),
        .src_ready (src_ready),
        .dst_clk   (dst_clk),
        .dst_rst_n (dst_rst_n),
        .dst_data  (dst_data),
        .dst_valid (dst_valid)
    );

    //---------------------------------------------------------------
    // 0014: 极端时钟比实例 A (src 10ns / dst 7ns) 与 B (src 7ns / dst 10ns)
    //   只做背靠背事务 + ack 计数/重复写检查, 覆盖原 1 拍 ack 漏采的两个方向
    //---------------------------------------------------------------
    logic          a_src_clk, a_dst_clk, a_src_rst_n, a_dst_rst_n;
    logic          a_src_valid;
    logic [N-1:0]  a_src_data;
    wire           a_src_ready;
    wire  [N-1:0]  a_dst_data;
    wire           a_dst_valid;

    logic          b_src_clk, b_dst_clk, b_src_rst_n, b_dst_rst_n;
    logic          b_src_valid;
    logic [N-1:0]  b_src_data;
    wire           b_src_ready;
    wire  [N-1:0]  b_dst_data;
    wire           b_dst_valid;

    cdc_handshake_sync #(.N(N)) dut_ratio_a (
        .src_clk(a_src_clk), .src_rst_n(a_src_rst_n), .src_data(a_src_data),
        .src_valid(a_src_valid), .src_ready(a_src_ready),
        .dst_clk(a_dst_clk), .dst_rst_n(a_dst_rst_n),
        .dst_data(a_dst_data), .dst_valid(a_dst_valid)
    );

    cdc_handshake_sync #(.N(N)) dut_ratio_b (
        .src_clk(b_src_clk), .src_rst_n(b_src_rst_n), .src_data(b_src_data),
        .src_valid(b_src_valid), .src_ready(b_src_ready),
        .dst_clk(b_dst_clk), .dst_rst_n(b_dst_rst_n),
        .dst_data(b_dst_data), .dst_valid(b_dst_valid)
    );

    initial a_src_clk = 1'b0;
    always #(A_SRC_HALF) a_src_clk = ~a_src_clk;
    initial a_dst_clk = 1'b0;
    always #(A_DST_HALF) a_dst_clk = ~a_dst_clk;

    initial b_src_clk = 1'b0;
    always #(B_SRC_HALF) b_src_clk = ~b_src_clk;
    initial b_dst_clk = 1'b0;
    always #(B_DST_HALF) b_dst_clk = ~b_dst_clk;

    logic [N-1:0] a_exp [0:15];
    logic [N-1:0] b_exp [0:15];
    int           a_ack_cnt = 0, a_err = 0, a_dup = 0;
    int           b_ack_cnt = 0, b_err = 0, b_dup = 0;
    logic         a_prev_v = 1'b0, b_prev_v = 1'b0;

    always @(posedge a_dst_clk) begin
        if (a_dst_rst_n === 1'b1 && a_dst_valid === 1'b1) begin
            if (a_ack_cnt < 16 && a_dst_data !== a_exp[a_ack_cnt]) a_err = a_err + 1;
            if (a_prev_v === 1'b1) a_dup = a_dup + 1;
            a_ack_cnt = a_ack_cnt + 1;
        end
        a_prev_v = a_dst_valid;
    end

    always @(posedge b_dst_clk) begin
        if (b_dst_rst_n === 1'b1 && b_dst_valid === 1'b1) begin
            if (b_ack_cnt < 16 && b_dst_data !== b_exp[b_ack_cnt]) b_err = b_err + 1;
            if (b_prev_v === 1'b1) b_dup = b_dup + 1;
            b_ack_cnt = b_ack_cnt + 1;
        end
        b_prev_v = b_dst_valid;
    end


    //---------------------------------------------------------------
    // 时钟 (主用例: src 9.5ns / dst 10ns)
    //---------------------------------------------------------------
    initial src_clk = 1'b0;
    always #(SRC_HALF) src_clk = ~src_clk;

    initial dst_clk = 1'b0;
    always #(DST_HALF) dst_clk = ~dst_clk;

    //---------------------------------------------------------------
    // dst_valid 上升沿采样 (避开与 DUT always_comb 的阻塞赋值竞争)
    //---------------------------------------------------------------
    always @(posedge dst_valid) begin
        if (dst_rst_n === 1'b1) begin
            if (dst_word_cnt < 64)
                got[dst_word_cnt] = dst_data;
            dst_word_cnt = dst_word_cnt + 1;
            if (dst_ready !== 1'b1)
                bp_valid_cnt = bp_valid_cnt + 1;
        end
    end

    //---------------------------------------------------------------
    // dst 域逐拍监测: X / 重复投递 / src_ready / 背压
    //---------------------------------------------------------------
    always @(posedge dst_clk) begin
        if (dst_rst_n === 1'b1) begin
            if (prev_dst_valid === 1'b1 && dst_valid === 1'b1)
                dup_err = dup_err + 1;
            if ($isunknown(dst_valid) || $isunknown(dst_data))
                x_err = x_err + 1;
        end
        prev_dst_valid = dst_valid;

        if (src_ready !== 1'b0)
            sr_ready_viol = sr_ready_viol + 1;
        if (dst_ready === 1'b0)
            bp_low_cycles = bp_low_cycles + 1;
    end

    //---------------------------------------------------------------
    // 下游就绪模型: 3 拍就绪 / 6 拍不就绪 (间歇背压), bp_hold 时强制 0
    //---------------------------------------------------------------
    always @(posedge dst_clk) begin
        bp_cnt = (bp_cnt >= 8) ? 0 : bp_cnt + 1;
        if (bp_hold)
            dst_ready = 1'b0;
        else
            dst_ready = (bp_cnt < 3);
    end

    //---------------------------------------------------------------
    // 任务
    //---------------------------------------------------------------
    // 等待第 target 笔投递 (最多 max_cyc 个 dst 周期, 超时记 FAIL, 不死等)
    task automatic wait_word(input int target, input int max_cyc);
        int t;
        t = 0;
        while (dst_word_cnt < target && t < max_cyc) begin
            @(posedge dst_clk);
            t = t + 1;
        end
        if (dst_word_cnt < target) begin
            $display("[WAIT] timeout: expect word #%0d, received %0d (waited %0d dst cycles)",
                     target, dst_word_cnt, t);
            $display("       提示: 0014 起 ack 为翻转电平, 不应再漏采; 超时说明握手/复位协调有问题");
            tc_total = tc_total + 1;
            tc_fail  = tc_fail + 1;
        end
    endtask

    // 连续发送 n 笔 (wr_data[0..n-1]), 每笔在观测到 dst 投递后才换下一笔
    task automatic send_phase(input int n);
        int i;
        int b0;
        b0 = dst_word_cnt;
        for (i = 0; i < n; i = i + 1) begin
            exp_q[b0 + i] = wr_data[i];
        end
        exp_hi = b0 + n;

        // 数据先建立 1 个 src 拍, 满足 DUT data_stable_during_valid 断言
        src_data = wr_data[0];
        @(posedge src_clk);
        src_valid = 1'b1;

        for (i = 0; i < n; i = i + 1) begin
            wait_word(b0 + i + 1, 2000);
            if (i < n - 1)
                src_data = wr_data[i + 1];
            else
                src_valid = 1'b0;
        end
    endtask

    // 校验: 笔数 == 期望笔数, 且逐笔数值一致 (无丢无重)
    task automatic check_phase(input int tid);
        int i;
        bit err;
        err = 1'b0;
        if (dst_word_cnt != exp_hi)
            err = 1'b1;
        for (i = 0; i < exp_hi; i = i + 1) begin
            if (got[i] !== exp_q[i])
                err = 1'b1;
        end
        if (err) begin
            $display("[PHASE-%0d] expected %0d words, received %0d", tid, exp_hi, dst_word_cnt);
            for (i = 0; i < exp_hi; i = i + 1) begin
                $display("    [%0d] exp=0x%08h got=0x%08h", i, exp_q[i], got[i]);
            end
        end
        `TC_CHECK(!err, "逐笔比对一致: 无丢无重且顺序正确")
    endtask

    //---------------------------------------------------------------
    // 主流程
    //---------------------------------------------------------------
    int base;

    initial begin
        $display("============================================================");
        $display(" cdc_handshake_sync — PASS/FAIL Testbench (N=%0d)", N);
        $display(" src_clk=10ns / dst_clk=9.5ns (异步, 理由见文件头)");
        $display("============================================================");

        src_rst_n = 1'b0;
        dst_rst_n = 1'b0;
        src_data  = '0;
        src_valid = 1'b0;

        repeat (10) @(posedge src_clk);
        src_rst_n = 1'b1;
        repeat (10) @(posedge dst_clk);
        dst_rst_n = 1'b1;
        repeat (10) @(posedge src_clk);

        //====================== TC-0 复位后静止 ======================
        `TC_CHECK(dst_word_cnt == 0 && dst_valid === 1'b0 && src_ready === 1'b0,
                  "复位释放后: 无 dst_valid, src_ready=0")

        //====================== a) 8 笔多比特连续握手 ================
        $display("[PHASE-1] a) 8 笔多比特连续握手 (dst_ready 间歇为 0)");
        wr_data[0] = 32'h0000_0000;
        wr_data[1] = 32'hFFFF_FFFF;
        wr_data[2] = 32'hAAAA_AAAA;
        wr_data[3] = 32'h5555_5555;
        wr_data[4] = 32'h1234_5678;
        wr_data[5] = 32'h9ABC_DEF0;
        wr_data[6] = 32'h00FF_00FF;
        wr_data[7] = 32'hFF00_FF00;
        send_phase(8);
        check_phase(1);
        `TC_CHECK(bp_low_cycles > 5,
                  "间歇背压已生效: dst_ready 出现过 0")
        if (bp_valid_cnt > 0)
            $display("[INFO] dst_ready=0 期间 DUT 仍投递 %0d 笔 (DUT 无 dst_ready 反压端口)",
                     bp_valid_cnt);

        //====================== b1) 传输中途 src 复位 ================
        $display("[PHASE-2] b1) 传输中途拉低 src_rst_n (dst 已投递, src 仍在等 ack)");
        base = dst_word_cnt;
        exp_q[base] = 32'hDEAD_BEEF;
        exp_hi      = base + 1;
        src_data  = 32'hDEAD_BEEF;
        @(posedge src_clk);
        src_valid = 1'b1;
        wait_word(base + 1, 2000);          // dst 已收到该笔
        #1 src_rst_n = 1'b0;                // src 尚在 WAIT_ACK → 复位中断
        src_valid = 1'b0;
        src_data  = '0;
        repeat (20) @(posedge src_clk);      // 复位保持 ~200ns
        `TC_CHECK(dst_valid === 1'b0 && !$isunknown(dst_data),
                  "src 复位期间: dst_valid=0 且 dst_data 无 X")
        src_rst_n = 1'b1;
        repeat (20) @(posedge src_clk);      // 等 ack 同步链清空
        `TC_CHECK(dst_word_cnt == exp_hi,
                  "src 复位中断后无重复投递")
        check_phase(2);

        //====================== b2) 传输中途 dst 复位 ================
        $display("[PHASE-3] b2) 传输中途拉低 dst_rst_n");
        base = dst_word_cnt;
        exp_q[base] = 32'hCAFE_F00D;
        exp_hi      = base + 1;
        src_data  = 32'hCAFE_F00D;
        @(posedge src_clk);
        src_valid = 1'b1;
        wait_word(base + 1, 2000);
        #1 dst_rst_n = 1'b0;
        src_valid = 1'b0;
        src_data  = '0;
        repeat (20) @(posedge dst_clk);
        `TC_CHECK(dst_valid === 1'b0 && !$isunknown(dst_data),
                  "dst 复位期间: dst_valid=0 且 dst_data 无 X")
        dst_rst_n = 1'b1;
        repeat (20) @(posedge dst_clk);
        // DUT 无超时/重试机制: 目的域单独复位会丢掉 ack, src FSM 将永久停在
        //   WAIT_ACK (用例中可观察到 handshake_closed SVA 报一次 $error)。
        //   故按两域协调复位恢复 (真实使用中也必须先 dst 后 src 整体复位)。
        src_rst_n = 1'b0;
        repeat (20) @(posedge src_clk);
        src_rst_n = 1'b1;
        repeat (20) @(posedge dst_clk);
        `TC_CHECK(dst_valid === 1'b0 && src_ready === 1'b0,
                  "协调复位后: 无残留 dst_valid, src_ready=0")
        check_phase(3);

        $display("[PHASE-4] b2-续) 复位后重新发送 3 笔");
        wr_data[0] = 32'h0F0F_0F0F;
        wr_data[1] = 32'hF0F0_F0F0;
        wr_data[2] = 32'h1357_9BDF;
        send_phase(3);
        check_phase(4);

        //====================== c) dst 侧长时间背压 ==================
        $display("[PHASE-5] c) dst_ready 长时间为 0 (背压)");
        bp_hold = 1'b1;
        repeat (5) @(posedge dst_clk);
        base = dst_word_cnt;
        exp_q[base] = 32'hA5A5_5A5A;
        exp_hi      = base + 1;
        src_data  = 32'hA5A5_5A5A;
        @(posedge src_clk);
        src_valid = 1'b1;
        wait_word(base + 1, 2000);
        src_valid = 1'b0;
        src_data  = '0;
        repeat (40) @(posedge dst_clk);      // 背压窗口: dst_ready 持续 0
        `TC_CHECK(src_ready === 1'b0 && sr_ready_viol == 0,
                  "背压窗口内 src_ready 恒为 0 (握手不完成)")
        `TC_CHECK(dst_word_cnt == exp_hi,
                  "背压窗口内无重复/超前投递")
        check_phase(5);

        $display("[PHASE-6] c-续) 背压解除后继续发送 4 笔");
        bp_hold = 1'b0;
        repeat (3) @(posedge dst_clk);
        wr_data[0] = 32'h1111_1111;
        wr_data[1] = 32'h2222_2222;
        wr_data[2] = 32'h4444_4444;
        wr_data[3] = 32'h8888_8888;
        send_phase(4);
        check_phase(6);

        //=============================================================
        // 0014: 极端时钟比背靠背事务
        //   A: src 10ns / dst 7ns (dst 快) — 原 1 拍 ack 会漏采的方向
        //   B: src 7ns / dst 10ns (src 快) — 反向
        //=============================================================
        begin : ratio_extremes
            int i;
            a_src_rst_n = 1'b0; a_dst_rst_n = 1'b0;
            b_src_rst_n = 1'b0; b_dst_rst_n = 1'b0;
            a_src_valid = 1'b0; a_src_data = '0;
            b_src_valid = 1'b0; b_src_data = '0;
            a_ack_cnt = 0; a_err = 0; a_dup = 0;
            b_ack_cnt = 0; b_err = 0; b_dup = 0;
            for (i = 0; i < 12; i = i + 1) begin
                a_exp[i] = 32'hA500_0000 | i;
                b_exp[i] = 32'h5A00_0000 | i;
            end
            repeat (10) @(posedge a_src_clk);
            a_src_rst_n = 1'b1; a_dst_rst_n = 1'b1;
            b_src_rst_n = 1'b1; b_dst_rst_n = 1'b1;
            repeat (5) @(posedge a_src_clk);

            // A: src 10ns / dst 7ns — 背靠背 12 笔
            for (i = 0; i < 12; i = i + 1) begin
                a_src_data = a_exp[i];
                @(posedge a_src_clk);
                a_src_valid = 1'b1;
                @(posedge a_src_clk);
                a_src_valid = 1'b0;
                wait (a_ack_cnt == i + 1);
            end
            repeat (20) @(posedge a_dst_clk);
            `TC_CHECK(a_ack_cnt == 12 && a_err == 0 && a_dup == 0,
                      $sformatf("极端比 src10/dst7: 12 笔背靠背 ack=%0d err=%0d dup=%0d",
                                a_ack_cnt, a_err, a_dup))

            // B: src 7ns / dst 10ns — 背靠背 12 笔
            repeat (5) @(posedge b_src_clk);
            for (i = 0; i < 12; i = i + 1) begin
                b_src_data = b_exp[i];
                @(posedge b_src_clk);
                b_src_valid = 1'b1;
                @(posedge b_src_clk);
                b_src_valid = 1'b0;
                wait (b_ack_cnt == i + 1);
            end
            repeat (20) @(posedge b_dst_clk);
            `TC_CHECK(b_ack_cnt == 12 && b_err == 0 && b_dup == 0,
                      $sformatf("极端比 src7/dst10: 12 笔背靠背 ack=%0d err=%0d dup=%0d",
                                b_ack_cnt, b_err, b_dup))
        end

        //====================== 汇总 ================================
        $display("[INFO] x_err=%0d dup_err=%0d sr_ready_viol=%0d total_words=%0d",
                 x_err, dup_err, sr_ready_viol, dst_word_cnt);
        `TC_CHECK(x_err == 0 && dup_err == 0,
                  "全程无 X, 无重复/重叠 dst_valid")

        $display("============================================================");
        $display("SUMMARY: PASS=%0d / FAIL=%0d / TOTAL=%0d", tc_pass, tc_fail, tc_total);
        if (tc_fail == 0 && tc_pass == tc_total) begin
            $display("RESULT: PASS");
        end else begin
            $display("RESULT: FAIL");
            $fatal(1);
        end
        $display("============================================================");
        $finish;
    end

    // 绝对超时保护: 任何等待逻辑异常都不会挂死仿真
    initial begin
        #200000;
        $display("[WATCHDOG] 仿真超时 (200us): 握手未完成");
        $display("RESULT: FAIL");
        $fatal(1);
    end

endmodule
