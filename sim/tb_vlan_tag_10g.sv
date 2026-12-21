`timescale 1ns / 1ps
//=============================================================================
// tb_vlan_tag_10g.sv — 802.1Q VLAN Tag 插入 / 剥离 Testbench
//
// 0016: 按新接口 (AXI-Stream + insert/strip/passthru/TCI + 计数) 重写。
//
// Test Plan:
//   TC1 透传          : 关闭插入/剥离, 64B 帧逐字节一致
//   TC2 TX 插入       : 60B 帧 → 64B, 字节 12..15 = 81 00 TCI[15:8] TCI[7:0]
//   TC3 TX 插入 (64B) : 64B 帧 → 68B, 长度 +4 且逐字节比对
//   TC4 RX 剥离       : 带 0x8100 标签的 64B 帧 → 60B, 标签后内容前移 4B
//   TC5 RX 非 VLAN    : 无标签帧 → 原样输出 (不误剥)
//   TC6 RX 双标签     : Q-in-Q (0x8100 + 0x8100) → 只剥外层, 内层保留
//   TC7 RX 0x88A8     : 外层 TPID=0x88A8 → 不剥离
//   TC8 TX passthru   : 已带标签帧 + passthru_en=1 → 不重复插入
//   TC9 背压          : m_tready 50% 占空比, 插入/剥离结果仍正确
//   TC10 无气泡       : 帧内输出拍必须满 8 字节 (仅帧尾拍可 tkeep<全 1)
//   TC11 TX 插入 (24B) : 最短的"插入点在帧中"帧, 仅 1 个后转拍 → P1-01 定点用例
//   TC12 TX 插入 (128B): 长帧, 后转 (carry) 持续 14 拍, 逐字节比对
//   TC13 TX 插入 (1500B): 标准最大帧, 后转持续 186 拍, 逐字节比对
//
// P1-01 回归要点: 后转拍 (carry_mode) 的 m_keep 必须与实际有效字节一致。
//   修复前 rtl/mac/vlan_tag_10g.sv 的 `[2:0] nb3 = 3'd8` 被截断为 0,
//   carry_mode 下 tot=4 → m_keep=0x0F, 每拍丢 4 字节; >20B 帧必现。
//   因此 TC11~TC13 同时做三件事: 字节流逐字节比对、拍数比对、
//   keep 掩码合法性 (必须是连续低位掩码) 与帧内整拍检查。
//
// 判定: 任一 TC 失败 (err_cnt/bad_total/bad_keep_total 非 0) →
//   "RESULT: FAIL" + $fatal(1) (非零退出); 全部通过 → "RESULT: PASS"。
//   不存在"打了 FAIL 仍打印 PASS"的路径。
//=============================================================================
module tb_vlan_tag_10g;

    //------------------------------------------------------------------
    // DUT 接口
    //------------------------------------------------------------------
    logic        clk;
    logic        rst_n;

    logic        insert_en;
    logic        strip_en;
    logic        passthru_en;
    logic [15:0] tci;

    logic [63:0] s_tdata;
    logic [7:0]  s_tkeep;
    logic        s_tvalid;
    logic        s_tlast;
    logic        s_tready;

    logic [63:0] m_tdata;
    logic [7:0]  m_tkeep;
    logic        m_tvalid;
    logic        m_tlast;
    logic        m_tready;
    logic        bp_on;          // 背压开关 (50% 占空比)
    logic [7:0]  bp_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) bp_cnt <= 8'h0;
        else        bp_cnt <= bp_cnt + 8'd1;
    end
    assign m_tready = bp_on ? bp_cnt[0] : 1'b1;

    logic        vlan_detected;
    logic [15:0] vlan_tci;
    logic        ins_evt, strip_evt, short_evt;
    logic [15:0] ins_cnt, strip_cnt;

    vlan_tag_10g dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .insert_en_i        (insert_en),
        .strip_en_i         (strip_en),
        .passthru_en_i      (passthru_en),
        .tci_i              (tci),
        .s_tdata            (s_tdata),
        .s_tkeep            (s_tkeep),
        .s_tvalid           (s_tvalid),
        .s_tlast            (s_tlast),
        .s_tready           (s_tready),
        .m_tdata            (m_tdata),
        .m_tkeep            (m_tkeep),
        .m_tvalid           (m_tvalid),
        .m_tlast            (m_tlast),
        .m_tready           (m_tready),
        .rx_vlan_detected_o (vlan_detected),
        .rx_vlan_tci_o      (vlan_tci),
        .ins_evt_o          (ins_evt),
        .strip_evt_o        (strip_evt),
        .short_evt_o        (short_evt),
        .ins_cnt_o          (ins_cnt),
        .strip_cnt_o        (strip_cnt)
    );

    // 156.25 MHz
    always #3.2 clk = ~clk;

    //------------------------------------------------------------------
    // 发送队列 (每拍一条)
    //------------------------------------------------------------------
    logic [63:0] q_data[$];
    logic [7:0]  q_keep[$];
    logic        q_last[$];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_tvalid <= 1'b0;
            s_tdata  <= 64'h0;
            s_tkeep  <= 8'h0;
            s_tlast  <= 1'b0;
        end else if (!s_tvalid || s_tready) begin
            if (q_data.size() > 0) begin
                s_tvalid <= 1'b1;
                s_tdata  <= q_data.pop_front();
                s_tkeep  <= q_keep.pop_front();
                s_tlast  <= q_last.pop_front();
            end else begin
                s_tvalid <= 1'b0;
                s_tkeep  <= 8'h0;
                s_tlast  <= 1'b0;
            end
        end
    end

    //------------------------------------------------------------------
    // 输出采集
    //------------------------------------------------------------------
    byte         rx_bytes[$];     // 收到的字节
    int          rx_beats;        // 收到的拍数
    int          rx_bad_beats;    // 帧内 (非 tlast) 不满 8 字节的拍数
    int          rx_frames;
    int          bad_total = 0;   // 全测试期内帧内不满 8 字节的输出拍总数
    int          bad_keep_total = 0;  // keep 不是"连续低位掩码"的输出拍总数

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_beats     <= 0;
            rx_bad_beats <= 0;
            rx_frames    <= 0;
        end else if (m_tvalid && m_tready) begin
            for (int i = 0; i < 8; i++) begin
                if (m_tkeep[i]) rx_bytes.push_back(m_tdata[i*8 +: 8]);
            end
            rx_beats <= rx_beats + 1;
            if (!m_tlast && (m_tkeep != 8'hFF)) begin
                rx_bad_beats <= rx_bad_beats + 1;
                bad_total    = bad_total + 1;
            end
            // P1-01: keep 必须是"低 lane 连续"掩码 (0x0F/0x1F/0x3F/.../0xFF)。
            //   典型故障形态是数据 8 字节有效却给 keep=0x0F (高 4 lane 被丢),
            //   这类"keep 比数据窄"的错误在此统计, 并与逐字节比对互相印证。
            if ((m_tkeep & (m_tkeep + 8'h1)) != 8'h0) begin
                bad_keep_total = bad_keep_total + 1;
                $display("[FAIL] keep 掩码非连续低 lane: keep=%02h (time=%0t)", m_tkeep, $time);
            end
            if (m_tlast) rx_frames <= rx_frames + 1;
        end
    end

    //------------------------------------------------------------------
    // 期望 / 统计
    //------------------------------------------------------------------
    int err_cnt = 0;
    int tc_num  = 0;

    `define CHK(cond, msg) \
        if (!(cond)) begin \
            err_cnt = err_cnt + 1; \
            $display("[FAIL] TC%0d %s (time=%0t)", tc_num, msg, $time); \
        end

    //------------------------------------------------------------------
    // 工具任务
    //------------------------------------------------------------------
    function automatic logic [7:0] keep_of(input int n);
        keep_of = (n >= 8) ? 8'hFF : (8'hFF >> (8 - n));
    endfunction

    task automatic reset_bus();
        rst_n       = 1'b0;
        insert_en   = 1'b0;
        strip_en    = 1'b0;
        passthru_en = 1'b0;
        tci         = 16'h0;
        bp_on       = 1'b0;
        q_data.delete();
        q_keep.delete();
        q_last.delete();
        rx_bytes.delete();
        repeat (5) @(posedge clk);   // 复位期间由 always 块清零 rx_beats/rx_frames
        rst_n = 1'b1;
        repeat (2) @(posedge clk);
    endtask

    // 把字节流压入发送队列 (每 8 字节一拍, 末拍按实际字节数给 tkeep)
    task automatic push_frame(input byte pkt[$]);
        int n;
        int idx;
        n   = pkt.size();
        idx = 0;
        while (idx < n) begin
            int bn;
            logic [63:0] d;
            bn = (n - idx > 8) ? 8 : (n - idx);
            d  = 64'h0;
            for (int i = 0; i < bn; i++) d[i*8 +: 8] = pkt[idx + i];
            q_data.push_back(d);
            q_keep.push_back(keep_of(bn));
            q_last.push_back((idx + bn) >= n);
            idx = idx + bn;
        end
    endtask

    // 等待发送完成 + 输出帧结束 (带超时)
    task automatic wait_done(input int max_cycles = 5000);
        int cyc;
        cyc = 0;
        while ((q_data.size() > 0 || s_tvalid || rx_frames == 0) && cyc < max_cycles) begin
            @(posedge clk);
            cyc = cyc + 1;
        end
        repeat (4) @(posedge clk);
        `CHK(cyc < max_cycles, "等待输出超时")
    endtask

    // 逐字节比对
    task automatic cmp_bytes(input byte exp_bytes[$], input string tag);
        string got;
        int    err0;
        err0 = err_cnt;                       // P1-01: 按本用例基线判定, 不依赖全局累计
        `CHK(rx_bytes.size() == exp_bytes.size(),
             $sformatf("%s 字节数不符: exp=%0d got=%0d", tag, exp_bytes.size(), rx_bytes.size()))
        for (int i = 0; i < exp_bytes.size() && i < rx_bytes.size(); i++) begin
            if (rx_bytes[i] !== exp_bytes[i]) begin
                `CHK(1'b0, $sformatf("%s 字节[%0d] 不符: exp=%02h got=%02h",
                                    tag, i, exp_bytes[i], rx_bytes[i]))
                i = exp_bytes.size();
            end
        end
        if (err_cnt != err0) begin
            got = "";
            for (int i = 0; i < rx_bytes.size() && i < 24; i++)
                got = {got, $sformatf("%02h ", rx_bytes[i])};
            $display("        got 前 24B: %s", got);
        end
    endtask

    //------------------------------------------------------------------
    // 帧构造
    //------------------------------------------------------------------
    // DA(6) + SA(6) + type(2) + payload(n) → 总长 = 14 + n
    function automatic void build_frame(output byte pkt[$], input int payload_n,
                                        input logic [15:0] etype,
                                        input logic is_tagged,
                                        input logic [15:0] vtag,
                                        input bit double_tag);
        pkt.delete();
        for (int i = 0; i < 6; i++) pkt.push_back(8'hFF);                 // DA
        for (int i = 0; i < 6; i++) pkt.push_back(8'h02 + i);             // SA
        if (is_tagged) begin
            pkt.push_back(8'h81); pkt.push_back(8'h00);
            pkt.push_back(vtag[15:8]); pkt.push_back(vtag[7:0]);
            if (double_tag) begin
                pkt.push_back(8'h81); pkt.push_back(8'h00);
                pkt.push_back(8'h30); pkt.push_back(8'h01);
            end
        end
        pkt.push_back(etype[15:8]); pkt.push_back(etype[7:0]);
        for (int i = 0; i < payload_n; i++) pkt.push_back(i[7:0]);
    endfunction

    //------------------------------------------------------------------
    // 主流程
    //------------------------------------------------------------------
    byte pkt[$];
    byte exp[$];
    int  base_n;

    initial begin
        clk = 1'b0;

        //==============================================================
        // TC1 透传
        //==============================================================
        tc_num = 1;
        reset_bus();
        build_frame(pkt, 50, 16'h0800, 1'b0, 16'h0, 1'b0);   // 64B
        base_n = pkt.size();
        `CHK(base_n == 64, "TC1 帧构造长度应为 64")
        exp.delete();
        foreach (pkt[i]) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC1 透传");
        `CHK(rx_beats == 8, $sformatf("TC1 输出拍数应为 8, got=%0d", rx_beats))
        `CHK(ins_cnt == 0 && strip_cnt == 0, "TC1 不应产生插入/剥离计数")

        //==============================================================
        // TC2 TX 插入 (60B → 64B)
        //==============================================================
        tc_num = 2;
        reset_bus();
        insert_en = 1'b1;
        tci       = 16'h2037;                                 // PCP=1 DEI=0 VID=0x037
        build_frame(pkt, 46, 16'h0800, 1'b0, 16'h0, 1'b0);    // 14+46 = 60B
        `CHK(pkt.size() == 60, "TC2 帧构造长度应为 60")
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);   // DA+SA
        exp.push_back(8'h81); exp.push_back(8'h00);           // TPID
        exp.push_back(8'h20); exp.push_back(8'h37);           // TCI
        for (int i = 12; i < 60; i++) exp.push_back(pkt[i]);  // 其余前移
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC2 插入");
        `CHK(rx_bytes.size() == 64, $sformatf("TC2 插入后应为 64B, got=%0d", rx_bytes.size()))
        `CHK(ins_cnt == 16'd1, $sformatf("TC2 插入计数应为 1, got=%0d", ins_cnt))
        `CHK(rx_beats == 8, $sformatf("TC2 输出拍数应为 8, got=%0d", rx_beats))

        //==============================================================
        // TC3 TX 插入 (64B → 68B) + 末拍/尾拍拼接
        //==============================================================
        tc_num = 3;
        reset_bus();
        insert_en = 1'b1;
        tci       = 16'hA5C3;
        build_frame(pkt, 50, 16'h0806, 1'b0, 16'h0, 1'b0);    // 64B
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);
        exp.push_back(8'h81); exp.push_back(8'h00);
        exp.push_back(8'hA5); exp.push_back(8'hC3);
        for (int i = 12; i < 64; i++) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC3 插入");
        `CHK(rx_bytes.size() == 68, $sformatf("TC3 插入后应为 68B, got=%0d", rx_bytes.size()))
        // 64+4 = 68B → 8 满拍 + 1 个 4B 尾拍
        `CHK(rx_beats == 9, $sformatf("TC3 输出拍数应为 9, got=%0d", rx_beats))

        //==============================================================
        // TC4 RX 剥离 (64B tagged → 60B)
        //==============================================================
        tc_num = 4;
        reset_bus();
        strip_en = 1'b1;
        build_frame(pkt, 46, 16'h0800, 1'b1, 16'h2037, 1'b0); // 14+4+46 = 64B
        `CHK(pkt.size() == 64, "TC4 帧构造长度应为 64")
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);   // DA+SA
        for (int i = 16; i < 64; i++) exp.push_back(pkt[i]);  // 跳过标签
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC4 剥离");
        `CHK(rx_bytes.size() == 60, $sformatf("TC4 剥离后应为 60B, got=%0d", rx_bytes.size()))
        `CHK(strip_cnt == 16'd1, $sformatf("TC4 剥离计数应为 1, got=%0d", strip_cnt))
        `CHK(vlan_tci == 16'h2037, $sformatf("TC4 提取 TCI 应为 0x2037, got=%04h", vlan_tci))
        `CHK(rx_beats == 8, $sformatf("TC4 输出拍数应为 8, got=%0d", rx_beats))

        //==============================================================
        // TC5 RX 非 VLAN 帧不误剥
        //==============================================================
        tc_num = 5;
        reset_bus();
        strip_en = 1'b1;
        build_frame(pkt, 50, 16'h0800, 1'b0, 16'h0, 1'b0);    // 64B, 无标签
        exp.delete();
        foreach (pkt[i]) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC5 非 VLAN");
        `CHK(strip_cnt == 0, "TC5 不应产生剥离计数")

        //==============================================================
        // TC6 RX 双标签 (Q-in-Q): 只剥外层
        //==============================================================
        tc_num = 6;
        reset_bus();
        strip_en = 1'b1;
        build_frame(pkt, 42, 16'h0800, 1'b1, 16'h2037, 1'b1); // 14+8+42 = 64B
        `CHK(pkt.size() == 64, "TC6 帧构造长度应为 64")
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);
        for (int i = 16; i < 64; i++) exp.push_back(pkt[i]);  // 仅去掉外层 4B
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC6 双标签");
        `CHK(strip_cnt == 16'd1, "TC6 只应剥离一次")

        //==============================================================
        // TC7 RX 外层 TPID=0x88A8 不剥离
        //==============================================================
        tc_num = 7;
        reset_bus();
        strip_en = 1'b1;
        build_frame(pkt, 46, 16'h0800, 1'b0, 16'h0, 1'b0);
        pkt[12] = 8'h88; pkt[13] = 8'hA8;                    // 改 TPID
        exp.delete();
        foreach (pkt[i]) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC7 0x88A8");
        `CHK(strip_cnt == 0, "TC7 不应剥离 0x88A8")

        //==============================================================
        // TC8 TX passthru: 已带标签帧不重复插入
        //==============================================================
        tc_num = 8;
        reset_bus();
        insert_en   = 1'b1;
        passthru_en = 1'b1;
        tci         = 16'h1111;
        build_frame(pkt, 46, 16'h0800, 1'b1, 16'h2037, 1'b0); // 64B 已带标签
        exp.delete();
        foreach (pkt[i]) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC8 passthru");
        `CHK(ins_cnt == 0, "TC8 passthru 不应插入")
        `CHK(rx_bytes.size() == 64, "TC8 帧长应保持 64B")

        //==============================================================
        // TC9 背压 (m_tready 50%)
        //==============================================================
        tc_num = 9;
        reset_bus();
        insert_en = 1'b1;
        tci       = 16'h0BEA;
        build_frame(pkt, 50, 16'h0800, 1'b0, 16'h0, 1'b0);
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);
        exp.push_back(8'h81); exp.push_back(8'h00);
        exp.push_back(8'h0B); exp.push_back(8'hEA);
        for (int i = 12; i < 64; i++) exp.push_back(pkt[i]);
        // 背压: m_tready 50% 占空比 (bp_on 打开)
        bp_on = 1'b1;
        push_frame(pkt);
        wait_done(20000);
        bp_on = 1'b0;
        cmp_bytes(exp, "TC9 背压插入");
        `CHK(ins_cnt == 16'd1, "TC9 背压下仍应插入一次")

        //==============================================================
        // TC11 TX 插入 24B (P1-01 定点用例: 最短的后转 carry 帧)
        //   24B = 3 满拍: beat0(pos0) 透传, beat1(pos8) 插入, beat2(pos16)
        //   进入 carry_mode (r0_nb=8) → 修复前 tot=4+0=4/m_keep=0x0F 丢 4B
        //==============================================================
        tc_num = 11;
        reset_bus();
        insert_en = 1'b1;
        tci       = 16'h3064;
        build_frame(pkt, 10, 16'h0800, 1'b0, 16'h0, 1'b0);    // 14+10 = 24B
        `CHK(pkt.size() == 24, "TC11 帧构造长度应为 24")
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);
        exp.push_back(8'h81); exp.push_back(8'h00);
        exp.push_back(8'h30); exp.push_back(8'h64);
        for (int i = 12; i < 24; i++) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC11 24B 插入");
        `CHK(rx_bytes.size() == 28, $sformatf("TC11 插入后应为 28B, got=%0d", rx_bytes.size()))
        // 24+4 = 28B → 3 满拍 + 1 个 4B 尾拍
        `CHK(rx_beats == 4, $sformatf("TC11 输出拍数应为 4, got=%0d", rx_beats))
        `CHK(ins_cnt == 16'd1, $sformatf("TC11 插入计数应为 1, got=%0d", ins_cnt))
        `CHK(rx_frames == 1, $sformatf("TC11 应输出 1 帧, got=%0d", rx_frames))

        //==============================================================
        // TC12 TX 插入 128B: 16 拍帧, 后转 (carry) 覆盖 beat2~beat15 共 14 拍
        //==============================================================
        tc_num = 12;
        reset_bus();
        insert_en = 1'b1;
        tci       = 16'h7FFF;
        build_frame(pkt, 114, 16'h0800, 1'b0, 16'h0, 1'b0);   // 14+114 = 128B
        `CHK(pkt.size() == 128, "TC12 帧构造长度应为 128")
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);
        exp.push_back(8'h81); exp.push_back(8'h00);
        exp.push_back(8'h7F); exp.push_back(8'hFF);
        for (int i = 12; i < 128; i++) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done();
        cmp_bytes(exp, "TC12 128B 插入");
        `CHK(rx_bytes.size() == 132, $sformatf("TC12 插入后应为 132B, got=%0d", rx_bytes.size()))
        `CHK(rx_beats == 17, $sformatf("TC12 输出拍数应为 17, got=%0d", rx_beats))
        `CHK(ins_cnt == 16'd1, $sformatf("TC12 插入计数应为 1, got=%0d", ins_cnt))
        `CHK(rx_frames == 1, $sformatf("TC12 应输出 1 帧, got=%0d", rx_frames))

        //==============================================================
        // TC13 TX 插入 1500B: 标准最大帧 (188 拍), 后转覆盖 beat2~beat187 共 186 拍
        //   修复前该用例丢 740B, 是 P1-01 最直观的放大样本
        //==============================================================
        tc_num = 13;
        reset_bus();
        insert_en = 1'b1;
        tci       = 16'h1234;
        build_frame(pkt, 1486, 16'h0800, 1'b0, 16'h0, 1'b0);  // 14+1486 = 1500B
        `CHK(pkt.size() == 1500, "TC13 帧构造长度应为 1500")
        exp.delete();
        for (int i = 0; i < 12; i++) exp.push_back(pkt[i]);
        exp.push_back(8'h81); exp.push_back(8'h00);
        exp.push_back(8'h12); exp.push_back(8'h34);
        for (int i = 12; i < 1500; i++) exp.push_back(pkt[i]);
        push_frame(pkt);
        wait_done(20000);
        cmp_bytes(exp, "TC13 1500B 插入");
        `CHK(rx_bytes.size() == 1504, $sformatf("TC13 插入后应为 1504B, got=%0d", rx_bytes.size()))
        // 1500+4 = 1504B → 188 个满拍 (1504 % 8 == 0, 末拍即 tlast)
        `CHK(rx_beats == 188, $sformatf("TC13 输出拍数应为 188, got=%0d", rx_beats))
        `CHK(ins_cnt == 16'd1, $sformatf("TC13 插入计数应为 1, got=%0d", ins_cnt))
        `CHK(rx_frames == 1, $sformatf("TC13 应输出 1 帧, got=%0d", rx_frames))

        //==============================================================
        // TC10 无气泡 / keep 一致性 (全测试期累计, 放在最后)
        //==============================================================
        tc_num = 10;
        `CHK(bad_total == 0,
             $sformatf("TC10 帧内出现 %0d 个不满 8 字节的输出拍 (气泡)", bad_total))
        `CHK(bad_keep_total == 0,
             $sformatf("TC10 出现 %0d 个 keep 非连续低 lane 的输出拍", bad_keep_total))

        //==============================================================
        // 汇总 (唯一 PASS 出口: 三项计数全为 0)
        //==============================================================
        repeat (5) @(posedge clk);
        if (err_cnt == 0 && bad_total == 0 && bad_keep_total == 0) begin
            $display("RESULT: PASS (tb_vlan_tag_10g: 13 TC)");
        end else begin
            $display("RESULT: FAIL (errors=%0d, bad_beats=%0d, bad_keep=%0d)",
                     err_cnt, bad_total, bad_keep_total);
            $fatal(1, "tb_vlan_tag_10g FAILED");
        end
        $finish;
    end

    // 全局超时保护
    initial begin
        #5_000_000;
        $display("RESULT: FAIL (timeout)");
        $fatal(1, "tb_vlan_tag_10g TIMEOUT");
    end

endmodule
