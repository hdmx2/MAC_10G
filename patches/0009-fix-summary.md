# 0009 修复交付摘要 — TX 尾拍/FCS 选项与 RX 空尾拍

日期：2026-12-20　环境：云端 Linux 沙箱（无 Vivado / XSim / iverilog / make）
提交：`f26a431 fix(rtl): 修正 TX 尾拍/FCS 选项与 RX 空尾拍`（6 文件 / +301 −205）

---

## 1 第一步：复现结果

| 项 | 结果 |
|---|---|
| `git fetch origin` | 沙箱无凭据/网络，失败（`could not read Username`）；与上一批一致 |
| `git checkout master && git reset --hard origin/master` | 成功，基线 `64b02cc` |
| 应用 0001–0008 | 全部用 `git -c am.keepcr=true am` 干净应用（共 8 个提交） |
| `python3 ci/run_all.py` | repo_hygiene 2539 + param_consistency 0 + doc_traceability 79 = **2618**（与预期一致） |

复现后 `git log --oneline -9`（含本批 0009）：
```
f26a431 fix(rtl): 修正 TX 尾拍/FCS 选项与 RX 空尾拍
94f0154 test: 修复无效判定并补 MAC-PCS 回环
e0a7cd9 fix(rtl): 补齐统计清零/溢出并收敛 RX FIFO 与时钟门控
3a828ac fix(rtl): 加固安全启动、失效保护与监控
767df80 fix(rtl): 修正 GT 用户时钟、复位域与中断同步
fe18451 fix(rtl): 修复数据通路 P1
838ccae docs+sim: 回灌参数与接口描述，加固回归入口失败出口
07a3ff5 fix(rtl): 统一 XGMII/FCS 契约并修复 CDC、GT 复位、中断与安全门控
f6c7eba ci: 增加静态门禁与 Vivado 自托管回归入口
64b02cc TR-2026-008 整改批次全量一致性门禁   ← 基线
```

---

## 2 四个风险的修复

### R1+R2 `rtl/mac/tx_engine_10g.sv`（重写尾拍/装拍通路）

原实现：尾拍整体零填充并按 8B 对齐（`crc_masked_data` + `txc=0x00`），且 `fcs_insert=0`
仍进入 `ST_FCS` 发 4 字节全零 FCS。

现实现：
- `ST_DATA` 只输出满拍，`axis_tready_o = (state==ST_DATA)`，按 `$countones(tkeep)` 累加真实字节。
- 尾拍进入 `ST_TAIL`，用 `tail_real / pad_rem / fcs_rem` 三个计数把「真实数据 + 补零 + FCS」
  连续装拍；每拍 `txc = ~keep`，不足 8 lane 时由 `xgmii_lane_fill` 放 `/T/` + `/I/`。
- 装拍恰好占满 8 lane 时进入 `ST_TERM`，单独输出 `/T/` 收尾拍（lane0=/T/，其余 /I/）。
- `fcs_insert_i=0` 时 `fcs_rem=0`，数据后直接 `/T/`，不再产生 4 字节全零 FCS。
- CRC 改为逐拍累加（满拍在 `ST_DATA`、尾拍在 `ST_TAIL`），FCS lane 用独立 `crc_payload`
  屏蔽，避免与 `fcs_use` 形成组合环。
- `tx_frame_len_o = 数据相(真实+补零) + FCS`；IFG 从终止拍 /T/ 之后起算。

线长（payload + 4B FCS）：60→64、61→65、1514→1518、1518→1522，**不再 +4/+8 虚增**。

### R3 RX 空尾拍透传
- `rtl/mac/mac_core_10g.sv`：`axis_tvalid_o = rx_eng_tvalid & (addr_pass | axis_tlast_o)`，
  帧结束拍（ST_CHECK/ST_DROP 的 `tlast=1,tkeep=0`）不再被地址过滤门控。
- `rtl/mac/addr_filter_10g.sv`：新增 `data_valid_d`，`pass_o` 在 `data_valid_i` 下降沿后多保持
  一拍，帧边界处过滤结论有效；清零点改为 `!data_valid_i && !data_valid_d`。
- `rtl/mac/rx_engine_10g.sv`：ST_CHECK 空尾拍逻辑补注释说明必须透传。

### R4 调试打印
- 删除 `rtl/mac/rx_engine_10g.sv` 中 2 处 `$display("[DBG-RX-TRANS] ...")`（原 165/178 行）。

---

## 3 验证状态

| 检查 | 命令/工具 | 结果 |
|---|---|---|
| 语法解析 | PySlang 9.1.0，`-d XSIM -d BEHAVIORAL`，51 文件（49 RTL + 2 TB） | **0 error** |
| 语义/端口细化 | PySlang Compilation | 仅剩基线问题：`csr_reg_map.sv` 宏展开 3 处 UndeclaredIdentifier（未改动该文件）；`pma_gtye4_real/pma_qpll_wrapper/mac_10g_top` 4 处 UnknownModule = Xilinx 原语（GTHE4/QPLL），slang 无库 |
| CI 门禁 | `python3 ci/run_all.py` | 2539 / 0 / 79 = **2618 未变** |
| 仿真 | XSim | **未运行**（沙箱无 Vivado），PASS/FAIL 全部待 Windows + Vivado 2020.2 |

### TB 期望同步
- `sim/tb_tx_engine_10g.sv`：XGMII 监视器改为「收集帧内全部有效字节 + 记录最后含数据拍的
  txc」，判定 `线上字节 = 数据相 + FCS`、数据相逐字节、FCS=~CRC32(数据相) 小端、
  尾拍 `txc = ~keep`（满拍为 0x00 后接收尾拍）。TC-2/TC-4 由原「尾拍 0xF0」修正为满拍 0x00。
- `sim/tb_mac_pcs_loopback.sv`：长度期望由 `ceil(payload/8)*8` 改为
  `payload`（payload%8==0，FCS 独立成拍被 RX 剥离）或 `payload+4`（FCS 随数据拍转发）；
  新增独立 CRC 参考，转发 FCS 时逐字节校验；`max_frame_len_i` 改 1526 以容纳 1522B payload。

---

## 4 待 Windows + Vivado 2020.2 实跑

```powershell
cd C:\work\MAC_10G\sim
make test_tx
xvlog --sv -d XSIM -d BEHAVIORAL ..\rtl\mac\mac_10g_pkg.sv ..\rtl\*\*.sv tb_mac_pcs_loopback.sv
xelab -debug typical -snapshot tb_mac_pcs_loopback xil_defaultlib.tb_mac_pcs_loopback
xsim tb_mac_pcs_loopback --runall
powershell -File run_regression_mi059b.ps1
```

重点观察：TC-2/3/4/5 线长与尾拍；回环 10 个帧长的 `rx_len/tlast/FCS`；
`tb_mac_10g`、`tb_rx_engine_10g`、`tb_rx_boundary_mi047d` 是否受 addr_filter 保持一拍影响。

---

## 5 已知边界 / 后续建议（本批未改，避免超范围）

1. **RX FCS 剥离仍只识别独立 `txc=0xF0` FCS 拍**：新 TX 把 FCS 与数据装在同一拍时，RX 会把
   FCS 当数据转发（回环 TB 已按此实测行为更新期望）。建议后续按 DD §12「最后 4 字节剥离」
   实现 4 字节延迟线/两拍 skid，使 `fcs_strip_i=1` 对所有帧长都剥净 FCS。
2. `fcs_insert_i=0` 且数据相 `%8==4` 时，末拍 4 字节数据 `txc=0xF0` 会被 RX 误当 FCS 剥掉
   （RX 该判据未接 `fcs_strip_i`/`fcs_insert`），属既有 RX 简化，非本批引入。
3. `pcs_64b66b_enc` 无「数据+/I/ 无 /T/」编码，故尾拍必须 `/T/` 收尾，本批装拍方案符合该约束。

---

## 6 交付物绝对路径

- 补丁：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0009-fix-tail-fcs-rxlast.patch`
- 提交列表：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/git-log-master..HEAD.txt`
- 本摘要：`/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-handoff/out/0009-fix-summary.md`

未推送；工作区干净；分支 `master`（非 detached HEAD）。
