# 10G MAC IP FPGA 实现 — TR-2026-005 整改计划

| 项目 | 内容 |
|------|------|
| **文档编号** | Remediation_Plan_TR-10G-MAC-2026-005 |
| **版本** | V1.0 |
| **日期** | 2026-08-23 |
| **关联评审** | TR-2026-005 (有条件通过, 需完成 P0 整改后最终闭环) |
| **整改批次** | MI-061 |

## 一、整改范围

TR-2026-005 评审意见书确认的未闭环/有条件闭环项 + 新发现问题:

| 评审项 | 问题 | 对应整改 |
|--------|------|----------|
| CRT-201 | 回归测试 46 TB PASS 32/FAIL 14 (含 5 ELAB FAIL), 未达 PASS 46/FAIL 0 | MI-061-A/B1~B8 |
| CRT-203 | 功耗 1.399W 未回灌 (PRD 仍 1.209W) | MI-061-C |
| CRT-204 | PRD Tjmax 仍 125°C (应为 100°C 工业级) | MI-061-C |
| CRT-207 | RTM WNS=0.010 未回灌 (实测 0.006) | MI-061-C |
| CRT-209 | SVA 残留 axi_rst_n 2 处 (AS-04/AS-05) | MI-061-A |
| P1-004 | 功耗置信度矛盾 (报告 Low vs 文档 Medium) | MI-061-C |
| LL-060 | 经验教训未入库 | MI-061-D |
| CM | REV-INDEX/Micro_Improvement_Log/Deferred 签署缺失 | MI-061-E |
| — | 独立监督组最终决议 (TR-2026-005 闭环) | MI-061-F |

## 二、MI-061 子项跟踪

| 子项 | 描述 | 状态 |
|------|------|------|
| MI-061-A | P0-003 SVA 残留修正 (mac_10g_top.sv axi_rst_n→s_axi_rst_n, AS-04/AS-05) | ✅ 完成 |
| MI-061-B1 | CRT-201 GTHE4 行为模型回退 (5 个 ELAB FAIL TB) | ✅ 完成 |
| MI-061-B2 | CDC SVA 过约束放宽 (cdc_sync_2ff 区间断言, 修复 3 TB) | ✅ 完成 |
| MI-061-B3 | FCS 字节序闭环 (gen/chk/rx_engine 端到端自洽, crc64k+CRC32_MAGIC) | ✅ 完成 |
| MI-061-B4 | pma_reset 脉冲宽度 24 vs 32 核查修复 | ✅ 完成 |
| MI-061-B5 | tb_rx_boundary_mi047d 7/7 | ✅ 完成 |
| MI-061-B6 | tb_vlan_tag_10g 8/8 (RTL 3 缺陷修复: 相位边界/keep 语义/gap-fill) | ✅ 完成 |
| MI-061-B7 | phy_adapt_10g_tb 10/10 (RTL 1 缺陷: xgmii_rx_captured 粘滞) | ✅ 完成 |
| MI-061-B8 | 全量回归重跑 (目标 PASS 46/FAIL 0) | 进行中 |
| MI-061-C | 功耗 1.399W 回灌 3 文档 + PRD Tjmax/RTM WNS/置信度 P1 回灌 | 待启动 |
| MI-061-D | LL-060-001~003 入库 + LL-R-038/039 经验教训 | 待启动 |
| MI-061-E | CM 补齐 (REV-INDEX MI-040~060 + Micro_Improvement_Log + Deferred 签署) | 待启动 |
| MI-061-F | 独立监督组 IS1~IS5 最终决议 (TR-2026-005 闭环) | 待启动 |

## 三、MI-061-B1 详细记录 (2026-08-23)

### 3.1 五个 ELAB FAIL TB 根因与修复

| TB | 根因 | 修复 | 结果 |
|----|------|------|------|
| tb_pcs_pma_wrapper | ① 编译未定义 BEHAVIORAL → 引用 GTHE4 原语; ② CRT-209 端口改名未同步 (gt_pll_locked_i 等 input→output) | 脚本加 `-d BEHAVIORAL`; TB 端口连接/信号类型同步 | 10/10 PASS, 0 Error |
| pcs_pma_wrapper_tb | 同上 ② (tx_resetdone_i/rx_resetdone_i/gt_pll_locked_i) | 同上; TC03 改监视 DUT output 非 X | 10/10 PASS, 0 Error |
| tb_pma_gtys_wrapper | ① | 脚本加 `-d BEHAVIORAL` | 6/6 PASS |
| tb_mac_10g_fullchain | ① | 同上 | 18/18 PASS |
| tb_mac_10g | 层级引用过时 (dut.u_tx/u_rx → mac_core 内为 u_tx_engine/u_rx_engine) | TB 层级名修正 | 6/6 PASS |

**脚本修复** (符合 Detailed_Design §9.2.6 约定 "综合脚本不加 BEHAVIORAL 宏, TB 编译时加"; 2026-12-21 勘误: 原引 §4303 实为 DD 文件行号, DD 无该编号章节):
- `sim/run_regression_mi059b.ps1`: RTL 编译行加 `-d BEHAVIORAL`
- `sim/run_tb_mi061.ps1`: 同上

### 3.2 tb_mac_10g 恢复后暴露的 5 项 RTL 真实缺陷 (已修复)

ELAB 恢复后 tb_mac_10g 功能 FAIL 5/6, 深挖发现系统性缺陷链:

| # | 缺陷 | 根因 | 修复 |
|---|------|------|------|
| 1 | 非 8B 对齐帧尾拍字节丢失 (1518→1512, 939→936, 78→72) | mac_core `rx_data_valid` 仅认 rxc==00 满拍, addr_filter 在 partial 尾拍即判帧结束清 pass_o, 经 `tvalid_o = rx_eng_tvalid & addr_pass` 门控吞掉尾拍 | rx_data_valid 判据对齐 rx_engine (≠FF/FE/01, 含 partial/FCS 拍) |
| 2 | FCS 拍被当数据转发 (tkeep=0x0F) | rx_engine ST_DATA 无 FCS 拍识别, 依赖缺陷 1 的 addr_pass=0 "意外"遮挡 | rx_engine FCS 拍识别 (rxc[7:4]=F && rxc[3:0]=0 && rxd[63:32]=0x07070707) → 仅入 CRC 不转发 |
| 3 | 4B 尾拍帧被 FCS 剥离逻辑误剥 (60B 帧→56B) | TX partial 拍透传 tdata 残留, 4B 尾拍 (rxc=f0) 与 FCS 拍同型不可区分 | tx_engine XGMII lane 填充 (IEEE 802.3 Cl.46): 首个无效 lane=/T/ 0xFD, 其余=idle 0x07; RX 以 lane4 内容区分 |
| 4 | PAUSE 帧检测整体缺失 (rx_pause_cnt 恒 0) | mac_core flow_ctrl.rx_pause_req_i 恒接 0 (注释 "no pause frame detection") | rx_engine 增加 PAUSE 检测 (DA=01-80-C2-00-00-01 + Type 0x8808 + Opcode 0x0001 → 单拍脉冲 + quanta); mac_core 接通 flow_ctrl/stats |
| 5 | PAUSE 窗口内 TX 发帧丢首拍 | TB send_frame pre-drive 段不等 pause_active/tx_busy (TB 缺陷, 违反 AXI-S 握手) | TB send_frame 开头等待 `!(pause_active || tx_busy)` |

### 3.3 cdc_async_fifo 断言语义修正 (新暴露问题)

tb_pcs_pma_wrapper/pcs_pma_wrapper_tb 恢复后报 UNDERFLOW/Gray violation 误报:

- **UNDERFLOW 误报**: 断言 `empty_comb |-> !rd_en` 把内部防护条件当外部协议检查。使用者 (pcs_pma_wrapper) 以寄存器版 empty (MI-054 CRT-101 寄存器化, 滞后组合版 1 拍) 门控 rd_en, 读空后 1 拍内 rd_en=1 属正常时序; 指针推进由 `rd_en && !empty_comb` 防护, 无真实下溢。
  **修复**: 断言检查点改为指针不变量 `empty_comb |-> (rptr_gray_next == rptr_gray)` (语义强化, 非放宽); no_overflow 同理。
- **Gray violation 误报**: TB 以 blocking 赋值在 posedge 返回点驱动 wr_en (违反 LL-R-017), 与 FIFO always_ff 竞争。
  **修复**: TB 激励改 NBA (LL-R-017); RTL 断言加 `$isunknown` 防护 (复位释放初期 X 态)。

### 3.4 受影响回归 (全 PASS)

| TB | 结果 |
|----|------|
| tb_tx_engine_10g (RTL 改动) | 6/6 PASS |
| tb_rx_engine_10g (RTL 改动 + 激励对齐真实线格式) | 6/6 PASS |
| tb_rx_boundary_mi047d (同上) | 7/7 PASS |
| tb_addr_filter_10g | 11/11 PASS |
| tb_cdc_async_fifo_mi054 (断言改动) | 12/12 PASS |

### 3.5 验证证据

- 仿真日志: `sim/mi061_work/tb_ppw_r3.log` (tb_pcs_pma_wrapper 10/10 0 Error), `tb_mac_10g_dbg5.log` (tb_mac_10g 6/6 PASS) 等
- B2B 帧长恢复: 114/389/664/939/1214/1518/78 全部精确匹配 (尾拍 2/5/0/3/6/6/6 字节)

## 四、变更文件清单 (MI-061-B1)

**RTL**:
- `rtl/mac/tx_engine_10g.sv`: xgmii_lane_fill 函数 (/T/ 0xFD + idle 0x07)
- `rtl/mac/rx_engine_10g.sv`: FCS 拍剥离 + PAUSE 检测 (rx_pause_req_o/rx_pause_quanta_o 新端口)
- `rtl/mac/mac_core_10g.sv`: rx_data_valid 判据 + PAUSE 信号接通 flow_ctrl/stats
- `rtl/cdc/cdc_async_fifo.sv`: no_overflow/no_underflow 断言语义修正 + Gray X 防护

**TB**:
- `sim/tb_pcs_pma_wrapper.sv`: 端口同步 + 激励 NBA 化
- `sim/pcs_pma_wrapper_tb/pcs_pma_wrapper_tb.sv`: 端口同步 + TC03 改监视
- `sim/tb_mac_10g.sv`: 层级名 + send_frame 就绪等待 + recv 调试探针 (临时)
- `sim/tb_rx_engine_10g.sv`: FCS 拍激励对齐真实线格式 (0x07070707)
- `sim/tb_rx_boundary_mi047d.sv`: 同上

**脚本**:
- `sim/run_regression_mi059b.ps1`: RTL 编译加 -d BEHAVIORAL
- `sim/run_tb_mi061.ps1`: 同上
