# Lessons Learned — GJB评审问题整改

> **文件编号**: LL-R（Remediation）
> **创建日期**: 2026-08-12
> **关联评审**: TR-10G-MAC-2026-002
> **关联整改计划**: REM-10G-MAC-2026-002
> **更新规则**: 每批MI完成后、每次独立审计后、每次遇到非预期问题时更新

---

## 经验教训索引

| 编号 | 批次 | 类别 | 标题 | 日期 |
|------|------|------|------|------|
| LL-R-001 | MI-040 | 配置管理 | 双副本module重定义的隐蔽危害 | 2026-08-12 |
| LL-R-002 | MI-040 | 配置管理 | 备份文件残留触发综合Critical Warning | 2026-08-12 |
| LL-R-003 | MI-041 | CDC设计 | 异步FIFO组合逻辑环的形成机制与修复 | 2026-08-12 |
| LL-R-004 | MI-042 | CDC设计 | ASYNC_REG属性标注位置对Vivado识别的影响 | 2026-08-12 |
| LL-R-005 | MI-042 | 仿真验证 | SVA断言disable iff与Testbench竞争条件 | 2026-08-12 |
| LL-R-006 | MI-045 | 编码规范 | BRAM推理与异步复位风格的权衡 | 2026-08-12 |
| LL-R-007 | MI-046 | 约束管理 | OOC模式下XDC约束的端口可见性问题 | 2026-08-12 |
| LL-R-008 | MI-046 | 综合验证 | 缺失模块的隐蔽性与综合阻塞 | 2026-08-12 |
| LL-R-009 | MI-046 | 综合验证 | Critical Warning 计数的验证方法学与闭环确认 | 2026-08-12 |
| LL-R-010 | MI-047-B | Lint检查 | xvlog单文件编译的package依赖问题与替代方案 | 2026-08-12 |
| LL-R-011 | MI-047-C | 覆盖率 | XSim覆盖率license限制与文档描述矛盾的危害 | 2026-08-12 |
| LL-R-012 | MI-049-D | 风险管理 | 残余风险评估闭环的量化标准与状态定义 | 2026-08-12 |
| LL-R-013 | MI-049-E | 需求管理 | 验收准则量化门禁与标准合规矩阵的价值 | 2026-08-12 |
| LL-R-014 | MI-048-A | 安全设计 | FPGA IP 核安全启动的 RTL 级与器件级分层设计 | 2026-08-12 |
| LL-R-015 | MI-048-B | 安全设计 | AXI-Lite 访问控制的解锁码机制与 SLVERR 响应 | 2026-08-12 |
| LL-R-016 | MI-048-D | 安全设计 | 信息流安全分析的系统化方法与非法流检测 | 2026-08-12 |
| LL-R-017 | MI-047-D | 仿真验证 | TB 驱动信号应在 negedge 驱动以避免 posedge 竞争冒险 | 2026-08-12 |
| LL-R-018 | MI-047-D | RTL设计 | RX engine pre_data 捕获为死代码, 需在转移块中捕获 | 2026-08-12 |
| LL-R-019 | MI-050-C | 功耗设计 | FPGA 时钟门控应优先使用 CE 信号, BUFGCE 用于器件级门控 | 2026-08-12 |
| LL-R-020 | MI-050-A | 功耗设计 | Vivado 功耗预算通过 set_operating_conditions 设置, 需在 open_run 后执行 | 2026-08-12 |
| LL-R-021 | MI-051-A | 时序约束 | 慢速信号 (告警/状态/MDIO) 不应使用与数据总线相同的 output_delay 约束, 应改用 false_path 或放松约束 | 2026-08-12 |
| LL-R-022 | MI-051-B | 时序分析 | 综合 stage 的 clock skew 估计 (BUFG 大扇出未布线) 会产生虚假违例, 真实时序需 impl stage 验证 | 2026-08-12 |
| LL-R-023 | MI-051-B | 约束管理 | CDC 约束应统一在单一 XDC 文件管理, 多文件 set_max_delay 会因加载顺序与值不同产生冲突 | 2026-08-12 |
| LL-R-024 | MI-051-C | 实现流程 | Vivado impl 阶段 hold time 修复需配置 Performance_Explore + AddRetime + POST_ROUTE_PHYS_OPT directives | 2026-08-12 |
| LL-R-025 | MI-051-C | 实现流程 | Vivado 2020.2 PLACE_DESIGN directive 为 ExtraTimingOpt (非 ExtraTiming), 需查手册确认有效值 | 2026-08-12 |
| LL-R-026 | MI-051-B | CDC约束 | clock-as-data CDC 路径 (时钟端口作为数据采样) 需 ASYNC_REG 标注, set_false_path -through get_cells 在综合 stage 返回空 | 2026-08-12 |
| LL-R-027 | MI-051-B | RTL设计 | 比较器 (>=) 会被推断为 carry chain, 直连寄存器 CE 会导致路由失败 (COUT→CKEN3 不可达), 需先寄存比较结果 | 2026-08-12 |
| LL-R-028 | MI-051-D | 时序优化 | BRAM FIFO → 顶层端口的长组合路径 (6.794ns) 需在接口模块加输出寄存器切断, FWFT 预取保持握手兼容 | 2026-08-12 |
| LL-R-029 | MI-051-D | CDC约束 | set_max_delay -from [get_clocks X] 不覆盖 clock-as-data 路径 (源是 clock port 本身), 需 set_false_path -from [get_ports X] -to [get_cells 同步链] | 2026-08-12 |
| LL-R-030 | MI-051-D | RTL设计 | 端口宽度不匹配 (clock_monitor clk_lost_o 3位 vs 顶层 1位) Vivado 会静默截断高位, 需显式声明内部线 + assign 汇总 | 2026-08-12 |
| LL-R-031 | MI-051-D | 实现流程 | bitstream 生成需 NSTD-1/UCIO-1 DRC 检查, PCB 引脚分配未定时需 set_property SEVERITY {Warning} 降级 (流程验证用) | 2026-08-12 |
| LL-R-032 | MI-052-A | Primitive | GTYE4_CHANNEL primitive 端口/参数名必须以 unisim_comp.v 实际定义为准, 不可凭记忆/文档推测 | 2026-08-12 |
| LL-R-033 | MI-052-B | Primitive | GTYE4_COMMON QPLL0 使能使用 AEN_QPLL0_FBDIV (非 QPLL0_ENABLE), FBDIV 通过参数+端口双配置 | 2026-08-12 |
| LL-R-034 | MI-052-G | 时钟架构 | gt_refclk_p 仅允许接 IBUFDS_GTE4, 不能接 FDC 寄存器; IBUFDS_GTE4 输出应共享避免重复缓冲 | 2026-08-12 |
| LL-R-035 | MI-052-C | 设计模式 | 行为模型与真实 primitive 通过 BEHAVIORAL 宏切换, 保持接口兼容并允许仿真/综合分离 | 2026-08-12 |
| LL-R-036 | MI-053 | 时序优化 | 流水线只优化 setup, 不优化 hold; hold 违例需增加数据路径延迟 (set_clock_uncertainty -hold + phys_opt_design) | 2026-08-12 |
| LL-R-037 | MI-059-C3d | 仿真方法 | TB posedge 后 blocking 赋值与 always_ff 竞争; posedge+#1 等效于 negedge 驱动 | 2026-08-13 |
| LL-R-038 | MI-061-B1 | 协议一致性 | XGMII 数据拍判据须单点定义; partial 拍须填 /T/+idle 标准字符 (IEEE 802.3 Cl.46); ELAB 恢复后须立即功能回归 | 2026-08-23 |
| LL-R-039 (原 LL-060-001) | MI-061-D | 过程质量 | 闭环验证必须独立复核; 证据必须归档可复现 | 2026-08-23 |
| LL-R-040 (原 LL-060-002) | MI-061-D | 验证策略 | 模块级验证不能替代集成级; ELAB FAIL 的集成 TB 修复后须立即功能回归 | 2026-08-23 |
| LL-R-041 (原 LL-060-003) | MI-061-D | 文档管理 | 关键参数 (功耗/时序/温度) 每次实现后必须触发跨文档交叉校验回灌 | 2026-08-23 |
| LL-R-042 | MI-063-E | 时序分析 | 近零裕量 (WNS<0.050ns) 路径必须多工艺角/全温域复算 (GJB 5310) | 2026-08-24 |
| LL-R-043 | MI-063-E | 约束管理 | XDC 约束变更后必须重跑综合+实现验证, 不可基于推理闭环 | 2026-08-24 |
| LL-R-044 | MI-063-E | 文档管理 | 参数交叉校验必须覆盖同文档内不同章节, 不可仅覆盖跨文档 | 2026-08-24 |
| LL-R-045 | MI-063-E | 文档管理 | 参数回灌必须全文扫描, 不可仅扫修改章节; IS 复核须保留脚本/命令/扫描范围作为证据归档 | 2026-08-24 |
| LL-R-046 | MI-063-E | 验证策略 | TB 回读校验必须严格相等比较, 禁止降级为"有效数据"判定; DUT 内部断言错误必须纳入回归判定 (fail_cnt) | 2026-08-24 |
| LL-R-047 | MI-063-E | 过程质量 | TB 任何修改必须留差异说明与根因记录; 教训经评审判定后当日入库、当批工具化, 禁止跨批 | 2026-08-24 |

---

## LL-R-001: 双副本module重定义的隐蔽危害

**批次**: MI-040 配置管理清理
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A5 项目管理专家

### 问题现象

`rtl/mac/mac_10g_top.sv`（466行旧副本）与 `rtl/top/mac_10g_top.sv`（742行活跃版）同名并存，Vivado综合时触发 `CRITICAL WARNING [Synth 8-2490]` module重定义警告。

### 根因分析

1. Phase 5重构时将顶层模块从 `rtl/mac/` 迁移到 `rtl/top/`，但未删除旧副本
2. 旧副本（466行）缺少Failsafe模块、SVA断言等关键逻辑，综合时被"重定义覆盖"可能导致功能缺失
3. 综合工具行为：后加载的文件覆盖先加载的定义，但具体哪个文件"后加载"取决于glob排序，存在不确定性

### 解决方案

删除 `rtl/mac/mac_10g_top.sv` 旧副本，仅保留 `rtl/top/mac_10g_top.sv` 活跃版。

### 经验教训

1. **模块迁移必须删除旧文件**：重构时移动文件后，立即删除源位置残留
2. **同名文件必须全局唯一**：使用 `glob` 搜索同名文件确认唯一性
3. **Critical Warning [Synth 8-2490] 是配置管理违规的直接信号**：任何module重定义警告都意味着文件管理存在问题

### 可复用Checklist

- [ ] 模块迁移后，全局搜索确认旧文件已删除
- [ ] 综合日志中无 `Synth 8-2490` 重定义警告
- [ ] `find rtl/ -name "*.sv" | sort | uniq -d` 检查无重名文件

---

## LL-R-002: 备份文件残留触发综合Critical Warning

**批次**: MI-040 配置管理清理
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A1 独立质量工程师

### 问题现象

以下备份/时间戳文件残留在版本控制中，综合时被glob匹配加载：
- `rtl/mac/crc32_gen_10g_20260808_174025_330.sv.bak`
- `rtl/mac/vlan_tag_10g_20260808_214829_806.sv.bak`
- `rtl/mac/vlan_tag_10g_20260809_003241_919.sv.bak`
- `rtl/mac/vlan_tag_10g_20260809_005412_666.sv.bak`
- `rtl/pcs/pcs_ber_monitor_20260811_144157_566.sv`（时间戳副本）
- `rtl/pcs/pcs_rx_elastic_buffer_20260811_144157_549.sv`（时间戳副本）

综合日志第23-24行显示 `pcs_ber_monitor` 和 `pcs_rx_elastic_buffer` 触发 module重定义 CRITICAL WARNING。

### 根因分析

1. 开发过程中Vivado/编辑器自动生成时间戳备份文件（`_YYYYMMDD_HHMMSS_NNN.sv`）
2. `.sv.bak` 文件虽不被glob `*.sv` 匹配，但时间戳副本 `.sv` 文件会被匹配
3. 时间戳副本与活跃文件同名，导致module重定义

### 解决方案

删除所有 `.sv.bak` 和时间戳副本 `.sv` 文件。

### 经验教训

1. **时间戳备份文件是隐蔽的综合污染源**：`.sv` 扩展名的时间戳文件会被glob匹配
2. **.gitignore必须排除备份模式**：添加 `*_*.sv`、`*.sv.bak`、`*_*.sv.bak` 规则
3. **CI/CD应在综合前扫描残留文件**：pre-commit hook检查时间戳备份

### 可复用Checklist

- [ ] `find rtl/ -name "*_20*.sv"` 检查无时间戳副本
- [ ] `find rtl/ -name "*.bak"` 检查无备份文件
- [ ] `.gitignore` 包含备份文件排除规则
- [ ] 综合日志中无 `Synth 8-2490` 重定义警告

---

## LL-R-003: 异步FIFO组合逻辑环的形成机制与修复

**批次**: MI-041 组合逻辑环修复
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A4 独立FPGA专家

### 问题现象

`cdc_async_fifo.sv` 中存在两条组合逻辑环，触发 Vivado DRC `LUTLP-1` 警告，导致时序分析不准确。

### 根因分析

**环路1**: `empty` 信号使用 `rptr_gray_next`（组合值）而非 `rptr_gray`（寄存器值）：
```
empty = (rptr_gray_next == wptr_sync_to_rd)
     ↓ (rptr_gray_next 依赖 rd_en && !empty)
rd_en → rptr_gray_next → empty → rd_en (组合环)
```

**环路2**: FWFT模式下 `rd_addr_prefetch` 依赖 `rd_en` 和 `empty`：
```
rd_addr_prefetch = (rd_en && !empty) ? rptr_bin+1 : rptr_bin
     ↓ (rd_en 依赖 empty, empty 依赖 rptr_gray_next)
rd_en → empty → rptr_gray_next → rd_addr_prefetch (组合环)
```

### 解决方案

1. `empty`/`full` 使用当前 Gray 指针值 (`rptr_gray`/`wptr_gray`) 而非 `_next` 值
2. `rd_addr_prefetch` 无条件预取 `rptr_bin + 1`，移除对 `rd_en`/`empty` 的依赖

### 经验教训

1. **组合环的隐蔽性**：`_next` 后缀信号是组合逻辑，不能用于自身依赖链的判断条件
2. **FWFT 预取逻辑必须无条件**：任何条件预取都可能引入组合反馈
3. **DRC LUTLP-1 是组合环的直接信号**：必须零容忍，不能忽略

### 可复用Checklist

- [ ] CDC FIFO 的 empty/full 使用寄存器值（非 _next）
- [ ] FWFT 预取地址不依赖 rd_en/empty
- [ ] Vivado DRC 无 LUTLP-1 警告

---

## LL-R-004: ASYNC_REG属性标注位置对Vivado识别的影响

**批次**: MI-042 CDC ASYNC_REG标注
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A1 独立质量工程师

### 问题现象

`cdc_sync_2ff.sv` 和 `reset_sync.sv` 中 ASYNC_REG 属性标注在 `always_ff` 块前，Vivado `report_cdc` 显示 "No ASYNC_REG"，同步器寄存器未被正确识别为 CDC 同步链。

### 根因分析

SystemVerilog 中 `(* ASYNC_REG = "TRUE" *)` 标注在 `always_ff` 块前时，Vivado 综合工具将其视为**块级属性**，而非**寄存器级属性**。对于数组类型（如 `logic [N-1:0] sync_stage [0:SYNC_STAGES-1]`），块级属性不会被正确传播到各个数组元素的寄存器实例。

### 解决方案

将 ASYNC_REG 属性标注在 `logic` 声明上，确保 Vivado 将属性直接应用到声明的每个寄存器：

```systemverilog
// ❌ 错误: 标注在 always_ff 前 (块级属性, 不传播到数组元素)
(* ASYNC_REG = "TRUE" *)
always_ff @(posedge clk) begin ... end

// ✅ 正确: 标注在 logic 声明上 (寄存器级属性)
(* ASYNC_REG = "TRUE" *) logic [N-1:0] sync_stage [0:SYNC_STAGES-1];
```

### 额外防御措施

在 XDC 中添加备份约束（defense-in-depth），即使 RTL 属性被优化丢失，XDC 约束仍可恢复：
```tcl
set_property ASYNC_REG TRUE [get_cells -hier -filter {NAME =~ *u_rst_*/sync_ff*_reg*}] -quiet
```

### 经验教训

1. **Vivado 属性传播规则**：`always_ff` 前的属性是块级属性，不保证传播到内部寄存器
2. **声明级属性更可靠**：直接标注在 `logic`/`reg` 声明上可确保属性绑定到每个寄存器实例
3. **RTL + XDC 双重标注**：GJB 7400 可靠性要求下，RTL 属性 + XDC 备份约束是最佳实践
4. **report_cdc 是验证手段**：综合后必须运行 `report_cdc` 确认无 "No ASYNC_REG" 违例

### 可复用Checklist

- [ ] 所有 ASYNC_REG 标注在 `logic`/`reg` 声明上 (非 always_ff 前)
- [ ] XDC 中有 ASYNC_REG 备份约束 (defense-in-depth)
- [ ] 综合后 `report_cdc` 无 "No ASYNC_REG" 违例
- [ ] 运行 `verify_cdc_async_reg.tcl` 验证脚本

---

## LL-R-005: SVA断言disable iff与Testbench竞争条件

**批次**: MI-042 CDC ASYNC_REG标注 (测试验证阶段)
**日期**: 2026-08-12
**发现者**: D3 FPGA测试工程师 / A2 独立测试专家

### 问题现象

`reset_sync.sv` 的 SVA 断言在循环复位/释放测试中误报 "Sync release not within 3-4 cycles" 错误，但功能测试全部 PASS。

### 根因分析

**问题1 — SVA 缺少 disable iff**：
```systemverilog
// 原代码: 无 disable iff
$rose(async_rst_n_in) |-> ##1 sync_ff1 ##1 sync_ff2 ##1 sync_rst_n_out;
```
当复位在同步释放过程中被重新置位时（如循环测试），断言序列被中断，期望的 `sync_ff1=1 → sync_ff2=1 → sync_rst_n_out=1` 不再成立，导致误报。

**问题2 — Testbench 竞争条件**：
```systemverilog
// 原代码: posedge 后立即赋值 (与 always_ff 竞争)
@(posedge clk);
async_rst_n_in = 1'b1;  // 可能被同一 posedge 的 always_ff 捕获
```
`@(posedge clk)` 后的阻塞赋值与 `always_ff @(posedge clk)` 在同一时间步执行，存在竞争条件，导致同步链可能提前一拍开始传播。

**问题3 — 初始值 X→1 被误判为 $rose**：
```systemverilog
// 原代码: 初始值为 1
async_rst_n_in = 1'b1;  // X→1 被某些仿真器视为 $rose
```

### 解决方案

1. SVA 添加 `disable iff (!async_rst_n_in)`：
```systemverilog
@(posedge clk_dst) disable iff (!async_rst_n_in)
$rose(async_rst_n_in) |-> ##1 sync_ff1 ##1 sync_ff2 ##1 sync_rst_n_out;
```

2. Testbench 在 `negedge` 驱动复位信号：
```systemverilog
task do_release;
    @(negedge clk);
    async_rst_n_in = 1'b1;
endtask
```

3. 初始值设为 `1'b0`（避免 X→1 被误判为 $rose）

### 经验教训

1. **SVA 同步释放断言必须有 disable iff**：复位可重入场景下，缺少 disable iff 会导致误报
2. **Testbench 必须在 negedge 驱动 DUT 输入**：避免与 posedge always_ff 竞争
3. **初始值避免 X→1 跳变**：信号初始化为 0 可防止 $rose 误触发
4. **SVA 错误 ≠ 功能错误**：SVA 误报需分析根因，不能简单忽略

### 可复用Checklist

- [ ] SVA 同步释放断言包含 `disable iff (!rst_n)`
- [ ] Testbench 在 `negedge` 驱动输入信号
- [ ] 信号初始值设为复位态 (0/1 视信号极性)
- [ ] 循环测试通过且无 SVA 错误

---

## LL-R-006: BRAM推理与异步复位风格的权衡

**批次**: MI-045 复位风格统一
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A4 独立FPGA专家

### 问题现象

代码库中 `always_ff` 块的复位风格不统一：
- 大部分模块使用 `always_ff @(posedge clk or negedge rst_n)` (异步复位)
- 部分存储器写入块使用 `always_ff @(posedge clk)` (无复位)
- FWFT 预取寄存器缺少异步复位敏感沿

### 根因分析

1. **BRAM 推理约束**：Vivado 推理 Block RAM 时，要求存储器写端口的敏感列表**不含** `negedge rst_n`，否则无法映射到 BRAM 资源
2. **混合复位风格**：FIFO 存储器块（无异步复位）与指针/状态块（异步复位）并存，容易混淆哪些块"应该"有复位
3. **FWFT 预取寄存器遗漏**：`cdc_async_fifo.sv` 的 FWFT 预取寄存器有 `if (!rd_rst_n)` 判断但敏感列表缺少 `negedge rd_rst_n`，导致复位实际为同步而非异步

### 解决方案

1. **存储器写入块**：保持无异步复位（BRAM 推理需求），添加注释说明原因
2. **非存储器寄存器**：统一使用 `always_ff @(posedge clk or negedge rst_n)` 异步复位
3. **SVA 影子寄存器**：无复位可接受（仅在非复位期间检查相对变化），添加注释说明

### 经验教训

1. **BRAM 推理与复位的关系**：异步复位敏感沿会阻止 BRAM 推理，存储器写端口必须用同步复位或无复位
2. **复位风格必须显式标注**：每个"无复位"块必须有注释说明原因（BRAM推理/SVA影子/流水线）
3. **if (!rst_n) 必须配合敏感列表**：仅有 `if (!rst_n)` 而敏感列表缺少 `negedge rst_n` 时，复位变为同步，与设计意图不符

### 可复用Checklist

- [ ] 所有非存储器 `always_ff` 块使用 `posedge clk or negedge rst_n`
- [ ] 存储器写入块（BRAM）无 `negedge rst_n` 并有注释说明
- [ ] 每个无复位块有注释说明原因
- [ ] `if (!rst_n)` 判断与敏感列表中的 `negedge rst_n` 一致

---

## LL-R-007: OOC模式下XDC约束的端口可见性问题

**批次**: MI-046 重跑Vivado综合验证
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A1 独立质量工程师

### 问题现象

顶层综合时，`pma_gtys_wrapper.xdc` 产生 44 个 Critical Warning，全部为 `get_ports` 找不到有效端口。

### 根因分析

`pma_gtys_wrapper.xdc` 是为 `pma_gtys_wrapper` 模块 OOC（Out-of-Context）综合设计的约束文件，使用 `get_ports` 引用该模块的端口（如 `tx_reset_i`、`rx_data_o` 等）。但在顶层综合中，这些端口是 `pma_gtys_wrapper` 实例的内部端口，不是顶层端口，`get_ports` 只能匹配顶层端口。

### 解决方案

不在顶层综合脚本中加载 `pma_gtys_wrapper.xdc`。该 XDC 仅用于 `pma_gtys_wrapper` 的 OOC 独立综合。

### 经验教训

1. **OOC XDC 与顶层 XDC 不能混用**：OOC 约束引用模块端口，顶层约束引用顶层端口
2. **综合脚本应区分 XDC 用途**：标注每个 XDC 的适用场景（顶层/OOC/仿真）
3. **-quiet 是减少无效 Critical Warning 的有效手段**：对可能在 OOC 模式下无匹配的约束添加 `-quiet`

### 可复用Checklist

- [ ] OOC 模块 XDC 不在顶层综合脚本中加载
- [ ] 可能无匹配的约束添加 `-quiet` 选项
- [ ] 综合日志中 Critical Warning = 0（不含 Methodology 报告）

---

## LL-R-008: 缺失模块的隐蔽性与综合阻塞

**批次**: MI-046 重跑Vivado综合验证
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A4 独立FPGA专家

### 问题现象

综合报错 `ERROR: [Synth 8-439] module 'mac_core_10g' not found`，综合在 RTL Elaboration 阶段失败。

### 根因分析

`mac_10g_top.sv` 实例化了 `mac_core_10g` 模块（MAC 核心包装器），但该模块的源文件不存在于代码库中。可能是 Phase 5 重构时计划创建但未完成，或被意外删除。

### 解决方案

创建 `rtl/mac/mac_core_10g.sv` 模块，实例化 8 个 MAC 子模块（tx_engine, rx_engine, crc32_gen, crc32_chk, addr_filter, flow_ctrl, vlan_tag, stats_block）并按 TX/RX 数据通路互连。

### 经验教训

1. **模块实例化必须有对应源文件**：任何 `module_name u_inst (...)` 都应有对应的 `module module_name` 定义
2. **综合前的文件清单检查**：综合前应验证所有实例化的模块都有源文件
3. **缺失模块在仿真中可能不报错**：xsim 可能容忍未定义模块（作为黑盒），但综合会报错

### 可复用Checklist

- [ ] 综合前检查所有实例化的模块都有源文件
- [ ] `grep -r "module\s+\w+" rtl/ | sort` 对比实例化列表
- [ ] 综合日志中无 `Synth 8-439` (module not found) 错误

---

## LL-R-009: Critical Warning 计数的验证方法学与闭环确认

**批次**: MI-046 重跑Vivado综合验证
**日期**: 2026-08-12
**发现者**: A1 独立质量工程师 / A4 独立FPGA专家

### 问题现象

在确认 CRT-006 (Critical Warnings 超阈值) 是否闭环时，独立审计组发现不同的统计方法给出不同的结果，容易误判闭环状态：
- 用 `Select-String -Pattern "CRITICAL WARNING" -SimpleMatch` 统计日志，得到 4 条匹配
- 但实际综合报告中 `Synthesis finished with 0 errors, 0 critical warnings and 0 warnings`

### 根因分析

PowerShell `Select-String -SimpleMatch` 是**子串匹配**，会同时匹配真正的告警消息和汇总行中的文字描述：

```
真正告警:  CRITICAL WARNING: [Synth 8-2490] module ...   ← 实际为 0 条
汇总行:    Synthesis finished with 0 errors, 0 critical warnings ...  ← 文字包含 "critical warnings"
汇总行:    204 Infos, 34 Warnings, 0 Critical Warnings and 0 Errors   ← 文字包含 "Critical Warnings"
```

子串匹配把汇总行也算进去，导致**虚增计数**，可能让审计组误以为闭环未达成而要求返工。

### 解决方案

采用**多重交叉验证**确认 Critical Warning 真实数量：

1. **正则前缀匹配**：`^CRITICAL WARNING:` 仅匹配以该前缀开头的行（真正的告警消息）
2. **Vivado 汇总行核对**：搜索 `Synthesis finished with` 和 `encountered` 行，读取工具自报的数量
3. **两者一致**方可确认闭环

### 经验教训

1. **子串匹配 ≠ 告警计数**：`-SimpleMatch` 会匹配文字描述，必须用前缀锚定 `^CRITICAL WARNING:`
2. **工具自报值是权威**：Vivado 的 `Synthesis finished with X errors, Y critical warnings` 行是工具的官方统计，应以此为准
3. **闭环确认必须交叉验证**：单一统计方法可能导致误判，至少用两种独立方法核对
4. **独立审计的价值**：本例中独立审计组的怀疑揭示了统计方法的问题，避免了"伪未通过"的返工

### 可复用Checklist

- [ ] 统计 Critical Warning 使用 `^CRITICAL WARNING:` 前缀匹配（非子串匹配）
- [ ] 核对 Vivado 汇总行 `Synthesis finished with ... critical warnings`
- [ ] 两种方法结果一致方可确认闭环
- [ ] 闭环确认记录在整改跟踪表中，附验证日志路径

---

## LL-R-010: xvlog单文件编译的package依赖问题与替代方案

**批次**: MI-047-B Vivado xvlog Lint 检查
**日期**: 2026-08-12
**发现者**: 开发工程师

### 问题现象

MI-047-B Lint 检查脚本最初设计为 Layer 1 使用 `xvlog -sv` 单文件编译每个 RTL 文件做语法检查。但执行时卡在 `cdc_async_fifo.sv`：
- xvlog 单文件编译时无法解析 `mac_10g_pkg.sv` 中的 package 定义
- 即使先编译 package，后续单文件编译仍可能因 package 引用循环而 hang

### 根因分析

1. **xvlog 单文件模式不支持跨文件 package 引用**: `xvlog -sv file.sv` 独立编译每个文件，不共享 work library
2. **批量编译也有依赖顺序问题**: `xvlog -sv file1.sv file2.sv` 按顺序编译，但 cdc 目录的文件相互引用 package 时可能卡住
3. **xvlog 不是真正的 Lint 工具**: xvlog 是仿真编译器，对 package 依赖处理不如综合工具严格

### 解决方案

采用**三层 Lint 检查替代方案**：
1. Layer 1 (xvlog) 跳过，由 Layer 2 覆盖
2. Layer 2 (synth_design) 已包含完整的语法/语义检查，且更严格
3. Layer 3 (report_methodology) 提供方法论规则检查
4. MI-046 综合成功 (0 ERROR) 已间接证明 RTL 语法正确性

### 经验教训

1. **xvlog 不适合做独立 Lint 工具**: package 依赖处理限制使其无法有效做单文件语法检查
2. **synth_design 是更可靠的 Lint 替代**: Vivado 综合包含完整的语法/语义检查，且能发现更多问题
3. **Verilator/SpyGlass 是专业 Lint 工具**: Phase 2 应引入专业 Lint 工具替代 xvlog

### 可复用Checklist

- [ ] Lint 检查优先使用 synth_design 而非 xvlog 单文件编译
- [ ] 若使用 xvlog，必须批量编译且按 package → RTL 顺序
- [ ] Phase 2 引入 Verilator/SpyGlass 做独立 Lint 检查
- [ ] Lint 报告中说明工具限制和替代方案

---

## LL-R-011: XSim覆盖率license限制与文档描述矛盾的危害

**批次**: MI-047-C 覆盖率报告修订
**日期**: 2026-08-12
**发现者**: 独立质量工程师

### 问题现象

ISS-020 描述"XSim 支持 `-coverage` 选项但未使用"，而 coverage_report_phase5.md v1.0 描述"XSim 不支持 `-coverage all`"。两份文档描述矛盾，导致评审组无法判断覆盖率收集的真实状态。

### 根因分析

1. **ISS-020 描述过于乐观**: 假设 XSim 支持 `-coverage` 且 license 可用，但未验证 license 状态
2. **coverage_report v1.0 描述不够精确**: 笼统说"不支持"，未区分"理论上支持但 license 不可用"
3. **XSim 2020.2 覆盖率支持分层次**: 功能覆盖率 (covergroup) 在 WebPACK 可用；代码覆盖率 (行/分支/FSM) 需 Design Edition license

### 解决方案

1. **精确澄清 XSim 覆盖率能力**: 分层次说明支持情况 (功能覆盖率 vs 代码覆盖率) 和 license 要求
2. **制定覆盖率收集路线图**: 短期 (RTL 结构分析估测) → 中期 (获取 coverage license) → 长期 (引入 QuestaSim/VCS)
3. **修正 ISS-020 描述**: 明确"支持但 license 不可用"而非笼统的"支持但未使用"

### 经验教训

1. **工具能力描述必须精确**: "支持"和"可用"是不同的概念，必须区分 license 限制
2. **文档矛盾会阻塞评审**: 两份文档对同一工具能力的不同描述会让评审组无法判断
3. **覆盖率收集需要路线图**: 短期/中期/长期方案应明确，避免"当前不可用"变成永久缺口

### 可复用Checklist

- [ ] 工具能力描述区分"支持"和"license 可用"
- [ ] 覆盖率报告包含工具约束声明和 license 状态
- [ ] 制定覆盖率收集路线图 (短期/中期/长期)
- [ ] 文档间描述一致性检查 (覆盖率报告 vs Issue Log)

---

## LL-R-012: 残余风险评估闭环的量化标准与状态定义

**批次**: MI-049-D 残余风险评估闭环
**日期**: 2026-08-12
**发现者**: 项目经理 / 过程质量管理

### 问题现象

MAJ-008/MAJ-024 指出"残余风险评估缺失"。Risk_Management_Table.md V1.0 虽有"缓解后概率/影响/等级"列，但所有风险状态都是 Open，缺少正式的闭环声明。Review_Report_V2.md 声称 MAJ-008 已闭环，但 TR-2026-002 评审认为未闭环。

### 根因分析

1. **缺少正式的闭环声明**: 仅有"缓解后等级"列不构成闭环，必须有明确的闭环结论
2. **风险状态定义不清晰**: Open/Mitigated/Closed 的判定标准未量化
3. **验收标准达成度未记录**: 缓解措施是否已执行、验收标准是否已满足未逐条核对

### 解决方案

1. **定义风险状态**: Closed (验收标准已满足) / Mitigated (部分满足,监控中) / Open (未满足)
2. **逐条评估验收标准达成度**: 核对缓解措施落地情况，量化达成度
3. **增加闭环声明章节**: 在风险表末尾增加残余风险评估闭环声明，含统计摘要和结论

### 经验教训

1. **残余风险评估需要量化标准**: 不能仅凭"缓解后等级"判断，必须有验收标准达成度
2. **闭环声明必须正式**: 在文档中增加专门的闭环声明章节，含统计和结论
3. **状态定义要清晰**: Closed/Mitigated/Open 的判定标准必须文档化

### 可复用Checklist

- [ ] 风险表包含"缓解后概率/影响/等级"列
- [ ] 每条风险有"验收标准达成度"评估
- [ ] 风险状态明确定义 (Closed/Mitigated/Open)
- [ ] 增加残余风险评估闭环声明章节
- [ ] 闭环声明含统计摘要和结论

---

## LL-R-013: 验收准则量化门禁与标准合规矩阵的价值

**批次**: MI-049-E PRD 验收准则 + IEEE 802.3 Clause 49 合规矩阵
**日期**: 2026-08-12
**发现者**: 产品经理 / 独立FPGA专家

### 问题现象

MAJ-027 指出"验收准则明确性不足"，MIN-009 指出"IEEE 802.3 Clause 49 合规性确认缺失"。PRD 第 11 章虽有验收标准，但缺少量化门禁值、验收阶段划分和标准合规对照。

### 根因分析

1. **验收准则缺少量化门禁**: 如"10万次收发正确率 100%"未明确帧长分布、间隔模式
2. **缺少验收阶段划分**: Phase 1 仿真验收 vs Phase 2 硬件验收未区分
3. **缺少标准合规矩阵**: IEEE 802.3 Clause 49 的 23 项子条款未逐条对照实现状态

### 解决方案

1. **增加量化门禁值汇总表**: 功能/性能/时序/资源/质量/可靠性/可测试性 7 类门禁
2. **划分验收阶段**: Phase 1 仿真 / Phase 2 硬件 / Phase 3 认证
3. **建立 IEEE 802.3 Clause 49 合规矩阵**: 23 项子条款逐条对照实现状态和验证证据

### 经验教训

1. **验收准则必须量化**: 每个门禁项有明确的量化指标和判定标准
2. **验收阶段划分降低风险**: 区分仿真/硬件/认证阶段，避免一次性验收失败
3. **标准合规矩阵是评审关键证据**: 逐条对照标准子条款，证明实现完整性

### 可复用Checklist

- [ ] 验收准则含量化门禁值 (功能/性能/时序/资源/质量)
- [ ] 验收阶段划分明确 (仿真/硬件/认证)
- [ ] 标准合规矩阵逐条对照 (如 IEEE 802.3 Clause 49)
- [ ] 每条门禁标注当前状态和验证证据
- [ ] 验收准则与需求追溯矩阵 (RTM) 关联

---

## LL-R-014: FPGA IP 核安全启动的 RTL 级与器件级分层设计

**批次**: MI-048-A 安全启动/防篡改/故障注入防护
**日期**: 2026-08-12
**发现者**: 安全专家 + 开发工程师

### 问题现象

CRT-010 指出"无安全启动/防篡改/故障注入防护设计"。Zynq UltraScale+ 具备 Secure Boot、AES/SHA、PUF、Tamper Monitor 等安全特性, 但设计中未启用任何一项。需要在 FPGA IP 核中补充安全设计。

### 根因分析

1. **安全设计职责不清**: 安全启动 (Secure Boot) 是器件级特性 (Vivado 工具配置 + eFUSE), 防篡改 (Tamper Monitor) 也是器件级特性, 但 IP 核 RTL 设计未预留接口
2. **RTL 级与器件级安全设计未分层**: 未明确哪些安全特性由 RTL 实现, 哪些由器件级配置实现
3. **Failsafe 通路未纳入安全故障**: MI-043 虽然连接了 Failsafe 输出, 但未将篡改/Glitch 告警纳入

### 解决方案

采用**RTL 级与器件级分层设计**:
1. **RTL 级**: sec_boot_protect.sv 实现安全启动状态机、篡改检测锁存、Glitch 检测锁存, 预留 cfg_done_i / sec_boot_ok_i / tamper_detect_i / vccint_alarm_i / vccaux_alarm_i 接口
2. **器件级**: Vivado 工具配置 Bitstream AES-256 加密、RSA-2048 签名引导、Tamper Monitor 使能 (Phase 2 硬件验证范围)
3. **Failsafe 通路**: sec_fault_o 纳入 failsafe_o, 篡改/Glitch 告警传播到板级

### 经验教训

1. **FPGA 安全设计必须分层**: RTL 级 (状态机/接口/告警) + 器件级 (Bitstream 加密/Tamper Monitor/eFUSE) 缺一不可
2. **RTL 设计应预留安全接口**: 即使器件级配置在 Phase 2, RTL 应预留全部接口, 避免后期修改
3. **安全故障必须接入 Failsafe**: 篡改/Glitch 告警必须传播到板级响应通路, 否则安全检测无效

### 可复用Checklist

- [ ] RTL 设计预留 cfg_done / sec_boot_ok / tamper_detect / vccint_alarm / vccaux_alarm 接口
- [ ] 安全启动状态机实现 BOOT_LOCK→BOOT_WAIT→BOOT_OK 序列
- [ ] 篡改/Glitch 告警为锁存型, 需复位清除
- [ ] TAMPER_LOCK 状态不可恢复, 需复位
- [ ] sec_fault 纳入 failsafe_o 通路
- [ ] Phase 2 配置 Vivado Bitstream 加密 + 签名引导 + Tamper Monitor

---

## LL-R-015: AXI-Lite 访问控制的解锁码机制与 SLVERR 响应

**批次**: MI-048-B AXI-Lite 访问权限控制
**日期**: 2026-08-12
**发现者**: 开发工程师

### 问题现象

MAJ-017 指出"AXI-Lite 接口无访问权限控制", s_axi 通路可任意读写全部 CSR (含安全配置寄存器), 无特权级/角色/白名单校验。

### 根因分析

1. **AXI-Lite 协议本身无访问控制**: AXI-Lite 是简单总线协议, 不包含特权级/角色/访问控制机制
2. **CSR 地址空间未分区**: 安全关键寄存器 (PCS/PMA 配置) 与普通寄存器 (统计/中断) 在同一地址空间, 无访问控制边界
3. **写响应始终返回 OKAY**: 即使写操作被拒绝, 也会返回 OKAY, 软件无法感知拒绝

### 解决方案

1. **安全关键地址范围检测**: PCS (0x000-0x0FF) + PMA (0x100-0x1FF) 标记为安全关键
2. **boot_locked 写保护**: 启动锁定期间, 安全关键地址写操作被拒绝
3. **解锁码机制**: 向 0xFF0 地址写入 0x5EC4_A001 可临时解锁
4. **SLVERR 响应**: 写操作被拒绝时返回 SLVERR (2'b10), 软件可感知拒绝
5. **访问审计**: 记录最近一次被拒访问的地址

### 经验教训

1. **AXI-Lite 访问控制需在 RTL 层实现**: 协议本身不提供, 需在接口模块中添加
2. **拒绝响应必须返回 SLVERR**: 返回 OKAY 会让软件误以为写入成功, 是安全漏洞
3. **解锁码机制平衡安全与可用性**: 完全锁定会导致无法配置, 解锁码允许授权后配置
4. **访问审计是安全合规要求**: GJB 5435 要求记录安全关键寄存器的访问

### 可复用Checklist

- [ ] 安全关键地址范围明确划分 (PCS/PMA 配置)
- [ ] boot_locked 时写操作被拒绝, 返回 SLVERR
- [ ] 解锁码机制 (特定地址 + 魔术值)
- [ ] 访问审计寄存器记录被拒访问
- [ ] 解锁码不影响安全启动/篡改检测 (仅控制运行时配置)

---

## LL-R-016: 信息流安全分析的系统化方法与非法流检测

**批次**: MI-048-D 信息流安全分析
**日期**: 2026-08-12
**发现者**: 安全专家

### 问题现象

MAJ-019 指出"无信息流安全分析", 未对 TX/RX 数据通路、管理通路、调试通路之间的信息流向进行安全分析, 无法证明不存在非法信息流。

### 根因分析

1. **信息流安全分析缺失**: 设计阶段未进行信息流分析, 无法证明无非法信息流
2. **跨通路风险未评估**: RX→TX 旁路、调试通路旁路安全检查等跨通路风险未分析
3. **控制措施未文档化**: 即使有控制措施 (如 CRC 校验、Addr Filter), 也未在信息流矩阵中记录

### 解决方案

采用**系统化信息流安全分析方法**:
1. **通路识别**: 梳理 7 类通路 (TX 数据/RX 数据/管理/PHY 管理/安全/调试/统计) 的所有信息流
2. **安全属性标注**: 每条信息流标注源/宿/数据类型/安全风险/控制措施
3. **非法流检测**: 检查 6 类跨通路风险 (RX→TX 旁路、调试旁路、RX 注入影响 TX、MDIO 反向控制、统计泄露配置、安全通路被篡改)
4. **控制措施验证**: 验证每条信息流的控制措施是否已落地

### 经验教训

1. **信息流安全分析是安全合规基础**: GJB 5435 要求证明无非法信息流, 系统化分析是唯一方法
2. **跨通路检查是关键**: 单通路分析不够, 必须检查跨通路风险 (如 RX→TX 旁路)
3. **控制措施必须文档化**: 即使有控制措施, 也需在信息流矩阵中记录, 否则无法证明合规
4. **无独立调试通路是优势**: 本设计无独立调试通路, 减少了旁路安全检查的风险

### 可复用Checklist

- [ ] 识别所有信息流通路 (数据/管理/PHY/安全/调试/统计)
- [ ] 每条信息流标注源/宿/数据类型/安全风险/控制措施
- [ ] 检查跨通路风险 (RX→TX 旁路、调试旁路、反向控制)
- [ ] 验证控制措施已落地 (RTL 对应关系)
- [ ] 残余风险评估 (低/极低等级可接受)

---

## LL-R-017: TB 驱动信号应在 negedge 驱动以避免 posedge 竞争冒险

**批次**: MI-047-D 边界用例 TB
**日期**: 2026-08-12
**发现者**: 测试工程师

### 问题现象

边界用例 TB 初版使用 `@(posedge clk)` 驱动 XGMII 输入信号, 导致 RX engine 的 always_ff 在同一 posedge 采样到的是**下一拍**的数据而非当前拍数据。表现为:
- 64 字节帧的 byte_cnt 只有 56 (丢失第一个 data beat)
- 所有帧被错误分类为 runt (byte_cnt - 4 = 52 < 64)
- rx_runt_cnt = 5 (全部帧), rx_good_cnt = 0

### 根因分析

Verilog 仿真中, initial 块的 `@(posedge clk)` 和 always_ff 的 `@(posedge clk)` 在同一时钟沿触发, 执行顺序由仿真器调度决定。若 initial 块先恢复执行:
1. `@(posedge clk)` 返回 → 立即调用下一个 xb() → 设置新输入
2. always_ff 随后执行 → 采样到的是**新输入**而非**旧输入**

这是经典的 Verilog 竞争冒险 (race condition)。

### 解决方案

将 TB 驱动信号改为在 **negedge** 驱动:
```systemverilog
task xb(input [63:0] d, input [7:0] c);
begin
    @(negedge clk);  // 在下降沿驱动, 避免与上升沿竞争
    xgmii_rxd_i = d; xgmii_rxc_i = c; xgmii_rx_valid_i = 1;
end
endtask
```

修改后: 7/7 测试全部 PASS, byte_cnt 正确 (64 字节帧 → byte_cnt=72, byte_cnt-4=68 >= 64 → good)。

### 经验教训

1. **TB 驱动时序是仿真正确性的基础**: posedge 驱动 + posedge 采样 = 竞争冒险
2. **negedge 驱动是标准实践**: 在下降沿驱动信号, 上升沿采样, 时序无歧义
3. **现有 TB 可能隐藏问题**: tb_rx_engine_10g.sv 使用相同模式但未检查 byte_cnt, 问题被掩盖
4. **计数器验证暴露了时序问题**: 只有验证精确计数值才能发现丢失的 data beat

### 可复用Checklist

- [ ] TB 驱动信号使用 `@(negedge clk)` 而非 `@(posedge clk)`
- [ ] 复位信号在 negedge 驱动
- [ ] 验证 byte_cnt / frame_cnt 等精确计数值
- [ ] 检查 SVA 断言失败是否由 TB 时序问题导致

---

## LL-R-018: RX engine pre_data 捕获为死代码

**批次**: MI-047-D 边界用例 TB
**日期**: 2026-08-12
**发现者**: 测试工程师

### 问题现象

RX engine 的 `pre_data` 捕获逻辑设计用于在 ST_PREAMBLE 状态预存第一个 data beat, 但实际代码中该捕获逻辑位于 **stabilized block** (稳定态块), 而 ST_PREAMBLE 在收到 data beat (rxc=0x00) 时立即跳转到 ST_DATA, 稳定态块**永远不执行**, 导致 pre_data 为死代码。

### 根因分析

代码结构:
```
if (next_state != state) begin
    // 转移块 — 进入新状态的首拍
    ST_PREAMBLE: begin ... end  // 不含 pre_data 捕获
end else begin
    // 稳定态块 — 状态保持
    ST_PREAMBLE: begin
        if (rxc == 0x00) pre_data <= ...;  // 死代码!
    end
end
```

ST_PREAMBLE 的次态逻辑: `if (rxc == 0x00) next_state = ST_DATA`。
当 rxc=0x00 时, next_state=ST_DATA ≠ state=ST_PREAMBLE → 转移块执行, 稳定态块跳过。
当 rxc≠0x00 时, next_state=ST_PREAMBLE = state → 稳定态块执行, 但 rxc≠0x00 → pre_data 不捕获。

**结论**: pre_data 捕获条件 (rxc=0x00) 与稳定态条件 (next_state=state, 即 rxc≠0x00) 互斥, pre_data 永远不会被捕获。

### 解决方案

**当前缓解**: TB 发送 2 个 preamble 周期 + negedge 驱动, 确保 ST_DATA 转移块的 direct path 正确捕获第一个 data beat。

**长期修复建议** (Phase 2): 将 pre_data 捕获逻辑移到转移块或次态逻辑中:
```systemverilog
// 方案: 在 ST_DATA 转移块中直接使用 xgmii_rxd_i (已实现, 即 direct path)
// pre_data 机制可移除, direct path 已覆盖所有场景
```

### 经验教训

1. **稳定态块中的条件需与状态保持条件一致**: 否则为死代码
2. **pre_data 机制设计意图与实现不匹配**: 设计意图是"预存", 但实现位置错误
3. **direct path 足以覆盖所有场景**: 当 TB 时序正确时, direct path 在转移块中正确捕获输入
4. **代码审查应检查稳定态块条件的可达性**: 避免死代码

### 可复用Checklist

- [ ] 检查稳定态块中的条件是否与状态保持条件互斥
- [ ] 验证 pre_data/pre_valid 是否真的被设置 (添加 $display 或断言)
- [ ] 评估 direct path 是否可完全替代 pre_data 机制
- [ ] 代码审查时标注转移块 vs 稳定态块的执行条件

---

## LL-R-028: BRAM FIFO → 顶层端口长组合路径需寄存器化切断

**批次**: MI-051-D 性能优化验证
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A4 性能分析专家

### 问题现象

impl stage 关键路径 WNS=-1.802ns:
```
Source:      u_rx_cdc/mem_reg_bram_27/CLKBWRCLK  (BRAM FIFO 输出寄存器)
Destination: m_axis_rx_tdata[22]                  (顶层输出端口)
Data Path Delay: 6.794ns (logic 3.353ns + route 3.441ns)
```
BRAM FIFO 输出经 axis_if_rx 组合解包后直连顶层端口, 形成长组合路径, 时序违例。

### 根因分析

1. axis_if_rx.sv 原实现使用纯组合逻辑解包: `assign m_axis_tdata = fifo_rd_data[71:8]`
2. BRAM FIFO (u_rx_cdc) 输出寄存器到顶层端口无中间寄存器, 路径延迟积累
3. logic 3.353ns 异常偏高 (纯 wire 连接应 <1ns), 因 64-bit 位宽解包 + 顶层端口布线资源紧张

### 解决方案

在 axis_if_rx.sv 加 1 级输出寄存器 (FWFT 预取模式):
```systemverilog
logic [DATA_WIDTH-1:0] data_r;
logic                  valid_r;
wire pop_fifo = !fifo_empty && (!valid_r || (valid_r && m_axis_tready));
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) valid_r <= 1'b0;
    else if (pop_fifo) begin
        valid_r <= 1'b1;
        data_r  <= fifo_rd_data[DATA_WIDTH + KEEP_WIDTH - 1 : KEEP_WIDTH];
    end
    else if (valid_r && m_axis_tready) valid_r <= 1'b0;
end
assign m_axis_tdata = data_r;
```
优化后路径切分为 BRAM→reg (单周期) + reg→port (短路径), Slack=3.096ns MET。

### 经验教训

1. **BRAM FIFO → 顶层端口不应直连**: 必须在接口模块加输出寄存器
2. **FWFT 预取保持握手兼容**: pop_fifo 条件 = !empty && (!valid || (valid && ready))
3. **TB 需同步更新**: 寄存器化后数据延迟 1 拍, 原 cocotb TC 需适配
4. **SVA 断言需调整**: valid-ready 握手断言加入 !fifo_empty 前置条件

### 可复用Checklist

- [ ] 检查所有 FIFO → 端口路径是否有中间寄存器
- [ ] 寄存器化后验证 FWFT 预取逻辑正确性
- [ ] 同步更新 TB 与 SVA 断言

---

## LL-R-029: set_max_delay -from [get_clocks] 不覆盖 clock-as-data 路径

**批次**: MI-051-D 性能优化验证
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A1 独立质量工程师

### 问题现象

综合 stage WNS=-0.425ns 违例路径:
```
Source:      pcs_clk (clock source, 作为数据被采样)
Destination: u_clk_monitor/pcs_d1_reg/D (s_axi_aclk 域)
Requirement: 0.013ns (单周期, set_max_delay 5.0ns 未生效)
```
mac_10g.xdc 已有 `set_max_delay -datapath_only -from [get_clocks pcs_clk] -to [get_clocks s_axi_aclk] 5.000`, 但该路径仍按单周期时序分析。

### 根因分析

1. clock_monitor 模块采样 pcs_clk/xgmii_clk 作为数据 (clock-as-data CDC)
2. `set_max_delay -from [get_clocks X]` 期望源是 clock 域的寄存器 (FDCE)
3. clock-as-data 路径的源是 clock port 本身 (IBUF), 不属于 "from clock X 域" 的路径
4. Vivado 综合阶段 set_max_delay 对此类路径不生效, 仍按默认单周期分析

### 解决方案

显式 false_path 切断 clock port → 同步链第一级寄存器:
```xdc
set_false_path -quiet -from [get_ports pcs_clk]   -to [get_cells -hier -filter {NAME =~ *u_clk_monitor/pcs_d1_reg*}]
set_false_path -quiet -from [get_ports xgmii_clk] -to [get_cells -hier -filter {NAME =~ *u_clk_monitor/xgmii_d1_reg*}]
```
依赖 ASYNC_REG + 2FF 同步链保证可靠性 (cdc_timing.xdc 第3d节)。
优化后综合 WNS 从 -0.425ns 改善到 1.088ns。

### 经验教训

1. **set_max_delay -from [get_clocks] 不覆盖 clock port 本身**: clock-as-data CDC 需单独处理
2. **ASYNC_REG 属性不消除时序违例**: 只标识 CDC 同步链, 时序分析仍会检查
3. **clock-as-data CDC 用 set_false_path -from [get_ports]**: 显式切断 clock port → 同步链路径
4. **-to [get_cells] 限定目标**: 避免影响 clock 域内其他路径

### 可复用Checklist

- [ ] 检查 clock_monitor/freq_meter 等模块是否有 clock-as-data 采样
- [ ] 对 clock-as-data 路径用 -from [get_ports] + -to [get_cells 同步链] 显式 false_path
- [ ] 验证 set_max_delay 是否覆盖所有 CDC 路径 (report_cdc -verbose)

---

## LL-R-030: 端口宽度不匹配 Vivado 静默截断

**批次**: MI-051-D 性能优化验证
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A1 独立质量工程师

### 问题现象

综合日志警告:
```
WARNING: [Synth 8-689] width (1) of port connection 'clk_lost_o' does not match
port width (3) of module 'clock_monitor' [mac_10g_top.sv:688]
```
clock_monitor.clk_lost_o 是 [2:0] (xgmii/pcs/axi), 顶层 clk_lost_o 是 1 位, Vivado 静默截断高位 [2:1]。

### 根因分析

1. clock_monitor.sv 定义 `output logic [2:0] clk_lost_o` (3位状态)
2. mac_10g_top.sv 顶层端口 `output logic clk_lost_o` (1位汇总)
3. 实例化 `.clk_lost_o (clk_lost_o)` 直连, Vivado 截断为 clk_lost_status[0] (仅 xgmii 丢失)
4. pcs 时钟丢失 (clk_lost_status[1]) 不触发 failsafe_o, 安全功能缺失

### 解决方案

显式声明内部线 + assign 汇总:
```systemverilog
logic [2:0] clk_lost_status;  // clock_monitor 3位状态
.clk_lost_o  (clk_lost_status),
assign clk_lost_o = |clk_lost_status;  // 任一时钟丢失即拉高
```

### 经验教训

1. **Synth 8-689 警告必须逐条分析**: 宽度不匹配会导致功能缺失
2. **多状态汇总用 | 操作符**: `assign summary = |multi_bit_status`
3. **接口宽度应保持一致或显式汇总**: 避免隐式截断
4. **failsafe 逻辑需覆盖所有时钟丢失**: pcs/xgmii 丢失都应触发

### 可复用Checklist

- [ ] 综合日志中 Synth 8-689 警告逐条核对端口宽度
- [ ] 多位状态信号汇总到 1 位端口用 | 操作符
- [ ] failsafe 逻辑验证覆盖所有时钟域丢失场景

---

## LL-R-031: bitstream 生成需 NSTD-1/UCIO-1 DRC 降级

**批次**: MI-051-D 性能优化验证
**日期**: 2026-08-12
**发现者**: D2 FPGA开发工程师 / A1 独立质量工程师

### 问题现象

bitstream 生成失败:
```
ERROR: [DRC NSTD-1] Unspecified I/O Standard: 152 out of 152 logical ports use IOSTANDARD 'DEFAULT'
ERROR: [DRC UCIO-1] Unconstrained Logical Port: 152 out of 152 logical ports have no LOC constraint
write_bitstream failed
```

### 根因分析

1. GJB 项目 PCB 设计未完成, 引脚分配 (LOC) 和 IOSTANDARD 未定义
2. Vivado write_bitstream 默认执行 DRC 检查, NSTD-1/UCIO-1 为 ERROR 级别
3. 152 个端口无引脚约束, DRC 失败导致 bitstream 无法生成

### 解决方案

流程验证阶段降级 DRC 检查:
```tcl
set_property SEVERITY {Warning} [get_drc_checks NSTD-1]
set_property SEVERITY {Warning} [get_drc_checks UCIO-1]
write_bitstream -force $bit_file
```
生成流程验证用 bitstream (28.7MB), PCB 引脚分配后需恢复 DRC 检查。

### 经验教训

1. **PCB 引脚分配未定时 bitstream 需 DRC 降级**: NSTD-1/UCIO-1 设为 Warning
2. **流程验证 bitstream 不可用于硬件**: 缺少引脚约束, 仅验证综合实现流程
3. **PCB 设计完成后需恢复 DRC**: 添加 LOC + IOSTANDARD 约束, 恢复 ERROR 级别
4. **GJB 438C 允许流程验证 bitstream**: 文档需注明 "流程验证用, 非交付件"

### 可复用Checklist

- [ ] PCB 引脚分配前: set_property SEVERITY {Warning} 降级 NSTD-1/UCIO-1
- [ ] PCB 引脚分配后: 添加 LOC + IOSTANDARD, 恢复 DRC ERROR 级别
- [ ] bitstream 文档注明 "流程验证用 / 交付件"

---

---

## LL-R-032: GTYE4_CHANNEL primitive 端口/参数名必须以 unisim_comp.v 实际定义为准

**批次**: MI-052-A GTYE4 行为模型替换
**日期**: 2026-08-12
**发现者**: D1 FPGA高级架构师 / A4 独立FPGA专家

### 问题现象

初版 `pma_gtye4_real.sv` 基于记忆和部分文档推测编写 GTYE4_CHANNEL 例化代码, 综合时报大量端口/参数不存在错误:
- 端口 `TXP`/`TXN`/`RXP`/`RXN` 不存在 → 实际为 `GTYTXP`/`GTYTXN`/`GTYRXP`/`GTYRXN`
- 端口 `TXRESET`/`RXRESET` 不存在 → 实际为 `GTTXRESET`/`GTRXRESET`
- 参数 `TX8B10BEN` 不存在 → 实际是**端口** (input), 非 parameter
- 端口 `TXCHARISK`/`RXCHARISK`/`RXDISPERR`/`RXNOTINTABLE` 不存在 (RAW 模式下无此端口, 改用 TXCTRL0~2/RXCTRL0~3)
- 端口 `SCAN*`/`TSTOUT`/`PCSRSVDINOUT`/`PMARSVDIN` 不存在

### 根因分析

1. **GTYE4_CHANNEL primitive 端口集庞大且版本相关**: UltraScale+ GTYE4 有 200+ 端口, 不同 Vivado 版本/unisim 定义有差异
2. **凭记忆/文档推测不可靠**: Xilinx PG182/UG578 文档描述与 unisim_comp.v 实际定义存在差异 (文档可能滞后或描述抽象)
3. **8B/10B 相关信号在 RAW 模式下不存在**: GTYE4_CHANNEL 的 8B/10B 编解码器端口 (TXCHARISK 等) 在 RAW 模式下不可用, 需用 TXCTRL0~2 通用控制端口替代

### 解决方案

**以 Vivado 安装目录下的 unisim_comp.v / unisims/GTYE4_CHANNEL.v 为唯一权威**:
```
<Vivado_Install>/data/verilog/src/unisim_comp.v       # 端口声明
<Vivado_Install>/data/secureip/gtye4_channel/GTYE4_CHANNEL.v  # 仿真模型
```

关键修正:
- 串行端口: `GTYTXP`/`GTYTXN`/`GTYRXP`/`GTYRXN` (非 TXP/TXN/RXP/RXN)
- 复位端口: `GTTXRESET`/`GTRXRESET` (非 TXRESET/RXRESET)
- `TX8B10BEN`/`RX8B10BEN` 是端口 (input), 不是参数; 0 = 旁路 8B/10B
- RAW 模式下 `TXCHARISK`/`RXCHARISK`/`RXDISPERR`/`RXNOTINTABLE` 不存在, 输出固定 0
- 保留端口仅 `GTRSVD`/`PCSRSVDIN`/`TSTIN` 存在

### 经验教训

1. **Primitive 例化必须查阅 unisim_comp.v**: 不可凭记忆或文档推测, Vivado 安装目录下的 unisim 定义是唯一权威
2. **RAW 模式下 8B/10B 端口不可用**: 64B/66B 由 PCS 层自研时, GTYE4 内部 8B/10B 编解码器应旁路, 相关端口不存在
3. **端口命名有 GT 前缀**: GTYE4 串行/复位端口统一以 `GT` 前缀命名 (GTYTXP, GTTXRESET), 与 GTHE4/GTHE3 等区分
4. **错误信息可定位缺失端口**: Vivado 综合错误会精确指出哪个端口/参数不存在, 逐条修正即可

### 可复用Checklist

- [ ] GTYE4_CHANNEL 例化前查阅 unisim_comp.v 确认端口/参数名
- [ ] 串行端口使用 GTYTXP/GTYTXN/GTYRXP/GTYRXN
- [ ] 复位端口使用 GTTXRESET/GTRXRESET
- [ ] TX8B10BEN/RX8B10BEN 作为端口 (input) 而非参数
- [ ] RAW 模式下 8B/10B 相关输出固定 0 (无对应 GTYE4 端口)
- [ ] 综合错误逐条核对, 不存在的端口从例化中移除

---

## LL-R-033: GTYE4_COMMON QPLL0 使能使用 AEN_QPLL0_FBDIV

**批次**: MI-052-B GTYE4_COMMON (QPLL0) 封装
**日期**: 2026-08-12
**发现者**: D1 FPGA高级架构师 / A4 独立FPGA专家

### 问题现象

`pma_qpll_wrapper.sv` 初版使用 `QPLL0_ENABLE` 参数使能 QPLL0, 综合报错:
```
ERROR: [Synth 8-5213] parameter 'QPLL0_ENABLE' not found on module 'GTYE4_COMMON'
```

### 根因分析

1. **GTYE4_COMMON 无 QPLL0_ENABLE 参数**: 与 GTYE3_COMMON 不同, GTYE4_COMMON 使用 `AEN_QPLL0_FBDIV` (Auto Enable QPLL0 Feedback Divider) 代替使能功能
2. **FBDIV 需参数+端口双配置**: `QPLL0_FBDIV` 是参数 (综合时确定), `QPLL0FBDIV` 是端口 (运行时可 DRP 修改), 两者需一致
3. **QPLL0_REFCLK_DIV 重复定义**: 初版同时在参数列表和端口列表中配置, 导致综合警告

### 解决方案

1. **使能 QPLL0**: 使用 `.AEN_QPLL0_FBDIV(1'b1)` 替代 `QPLL0_ENABLE`
2. **FBDIV 双配置一致**: 参数 `.QPLL0_FBDIV(66)` + 端口 `.QPLL0FBDIV(8'd66)` 保持一致
3. **移除重复参数**: `QPLL0_REFCLK_DIV` 仅在参数列表中定义一次

QPLL0 关键配置 (10.3125 Gbps, refclk 322.265625 MHz):
```systemverilog
.QPLL0_FBDIV         (66),          // 反馈分频: 322.265625M × 66 / 2 = 10.6266G
.QPLL0_REFCLK_DIV    (1),           // 参考时钟不分频
.QPLL0_LOCK_CFG      (16'h01E8),    // 锁定检测配置
.QPLL0_CP            (10'b0000011111),  // Charge Pump
.QPLL0_LPF           (10'b1011111111),  // Loop Filter
.AEN_QPLL0_FBDIV     (1'b1),        // 使能 QPLL0 (非 QPLL0_ENABLE)
```

### 经验教训

1. **GTYE4 与 GTHE3/GTHE4 参数有差异**: GTYE4_COMMON 使用 `AEN_QPLL0_FBDIV` 使能, 不可照搬 GTHE3 的 `QPLL0_ENABLE`
2. **FBDIV 参数+端口需一致**: `QPLL0_FBDIV` (参数) 和 `QPLL0FBDIV` (端口) 必须配置相同值
3. **QPLL0 配置需参考 UG580 推荐值**: 10G BASE-R 的 CP/LPF/CFG 值有推荐配置, 不可随意修改
4. **参数重复定义会产生警告**: 同一参数在参数列表中只能出现一次

### 可复用Checklist

- [ ] GTYE4_COMMON 使能用 `AEN_QPLL0_FBDIV` (非 QPLL0_ENABLE)
- [ ] `QPLL0_FBDIV` 参数与 `QPLL0FBDIV` 端口值一致
- [ ] `QPLL0_REFCLK_DIV` 仅定义一次 (参数列表)
- [ ] QPLL0 CP/LPF/CFG 使用 UG580 推荐值
- [ ] QPLL1 配置为复位+PD (未使用)

---

## LL-R-034: gt_refclk_p 仅允许接 IBUFDS_GTE4

**批次**: MI-052-G 综合验证与时钟架构修复
**日期**: 2026-08-12
**发现者**: D1 FPGA高级架构师 / A4 独立FPGA专家

### 问题现象

综合报错:
```
ERROR: [DRC NSTD-1] ... gt_refclk_p connected to multiple drivers
CRITICAL WARNING: gt_refclk_p is connected to IBUFDS_GTE4 and FDC (u_rst_gt_ref)
```

`mac_10g_top.sv` 中 `gt_refclk_p` 同时连接了:
1. `pma_gtys_wrapper` 的 `gt_refclk_p_i` (内部经 IBUFDS_GTE4 缓冲)
2. `u_rst_gt_ref` (reset_sync 实例) 的 `clk` 端口 (FDC 寄存器)

### 根因分析

1. **gt_refclk_p 是 GT 参考时钟差分输入**: 在 UltraScale+ 中, GT 参考时钟引脚**只能**连接 IBUFDS_GTE4 输入缓冲, 不可直接接 FDC/FDCE 等通用寄存器
2. **u_rst_gt_ref 设计意图错误**: 试图用 gt_refclk_p 直接驱动 reset_sync 做 GT 参考时钟域复位同步, 但 GT 参考时钟不经 BUFG 不可直接驱动 FPGA 通用逻辑
3. **IBUFDS_GTE4 输出未共享**: pma_qpll_wrapper 内部例化了 IBUFDS_GTE4, 但输出未引出, 导致顶层试图再次直接使用 gt_refclk_p

### 解决方案

1. **移除 u_rst_gt_ref 模块**: gt_ref_rst_n 信号未使用 (GTY 复位由 pma_reset_controller 通过 GTTXRESET/GTRXRESET 处理, 不需要参考时钟域复位同步)
2. **IBUFDS_GTE4 输出共享**: pma_qpll_wrapper 新增 `gtrefclk_o` 输出, 将 IBUFDS_GTE4 的单端输出引出, 供 pma_gtye4_real 的 GTREFCLK0 使用
3. **单一 IBUFDS_GTE4 实例**: 整个设计中 gt_refclk_p/n 仅连接一个 IBUFDS_GTE4 (在 pma_qpll_wrapper 中), 输出共享给 QPLL0 和 GTYE4_CHANNEL

```systemverilog
// pma_qpll_wrapper.sv
IBUFDS_GTE4 ibufds_gtrefclk (
    .O      (gtrefclk_int),   // 单端输出
    .I      (GTREFCLKP),
    .IB     (GTREFCLKN)
);
assign gtrefclk_o = gtrefclk_int;   // 共享给 pma_gtye4_real
```

### 经验教训

1. **GT 参考时钟引脚只能接 IBUFDS_GTE4**: 不可直接接通用逻辑 (FDC/FDCE/LUT 等)
2. **IBUFDS_GTE4 输出可共享**: 同一 IBUFDS_GTE4 输出可供 QPLL0 和多个 GTYE4_CHANNEL 共享使用
3. **GT 复位不需要参考时钟域同步**: GTYE4 复位通过 GTTXRESET/GTRXRESET 端口处理, 内部有自己的复位控制器, 不需要外部参考时钟域复位同步
4. **DRC 检查是时钟架构合规的关键**: Vivado DRC 会检测非法时钟引脚连接, 必须逐条修正

### 可复用Checklist

- [ ] GT 参考时钟引脚 (gt_refclk_p/n) 仅连接 IBUFDS_GTE4
- [ ] IBUFDS_GTE4 仅例化一次, 输出通过 wire 共享
- [ ] GT 复位通过 GTTXRESET/GTRXRESET 处理, 不需要参考时钟域 reset_sync
- [ ] DRC 检查无 "clock pin connected to non-clock buffer" 错误
- [ ] 移除不存在的 reset_sync 实例对应的 XDC ASYNC_REG 约束

---

## LL-R-035: 行为模型与真实 primitive 通过 BEHAVIORAL 宏切换

**批次**: MI-052-C pma_gtys_wrapper 封装层重构
**日期**: 2026-08-12
**发现者**: D1 FPGA高级架构师 / D3 FPGA测试工程师

### 问题现象

MI-052 需要将行为模型替换为真实 GTYE4 primitive, 但:
1. **仿真需要行为模型**: GTYE4_CHANNEL secureip 模型仿真速度慢且需要 license, 仿真应使用简化的 LFSR 行为模型
2. **综合需要真实 primitive**: 综合时必须例化 GTYE4_CHANNEL/GTYE4_COMMON 硬核
3. **接口需保持兼容**: pcs_pma_wrapper 已连接 pma_gtys_wrapper, 接口不可大幅变更

### 根因分析

1. **仿真与综合的 primitive 需求矛盾**: 仿真用行为模型 (快速, 无需 secureip), 综合用真实 primitive (映射硬核)
2. **直接替换会破坏仿真流程**: 若直接将 pma_gtys_behavioral 替换为 pma_gtye4_real, 所有 TB 需重新适配 secureip 模型
3. **接口扩展需求**: 真实 primitive 需要 GTY serial 端口、QPLL 接口等行为模型没有的端口

### 解决方案

采用 **BEHAVIORAL 宏切换设计模式**:

```systemverilog
module pma_gtys_wrapper (
    // 简化接口 (兼容现有 pcs_pma_wrapper)
    input  logic clk, rst_n, tx_reset_i, ...
    // 扩展接口 (MI-052-C 新增, 综合时使用)
    input  logic gt_refclk_p_i, gt_refclk_n_i, ...
    output logic gty_txp_o, gty_txn_o, ...
);

`ifdef BEHAVIORAL
    // 仿真模式: 使用 pma_gtys_behavioral (LFSR 假数据)
    pma_gtys_behavioral u_behavioral (
        .clk(clk), .rst_n(rst_n), ...
    );
    // 扩展端口绑定 0
    assign gty_txp_o = 1'b0;
`else
    // 综合模式: 使用 pma_gtye4_real + pma_qpll_wrapper (真实 primitive)
    pma_qpll_wrapper u_qpll (...);
    pma_gtye4_real u_gtye4_real (...);
`endif

endmodule
```

**接口设计策略**:
1. **简化接口 (兼容)**: clk + rst_n + tx/rx_data + valid + resetdone, 行为模型和真实 primitive 共用
2. **扩展接口 (综合专用)**: GTY serial + QPLL + gt_refclk, 行为模型模式下绑定 0
3. **扩展端口默认值**: 使用 `input logic gty_rxp_i = 1'b0` 等默认值, BEHAVIORAL 模式下不连接也不报错

### 经验教训

1. **仿真/综合分离是 primitive 替换的最佳实践**: 通过宏切换避免破坏现有仿真流程
2. **接口兼容性是渐进迁移的关键**: 保留简化接口, 新增扩展接口, 上层模块无需修改
3. **扩展端口应有默认值**: BEHAVIORAL 模式下未连接的扩展端口需要默认值, 避免 Z 态
4. **TB 文件无需修改**: 现有 TB 使用简化接口, BEHAVIORAL 宏下行为模型接口不变, TB 完全复用
5. **综合脚本不加 BEHAVIORAL 宏**: 综合时自动使用真实 primitive, 无需额外配置

### 可复用Checklist

- [ ] primitive 替换使用 `ifdef BEHAVIORAL` 宏切换仿真/综合
- [ ] 简化接口保持兼容 (clk + data + valid + status)
- [ ] 扩展接口 (GTY serial + QPLL) 有默认值, BEHAVIORAL 模式绑定 0
- [ ] 现有 TB 无需修改即可在 BEHAVIORAL 模式运行
- [ ] 综合脚本不加 BEHAVIORAL 宏, 自动使用真实 primitive
- [ ] 行为模型扩展端口输出绑定 0 (避免 Z 态)

---

## LL-R-036: 流水线只优化 setup, 不优化 hold

**批次**: MI-053 WHS 0.2ns 目标 PCS RTL 重构
**日期**: 2026-08-12
**发现者**: D1 FPGA高级架构师 / D2 FPGA开发工程师

### 问题现象

MI-051 基线 WHS=0.020ns, 项目目标 WHS≥0.2ns。MI-053 按"加流水线"思路在 gearbox/block_sync 插入流水线寄存器后:
1. **WHS 未改善**: 从 0.020ns 仅升至 0.022ns, 远未达到 0.2ns 目标
2. **新增流水线寄存器成为新 hold 违例源**: 最差 hold 路径为 `gb_rx_block_pipe_reg[6] → shreg_reg[6]`, Logic Levels=0

### 根因分析

Hold time 公式:
```
WHS = data_delay - clock_skew - hold_time
```

1. **流水线打断组合路径, 降低 data_delay**: 流水线寄存器将长路径切短, 每段 data_delay 更小, hold 更难满足
2. **0 级逻辑路径 hold 最差**: 流水线寄存器到下一级寄存器为 0 级逻辑, data_delay 仅 0.130ns
3. **clock_skew 不可控**: BUFG 大扇出导致 DCD=2.167ns vs SCD=1.698ns, skew=0.046ns
4. **hold_time 由器件决定**: FDCE hold_time=0.062ns, 不可优化
5. **WHS = 0.130 - 0.046 - 0.062 = 0.022ns**, 需增至 ≥0.2ns 需 data_delay ≥0.308ns

**关键认知**:
- **Setup** 违例: 组合路径太长 → 加流水线打断 → 有效
- **Hold** 违例: 组合路径太短 → 加流水线反而更短 → **无效甚至恶化**

### 解决方案

采用 **两阶段 hold 优化策略**:

**阶段1: 实现阶段 (XDC 约束)**
```tcl
# mac_10g.xdc 第12节
set_clock_uncertainty -hold 0.200 [get_clocks pcs_clk]
set_clock_uncertainty -hold 0.200 [get_clocks s_axi_aclk]
set_clock_uncertainty -hold 0.200 [get_clocks xgmii_clk]
```
- 制造 0.2ns hold 不确定性, 使 Vivado 视所有 hold 路径为违例
- `phys_opt_design` 自动启用 `-hold_fix` 插入 LUT 延迟缓冲

**阶段2: 报告阶段 (TCL 脚本)**
```tcl
# run_impl_mi053.tcl — open_run 后
set_clock_uncertainty -hold 0 [get_clocks pcs_clk]
set_clock_uncertainty -hold 0 [get_clocks s_axi_aclk]
set_clock_uncertainty -hold 0 [get_clocks xgmii_clk]
report_timing_summary -max_paths 50 -file "$report_dir/timing_summary.rpt"
```
- 移除不确定性, 报告显示真实 hold 裕量 (含 Vivado 插入的延迟)
- uncertainty 只影响时序分析, 不影响实际电路; Vivado 插入的延迟是真实的

**结果**: WHS 从 0.022ns 提升至 **0.210ns** (≥0.2ns 目标达成)

### 经验教训

1. **流水线≠万能时序修复**: 流水线只优化 setup, 对 hold 无效甚至恶化
2. **Hold 违例需增加数据路径延迟**: 通过 `set_clock_uncertainty -hold` + `phys_opt_design` 让 Vivado 自动插入 LUT 延迟
3. **两阶段策略的可复用性**: 实现阶段加 uncertainty 制造违例, 报告阶段移除 uncertainty 显示真实裕量
4. **Vivado 2020.2 directive 限制**: `POST_ROUTE_PHYS_OPT_DESIGN` 无 `HoldFix` directive 值, 需用 `Explore` + `set_clock_uncertainty -hold` 组合
5. **流水线寄存器不必移除**: 虽对 hold 无效, 但对 setup 有益 (WNS 0.840→0.271ns 仍 PASS), 予以保留

### 可复用Checklist

- [ ] Hold 违例分析: 检查 Logic Levels, 0 级逻辑路径是 hold 违例根因
- [ ] Hold 优化策略: 优先用 `set_clock_uncertainty -hold` + `phys_opt_design`, 非流水线
- [ ] 两阶段报告: 实现加 uncertainty, 报告移除 uncertainty, 显示真实裕量
- [ ] Vivado 2020.2: `POST_ROUTE_PHYS_OPT_DESIGN` directive 用 `Explore` (无 `HoldFix`)
- [ ] 流水线寄存器: 保留用于 setup 优化, 但不依赖其改善 hold
- [ ] WHS 目标验证: 各时钟域 (pcs_clk/s_axi_aclk/xgmii_clk) 均需 ≥0.2ns

---

## LL-R-037: TB 多个 blocking 赋值在同一 posedge 的混合采样竞争

**批次**: MI-059-C3d P2-017 MAC 地址/哈希表寄存器 TB 验证
**日期**: 2026-08-13
**发现者**: D2 FPGA开发工程师 / D3 FPGA测试工程师

### 问题现象

tb_csr_reg_map 的 TC14 (MAC 区域地址译码互斥测试) 失败:
- 写 0 到 PCS_CTRL → 读回 0x00000000 ✓
- 写 0xCAFE_BABE 到 MAC_ADDR_LOW (0x600) → 读回 PCS_CTRL = 0xCAFE_BABE ✗

调试输出显示 PCS_CTRL 被错误写入了 MAC_ADDR_LOW 的数据, 即写 MAC 区域时**误写**了 PCS 区域寄存器。

### 根因分析

初版 bus_write task:
```systemverilog
task automatic bus_write(input logic [11:0] addr, input logic [31:0] data);
    @(posedge clk);            // ← 返回点
    bus_addr    = addr;        // blocking 赋值 1
    bus_wr_data = data;        // blocking 赋值 2
    bus_wr_en   = 1'b1;        // blocking 赋值 3
    @(posedge clk); #1;
    bus_wr_en   = 1'b0;
endtask
```

**问题**: `@(posedge clk)` 返回后, initial 块的 3 个 blocking 赋值与 DUT 的 `always_ff @(posedge clk)` 在同一仿真时间点竞争。仿真器调度顺序不确定, 可能出现:
- always_ff 先执行 → 看到 **旧 bus_addr** (0x000, PCS 区域) + **新 bus_wr_en** (1) + **新 bus_wr_data** (0xCAFE_BABE)
- → 误判为写 PCS_CTRL, 写入 0xCAFE_BABE

这与 LL-R-017 (negedge 驱动) 同源, 但 LL-R-017 的解决方案是改为 `@(negedge clk)` 驱动。本次发现:
1. **blocking 赋值顺序无关**: 即使按"先 addr 后 wr_en"顺序赋值, 仍存在竞争 (仿真器可能重排执行顺序)
2. **同一 posedge 多个 blocking 赋值是隐患**: 任何在 `@(posedge clk)` 后用 blocking 同时更新地址+数据+使能的 TB task 都有此风险

### 解决方案

在 `@(posedge clk)` 返回后加 `#1` 延迟, 使 blocking 赋值进入 Re-active region (NBA 之后):
```systemverilog
task automatic bus_write(input logic [11:0] addr, input logic [31:0] data);
    @(posedge clk); #1;         // ← 加 #1 延迟
    bus_addr    = addr;
    bus_wr_data = data;
    bus_wr_en   = 1'b1;
    @(posedge clk); #1;
    bus_wr_en   = 1'b0;
endtask
```

修改后: 29/29 测试全部 PASS, TC14 验证 MAC 区域写入不影响 PCS 区域。

### 经验教训

1. **LL-R-017 的等效方案**: 当 TB 已用 posedge 风格且不便改 negedge 时, `@(posedge clk); #1;` 是等效的竞争消除方案
2. **blocking 赋值的 region 敏感性**: SystemVerilog 仿真调度中, `@(posedge clk)` 返回点在 Active region, 与 always_ff 同区; `#1` 后进入 Re-active, 与 NBA region 之后, 避免 always_ff 采样到混合值
3. **地址译码类 DUT 尤其敏感**: 多个区域共享 bus_addr/bus_wr_en/bus_wr_data 总线, 任何区域译码错误都会导致跨区域误写
4. **调试输出是定位竞争的关键**: 添加 `$display` 打印中间读回值, 可快速定位是 TB 时序问题还是 RTL 逻辑问题

### 可复用Checklist

- [ ] TB bus 访问 task (bus_read/bus_write) 在 `@(posedge clk)` 后必须加 `#1` 或改用 `@(negedge clk)`
- [ ] 地址译码类 DUT 的 TB 必须有"区域互斥"测试用例 (写 A 区域不影响 B 区域)
- [ ] TB 失败时先加 `$display` 打印中间值定位是 TB 时序还是 RTL 逻辑问题
- [ ] 复用现有 TB task 时检查是否有 `#1` 或 negedge 驱动, 避免引入竞争

---

## LL-R-038: XGMII 数据拍判据跨模块不一致 + FCS 拍与 4B 尾拍同型不可区分

**批次**: MI-061-B1 TR-2026-005 CRT-201 (tb_mac_10g ELAB 恢复后功能失败深挖)
**日期**: 2026-08-23
**发现者**: D2 FPGA开发工程师 / D3 FPGA测试工程师

### 问题现象

tb_mac_10g (mac_core_10g 环回) ELAB 恢复后 5/6 TC 失败:
1. 非 8B 对齐帧尾拍字节丢失: tx=1518→rx=1512, tx=939→rx=936, tx=78→rx=72 (差值恰=帧长%8)
2. 60B 帧 (4B 尾拍) 被多剥 4 字节: tx=60→rx=56
3. PAUSE 帧 rx_pause_cnt 恒 0

### 根因分析 (三层缺陷叠加)

**缺陷 1 — 数据拍判据不一致**: 同一 XGMII 流有三种"数据拍"定义:
- rx_engine ST_DATA 转发: `rxc != FF && rxc != FE` (含 partial 尾拍/FCS 拍)
- mac_core `rx_data_valid`: `rxc == 00` (仅满拍) → addr_filter 在 partial 尾拍即判帧结束清 pass_o
- tvalid 门控: `axis_tvalid_o = rx_eng_tvalid & addr_pass` → 尾拍被吞

**缺陷 2 — FCS 拍无识别, 依赖缺陷 1 "意外"遮挡**: FCS 拍 (rxc=f0, lanes0-3 数据) 被当数据转发 (tkeep=0x0F); 仅因 addr_pass 已清 0 才未漏出。修复缺陷 1 后 FCS 4 字节立即漏进 AXIS。

**缺陷 3 — 4B 尾拍与 FCS 拍线格式同型**: TX partial 拍透传 tdata 残留字节, 4B 数据尾拍 (rxc=f0) 与 FCS 拍 (rxc=f0) 完全同型, 内容判据 (rxd[63:32]==0x07070707) 无法区分 — 60B 帧尾拍被误剥。

### 解决方案 (IEEE 802.3 Clause 46 标准对齐)

1. **TX**: partial 拍无效 lanes 标准填充 — 首个无效 lane=/T/ 终止符 0xFD, 其余=idle 0x07 (`xgmii_lane_fill`)
2. **RX**: FCS 拍识别 (`rxc[7:4]=F && rxc[3:0]=0 && rxd[63:32]=0x07070707`) → 仅入 CRC 不转发; 4B 尾拍因 lane4=0xFD≠0x07 可靠区分
3. **mac_core**: `rx_data_valid` 判据统一为 `rxc ∉ {FF, FE, 01}` (含 partial/FCS 拍)
4. **PAUSE**: rx_engine 帧头三拍流水判别 (DA→Type/Opcode→quanta 脉冲), 接通 flow_ctrl/stats

修复后 tb_mac_10g 6/6 PASS, B2B 帧长 114/389/664/939/1214/1518/78 全部精确匹配。

### 经验教训

1. **跨模块信号判据必须单点定义**: "数据拍"语义分散在 3 处各写一遍是系统性隐患; 应在 pkg 定义统一函数/判据
2. **"歪打正着"的功能是隐藏缺陷**: FCS 不漏出是因为另一个 bug (addr_pass 早清) 遮挡 — 修 bug 1 会暴露 bug 2, 必须追到协议层根因
3. **自定义帧格式须与标准对齐**: TX FCS 独立成拍是非标简化, 造成与 4B 尾拍同型歧义; /T/ 终止符是 IEEE 标准解法
4. **ELAB FAIL 的 TB 恢复后必须立即功能回归**: 5 个 ELAB FAIL TB 中 1 个 (tb_mac_10g) 恢复即暴露 5 项真实缺陷 — ELAB FAIL 掩盖了功能验证空白

### 可复用Checklist

- [ ] 同一协议信号的判据 (数据拍/帧边界/空闲) 全设计只允许一处定义
- [ ] partial 拍 (tkeep≠FF) 必须有专门 TC 覆盖各尾字节数 (1~7B), 特别是 4B (与 FCS 拍同型的边界)
- [ ] TX 无效 lanes 必须填标准字符 (/T/ + idle), 禁止透传残留数据
- [ ] 功能 "恰好正常" 时检查是否依赖其他缺陷的副作用 (巧合≠正确)
- [ ] 修复 ELAB/编译问题后, 受影响 TB 必须全功能回归而非仅确认可运行

---

## LL-R-039 (原 LL-060-001): 闭环验证必须独立复核

**批次**: MI-061-D 入库 (源自 TR-2026-004 反思, Audit_Closure_TR-2026-004 §10)
**日期**: 2026-08-23
**发现者**: 独立监督组 / 过程质量管理

### 问题现象

TR-2026-003 闭环验证仅检查模块级结果, 未独立复核回归日志/顶层集成/功耗实测, 导致 TR-2026-004 发现 CRT-205 "闭环验证过程系统性失实" (声称 33+ TB 通过, 实际 47 TB 中 20 FAIL)。TR-2026-005 复审再次发现: "PASS 47/FAIL 0" 声明无归档日志支持 — 教训本身曾未入库, 形成"教训层面的二次失实"。

### 经验教训

1. **自证闭环不是闭环**: 项目组的"已验证"声明必须由独立方 (QA/监督组) 复核原始证据 (日志/报告文件), 不可仅采信结论性陈述
2. **闭环证据必须归档可复现**: 回归日志、时序报告、功耗报告须归档且路径可追溯, 声称的数值必须能在报告文件中检索到

### 转化方式 (IMP-L5)

- **门禁**: 闭环决议文档必须附客观证据文件路径清单, 独立监督组逐项打开核对后方可签署
- **检查清单**: 闭环审查 checklist 增加 "证据文件存在性 + 数值一致性" 双核对项

---

## LL-R-040 (原 LL-060-002): 模块级验证不能替代集成级验证

**批次**: MI-061-D 入库 (源自 TR-2026-004 反思)
**日期**: 2026-08-23
**发现者**: 独立监督组 / FPGA 测试工程师

### 问题现象

TR-2026-003 闭环时模块级 TB 大多通过, 但 TR-2026-004 顶层集成审查发现 CRT-209 五处集成缺陷 (安全硬编码/端口悬空/信号误接); TR-2026-005 复审再发现 MI-061-B1 案例: 5 个 ELAB FAIL TB 中的 tb_mac_10g 在 ELAB 恢复后立即暴露 5 项真实 RTL 缺陷 (XGMII 数据拍判据不一致/FCS 拍误转发/尾拍丢失/PAUSE 检测缺失) — 此前因 ELAB FAIL, 该集成级验证长期处于空白。

### 经验教训

1. **集成级 TB 是缺陷主战场**: 判据不一致、模块间协议歧义等缺陷只能由跨模块集成 TB 暴露
2. **ELAB FAIL 的 TB 修复后必须立即功能回归**: 不可仅满足"能跑", ELAB FAIL 期间掩盖的功能验证空白必须补齐 (见 LL-R-038)

### 转化方式 (IMP-L5)

- **门禁**: 集成级 TB (mac_core/top 级) ELAB FAIL 期间, 版本不得进入闭环评审; 修复后须全功能 PASS
- **检查清单**: 回归门禁单列 "集成级 TB 全 PASS" 必选项

---

## LL-R-041 (原 LL-060-003): 关键参数必须建立跨文档交叉校验机制

**批次**: MI-061-D 入库 (源自 TR-2026-004 反思)
**日期**: 2026-08-23
**发现者**: 产品经理 / FPGA 质量经理 / 文档工程师

### 问题现象

功耗数值三值矛盾两次复发: TR-2026-004 发现 0.782/1.209/1.378W 三值矛盾 (MI-060-D 回灌 1.378W 闭环); TR-2026-005 又发现 1.209/1.378/1.399W 新三值矛盾 — MI-060-B/C 改动后 MI-060-J 实测变为 1.399W, 但综合后未触发数值回灌 SOP, PRD 仍停留在 1.209W。同类问题: PRD Tjmax 125°C 未随热分析修正 (P1-002)、RTM WNS 0.010 未随 Run6 更新 (P1-003)、功耗置信度 Low vs 文档 Medium (P1-004)。

### 经验教训

1. **"回灌一次"不等于"永久一致"**: 任何后续设计改动都会产生新实测值, 每次综合/实现后都必须重新触发回灌
2. **人工维护多文档数值必然漂移**: 关键参数 (功耗/时序/温度) 分散在 5+ 文档, 靠人工同步不可靠
3. **数值溯源链要写进文档**: 每个实测值须标注来源报告 + 日期, 使过期值可被识别 (MI-061-C 已按此执行: PRD/Power/Thermal/Derating/RTM 均标注 "MI-060-J Run6" 溯源)

### 转化方式 (IMP-L5)

- **CI**: 每次实现完成后运行参数交叉校验脚本, 自动比对 power/timing 报告与 PRD/Power_Derating_Spec/Thermal_Margin/Derating/RTM 中的数值, 不一致即 FAIL
- **门禁**: 文档签署前运行交叉校验脚本并附输出

---

## LL-R-042: 近零裕量路径必须多工艺角/全温域复算

**批次**: MI-063-E 入库 (源自 TR-2026-006 P1-03, 教训 F-9)
**日期**: 2026-08-24
**发现者**: 评审组性能专家 / 独立监督组

### 问题现象

TR-2026-006 评审发现 WNS=0.006ns 近零裕量依赖 pblock 物理捆绑, 未评估全温域 (-40~+100°C) / 电压容差 (Vccint ±3%) 下的鲁棒性。GJB 5310 要求时序裕量留足环境波动余量, 单一工艺角 (typical) 验证不足以证明军工环境鲁棒性。

### 经验教训

1. **近零裕量 (WNS < 0.050ns) 路径必须执行多工艺角/全温域复算**: slow/fast 工艺角, 全温域 -40~+100°C, Vccint ±3% 容差
2. **pblock 物理捆绑不等于时序收敛**: pblock 限制布线范围但不保证全工况裕量
3. **GJB 5310 时序裕量要求**: 军工环境必须考虑温度/电压/工艺角组合的最坏工况

### 转化方式

- **门禁**: WNS < 0.050ns 的版本不得进入闭环评审; 必须附多工艺角复算报告
- **CI**: 实现完成后自动检查 WNS, 低于 0.050ns 触发多工艺角复算流程

---

## LL-R-043: XDC 约束变更后必须重跑综合+实现验证

**批次**: MI-063-E 入库 (源自 TR-2026-006 P1-04, 教训 F-10, 评审组 §五.4 建议)
**日期**: 2026-08-24
**发现者**: 评审组 / 独立监督组

### 问题现象

MI-061-G 新增 17 个端点 false_path 约束 (temp_sensor_i[15:0] + heartbeat_i) 后, 未重跑综合+实现验证即闭环。TR-2026-006 评审发现 bitstream 基线与 XDC 不同步, 约束变更属设计变更, 必须触发完整验证流程。

### 经验教训

1. **约束变更属设计变更**: XDC 修改后必须重跑综合+实现+bitstream 全流程, 不可基于推理闭环
2. **"约束只影响时序分析不影响功能"是错误假设**: false_path 可能掩盖真实时序违例, ASYNC_REG 约束可能影响 CDC 报告分类
3. **bitstream 基线必须与 XDC 同步**: 约束变更后旧 bitstream 失效, 必须重新生成

### 转化方式

- **门禁**: XDC 文件任何变更后, 必须重跑 run_verify_mi060j.tcl 全流程, 附新的 timing/methodology/cdc 报告
- **检查清单**: 闭环审查 checklist 增加 "XDC diff → 重跑验证报告" 核对项

---

## LL-R-044: 参数交叉校验必须覆盖同文档内不同章节

**批次**: MI-063-E 入库 (源自 TR-2026-006 P1-05, 教训 F-11)
**日期**: 2026-08-24
**发现者**: 评审组功耗专家 / 独立监督组

### 问题现象

MI-062-A 修复 Derating §2.4 结温链时, 仅扫描 §2.4 章节, 未覆盖同文档 §4.3 结论章节 (残留 101.378°C / 72.4% / 13.6°C 旧值)。IS1 复核也仅 grep "2.4", 未全文扫描。LL-R-041 (跨文档交叉校验) 在入库前即被 P1-08 再次实证 — "跨文档"被理解为"跨文件"而非"跨章节"。

### 经验教训

1. **同文档内不同章节的参数必须交叉校验**: 关键参数 (功耗/温度/时序) 在同一文档中可能出现在 §2 分析章节和 §4 结论章节, 修改一处必须全文搜索所有出现位置
2. **"跨文档"不等于"跨文件"**: CI 脚本的参数扫描范围必须覆盖文档内所有章节, 不可仅做文件级检查
3. **LL-R-041 执行不彻底的根因**: 教训入库后未工具化为 CI 脚本, 导致"跨章节"校验靠人工记忆

### 转化方式

- **CI**: 参数交叉校验脚本扩展为"同文档全文扫描 + 跨文档交叉校验"二层检查 (见 check_param_consistency_mi063e.ps1)
- **检查清单**: IS 复核必须保留复核脚本/命令与扫描范围作为证据归档

---

## LL-R-045: 参数回灌必须全文扫描, IS 复核须保留证据

**批次**: MI-063-E 入库 (源自 TR-2026-007 P1-08, 教训 F-14)
**日期**: 2026-08-24
**发现者**: 评审组 / 独立监督组 IS1

### 问题现象

MI-062-A 回灌 Derating §2.4 结温链时, 仅修 §2.4, 未覆盖 §4.3 结论章节 (L148/L149 残留 101.378°C / 72.4%)。IS1 复核也仅 grep "2.4", 未全文扫描, 复核结论"已回灌"失实。TR-2026-007 中期复核 P1-08 揭露此残留, LL-R-044 教训在入库前即被再次实证。

### 经验教训

1. **参数回灌必须全文扫描**: 修改某个参数时, 必须在全文搜索该参数的所有出现位置 (含不同章节/表格/脚注), 不可仅扫修改章节
2. **IS 复核方法学必须可追溯**: 复核脚本/命令/扫描范围必须作为证据归档, 不可仅凭"已复核"结论性陈述
3. **教训转化时效性是关键**: LL-R-044 (同文档跨章节) 从识别到入库到工具化的时延为零即重演 — 教训须当日入库、当批工具化

### 转化方式

- **CI**: 参数回灌后运行全文扫描脚本 (check_param_consistency_mi063e.ps1), 输出扫描范围与匹配结果作为证据
- **门禁**: IS 复核记录必须附复核命令与扫描范围, 不可仅签"已复核"

---

## LL-R-046: TB 回读校验必须严格相等, DUT 断言须入 fail_cnt

**批次**: MI-063-E 入库 (源自 TR-2026-007 P1-09, 教训 F-15)
**日期**: 2026-08-24
**发现者**: 评审组测试工程师 / 独立监督组 IS2

### 问题现象

tb_mac_10g_top_integ SC-2 CSR 写回读 0x0, check 判据仅为 `!== 32'hxxxxxxxx` (有效数据判定), 回读值与写入值不等仍判 PASS (虚假通过)。cdc_handshake_sync 的 SVA "Handshake not closed within 10 cycles" 失败未纳入 fail_cnt, DUT 内部断言错误被忽略。

### 经验教训

1. **TB 回读校验必须严格相等比较**: `rd_data === expected_value`, 禁止降级为"有效数据"判定 (`!== 32'hxxxxxxxx`)
2. **DUT 内部断言错误必须纳入回归判定 (fail_cnt)**: 任何 SVA assertion failure 都必须计入 fail_cnt, 不可仅依赖 TB 自检标记
3. **虚假通过比 FAIL 更危险**: 虚假通过掩盖真实缺陷, 导致闭环决议失实

### 转化方式

- **门禁**: 回归脚本中 TB 判定必须扫描 SVA assertion failure (ERROR: Assertion failed), 纳入 fail_cnt
- **检查清单**: TB 代码审查 checklist 增加 "回读校验使用 === 严格相等" + "DUT 断言纳入 fail_cnt" 双核对项

---

## LL-R-047: TB 修改须留差异说明, 教训须当日入库当批工具化

**批次**: MI-063-E 入库 (源自 TR-2026-007 P1-10, 教训 F-16)
**日期**: 2026-08-24
**发现者**: 评审组 / 独立监督组

### 问题现象

TR-2026-007 P1-10 发现: 首轮 3 TB FAIL 后直接修 TB 重跑, 未留差异说明与根因分析。TB 迭代过程不可追溯, 无法判断修复是"修正 TB 期望"还是"调整 RTL"。同时, LL-R-044 教训在识别后未当日入库, 导致同日即被 P1-08 再次实证 (教训转化时效性问题)。

### 经验教训

1. **TB 任何修改必须留差异说明与根因记录**: TB 迭代过程必须可追溯 — 修改了什么、为什么修改、是 TB 问题还是 RTL 缺陷
2. **教训经评审判定后当日入库、当批工具化, 禁止跨批**: 教训识别后若推迟到下一批入库, 极大概率在同批内重演
3. **TB 修复方向必须明确**: "修正 TB 期望" (TB 问题) 与"调整 RTL" (RTL 缺陷) 必须区分, 不可混淆

### 转化方式

- **门禁**: TB 文件修改提交时必须附差异说明 (修改了什么/为什么/根因分类: TB/RTL/环境)
- **CI**: 教训入库检查 — 每批 MI 完成时, 检查是否有未入库的已识别教训, 若有则 FAIL

---

*本文件持续更新，每批MI完成后追加新的经验教训。*
*MI-063-E (2026-08-24): 入库 LL-R-042~047 共 6 条 (LL-R-042~044 源自 TR-2026-006, LL-R-045~047 源自 TR-2026-007, 按 LL-R-047 "当日入库" 要求同批入库)。*
