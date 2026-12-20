# 0013 交付摘要 — 验证 TB 加固

日期：2026-12-20　提交：`ef83e55 test: 加固 PCS/PMA 与 CDC 验证判定`
环境：云端 Linux 沙箱（无 Vivado / XSim）；仓库被重新 clone 后已按 0001–0012 补丁重建基线。
结论：**静态解析 0 error；XSim 未运行，所有 PASS/FAIL 待 Windows + Vivado 2020.2 回归。**

---

## 1. `sim/tb_pcs_pma_wrapper.sv` 重写（+390/−183）

原 TC-2/4/5/7/8/9 只等时间或恒真判定；现全部读取 DUT 输出逐拍/逐块比对：

| TC | 行位 | 判定 |
|---|---|---|
| TC-0 | L211 | 复位后 `xgmii_rxd=0`、`rxc=0`、`rx_valid=0` |
| TC-1 | L216 | `txreset/rxreset` 非 X |
| TC-2 | L237 | bypass 加扰后 16 个数据字 → 8 种重复字节 pattern 必须全部出现在 `enc_block0[65:2]`（≥8 块） |
| TC-3 | L261 | loopback=01 + 双向 bypass，驱动 16 字，在 RX 捕获流中查找 **连续 16 字** pattern 串 |
| TC-4 | L276 | gearbox TX 字数 ∈ [20,60]（16 块 ≈ 33 字）；`tx_overflow_o` 不触发、`tx_ovf_cnt_o=0` |
| TC-5 | L284 | `rx_disable=1` 期间 `xgmii_rx_valid` 恒 0（环回仍在送数） |
| TC-6 | L300 | `tx_disable=1` 期间 `dut.u_gtys.tx_valid_i` 恒 0 |
| TC-7 | L316 | `force_hi_ber=1` → `hi_ber=1`；释放 → 0 |
| TC-8 | L326 | `pcs_soft_reset` 单拍 → `u_gearbox.tx_bits=0` 且 `block_lock=0` |
| TC-9 | L338 | 关闭环回 → `xgmii_rx_valid` 回落、`rx_lol` 已定义 |
| TC-10 | L346 | 沿用 0012：`scram_blk_cnt==enc_word_cnt`、零块数=0 |

数据字采用重复字节 pattern（A5/3C/5A/FF/00/0F/F0/81），规避块内字节序假设。
失败出口：`RESULT: FAIL` + `$fatal(1)`。

## 2. `sim/tb_pcs_gearbox.sv`（+221/−？）

- TC13（L268）、TC14（L293）：原 `||` 判定改为严格逐字比对
  （TC13：2 个 32-bit 字 `0x76543210/0xFEDCBA98` 且 ready/valid/overflow 定值；
   TC14：offset=33 重组块 `66'h1_1234_5678_DEAD_BEEF`）。
- TC15（L317）正常速率：每 2 个 pcs_clk 送 1 块共 32 块 → `tx_ready` 全程 1、0 溢出、恰好 66 个 32-bit 字。
- TC16（L344）背靠背 16 拍 → 溢出脉冲出现、计数递增。
- TC17（L366）脉冲合法性：脉冲只出现在上一拍 `tx_bits>100 && tx_valid`，脉冲数=计数=ready 拉低数。
- 末尾 `RESULT: PASS/FAIL` + `$fatal(1)`（L386）。

## 3. 死模块 phy_adapt_10g 与回归清单

- `rtl/pcs/phy_adapt_10g.sv:2`、`sim/tb_phy_adapt_10g.sv:1`：加 `OBSOLETE (0013)` 标注。
- `sim/run_regression_mi059b.ps1`：L134-135 跳过 `tb_phy_adapt_10g`；L139 从子目录清单删除 `phy_adapt_10g_tb`。
- 其余 Makefile/ci/README/workflow 均无该用例条目（已核实）。

## 4. `tb_pcs_csr_if` 与 `run_xsim_tdd.py`

- `sim/tb_mgmt/tb_pcs_csr_if.sv`：`check()` 真正累加 `tc_pass/tc_fail`（L299/L302），`tc_header` 不再清零，末尾 `RESULT: PASS/FAIL` + `$fatal(1)`（L415-426）。
- `sim/run_xsim_tdd.py`：**标 DEPRECATED (0013)**（L3-13），理由：10 个 `*_wrap.sv` 全仓不存在、`RTL_SRCS["mac_10g_top"]` 缺 mac/pcs/pma/mgmt 四个目录、pkg 路径写错、未传 `-d XSIM -d BEHAVIORAL`；`ci/README.md` §6 同步注明。该脚本未被任何入口调用。

## 5. 新增 TB 与入口

- `sim/tb_cdc_handshake_sync.sv`（385 行）：多比特顺序/无重传、src/dst 复位中断、背压窗口；含超时与 200µs 看门狗；`RESULT` + `$fatal`。
- `sim/tb_pma_qpll_wrapper.sv`（452 行）：复位 lock=0/无翻转、释放锁定、三路时钟翻转、PD 掉锁/恢复、再次复位；`ifdef BEHAVIORAL` 下自带 IBUFDS_GTE4/GTHE4_COMMON 行为占位模型（不改 DUT），并列出须真实 GTY 验证项。
- `sim/Makefile`：新增 `test_cdc_handshake_sync`、`test_pma_qpll_wrapper` 目标（xvlog→xelab→xsim，`grep "RESULT: PASS"` 且无 FAIL 才返回 0）。
- `sim/tb_rx_engine_10g.sv` L199-211：补 `RESULT: PASS/FAIL` + `$fatal`。

## 6. 回归入口假 PASS 修复（关键）

`sim/run_regression_mi059b.ps1` 原来 `$hasPass` 只要日志出现 `RESULT:` 就匹配，
且 `elseif ($hasPass)` 不检查退出码 → 打印 `RESULT: FAIL` 的 TB 仍会被判 PASS。已修：

- L248-250：新增 `$explicitResultFail = RESULT:\s*FAIL`，`$hasPass` 只认 `RESULT:\s*PASS`；
- L252：`$hasActualFail` 并入 `$explicitResultFail`；
- L263/L268：仅 `simExit==0 && hasPass && !explicitResultFail` 判 PASS。

## 7. 静态验证

| 检查 | 结果 |
|---|---|
| PySlang 9.1.0 `-d XSIM -d BEHAVIORAL`（49 RTL + 9 受影响/新增 TB = 58 文件） | **0 syntax error** |
| PySlang 细化（该子集） | 5 项全为基线：`csr_reg_map` 宏展开 3、Xilinx 原语 2 |
| `python3 ci/run_all.py` | repo_hygiene 2539 + param 0 + doc 79 = **2618**（与基线一致，未新增发现） |
| XSim | **未运行** |

## 8. 遗留 / 新发现

1. **`cdc_handshake_sync` ack 单拍脉冲可丢**（新发现，P1）：`ack_from_dst = (dst_state==DST_VALID)` 仅 1 个 dst 周期，
   当 dst_clk 显著快于 src_clk（如 10ns/7ns）时 src 采样不到，第二笔即永久停在 WAIT_ACK。
   TB 为可判定采用 10ns/9.5ns 并在文件头说明；建议下一批把 ack 改为"保持到 req 撤销"的电平或翻转握手。
2. `cdc_handshake_sync` 无 `dst_ready` 端口、`src_ready` 恒 0；TB 的背压用例验证的是 DUT 自身可保证性质。
3. `tb_pcs_gearbox` 的 TC5/TC6 仍是较宽判定（本次只要求 TC13/14）。
4. `pma_qpll_wrapper` 真实锁定时间/频率/抖动必须回硬件或 unisim+secureip 验证；行为 TB 只验证连线/极性。

## 9. 待 Windows + Vivado 2020.2 验证

```powershell
cd C:\work\MAC_10G\sim
make test_cdc_handshake_sync
make test_pma_qpll_wrapper
powershell -File run_regression_mi059b.ps1   # 13 个新增/加固 TB 应全 PASS, 任一 FAIL 非零退出
```
重点：TC-2 编码块命中 8/8、TC-3 连续 16 字、TC-4 字数落在 20~60、TC15 恰好 66 字且 0 溢出、
TC16/17 脉冲数与计数一致；`tb_pcs_csr_if` / `tb_rx_engine_10g` 在失败时确实非零退出。

## 10. 交付物绝对路径

- 补丁：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0013-test-hardening.patch`
- 本摘要：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0013-fix-summary.md`
- 工作区副本：`/workspace/MAC_10G-eu288ktc/patches/0013-test-hardening.patch`

分支 `master`（非 detached HEAD），未推送。
