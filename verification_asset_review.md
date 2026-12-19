# MAC_10G 验证资产 Review 核验报告

| 项 | 内容 |
|---|---|
| 核验对象 | 团队仓库 MAC_10G（hdmx2/MAC_10G，master），rtl/ 49 个 SV 模块、sim/ 36 个 SV TB + 10 个 cocotb TB、tb/ 5 个 TB、docs/ 87 份文档 |
| 核验方式 | 只读静态审查（逐文件读取 + 交叉引用 + 基线日志解码核对） |
| 核验环境 | Linux 沙箱，**无 vivado / xvlog / xelab / xsim / iverilog / verilator / make**；`which` 仅有 python3 |
| 核验结论 | **未运行任何仿真**。本文所有"通过/失败"均引自仓库内历史日志，并明确标注来源；需在 Windows + Vivado 2020.2 复跑的部分列于 §5 |
| 当前 HEAD | 分支 `trae/agent-8a8969351dac5a5c`，提交 `64b02cc TR-2026-008 整改批次全量一致性门禁`（非 detached HEAD） |
| 改动 | 未修改、未删除、未提交任何仓库文件；本报告为新增只读产物 |

---

## 0. 结论先行

1. **历史基线"51/51 PASS"不能等同于"51 个有效验证"**。经逐用例核对，实际为 **48 强判定 + 3 弱判定（已知 P2-10）**，且另有 **至少 15 个 TC 属"形式 PASS、实质空判"**（见 §2.1、§2.2），集中在 `pcs_pma_wrapper_tb`(8/10)、`phy_adapt_10g_tb`(7/11)、`tb_tx_engine_10g`(6/6 只比计数器)。PCS/PMA 主数据通路目前**没有逐字节比对证据**。
2. **正式回归关闭了 RTL 断言**。`run_regression_mi059b.ps1` 仅传 `-d BEHAVIORAL`（L68），而 31 个 RTL 文件的 SVA 包在 `` `ifdef XSIM `` 内（如 [mac_10g_top.sv](file:///workspace/MAC_10G-aragqscj/rtl/top/mac_10g_top.sv#L970-L1001)）→ **51/51 PASS 的基线是在"零 SVA 生效"下取得的**。Makefile 用 `-d XSIM` 却无 `-d BEHAVIORAL` → 两个入口编译的是**不同 RTL 配置**。
3. **回归入口在本环境（及任何 Linux/CI）不可执行**：ps1 硬编码 `C:\work\MAC_10G`；Makefile 只覆盖 `rtl/mac` 的 7 个 TB，且 PATH 用 `;`、混用 `rm -rf`、目标不 `exit 1`。
4. **10 个 cocotb TB 全部从未执行**，且无任何 harness 接入；`cdc_handshake_sync` / `cdc_sync_2ff` / `clk_gen` / `axis_if_tx` / `axis_if_rx` / `xgmii_if` 因此**零回归覆盖**；`pma_qpll_wrapper` **完全无 TB**。
5. 失败出口缺失：48 个 SV TB **`$fatal` 计数全为 0**，TB 内 **`assert property` 计数为 0**，判定完全依赖脚本 grep 文本；ps1 存在"exit 0 即 PASS (no marker)"分支，是假通过的机制性入口。

---

## 1. 覆盖缺口清单

级别定义：**P1** = 关键路径无有效验证，须板级前闭环；**P2** = 覆盖不足或形态不一致，随批次整改；**P3** = 文档/证据链问题。

### 1.1 无任何可执行验证的模块（P1）

| 模块 | TB 现状 | 证据 |
|---|---|---|
| `rtl/pma/pma_qpll_wrapper.sv` | **无 TB，sim/ 与 tb/ 全仓无引用** | `grep -r pma_qpll_wrapper sim tb` 无命中 |
| `rtl/cdc/cdc_handshake_sync.sv` | 仅 `tb_cdc_handshake_sync.py`（cocotb，未执行） | 回归只 glob `tb_*.sv`（ps1 L91）；Makefile 无 cocotb 目标 |
| `rtl/cdc/cdc_sync_2ff.sv` | 仅 `tb_cdc_sync_2ff.py` | 同上 |
| `rtl/cdc/clk_gen.sv` | 仅 `tb_clk_gen.py` | 同上 |
| `rtl/interface/axis_if_tx.sv` | 仅 `tb_axis_if_tx.py` | 同上 |
| `rtl/interface/axis_if_rx.sv` | 仅 `tb_axis_if_rx.py` | 同上 |
| `rtl/interface/xgmii_if.sv` | 仅 `tb_xgmii_if.py` | 同上 |

> cocotb 不可执行的根因已有记录：`docs/Issue_Log.md` ISS-017、`docs/Micro_Improvement_Log.md` L190/L196 —— "cocotb 2.0.1 虽已安装但无原生 XSim 支持（无 Makefile.xsim）"。**结论：这 6 个模块 + 1 个 PMA 模块在当前工具链下等于零回归覆盖**，与"49 模块、36+9 TB"的名义规模存在显著落差。

### 1.2 有 TB 但无法仿真/仅间接覆盖（P2）

| 模块 | 现状 | 证据 |
|---|---|---|
| `rtl/pma/pma_gtye4_real.sv` | 无 TB；依赖 GTHE4 加密模型，XSim WebPACK 不可仿真 | ps1 L65-67 注释明示改用 BEHAVIORAL 行为模型 |
| `rtl/pma/pma_gtys_behavioral.sv` | 无直接 TB，经 `pma_gtys_wrapper` 间接 | — |
| `rtl/mac/mac_10g_pkg.sv` | 包文件，无需 TB（仅需保证编译顺序，见 §3.4） | — |

### 1.3 关键路径场景缺失（P1）

| 域 | 缺失场景 | 现状证据 |
|---|---|---|
| MAC 集成层 | 地址过滤：`tb_mac_10g.sv` **全程 `promiscuous = 1`**（L515），`addr_filter_10g` 在集成层被旁路；仅单元 TB 覆盖 | [tb_mac_10g.sv](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L515) |
| MAC 集成层 | 错误注入：无错 FCS 帧、无 runt/jabber、无超长帧、无 IFG 违例（`fcs_strip=1` 使 CRC 被剥离且**从未校验**） | L512-513 配置；`compare_buffers` 只比 `tx_len` 字节（L460-469） |
| MAC 集成层 | VLAN：`tc6_vlan_tagged` 注释自认"VLAN tag 未真正插入 SA 与 Type 之间"，且 `vlan_mode=2'b00` 直通 → 等价普通帧 | [L810-814](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L810-L814) |
| MAC 集成层 | AXI-Stream 协议约束（tvalid 稳定性、tlast/tkeep 一致性）完全无检查 | 全部 TB `assert property` 计数 = 0 |
| CDC | 仅一种反压（"RX 不 ready 5 周期"）；无 FIFO 满/近满、无随机 tready、无复位释放竞态注入、无亚稳态模型 | [tb_mac_10g_top_integ.sv L365-381](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L365-L381) |
| CDC | 顶层只暴露 3 个时钟输入 + 1 组 GT 差分参考；行为模型下 TX/RX 用户时钟同源 → **频偏/漂移场景未建模** | [mac_10g_top.sv L39-43](file:///workspace/MAC_10G-aragqscj/rtl/top/mac_10g_top.sv#L39-L43) |
| PCS | `pcs_block_sync` 仅测 offset=0；未测非零对齐偏移（`mi058c6` 变体有 `!=0` 断言，但孤例） | [tb_pcs_block_sync.sv L84-87](file:///workspace/MAC_10G-aragqscj/sim/tb_pcs_block_sync.sv#L84-L87) |
| MGMT | `mdio_master_45` 无从设备模型，读值恒 `0xFFFF`；未核对 C22/C45 帧位序与计数 | [tb_mdio_master_45.sv L113/L144](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_mdio_master_45.sv#L113) |
| 顶层 | 不可纠正错误/中断风暴、CSR 非法访问与越权矩阵未做交叉验证（`tb_pcs_csr_if` 有单点覆盖，但无判定输出，见 §2.3） | — |

### 1.4 已降级为板级项、但文档仍宣称已覆盖（P3）

- `docs/GJB_Review_TR-2026-008/Review_Opinion_TR-2026-008.md` P1-11：CR-063-001 已把"10 万帧随机 / HD=4 / 16384B 巨帧"降级为板级验证项，但 `RTM` F-001 仍标"✅ 64~16384B 帧收发 100%"。本次复核确认：**sim/ 无 16384B 帧用例，无 10 万帧随机用例**，RTM 该行与代码事实不符。
- `docs/coverage_report_phase5.md` §2.1 写"总 RTL 模块数 **39**"，实际 `rtl/**/*.sv` = **49** → 覆盖率报告的分母口径与代码不一致。

---

## 2. 判定强度不足的用例

### 2.1 完全空判（无任何输出比对，恒 PASS）——P1

| TB / 用例 | 证据 | 问题 |
|---|---|---|
| `pcs_pma_wrapper_tb` TC01/04/05/06/07/08/09/10（**8/10**） | [L110-198](file:///workspace/MAC_10G-aragqscj/sim/pcs_pma_wrapper_tb/pcs_pma_wrapper_tb.sv#L110-L198)：仅 `repeat(N) @(posedge clk); tc_done();` | TC06"TX data path"、TC07/08"loopback"、TC09/TC10 均未读取任何 DUT 输出。PCS+PMA 主通路无逐字节证据 |
| `phy_adapt_10g_tb` TC1/2/4/5/6/8/9（**7/11**） | [L82-169](file:///workspace/MAC_10G-aragqscj/sim/phy_adapt_10g_tb/phy_adapt_10g_tb.sv#L82-L169)：`tc_done()` 无条件调用 | TC4"SDR→DDR"、TC6"txc 4→8 映射"、TC9"ctrl pattern"标题声明的行为**一个都没比对** |
| `tb_mac_10g_top_integ` SC-1 / SC-2 / SC-3 | [L385-386](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L385-L386)、[L412-413](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L412-L413)、[L470-471](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L470-L471) | `check()` 之后**无条件** `$display("[PASS] ..."); pass_cnt = pass_cnt + 1;` → 三个场景各多计 1 次通过，且与 `check()` 结果解耦 |
| `tb_tx_engine_10g` TC1~TC6（**6/6**） | [L79-87](file:///workspace/MAC_10G-aragqscj/sim/tb_tx_engine_10g.sv#L79-L87) 等 6 处同构 | 全部只比 `tx_frame_cnt_o` 自增。TC4"pad_insert"、TC5"no_fcs" **名义行为完全未验证**（XGMII 侧无前导码/SFD/IFG/FCS/padding 观测） |
| `tb_min.sv` | 全文 15 行：只产生时钟 + 打印 `DONE` | 无 DUT、无检查，却计入回归（`PASS (no marker)`） |
| `tb_rx_debug.sv` | [L84](file:///workspace/MAC_10G-aragqscj/sim/tb_rx_debug.sv#L84) 5000 周期后自 `$finish`，仅打印内部信号 | 调试 TB 混入回归清单 |

> 已知项 P2-10 仅点到 `tb_min` / `tb_rx_debug` / `tb_pcs_csr_if` 三个"无显式标记"TB；**本报告新增 `pcs_pma_wrapper_tb`、`phy_adapt_10g_tb`、`tb_tx_engine_10g`、`tb_mac_10g_top_integ` 四组"有 PASS 标记但实质空判"的用例**，这是比 P2-10 更严重的形态（自检标记齐全，评审易误判为强判定）。

### 2.2 弱判定表达式（OR / 容差 / 指纹不全）——P1

| 用例 | 代码 | 问题 |
|---|---|---|
| `tb_pcs_gearbox` TC13 | [L193](file:///workspace/MAC_10G-aragqscj/sim/tb_pcs_gearbox.sv#L193) `(tx_data_o != 32'd0 \|\| tx_valid_o != 1'b0)` | "block_lock=0 时 TX 应被抑制"被写成**任一非零即通过**；即使 `tx_valid_o=1` 违法输出也判 PASS |
| `tb_pcs_gearbox` TC14 | [L201](file:///workspace/MAC_10G-aragqscj/sim/tb_pcs_gearbox.sv#L201) 同构 OR | 同上 |
| `tb_mac_10g_top_integ` SC-2 | [L398](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L398) `rd_data !== 32'hxxxxxxxx` | 只要不是 X 就通过，任意错误值均可 |
| `tb_mac_10g_top_integ` SC-2 中断 | [L410-411](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L410-L411) | 注释称"检查 mac_irq_o 可触发"，实际只写寄存器 + 打印，**未校验 mac_irq_o** |
| `tb_mac_10g_top_integ` SC-3a/3b/3c | [L425](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L425) / [L450](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L450) / [L463](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L463) 全部 `A === 1 \|\| B === 1` | 任一信号即可通过；`failsafe_o` 可因温度/时钟等原因触发，导致 **WDT/篡改用例被误判通过**（假阳性） |
| `tb_mac_10g_top_integ` SC-1 | [L384](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g_top_integ.sv#L384) `s_axis_tx_tvalid === 1'b0` | `send_axis_frame` 末尾必然拉低 tvalid（L298-300）→ **恒真断言**，未验证任何反压行为 |
| `tb_mac_10g` 长度判定 | [L587](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L587)/[L638](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L638)/[L720](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L720)/[L827](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L827) 均为 `rlen < tx_len` | 允许 `rlen > tx_len`（多余字节/FCS 残留不报错）；非严格相等 |
| `tb_mac_10g` TC3 最小帧 | [L672-680](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L672-L680) | **完全无长度判定**，padding 到 60B 未验证 |
| `tb_mac_10g` wait_idle | [L482-484](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L482-L484) | 超时仅 `$display`，**不递增 fail_cnt** → 超时不计失败 |
| `tb_mac_10g` recv_frame | [L404-405](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L404-L405) | 以"tvalid 掉落"推断帧尾，弱推断；无 tkeep/tlast 一致性校验，可能跨帧吞数据 |
| `tb_mac_10g` send_frame | [L302-321](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L302-L321) | 首拍**不遵守 tready** 预推（注释自认 "AXIS 无握手保护"），依赖固定 4 拍时延假设 |
| `tb_pcs_block_sync` TC2 | [L84-87](file:///workspace/MAC_10G-aragqscj/sim/tb_pcs_block_sync.sv#L84-L87) | 激励固定 `offset=0`，却断言 `sync_offset == 0` → 恒真 |
| `tb_mdio_master_45` | [L166](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_mdio_master_45.sv#L166) `mdc == 1'b1 \|\| busy` | OR 判定；MDC 是否真正翻转未独立验证 |
| `pcs_ber_monitor_tb` | [L136](file:///workspace/MAC_10G-aragqscj/sim/pcs_ber_monitor_tb/pcs_ber_monitor_tb.sv#L136)/[L145](file:///workspace/MAC_10G-aragqscj/sim/pcs_ber_monitor_tb/pcs_ber_monitor_tb.sv#L145)/[L154](file:///workspace/MAC_10G-aragqscj/sim/pcs_ber_monitor_tb/pcs_ber_monitor_tb.sv#L154)/[L179](file:///workspace/MAC_10G-aragqscj/sim/pcs_ber_monitor_tb/pcs_ber_monitor_tb.sv#L179)/[L190](file:///workspace/MAC_10G-aragqscj/sim/pcs_ber_monitor_tb/pcs_ber_monitor_tb.sv#L190) | 5 处**断言文案与语义相反**（如 "hi_ber asserted with no errors" 实为断言 `===0`），误导读日志评审 |
| `tb_cdc_async_fifo_mi054` | [L189](file:///workspace/MAC_10G-aragqscj/sim/tb_cdc_async_fifo_mi054.sv#L189) 等 8 处 `while (full === 1'b1) @(negedge wr_clk);` | 无界等待（有全局 watchdog，见 §3.6，风险可控但不符合"边界必须显式限幅"） |

### 2.3 判定强度不足的**机制**（非个案）——P1

| 机制 | 证据 | 后果 |
|---|---|---|
| 48 个 SV TB 中 `$fatal` 计数 **全为 0** | `grep -c '\$fatal'` 遍历 48 个 TB | 失败不改变 xsim 退出码，"失败"仅是可被忽略的文本 |
| 仅 4 个 TB 使用 `$error`（`top_integ` 3、`rx_engine` 9、`cdc_pulse` 1、`stats_cdc` 1） | 同上 | 其余 44 个 TB 无任何仿真器级错误上报 |
| TB 内 `assert property` 计数 **= 0** | `grep -rn 'assert property' sim tb` 无命中 | 无 AXI-Stream/AXI-Lite/CDC 协议监视器；协议违例只能靠 RTL 内 SVA，而 SVA 多数被 `ifdef` 关闭（§3.3） |
| `tb_pcs_csr_if` 无判定汇总 | [L416-419](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_pcs_csr_if.sv#L416-L419) 仅打印 "RED PHASE COMPLETE"，无 `RESULT:` / `FAIL=` 行 | 用例若失败只打印 `[TC FAIL]`，**不被 ps1 的 `\[FAIL\]` 正则匹配**，且无汇总行 → 落回 "exit 0 = PASS" 分支 → **失败被报成 PASS** |
| `tb_pcs_descrambler` 以 `$stop` 收尾 | [L187](file:///workspace/MAC_10G-aragqscj/sim/tb_pcs_descrambler.sv#L187) | 非 `$finish`；batch 模式下行为依 xsim 版本而定（历史日志显示已结束，但属不稳定形态），且该 TB 无 watchdog |

---

## 3. 回归阻塞点

### 3.1 环境阻塞（本次无法闭环）——P0

- 沙箱无 `vivado/xvlog/xelab/xsim/iverilog/verilator/make`，**无法产生任何本地仿真结论**。所有"PASS"引用均来自 `sim/mi059b_regression_log.txt`（UTF-16）与 `docs/GJB_Review_TR-2026-007/MI-063-F_Regression_Log_51TB_AllPASS.txt`（UTF-16），属**历史证据**。

### 3.2 硬编码路径 / Windows 语义 ——P0

| 位置 | 内容 |
|---|---|
| [run_regression_mi059b.ps1 L5](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L5) | `Set-Location "C:\work\MAC_10G\sim"` |
| 同 L7/L19-22/L26/L103/L117 | 日志、清理、pkg、子目录 TB 路径全部硬编码 `C:\work\MAC_10G` |
| 同 L2-4 | `C:\Xilinx\Vivado\2020.2\bin`、`.bat` 后缀 → 仅 Windows |
| [Makefile L6-12](file:///workspace/MAC_10G-aragqscj/sim/Makefile#L6-L12) | `VIVADO_BIN`/`MSVC_HOME`/`WINSDK_*` 全部绝对 Windows 路径 |
| [Makefile L14-16](file:///workspace/MAC_10G-aragqscj/sim/Makefile#L14-L16) | `export PATH := ...;$(PATH)` —— **分号分隔**，Linux/CI 下 PATH 被写成单条无效字符串 |
| [Makefile L153](file:///workspace/MAC_10G-aragqscj/sim/Makefile#L153) | `clean` 用 `rm -rf`，与其他目标的 Windows `.bat` 调用互斥 |

→ **结论：不存在跨平台可执行的回归入口**。CI 只能跑 ps1（Windows）或 make（仅 mac 7 个 TB，且见 §3.4）。

### 3.3 宏配置不一致（本次新发现，高危）——P0

- 正式回归：[run_regression_mi059b.ps1 L68](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L68) `xvlog --sv -d BEHAVIORAL`，**未定义 `XSIM`**。
- Makefile：[L33](file:///workspace/MAC_10G-aragqscj/sim/Makefile#L33) `XVLOG_OPTS := --sv -work $(WORK_LIB) -d XSIM`，**未定义 `BEHAVIORAL`**。
- 全仓 `\`ifdef XSIM` 出现在 **31 个 RTL 文件**（`rtl/top`、`rtl/mgmt/*`、`rtl/pcs/*`、`rtl/pma/*`、`rtl/cdc/cdc_pulse_sync`、`rtl/cdc/stats_cdc_bridge` 等），其内容基本为 SVA，例如 `a_tx_fifo_no_ovf`（[mac_10g_top.sv L1001](file:///workspace/MAC_10G-aragqscj/rtl/top/mac_10g_top.sv#L1001)）、`a_axi_aw_mutex`（L1010）、`a_axi_ar_mutex`（L1019）。

→ **51/51 PASS 基线在"31 个文件的 SVA 全部被编译掉"的条件下取得**；两个入口编译的 RTL 配置不同，结论不可互换。这直接削弱 `tb_mac_10g_top_integ` SC-1（CDC FIFO 反压）的证据力——该场景唯一相关的溢出断言恰好被关闭。

### 3.4 Makefile 作用域与编译顺序 ——P0

- [L19-30](file:///workspace/MAC_10G-aragqscj/sim/Makefile#L19-L30)：`RTL_MAC := ../rtl/mac`，`RTL_SRCS := $(wildcard $(RTL_MAC)/*.sv)` → **只覆盖 mac 子域**。7 个目标全部是 mac 单元 TB；**pcs / pma / cdc / mgmt / interface / top 一个都不在 make 里**。
- 包顺序：wildcard 按名字排序为 `addr_filter → crc32_chk → crc32_gen → flow_ctrl → mac_10g_pkg → ...`，而同一次 `xvlog` 传入。`crc32_chk_10g.sv`、`crc32_gen_10g.sv`、`rx_engine_10g.sv`、`tx_engine_10g.sv` 均 `import mac_10g_pkg::*`（`grep -rln 'import mac_10g_pkg' rtl`），**排在 pkg 之前**。回归脚本对此有明确告警（L24-39："critical: mac_10g_pkg must be in library before any RTL that uses it"，并单独先编 pkg）→ **Makefile 与回归脚本对该约束的处理相反**，`make test_tx/test_rx/test_crc32_*` 高概率编译失败（须在 Windows 实测确认，命令见 §5.1）。
- 退出码：所有目标末尾只 `echo "[test_x] RESULT: PASS/FAIL"`，**无 `exit 1`**（L47-51、L60-65、L74-79 …）→ `make` 恒返回 0，CI 无法把关。

### 3.5 cocotb 通路整体失效 ——P0

- 10 个 `sim/tb_*.py` 均为真 cocotb（`grep -l 'import cocotb'` 命中全部 10 个）。
- 无任何 harness 引用：Makefile 无 cocotb 目标；ps1 只 glob `tb_*.sv`；`docs` 记录 cocotb 无 XSim 支持。
- [run_xsim_tdd.py L37](file:///workspace/MAC_10G-aragqscj/sim/run_xsim_tdd.py#L37) 指向 `rtl\top\mac_10g_pkg.sv`（**实际在 `rtl/mac/`**）；L50-61 的 `TB_WRAPPERS` 引用 `rtl/cdc/tb_reset_sync_wrap.sv` 等 **9 个不存在的文件** → 该 runner 已完全失效，不能作为 cocotb 替代通路。

### 3.6 超时与挂起风险 ——P0

- ps1 以 `& xsim.bat ... -runall` 同步阻塞（[L177](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L177)），**无 per-TB 超时/无 Wait-Process 击杀**。单 TB 挂起 = 整批回归挂起。
- 存在无界等待且**无 watchdog** 的 TB：
  - [tb_pcs_csr_if.sv L201/L218/L236/L262/L279](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_pcs_csr_if.sv#L201) 5 处 `while (!awready) @(posedge clk);`
  - [tb_axi_lite_mi056.sv](file:///workspace/MAC_10G-aragqscj/sim/tb_axi_lite_mi056.sv) 全文无 timeout / watchdog
  - [tb_mac_10g.sv L296](file:///workspace/MAC_10G-aragqscj/sim/tb_mac_10g.sv#L296) `while (pause_active || tx_busy) @(posedge clk);` 无界
- 有 watchdog 的仅部分 TB（如 `tb_cdc_async_fifo_mi054` L454-459、`tb_mac_10g_top_integ` L501-505、安全类 `*_mi062` 各 1 处）。

### 3.7 结果判定与日志形态 ——P1

| 问题 | 证据 |
|---|---|
| **"exit 0 即 PASS"** 兜底分支 | [ps1 L213-218](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L213-L218)：无 PASS/FAIL 标记且退出码 0 → `PASS (no explicit marker, exit 0)` |
| PASS 正则过宽 | [L194](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L194) `-match "PASS[=\s:/]\|Test (Passed\|passed)\|All tests\|Testcase\|RESULT:"`（`-match` 大小写不敏感）→ 任何打印 `RESULT:` 的 TB 都算"有 PASS 标记" |
| FAIL 过滤可吞失败 | [L186-188](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L186-L188)：排除含 `RED`、含 `must FAIL` 的行 → 任何带 RED 字样的真实失败行被丢弃 |
| `[TC FAIL]` 不被识别 | 正则只找 `\[FAIL\]`；`[TC FAIL]`（`tb_csr_reg_map`/`tb_intr_ctrl`/`tb_stats_collector`/`tb_pcs_csr_if`/`tb_fullchain` 等采用的格式）不匹配，仅靠 `N FAIL` 汇总行兜住 |
| 日志 UTF-16 | ps1 全程 `Out-File`（默认 UTF-16LE）→ 文本工具/CI diff 直接乱码（本次需 `iconv` 才能读）；`grep`/`diff` 类门禁失效 |
| 清理误伤 | [L22](file:///workspace/MAC_10G-aragqscj/sim/run_regression_mi059b.ps1#L22) 删除 `sim\*.log` → 会一并删除归档用日志，与 TR-008 P1-13"基线不可覆盖"要求相悖 |

### 3.8 基线数字的构成

历史基线日志（解码后）明确构成：

```
Total TBs: 51 / PASS: 51 / FAIL: 0
其中 3 个为 "PASS (no explicit marker, exit 0)"：tb_min、tb_rx_debug、tb_pcs_csr_if
```

→ 与 TR-008 P2-10 描述一致。本次复核**确认该问题未闭环**，并补充"另有 4 组带标记的空判用例"（§2.1）。

---

## 4. 与 TDD 要求 / 历史基线的差距

| 维度 | 要求/基线 | 实际 | 差距 |
|---|---|---|---|
| 全量回归通过 | 51/51 PASS（`MI-063-F_Regression_Log_51TB_AllPASS.txt`） | 48 强 + 3 弱；另叠加 15 个空判/弱判 TC | **"通过"强度被高估**；有效强判定用例数显著低于名义 51 |
| TDD RED→GREEN | 每个模块先 RED 后 GREEN | 4 个 TB 注释仍停留在 "RED — all TC should FAIL"（[tb_intr_ctrl L3](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_intr_ctrl.sv#L3)、[tb_stats_collector L3](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_stats_collector.sv#L3)、[tb_pcs_csr_if L3](file:///workspace/MAC_10G-aragqscj/sim/tb_mgmt/tb_pcs_csr_if.sv#L3)、[tb_flow_ctrl_10g L3](file:///workspace/MAC_10G-aragqscj/sim/tb_flow_ctrl_10g.sv#L3)）；回归脚本**无双跑/无 RED 证据留存** | TDD 循环缺"RED 阶段曾失败"的机器可验证证据（仅注释文本） |
| 覆盖率门禁 | 完备性可量化 | `coverage_report_phase5.md` §0.1 明确：WebPACK 无 coverage license，`xelab -coverage all` 不可用；TB 内 **无 covergroup** | 完备性只能靠"结构分析估测 ±10~15%"，无客观门禁；且该报告模块数 39 vs 实际 49 |
| SVA 协议监视 | 断言作为判定手段 | TB 内 0 条；RTL 内多数 SVA 被 `ifdef XSIM` 关闭（§3.3） | 基线回归**无任何断言生效** |
| 需求追溯 | RTM 与用例双向一致 | RTM F-001 标"64~16384B 100%"（TR-008 P1-11），sim/ 无 16384B 用例 | 追溯失真，与代码事实不符 |
| 回归可复现 | 任意环境可重跑 | 仅 Windows + 硬编码路径 + 双宏配置（§3.2/§3.3） | 不具备 CI 可复现性 |

---

## 5. 待 Windows + Vivado 2020.2 执行的核验命令（本环境未跑）

> 以下仅为**待跑清单**，本次未执行，不得作为结论引用。预期输出用于确认 §3 中标注"须实测"的两项。

### 5.1 确认 Makefile 包编译顺序缺陷
```bat
cd C:\work\MAC_10G\sim
make clean
make test_tx
```
预期：若 `xvlog` 在处理 `crc32_chk_10g.sv` 时报 package 未找到（VRFC 10-2862 / 类似），即证实 §3.4；若通过，则说明 xvlog 支持跨文件延迟解析，该项降级为 P3。

### 5.2 确认"宏配置差异导致 SVA 关闭"的量化影响
```bat
cd C:\work\MAC_10G\sim
xvlog.bat --sv -d BEHAVIORAL -work xil_defaultlib ..\rtl\mac\mac_10g_pkg.sv
xvlog.bat --sv -d BEHAVIORAL -work xil_defaultlib ..\rtl\top\mac_10g_top.sv
xelab.bat -L xil_defaultlib -L unisims -L secureip xil_defaultlib.tb_mac_10g_top_integ -snapshot with_beh -debug typical -timescale 1ns/1ps
xsim.bat with_beh -runall
```
对照再以 `-d BEHAVIORAL -d XSIM` 编译一次。预期：后者日志中出现 SVA/assertion 相关信息（或断言触发），前者无 → 证实 §3.3。

### 5.3 复现弱判定（回归假通过）机制
```bat
cd C:\work\MAC_10G\sim
xvlog.bat --sv -d BEHAVIORAL -work xil_defaultlib ..\rtl\mac\mac_10g_pkg.sv
xvlog.bat --sv -d BEHAVIORAL -work xil_defaultlib ..\rtl\mgmt\pcs_csr_if.sv ..\rtl\interface\axi_lite_if.sv ..\rtl\mgmt\csr_reg_map.sv
xvlog.bat --sv -work xil_defaultlib tb_mgmt\tb_pcs_csr_if.sv
xelab.bat -L xil_defaultlib xil_defaultlib.tb_pcs_csr_if -snapshot pcs_csr_snap -debug typical
xsim.bat pcs_csr_snap -runall
```
预期：日志仅有 `[TC FAIL]` 与 "RED PHASE COMPLETE"，**无 `RESULT:` / `N FAIL` 行**，`%ERRORLEVEL%` = 0 → 证实 §2.3 的"失败被判 PASS"链路。

### 5.4 官方全量回归（复跑基线）
```powershell
powershell -ExecutionPolicy Bypass -File C:\work\MAC_10G\sim\run_regression_mi059b.ps1
```
预期：51 个 TB，其中 `tb_min` / `tb_rx_debug` / `tb_pcs_csr_if` 仍应为 `PASS (no explicit marker, exit 0)`（若已变化说明仓库状态与本文基线不同，需重新对齐）。

---

## 6. 优先补测建议（按 ROI 排序）

### P0（阻断级，先修机制再补用例）

1. **统一回归入口并消除双宏配置**：单一脚本（推荐 Python + Tcl 驱动 xvlog/xelab/xsim），项目根目录参数化（去掉 `C:\work\MAC_10G`），统一 `-d XSIM -d BEHAVIORAL`，写入 README 化的一条命令。
2. **建立失败出口**：所有 TB 收尾统一 `if (fail_cnt != 0) $fatal(1, ...)`；回归脚本改以**退出码**为主判据，文本匹配仅作辅助；Make 目标补 `exit 1`。
3. **加超时护栏**：ps1 侧 per-TB 超时（如 10 min）并击杀；TB 内所有 `while (cond)` 改为带上限的 `for` 或引入 `MAX_WAIT` 常量 + 超时即 `fail_cnt++`（首修 `tb_pcs_csr_if`、`tb_axi_lite_mi056`、`tb_mac_10g`）。
4. **清理回归清单**：`tb_min`、`tb_rx_debug` 移出；`tb_pcs_csr_if` 补 `RESULT:` 汇总（闭环 TR-008 P2-10）；回归报告显式标注 "strong / weak" 计数。

### P1（判定强度与关键路径）

5. **重写空判 TC**：`pcs_pma_wrapper_tb` 8 个、`phy_adapt_10g_tb` 7 个 —— 改为"注入已知 XGMII 帧 → 回环 → 逐字节比对 + txc 期望映射表"，严禁 `tc_done()` 无检查即通过。
6. **修正弱判定表达式**：`tb_pcs_gearbox` TC13/TC14 改严格相等；`tb_mac_10g_top_integ` 删除 3 处无条件 PASS、3 处 OR 判定改单信号严格判定、SC-2 增补 `mac_irq_o` 实际校验。
7. **补齐 TX 引擎可观测性**：`tb_tx_engine_10g` 增加 XGMII 侧观测——前导码 `0x55×7 + 0xD5`、IFG ≥ 12、pad 至 60B、FCS 与 `crc32_gen_10g` 参考模型比对；使 TC4/TC5 名副其实。
8. **补 SV TB 覆盖 cocotb 遗留缺口**：优先 `cdc_handshake_sync`（5 时钟域握手核心）→ `cdc_sync_2ff` → `axis_if_tx/rx` → `xgmii_if` → `clk_gen`；每条至少覆盖"正常/反压/复位释放竞态"三态。
9. **顶层 CDC 场景扩展**：FIFO 满/近满、随机 tready 反压、异步复位释放竞态；并在统一宏下确认 `a_tx_fifo_no_ovf`、`a_axi_aw_mutex`、`a_axi_ar_mutex` 真正生效。
10. **MAC 集成层补错误与边界**：`promiscuous=0` 的地址过滤、错 FCS 注入、runt/巨帧、`rlen === tx_len` 严格相等、VLAN insert/remove 真实标签帧。

### P2（覆盖完善与证据链）

11. `pma_qpll_wrapper` 补单元 TB，或在不验证时显式登记为"依赖硬核、仅综合验证"，避免"49 模块全覆盖"的口径误读。
12. `pma_gtye4_real` 补 elaboration/综合门禁证据（XSim 不可仿真的部分以综合通过 + 时序报告替代）。
13. 建立 **TC 级台账**（用例名 → 判定表达式 → 激励摘要 → 期望值来源），使评审可逐条核查强度，而不仅看 TB 级 PASS。
14. 修正 `coverage_report_phase5.md` 模块数（39→49）；RTM F-001 按 CR-063-001 实际降级范围改写，消除"✅ 100%"失真。
15. TDD 证据留存：回归脚本对关键模块保留 RED 阶段日志（stub 版 RTL 必失败），归档到批次目录，避免仅凭注释声称 RED。

---

## 附录 A：模块 → TB 覆盖矩阵（静态核对结论）

| 模块 | 主要 TB | 执行状态 | 判定强度 |
|---|---|---|---|
| `addr_filter_10g` | tb_addr_filter_10g.sv | 回归内 | 强（11 TC，含边界/门控） |
| `crc32_gen_10g` / `crc32_chk_10g` | 各自 SV TB | 回归内 | 强（固定向量 + 超时检测） |
| `tx_engine_10g` | tb_tx_engine_10g.sv | 回归内 | **弱（仅计数器）** |
| `rx_engine_10g` | tb_rx_engine_10g.sv / tb_rx_boundary_mi047d.sv | 回归内 | 强（含错 FCS/runt/jabber 注入）；TC-6 明示"alignment not checked" |
| `vlan_tag_10g` | tb_vlan_tag_10g.sv | 回归内 | 强（逐字节队列比对） |
| `flow_ctrl_10g` | tb_flow_ctrl_10g.sv | 回归内 | 较强（时序 + 零 quanta 边界） |
| `stats_block_10g` | tb_stats_block_10g.sv | 回归内 | 强（严格相等 + 并发） |
| `mac_core_10g` | tb_mac_10g.sv | 回归内 | **弱（promiscuous 常开、长度非严格、超时不计数）** |
| `mac_10g_top` | tb_mac_10g_top_integ.sv / py | 回归内 | **弱（3 处无条件 PASS + 3 处 OR）**；SVA 被宏关闭 |
| `pcs_64b66b_enc/dec` | 各自 SV TB | 回归内 | 强（逐字段期望值） |
| `pcs_scrambler` | tb_pcs_scrambler.sv | 回归内 | 强 |
| `pcs_descrambler` | tb_pcs_descrambler.sv | 回归内 | 较强（`$stop` 收尾、无 watchdog） |
| `pcs_block_sync` | 2 个 SV TB | 回归内 | 中（offset 恒 0） |
| `pcs_gearbox` | tb_pcs_gearbox.sv / 子目录 2 个 | 回归内 | **弱（TC13/14 OR 判定）** |
| `pcs_ber_monitor` | 2 个 SV TB | 回归内 | 中（文案反义；TC04/07/08 严格） |
| `pcs_rx_elastic_buffer` | 2 个 SV TB | 回归内 | 中（多为"信号出现"判定，无数据完整性） |
| `pcs_pma_wrapper` | 3 个 TB | 回归内 | **弱（主 TB 8/10 空判）** |
| `phy_adapt_10g` | 2 个 TB | 回归内 | **弱（7/11 空判）** |
| `pma_gtys_wrapper` / `pma_link_monitor` / `pma_loopback_mux` / `pma_reset_controller` | 各自子目录 TB | 回归内 | 中（需以 TB 内实际比对为准，本次抽检未发现空判） |
| `pma_gtye4_real` | 无 | — | 不可仿真（GTHE4 加密模型） |
| `pma_gtys_behavioral` | 间接 | 回归内 | 间接 |
| `pma_qpll_wrapper` | **无** | — | **零验证** |
| `cdc_async_fifo` | SV（2 个）+ py | 回归内（SV） | 中（无界 while，有 watchdog） |
| `cdc_pulse_sync` / `stats_cdc_bridge` / `reset_sync` | SV | 回归内 | 较强（`$error` 上报） |
| `cdc_handshake_sync` / `cdc_sync_2ff` / `clk_gen` | **仅 py（未执行）** | **未执行** | **零回归覆盖** |
| `axis_if_tx` / `axis_if_rx` / `xgmii_if` | **仅 py（未执行）** | **未执行** | **零回归覆盖** |
| `axi_lite_if` | tb_axi_lite_mi056.sv + py | 回归内（SV） | 较强（含 SLVERR 负向），但无 watchdog、无协议 SVA |
| `csr_reg_map` / `intr_ctrl` / `stats_collector` | tb_mgmt 下 | 回归内 | 强（严格相等，TC 数最多的三组） |
| `mdio_master_45` | tb_mgmt | 回归内 | 中（`\|\|` 判定；无从模型） |
| `pcs_csr_if` | tb_mgmt | 回归内 | **弱（无 RESULT 汇总 → 失败可假通过）** |
| `clk_gate_ctrl` / `clock_monitor` / `thermal_protect` / `sec_boot_protect` / `wdt_hb_monitor` | 各自 SV TB | 回归内 | 较强（`===` 严格 + 边界温度/阈值 + watchdog） |

---

## 附录 B：本次核验的可复核命令（只读）

```bash
# 工具链确认（本环境结果：仅 python3）
which vivado xvlog xelab xsim iverilog verilator make

# TB 自检原语统计（结果：48 个 SV TB 中 $fatal 全为 0）
for f in sim/tb_*.sv sim/*_tb/*.sv sim/tb_mgmt/*.sv; do
  printf "%-40s fatal=%s error=%s\n" "$(basename $f)" \
    "$(grep -c '\$fatal' $f)" "$(grep -c '\$error' $f)"
done

# 宏配置差异（结果：31 文件含 `ifdef XSIM，回归脚本仅 -d BEHAVIORAL）
grep -rl '`ifdef XSIM' rtl --include='*.sv' | wc -l
grep -n 'BEHAVIORAL\|XSIM' sim/run_regression_mi059b.ps1 sim/Makefile

# cocotb 未执行（结果：10 个 py TB，无 harness 引用）
grep -l 'import cocotb' sim/*.py | wc -l
grep -rn -i 'cocotb' sim/Makefile sim/run_regression_mi059b.ps1

# 基线日志解码（UTF-16LE）
iconv -f UTF-16LE -t UTF-8 sim/mi059b_regression_log.txt | sed -n '/Regression Summary/,$p'
```
