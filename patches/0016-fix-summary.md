# 0016 — VLAN 802.1Q 标签插入 / 剥离落地

- 分支：`master`（本地提交 `e01859e feat(mac): 实现 VLAN 标签插入与剥离`，未推送）
- 补丁：`0016-vlan.patch`（`git format-patch -1`，10 个文件，+1093 / −470）
- 前置基线：`ead5d60 refactor(rtl): 清理死模块并修正顶层断言`（0001–0015 全部在案）

## 1. 改动清单

| 文件 | 改动 |
|---|---|
| `rtl/mac/vlan_tag_10g.sv` | 按 DD §5.2 重写（AXI-Stream 64-bit 变换引擎，+430 行） |
| `rtl/mac/mac_core_10g.sv` | TX 在 `tx_engine` 之前插入 VLAN 级、RX 在 `rx_engine` 之后剥离；端口由 `vlan_mode_i/vlan_tag_i` 换成 `vlan_insert_en_i/vlan_strip_en_i/vlan_passthru_en_i/vlan_tci_i` |
| `rtl/mgmt/csr_reg_map.sv` | 新增 `VLAN_CONTROL`(0x640) / `VLAN_TCI`(0x644)，复位 0（默认关闭） |
| `rtl/top/mac_10g_top.sv` | CSR→xgmii 域 3-FF CDC（3 bit / 16 bit），连线到 `u_mac_core` |
| `sim/tb_vlan_tag_10g.sv` | 按新接口重写，10 个 TC，逐字节比对 + `RESULT: PASS/FAIL` + `$fatal` |
| `sim/Makefile` | 新增 `test_vlan` 目标（xvlog/xelab/xsim + 非零退出） |
| `sim/tb_mac_10g.sv`、`sim/tb_mac_pcs_loopback.sv` | 端口改名，VLAN 默认关闭（行为不变）；顺带修掉 TB 里失效的层次引用 `u_tx_engine.frame_valid`（该信号已在 583a8fd 移除，会导致 `make test_mac` 的 xelab 失败），改为观测 `axis_tready_o` |
| `ci/params_manifest.py` | 新增 `VLAN_TPID=0x8100`（RTL ↔ DD §5.2.3） |
| `docs/Detailed_Design.md` | §5.2.5 实现说明（模块、端口映射、无气泡、CSR、范围） |

## 2. 设计要点

- **位置**：TX 级在 `tx_engine` 之前 → tx_engine 的 CRC/FCS 在插入后计算，**FCS 自动覆盖标签**（帧长 +4）；RX 级在 `rx_engine` 之后 → 在 FCS 校验/剥离之后。`crc32_gen` 监视点同步改到插入后的流。
- **无气泡**：单级流水 `r0` + 4 字节前转寄存器 `r0_ff` + 帧尾 `tail` 拍。
  - 插入拍输出 `{TAG, 原字节8..11}`，原字节 12.. 存入 `r0_ff`，**当拍**随下一拍发射，不等待下一拍数据；
  - 剥离拍删除字节 12..15 后与**当拍 s 的低半拍**拼成满 8 字节拍（`pair` 路径，一次消费 r0+s）；
  - 帧内输出恒为满 8 字节拍（1 拍/周期），`tlast` 只出现在帧尾；帧尾溢出字节追加 1 拍 `tail`（帧间，不占帧内带宽）。
  - 支持 `r0` 空闲时从 `s` 组合直发（直插 / 剥离对 / 后转直发），上游断流时不产生空拍。
- **只剥一层**：仅在 `pos==8` 的拍检查 TPID=0x8100；Q-in-Q 内层保留；0x88A8 外层不剥离。
- **默认关闭**：`VLAN_CONTROL=0` → 纯透传（仅 1 拍固定延迟），`insert/strip=0` 时行为与未接入等价。
- **观测/统计**：`rx_vlan_detected_o`（脉冲）、`rx_vlan_tci_o`、`ins_cnt_o/strip_cnt_o`（16 位饱和）、`ins_evt/strip_evt/short_evt`。

## 3. 验证状态

| 项 | 结果 |
|---|---|
| PySlang 静态解析（`-d XSIM -d BEHAVIORAL`，rtl/*/*.sv + tb_mac_10g/tb_mac_pcs_loopback/tb_vlan_tag_10g） | **0 新增错误**；7 项为既有基线（`CSR_ASSERT` 宏形参 3 项 + 4 个 Xilinx 原语 UnknownModule）。改动前该集合为 8 项（含 TB 失效层次引用），本次降为 7 项 |
| `python3 ci/run_all.py` | repo_hygiene FAIL 2539、**param_consistency PASS 0**、doc_traceability FAIL 79 → 合计 2618，与 0015 基线一致（新增 `VLAN_TPID` 条目通过） |
| RTL 语义模型交叉验证（Python 逐拍翻译 always_comb/always_ff） | 13 个定向用例 + 500 个随机用例（帧长 12–80B、插入/剥离/passthru、随机 tvalid 空洞与 m_tready 背压）**全部字节级一致，帧内无半拍**；唯一差异为 14B 截断标签帧是否算"已带标签"的定义分歧（DUT 视为已带标签→passthru，属预期） |
| **XSim 仿真** | **未跑**（沙箱无 vivado/xsim/iverilog/verilator）。需回 Windows + Vivado 2020.2 执行：`cd sim && make test_vlan`，预期 `[test_vlan] RESULT: PASS`；另需回归 `make test_mac`（tb_mac_10g 端口改名 + 层次引用已修，VLAN 关闭） |
| 综合/时序 | 未跑（新增组合路径：`s_tdata → m_tdata` 直发路径；建议综合后确认 xgmii 域 156.25MHz 收敛） |

## 4. 风险与后续

1. **XSim 未执行**：TB 已按可判定方式编写（逐字节比对 + 帧内满拍检查 + `$fatal`/`RESULT: FAIL`），但只能在 Windows 环境确认。
2. **RX 侧长帧计数**：`rx_engine` 的 `rx_frame_len` 仍按收到（含标签）的字节计；剥离后 AXI 侧少 4 字节。若上层用该计数核对 DMA 长度，需要额外对齐（本批未改统计口径）。
3. **组合直发路径**：`s_tdata → m_tdata` 为组合通路（插入/剥离点各一次），时序需在实现后复核。
4. **QinQ 0x88A8**：按 DD §5.2 只处理 0x8100，未实现 0x88A8 剥离；如需支持另开任务。
5. **CSR 读回**：0x648–0x64F 仍保留；VLAN 计数未映射到 CSR（仅模块端口，当前未引出顶层）。
