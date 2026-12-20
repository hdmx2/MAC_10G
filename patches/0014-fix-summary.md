# 0014 交付摘要 — 修复 cdc_handshake_sync 的 ack 漏采与死锁

日期：2026-12-20　提交：`c416812 fix(cdc): 握手 ack 保持到 req 撤销`
环境：云端 Linux 沙箱（无 Vivado / XSim）。
结论：**静态解析 0 error；XSim 未运行，握手时序与 TB PASS/FAIL 待 Windows + Vivado 2020.2 回归。**

---

## 1 根因

`ack_from_dst = (dst_state == DST_VALID)` 仅保持 1 个 `dst_clk` 周期。
当 `dst_clk` 快于 `src_clk`（如 src 10ns / dst 7ns）时，该脉冲可能整拍落在
src 域 2FF 采样沿之间被漏采，`src` 永久停在 `SRC_WAIT_ACK`，第二笔起死锁。

## 2 修复：翻转 (toggle) 握手

`rtl/cdc/cdc_handshake_sync.sv`（重写数据通路，端口/参数不变）：

| 行位 | 内容 |
|---|---|
| L51-67 | `src_toggle`：仅在该笔启动（IDLE 且 `src_valid`）时翻转，电平保持到事务完成 |
| L80-92 | `SRC_WAIT_ACK` 判据改为 `src_ack_sync == src_toggle`（电平比较，非脉冲） |
| L96-101 | ack 同步器改为同步 `dst_ack_toggle`（电平） |
| L118-150 | dst 侧：`req_sync != dst_ack_toggle` 即有待处理事务；`DST_VALID` 输出 1 拍 `dst_valid`；VALID 结束时 `dst_ack_toggle <= req_sync`（保持，下一笔再翻转） |
| L153-158 | `dst_data = data_hold`，事务期间由 src 域保持稳定 |

任意时钟比下 ack 都由电平携带，不会漏采；toggle 每笔只翻转一次，ack 与 req 一一对应。
新增 SVA：
- `ack_single_use`：看到匹配 ack 后下一拍必回 IDLE（ack 不重复消耗）；
- `one_valid_per_req`：`DST_VALID` 只持续 1 拍（每笔 req 一次 ack）；
- `valid_needs_req`：`dst_valid` 只在存在未确认 req 时出现；
- `dst_data_stable`：`dst_valid` 期间 `dst_data` 稳定（无重复写/半更新）。
保留 `handshake_closed`（10 拍）与 `data_stable_during_valid`。

## 3 例化点影响核查

全仓 `cdc_handshake_sync` 仅 2 处例化：
- `rtl/top/mac_10g_top.sv:791` N=3（PMA 复位 FSM 状态跨到 s_axi 域，`src_valid` 为状态变化单拍脉冲）；
- `rtl/top/mac_10g_top.sv:1303` N=416（MAC 统计快照跨到 s_axi 域，`src_valid` 为快照翻转单拍脉冲）。

两者都是"单拍启动 + dst_valid 单拍锁存"的用法，端口语义未变；翻转握手只把完成
时延从 ~3 拍增加到 ~5 拍（2 dst + 2 src），`handshake_closed` 10 拍窗口仍满足。
WDT/心跳模块未例化本模块（已全仓确认）。`src_valid` 在 WAIT_ACK 期间到来的脉冲
仍按原语义忽略，非本批引入的回归。

## 4 TB 更新

`sim/tb_cdc_handshake_sync.sv`：
- 主用例时钟改为 **src 9.5ns / dst 10ns**（原 10/9.5），复位/背压/逐笔比对用例保留；
- 新增两个独立 DUT 实例做极端比背靠背（L109-175 实例与监视，L426-471 驱动）：
  - A：src 10ns / dst 7ns，连续 12 笔，检查 `ack==12`、逐笔数值一致、无相邻重复 `dst_valid`；
  - B：src 7ns / dst 10ns，同检查；
- 原 `wait_word` 超时提示改为"ack 为翻转电平，超时说明握手/复位协调异常"；
- 保留 200µs 看门狗与 `RESULT: FAIL` + `$fatal(1)`。

## 5 静态验证

| 检查 | 结果 |
|---|---|
| PySlang 9.1.0 `-d XSIM -d BEHAVIORAL`（49 RTL + 7 CDC/PCS/TB = 56 文件） | **0 syntax error** |
| PySlang 细化 | 7 项全为基线：`csr_reg_map` 宏展开 3、Xilinx 原语 4（`pma_qpll_wrapper` 2 / `pma_gtye4_real` 1 / `mac_10g_top` 1） |
| 模块级细化（`cdc_handshake_sync` + TB） | 0 error（含 `dst_ack_toggle` 前向引用修正） |
| `python3 ci/run_all.py` | 2539 + 0 + 79 = **2618**（与基线一致） |
| XSim | **未运行** |

## 6 遗留

1. **复位协调**：src/dst 单域复位会使两域 toggle 失配，可能产生一次伪 `dst_valid`
   （数据为旧值）。顶层两处例化均使用同一复位源的同批释放，当前安全；若后续
   出现独立复位域，需加"复位后首笔丢弃"或复位同步。
2. `src_ready` 仍恒 0（无下游反压端口），语义未变。

## 7 待 Windows + Vivado 2020.2 验证

```powershell
cd C:\work\MAC_10G\sim
make test_cdc_handshake_sync    # 主用例 + 极端比 A/B 应全 PASS
powershell -File run_regression_mi059b.ps1
```
重点：A/B 两组 12 笔背靠背 `ack_cnt=12`、`err=0`、`dup=0`；SVA
`ack_single_use`/`one_valid_per_req`/`valid_needs_req` 无 `$error`；
`tb_mac_10g_top_integ` 中 N=3/N=416 握手时延增加后统计快照与复位状态仍正确。

## 8 交付物绝对路径

- 补丁：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0014-fix-cdc-handshake.patch`
- 本摘要：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0014-fix-summary.md`
- 工作区副本：`/workspace/MAC_10G-eu288ktc/patches/0014-fix-cdc-handshake.patch`

分支 `master`（非 detached HEAD），未推送。
