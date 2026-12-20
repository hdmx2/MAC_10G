# 第七批验证资产 — 交付摘要（MAC_10G / master）

日期：2026-12-20　执行环境：云端 Linux 沙箱（无 Vivado / XSim / iverilog / make）
结论先行：**7 个补丁 + CI 基线 2618 全部复现；第七批 10 个验证文件已落地并提交；PySlang 静态解析通过；所有 PASS/FAIL 均待 Windows + Vivado 2020.2 实跑，本摘要不含任何仿真结论。**

---

## 1 第一步：复现结果

### 1.1 仓库同步
- `git fetch origin` 在沙箱内不可用（无网络/凭据），已确认本地 `origin/master` = `master` = 基线提交 `64b02cc`，`git reset --hard origin/master` 无内容变化。
- 分支：`master`（本地，未推送）。

### 1.2 7 个补丁应用结果
| 补丁 | 方式 | 结果 |
|---|---|---|
| 0001-ci-Vivado.patch | `git am` | 成功 → f68a930 |
| 0002-fix-rtl-XGMII-FCS-CDC-GT.patch | `git am` **失败** → `git -c am.keepcr=true am` | 成功 → 6b6ea90 |
| 0003 | `git -c am.keepcr=true am` | 成功 → bc0baa8 |
| 0004 | 同上 | 成功 → 19564bf |
| 0005 | 同上 | 成功 → 2815dc2 |
| 0006 | 同上 | 成功 → 4b92b40 |
| 0007-fix-stats-resource.patch | 同上 | 成功 → f8e93e6 |

失败原因（已定位，非补丁损坏）：`csr_reg_map.sv / intr_ctrl.sv / pcs_64b66b_enc.sv / pcs_64b66b_dec.sv / pcs_rx_elastic_buffer.sv` 为 **CRLF 行尾**，`git am` 默认的 mailsplit 会把 CR 吃掉导致上下文不匹配；`am.keepcr=true` 后全部干净应用。**后续重放请统一用 `git -c am.keepcr=true am`。**

### 1.3 `git log --oneline -8`（复现后）
```
f8e93e6 fix(rtl): 补齐统计清零/溢出并收敛 RX FIFO 与时钟门控
4b92b40 fix(rtl): 加固安全启动、失效保护与监控
2815dc2 fix(rtl): 修正 GT 用户时钟、复位域与中断同步
19564bf fix(rtl): 修复数据通路 P1
bc0baa8 docs+sim: 回灌参数与接口描述，加固回归入口失败出口
6b6ea90 fix(rtl): 统一 XGMII/FCS 契约并修复 CDC、GT 复位、中断与安全门控
f68a930 ci: 增加静态门禁与 Vivado 自托管回归入口
64b02cc TR-2026-008 整改批次全量一致性门禁
```

### 1.4 CI 门禁 `python3 ci/run_all.py`
```
repo_hygiene       FAIL — 2539 finding(s)
param_consistency  PASS —    0 finding(s)
doc_traceability   FAIL —   79 finding(s)
合计 = 2618
```
与预期 **2539 / PASS / 79 = 2618 完全一致**。总判定仍为 FAIL 是基线既有状态（构建产物跟踪、GJB 文档缺口），本批未改变任何计数；第七批提交后复跑仍为 2539/0/79。

---

## 2 第二步：验证资产改动（提交 0e61793，10 文件 / +1299 −218）

| 文件 | 改动要点 |
|---|---|
| `sim/tb_mac_10g.sv` | 例化补 `.stats_ovf_o()`（MI-067 新端口） |
| `sim/tb_mgmt/tb_stats_collector.sv` | 地址改 12-bit（0x400–0x438、0x5F0）；接 `clr_all_i/clr_ovf_i/csr_rd_valid_o`；新增 TC09（0x5F0 独立寻址、0x530 空洞读 0）、TC10（clr_all 清全部）、TC11（clr_ovf 只清标志）、TC12（读脉冲覆盖 0x5F0）；补 `` `timescale `` |
| `sim/tb_stats_cdc_bridge_mi058c5.sv` | 读地址改 0x400/0x408/0x410；模拟收集器按 12-bit 译码并新增 0x5F0；新增 TC6（0x5F0 读到 0xA5，证明未被折叠成 0x30）；失败 `$fatal` |
| `sim/tb_sec_boot_protect_mi062.sv` | 接 `boot_fail_o/pcs_lock_o`；SC-2 改为「5 拍不放行 → 掉一拍重新计数 → 连续 8 拍进 BOOT_OK → 写解锁码才解锁定」；SC-5 改为「复位不清取证位，仅解锁码可清」；新增 SC-7（`BOOT_TIMEOUT_CYCLES=60` 专用实例，验证 BOOT_FAIL fail-closed） |
| `sim/tb_wdt_hb_monitor_mi062.sv` | 接 `wdt_reset_o`；新增 SC-4（`ctrl_i[1]=0` 只复位不报中断）、SC-5（`ctrl_i[0]=0` 只报中断不复位） |
| `sim/tb_pcs_rx_elastic_buffer.sv` | 条目 66→**74-bit**；读侧复位改 `xgmii_rst_n`（独立信号）；TC7 由「非零」改为「等于写入条目或补偿 IDLE」；新增 TC13（`xgmii_rst_n` 独立清读侧） |
| `sim/pcs_rx_elastic_buffer_tb/pcs_rx_elastic_buffer_tb.sv` | 同上宽度/复位适配（`.*` 改显式连接） |
| `sim/tb_tx_engine_10g.sv` | **新增 XGMII 黄金模型监视器**：前导 `/S/`+6×0x55+SFD、数据逐字节、FCS=`~CRC32(payload)` 小端（TB 内独立实现反射 CRC，不调用 pkg）、FCS 拍 lane4=`/T/`、尾拍 `txc=~tkeep`、背靠背 IFG≥12；6 个 TC 全部改为 XGMII 侧判定，`tx_frame_cnt_o` 仅作辅助 |
| `sim/tb_mac_10g_top_integ.sv` | SC-1/2/3 删除 `check()` 后的无条件 `[PASS]`；SC-1 先写 `0xFF0` 解锁（`0x000` 属安全关键区，未解锁写不进去）再写 `PCS_CTRL(0x000)=0x00010001` 打开 tx/rx，然后在 `dut.mac_xgmii_txd/txc` 上比对 payload/FCS/前导；SC-2 增加 `PCS_VERSION`、`STATS_CTRL(0x660)` 自清、0x660 不影响 0x200、FIFO 深度断言（RX 16384 / TX 8192）；SC-3 三项安全事件逐条严格判定；补 `gty_*usrclk2/pcs_eb_*/wdt_reset/boot_fail` 端口 |
| `sim/tb_mac_pcs_loopback.sv`（**新增**） | `mac_core_10g` → `pcs_pma_wrapper(loopback_i=2'b01, PCS_NEAR)` → 回 `mac_core_10g` RX 的真实位流回环（编码/加扰/gearbox 66→32/回环/gearbox 32→66/block_sync/解扰/解码/弹性缓冲）；10 个帧长用例 60/61/62/63/64/65/66/67/1518/1522，覆盖 1~7 字节尾拍；逐字节 payload、`tkeep`、`tlast` 唯一性、`rx_fcs_err`、`rx_frame_err`、jabber 全判定 |

回归入口：`sim/run_regression_mi059b.ps1` 会自动收集 `sim/tb_*.sv`，新增的 `tb_mac_pcs_loopback` 自动纳入；`tb_tx_engine_10g` 走 `make test_tx`。

---

## 3 静态验证（PySlang，本沙箱唯一可执行项）

```
pyslang 9.1.0，predefines = XSIM, BEHAVIORAL
输入 59 个文件 = rtl/mac/mac_10g_pkg.sv + rtl/*/*.sv(47) + 10 个改动 TB
结果：本批 10 个 TB 全部 0 error（仅 signedness/未连接输出等 warning）
唯一 error：csr_reg_map.sv:399 CSR_ASSERT 宏实参内含 {…} 逗号 → slang 预处理按逗号切分
             （基线 64b02cc 已存在，非本批引入；XSim 是否同样报错待实跑确认）
```
结论：**语法与端口层面通过**；这不等于功能通过。

---

## 4 待 Windows + Vivado 2020.2 实跑（必须回填结果）

```powershell
cd C:\work\MAC_10G\sim
# 单测（本批加固的判定）
make test_tx                    # tb_tx_engine_10g（XGMII 黄金模型）
# 新增回环 TB（未加入 Makefile，手工三步）
xvlog --sv -d XSIM -d BEHAVIORAL ..\rtl\mac\mac_10g_pkg.sv ..\rtl\*\*.sv tb_mac_pcs_loopback.sv
xelab -debug typical -snapshot tb_mac_pcs_loopback xil_defaultlib.tb_mac_pcs_loopback
xsim tb_mac_pcs_loopback --runall
# 全量回归
powershell -File run_regression_mi059b.ps1
```
重点观察：`tb_mac_10g_top_integ`（需 glbl + IOBUF）、`tb_stats_collector`、`tb_stats_cdc_bridge_mi058c5`、`tb_sec_boot_protect_mi062`、`tb_wdt_hb_monitor_mi062`、`tb_pcs_rx_elastic_buffer`、`pcs_rx_elastic_buffer_tb`。

---

## 5 静态推断的风险项（**尚未经仿真确认**，供开发定位）

以下为读 RTL 得出的推断，不是仿真结果；对应断言已写进本批 TB，实跑即会暴露：

- **D1 `tx_engine_10g.sv:175-186 / 309-310`**：`pad_enable_i=1` 时尾拍被整体零填充（`crc_masked_data` + `txc=0x00`），补齐按 8 字节对齐后判 `byte_cnt>=PAD_MIN`。
  预测：60B payload → 线上 68B（应 64B）；1514B → 1524B（**超过 1518 上限，RX 会判 jabber**）；14B → 68B（应 64B）。
  对应断言：`tb_tx_engine_10g` TC-2/TC-3/TC-4 的帧长与尾拍 `txc`。
- **D2 `tx_engine_10g.sv:189-196`**：`fcs_insert_i=0` 仍进入 `ST_FCS` 发 4 字节 `0x00000000`，并无「无 FCS」通路。
  对应断言：`tb_tx_engine_10g` TC-5「fcs_insert=0 时 FCS 字节数应为 0」。
- **D3 `mac_core_10g.sv:285` + `addr_filter_10g.sv:61-62` + `rx_engine_10g.sv:199-207`**：RX 帧尾空拍在 `ST_CHECK` 拍输出（该拍 `rxc=0xFF` → `data_valid_i=0` → `pass_o` 同拍清零），而 `axis_tvalid_o = rx_eng_tvalid & addr_pass` → **tlast 被门控吞掉，AXI-S 侧看不到帧边界**。
  对应断言：`tb_mac_pcs_loopback` 的「tlast 恰好 1 次」与帧计数超时。
- **D4 `rx_engine_10g.sv:165,178`**：RTL 内残留 `$display("[DBG-RX-TRANS] ...")` 调试打印，长帧回归会产生大量日志，建议清理。

---

## 6 边界与未做项

- 按指令**未重写** `pcs_pma_wrapper_tb`、`phy_adapt_10g_tb`、`tb_pcs_gearbox`。
- `rtl/pcs/phy_adapt_10g.sv` 为**死模块**：仅被自身两个 TB 例化，`rtl/top/mac_10g_top.sv:625` 明确注释排除（32b DDR ↔ 64b SDR 位宽不匹配），建议在 RTM/DD 标注 obsolete。
- 未推送、未改动任何已应用补丁内容；工作区 `git status` 干净。
- 本摘要所有「PASS/FAIL」均未运行；唯一实际执行的是 `ci/run_all.py`（Python 静态门禁）与 PySlang 解析。
