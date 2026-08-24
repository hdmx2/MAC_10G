# 10G MAC IP FPGA 实现 — TR-2026-005 评审计划

| 项目编号 | TR-10G-MAC-2026-005 |
|---------|---------------------|
| 评审性质 | TR-2026-004 整改后复审 (验证 MI-060-A~K 整改最终有效性) |
| 评审日期 | 2026-08-13 |
| 评审依据 | GJB 7400-2012、GJB 546A-2020、GJB 5310-2010、GJB 438C、GJB 5000B、GJB 151B-2013、GJB 5435-2012、IEEE 802.3-2015 |
| 评审对象 | MI-060-A~K 整改交付物 + MI-060-J 综合+实现+bitstream 验证报告 (synth_verify_mi060j/) |
| 评审组 | 11 角色 (同 TR-2026-004) |

## 一、评审背景

TR-2026-004 评审 (2026-08-13) 结论: 不通过 (9 项核心阻断项 CRT-201~209)。
TR-2026-004 独立监督组 (IS1~IS5) 闭环决议: 有条件通过 (8/9 代码文档修复有效, 待 MI-060-J 验证)。
项目组执行 MI-060-A~K 整改, MI-060-J 综合+实现+bitstream 验证已执行 (synth_verify_mi060j/)。

本评审验证:
1. MI-060-J GJB 硬约束门禁达标
2. 9 项核心阻断项 (CRT-201~209) 最终闭环状态
3. 新发现问题识别 (TIMING-18×17 / BUFC-1 / 回归测试残留 FAIL)

## 二、MI-060-J 验证结果预审 (评审组已复核)

| 门禁项 | GJB 要求 | MI-060-J 实测 | 状态 |
|--------|---------|------|------|
| WNS (setup) | ≥ 0 ns | 0.006 ns | ✅ |
| WHS (hold) | ≥ 0 ns (目标 0.2 ns) | 0.210 ns | ✅ |
| 组合逻辑环路 | = 0 | 0 (check_timing loops=0) | ✅ |
| CDC Unsafe | = 0 | 0 | ✅ |
| CDC No ASYNC_REG | = 0 | 0 | ✅ |
| DRC Errors | = 0 | 0 | ✅ |
| Methodology Errors | = 0 | 0 | ✅ |
| 设计类 Critical Warnings | = 0 | 0 (NSTD-1/UCIO-1 PCB 引脚待分配) | ✅ |
| GTHE4 实例 | ≥ 1 | 1 (CHANNEL+COMMON) | ✅ |
| Bitstream 生成 | 成功 | ✅ mac_10g_top.bit | ✅ |

## 三、新发现问题 (MI-060-J 报告中)

| 问题 | 详情 | 严重级别 |
|------|------|---------|
| TIMING-18 × 17 | 新增 17 个 input ports 无 input delay (原 1→17, 疑似 MI-060-B 新增 temp_sensor_i/heartbeat_i 等端口未加约束) | P1 |
| BUFC-1 (新) | mdio IBUFCTRL 无 loads (IOBUF 修复引入) | P2 |
| RTSTAT-10 残留 2 | rxoutclk_int/txoutclk_int 无 routable loads (从 18→2, tkeep 已修复) | P2 |
| 回归测试残留 FAIL | MI-060-G 重跑仍 13 FAIL (8 FAIL + 5 ELAB FAIL), CRT-201 未完全闭环 | P0 |
