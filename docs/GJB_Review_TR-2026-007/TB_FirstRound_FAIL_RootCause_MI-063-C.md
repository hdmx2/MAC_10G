# MI-063-C: 首轮 3 TB FAIL 根因记录 (TR-2026-007 P1-10 整改)

| 项 | 内容 |
|----|------|
| 文档编号 | TB_FirstRound_FAIL_RootCause_MI-063-C |
| 对应 P1 | P1-10 (新增 5 TB 未纳入回归、首轮 3 TB FAIL 修复零根因记录) |
| 创建日期 | 2026-08-24 |
| 依据 | Review_Opinion_TR-2026-007.md §3.3 P1-10 |

## 一、首轮验证记录 (2026-08-24 10:47:36)

日志: sim/mi062_new_tb_verify_log.txt

| TB | 首轮结果 | 失败场景 | 修复后结果 |
|----|---------|---------|---------|
| tb_mac_10g_top_integ | ELAB FAIL | GTHE4/IBUFDS_GTE4/IOBUF 原语未找到 | 11:22 PASS (需 BEHAVIORAL 宏 + unisims/glbl 编译) |
| tb_clock_monitor_mi062 | FAIL (2/6) | SC-2 xgmii_clk 丢失未检出 / SC-3 pcs_clk 丢失未检出 | 10:51 PASS (6/6) |
| tb_sec_boot_protect_mi062 | FAIL (9/10) | SC-5 复位后 boot_locked 未重初始化 | 10:51 PASS (10/10) |
| tb_thermal_protect_mi062 | PASS (6/6) | — | — |
| tb_wdt_hb_monitor_mi062 | PASS (4/4) | — | — |

## 二、根因分析

### 2.1 tb_mac_10g_top_integ ELAB FAIL

**根因**: mac_10g_top 实例化 GTHE4_CHANNEL/GTHE4_COMMON/IBUFDS_GTE4 真实原语,需 secureip 加密模型库;另实例化 IOBUF 需 unisims 库 + glbl 模块。

**修复**: 编译 RTL 时加 `-d BEHAVIORAL` 宏走行为模型;单独编译 IOBUF.v 和 glbl.v;elaboration 时指定 `xil_defaultlib.glbl` 作为第二顶层。

**性质**: 环境配置问题,非 RTL 缺陷,非 TB 期望错误。

### 2.2 tb_clock_monitor_mi062 SC-2/SC-3 时钟丢失未检出

**根因**: clock_monitor 的时钟丢失检测机制为: 每 MONITOR_PERIOD(=100) 个 clk_i 周期检查一次被测时钟是否翻转;连续 CLK_LOST_THRESH(=10) 个监控周期未翻转才判定丢失。总等待时间 = 100×10 = 1000 个 clk_i 周期。TB 首轮仅等待 200 个周期,远不够。

**修复**: 将等待周期从 200 增加到 1200 (1000 + 20% 余量)。

**性质**: TB 等待窗口不足,非 RTL 检测延迟缺陷 (修复后 6/6 PASS 证实 RTL 功能正确)。

### 2.3 tb_sec_boot_protect_mi062 SC-5 复位后 boot_locked 未重初始化

**根因**: SC-5 复位前未清除 cfg_done_i/sec_boot_ok_i。复位释放后,因 cfg_done_i=1 && sec_boot_ok_i=1 仍成立,boot_state 从 BOOT_LOCK→BOOT_WAIT→BOOT_OK 快速跳转,boot_locked_o 迅速变 0。

**修复**: SC-5 复位前先清除 cfg_done_i 和 sec_boot_ok_i,模拟真实上电序列。

**性质**: TB 激励时序问题 (复位前未清除输入),非 RTL 语义缺陷。RTL 设计行为正确: 复位清除 tamper 告警并回到 BOOT_LOCK 初态,符合 TAMPER_LOCK"须复位方可解除"语义。修复方向是"修正 TB 期望"而非"调整 RTL 迎合 TB" (TR-007 §3.5 安全专家要求确认)。

## 三、结论

3 个首轮 FAIL 的根因均为 **TB 激励/环境配置问题**,非 RTL 功能缺陷:
- 1 个环境配置 (BEHAVIORAL 宏 + unisims 库)
- 1 个等待窗口不足 (200→1200 周期)
- 1 个激励时序问题 (复位前未清除输入)

修复后 5 个 TB 全部 PASS (9/9 + 6/6 + 4/4 + 6/6 + 10/10 = 35/35),证实 RTL 功能正确。