# R3 FPGA测试工程师评审意见

> **评审编号**：TR-10G-MAC-2026-002
> **评审角色**：R3 FPGA测试工程师
> **评审日期**：2026年8月12日
> **评审对象**：`c:\work\MAC_10G\sim\`（仿真测试与TDD流程）
> **文档版本**：V1.0

---

## 1. 评审范围与依据

### 1.1 评审范围

本次评审聚焦 FPGA 验证与测试工程，覆盖 `sim/` 目录全部资产：23 个 SystemVerilog testbench、9 个 Python testbench、Makefile、TDD 脚本 `run_xsim_tdd.py`、CDC 检查脚本 `cdc_check.tcl` 与 `cdc_report.rpt`、集成测试 `tb_fullchain/tb_mac_10g_fullchain.sv`，以及覆盖率与 lint 流程现状。TB 覆盖 cdc、interface、mac、mgmt、pcs、pma 全部子域。

### 1.2 评审依据

| 标准/规范 | 适用领域 |
|----------|---------|
| GJB 5000B | 验证与确认（VV）、测试管理 |
| GJB 438C | 测试文档通用要求 |
| GJB 546A | 电子设备质量保证 |
| IEEE 802.3-2018 Clause 4/46/49 | 协议一致性测试基准 |
| UG968 / UG901 | Xilinx 仿真与覆盖率方法 |

---

## 2. 评审方法

1. **测试资产盘点**：枚举 `sim/` 下 TB、脚本、日志、波形库（.wdb），核对覆盖模块完整性。
2. **TDD 流程核查**：审查 `run_xsim_tdd.py` 与 Git 提交中 SVA 断言/cover 点记录。
3. **覆盖率评估**：核查代码覆盖率报告是否存在（ISS-020）。
4. **CDC 验证评估**：核查 `cdc_check.tcl` / `cdc_report.rpt` 形式化验证缺失情况。
5. **边界用例核查**：对照 IEEE 802.3 检查最小帧/最大帧/runt/jabber/CRC 错误/PAUSE/VLAN 覆盖。
6. **集成测试核查**：确认 `tb_fullchain` 状态与全链路回归情况。

---

## 3. 评审发现

### 3.1 优势

- **TB 覆盖广度良好**：32 个 TB 覆盖全部子域模块，单元级验证基础扎实。
- **TDD 流程成型**：`run_xsim_tdd.py` 驱动红-绿-重构，Git 提交含 SVA 断言与 cover 属性，体现 GJB 5000B VV 过程意识。
- **CDC 测试已起步**：`cdc_check.tcl` + `cdc_report.rpt` 存在，跨时钟域模块（cdc_sync_2ff / cdc_async_fifo / cdc_handshake_sync）均有专项 TB。
- **混合语言 TB**：SV + Python 双轨，Python TB 适合 AXIS/XGMII 等接口级随机激励。
- **全链路集成 TB**：`tb_fullchain/tb_mac_10g_fullchain.sv` 提供端到端验证框架。

### 3.2 问题清单

#### Critical 级

| 编号 | 描述 | 证据 | GJB条款 | 整改建议 | 优先级 |
|------|------|------|--------|---------|--------|
| TST-C01 | **代码覆盖率报告缺失（ISS-020）**：XSim 不支持 `-coverage all`，无行/翻转/条件/FSM 覆盖率数据，无法量化验证充分性，违反 GJB 5000B VV 量化要求 | `sim/` 无覆盖率报告；Issue_Log ISS-020 | GJB 5000B VV；GJB 438C | 引入支持覆盖率的仿真器（如 VCS/Xcelium 或 Vivado xsim 覆盖率插件），生成并归档覆盖率报告，设定门限（行≥95%、FSM≥90%） | P0 |

#### Major 级

| 编号 | 描述 | 证据 | GJB条款 | 整改建议 | 优先级 |
|------|------|------|--------|---------|--------|
| TST-M01 | **无 Lint 检查（ISS-022）**：未引入 SpyGlass/Verilator 等静态检查，编码缺陷与 CDC 违例无法在仿真前拦截 | Issue_Log ISS-022 | GJB 5000B VV | 引入 Lint 工具纳入 CI，CDC 专项检查与 RTL Lint 分离报告 | P1 |
| TST-M02 | **TB 残留多版本迭代文件**：`tb_csr_reg_map.wdb / _green / _refactor / _v3`、`tb_stats_block_10g_green / _refactor`、`pcs_rx_elastic_buffer_tb_v2.sv`、`tb_vlan_tag_10g_20260809_*.sv`、`run_tb_20260808_*.tcl` 等多版本残留，版本管理混乱 | `sim/tb_mgmt/` / `sim/` 根目录 | GJB 5000B CM | 清理迭代残留，仅保留当前基线 TB，历史版本由版本库管理 | P1 |
| TST-M03 | **sim 目录大量临时日志未清理**：xelab* / xvlog* / xsim* / webtalk* / xelab*_err/out 等数十个临时日志散落根目录，污染交付物 | `sim/xelab*.log` / `sim/xvlog*.log` / `sim/xsim*.log` | GJB 5000B CM | 增加 `.gitignore` 与 `make clean`，日志统一归档 `sim/logs/` | P1 |
| TST-M04 | **CDC 形式化验证缺失**：`cdc_check.tcl`/`cdc_report.rpt` 为脚本化检查，未使用 SpyGlass CDC 或 Vivado CDC Analyzer 形式化工具，且 RTL 端点全部 No ASYNC_REG（见 R2 DEV-C03），CDC 正确性无形式化证据 | `sim/cdc_report.rpt` / 综合方法论报告 | GJB 546A；GJB 5000B VV | 引入形式化 CDC 工具，结合 ASYNC_REG 约束生成形式化报告 | P1 |
| TST-M05 | **边界用例覆盖需确认**：未见针对最小帧（64B）/最大帧（9600B，若支持 jumbo）/runt（<64B）/jabber（>10kB）/CRC 错误注入/PAUSE 帧/VLAN tag 的专项边界 TB，协议一致性存疑 | `sim/` TB 清单 | IEEE 802.3 Clause 4；GJB 438C | 补充边界与错误注入用例，覆盖合规必需场景 | P1 |
| TST-M06 | **集成测试 tb_fullchain 状态需确认**：`tb_fullchain/` 仅见 `.wdb` 与 TB 源文件，未见回归通过/失败记录与时序结果，全链路验证状态不明 | `sim/tb_fullchain/` | GJB 5000B VV | 补全集成测试回归报告，记录通过率与时序，纳入 CI 门禁 | P1 |

#### Minor 级

| 编号 | 描述 | 证据 | GJB条款 | 整改建议 | 优先级 |
|------|------|------|--------|---------|--------|
| TST-m01 | **TDD 流程规范性待加强**：`run_xsim_tdd.py` 缺少统一断言计数与 cover 命中率汇总输出 | `sim/run_xsim_tdd.py` | GJB 5000B VV | TDD 脚本输出断言/cover 统计摘要并归档 | P2 |
| TST-m02 | **TB 目录结构不统一**：部分 TB 散落 `sim/` 根目录，部分在子目录（tb_mgmt/pcs_*_tb/），组织混乱 | `sim/` 目录树 | GJB 5000B CM | 统一按子域建 TB 子目录 | P2 |
| TST-m03 | **重复 TB 目录**：`phy_tb2/phy_tb3/phy_tb4`、`pcs_pma_tb2/`、`pcs_gearbox_tb2/` 等重复目录残留 | `sim/phy_tb*/` | GJB 5000B CM | 合并去重，保留单一基线 | P2 |

#### Observation 级

| 编号 | 描述 | 证据 | 建议 | 优先级 |
|------|------|------|------|--------|
| TST-O01 | 随机激励与定向激励比例未量化 | `sim/` Python TB | 建议引入约束随机与功能覆盖率模型 | P3 |
| TST-O02 | 缺少回归测试基线与通过率趋势 | `sim/Makefile` | 建立 nightly regression 与趋势看板 | P3 |
| TST-O03 | 文档未转 GJB 438C（ISS-016），测试计划/报告格式延期 | Issue_Log | 转阶段前完成格式转换 | P3 |

---

## 4. 评审结论

**结论：有条件通过（Conditional Pass），须先关闭 1 项 Critical（P0：覆盖率报告缺失）后方可转阶段。**

测试工程在 TB 广度与 TDD 流程上具备良好基础，CDC 测试已起步。但**代码覆盖率完全缺失**为阻断性问题，无法证明验证充分性，违反 GJB 5000B VV 量化要求，必须优先解决。Major 级问题（Lint 缺失、CM 残留、CDC 形式化验证缺失、边界用例与集成测试状态待确认）应同步整改。整改完成后由 R3 复核并签署回归通过结论。

---

## 5. 签署

| 角色 | 姓名/代号 | 签字 | 日期 |
|------|---------|------|------|
| R3 FPGA测试工程师 | ________ | ________ | 2026-08-12 |
| 评审组长 | ________ | ________ | 2026-08-12 |
