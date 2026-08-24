# TR-2026-004 评审意见 — 安全专家

> **评审轮次**: TR-2026-004
> **评审角色**: 安全专家
> **评审依据**: GJB 7400-2012 / GJB 151B-2013 / GJB 5435-2012 / GJB 546A
> **评审日期**: 2026-08-13
> **前序闭环**: TR-2026-003 (CRT-105 AXI-Lite SLVERR / CRT-107 安全硬编码) 已于 2026-08-13 闭环通过
> **评审目标**: 验证 TR-2026-003 安全闭环的持续有效性,并对整体安全设计进行 GJB 合规性审查

---

## 一、评审范围

### 1.1 评审对象文件

| 文件 | 模块 | 安全关注点 |
|------|------|-----------|
| `docs/Security_Design_Spec.md` | 安全设计规格 | GJB 合规性声明、威胁模型、闭环声明 |
| `rtl/mgmt/sec_boot_protect.sv` | 安全启动/防篡改/故障注入 | 启动 FSM、解锁机制、篡改锁存 |
| `rtl/interface/axi_lite_if.sv` | AXI-Lite 接口 | SLVERR 锁存、读通道覆盖、解锁码校验 |
| `rtl/mac/mac_10g_pkg.sv` | 共享包 | SEC_UNLOCK_CODE 混淆定义 |
| `rtl/mgmt/mdio_master_45.sv` | MDIO Clause 45 | 写保护、访问控制 |
| `rtl/mgmt/csr_reg_map.sv` | CSR 寄存器映射 | 敏感寄存器访问权限 |
| `rtl/mgmt/thermal_protect.sv` | 热保护 | 真实温度输入、阈值配置 |
| `rtl/mgmt/wdt_hb_monitor.sv` | 看门狗/心跳 | 心跳源、超时配置 |
| `rtl/mgmt/clock_monitor.sv` | 时钟监控 | 时钟丢失检测、Failsafe |
| `rtl/top/mac_10g_top.sv` | 顶层集成 | 安全信号连接、Failsafe 聚合 |
| `sim/tb_axi_lite_mi056.sv` | SLVERR 测试台 | 测试覆盖完整性 |
| `docs/Issue_Log.md` | Issue 日志 | ISS-010/ISS-012 闭环状态 |

### 1.2 TR-2026-003 安全闭环结论(待验证)

- **CRT-105**: AXI-Lite SLVERR 锁存稳定(`wr_err_latched`)+读通道覆盖非法地址(`aw_unmapped`/`ar_unmapped` 检测)
- **CRT-107**: 解锁码集中化(`SEC_UNLOCK_CODE=KEY^MASK` 混淆存储,`mac_10g_pkg` 统一定义)+真实信号连接(`temp_sensor_i`+`stats_snapshot_pulse`+PCS RX block 统计+`csr_stats_wr_en`+`failsafe_combined` 上报)

---

## 二、GJB 合规性检查(重点 1-10 逐项验证)

### 重点 1:AXI-Lite SLVERR 闭环验证 — ⚠️ 部分有效,存在回归

**验证结论**: CRT-105 的 SLVERR 机制在 `axi_lite_if.sv` 模块级实现有效,但顶层集成存在回归。

**模块级实现验证(有效)**:
- `wr_err_latched` 寄存器实现正确(axi_lite_if.sv:131-164):在 `WRITE→RESP` 跳变时锁存 `write_err`,BRESP 期间使用锁存值,不再跟随组合跳变。TC1 验证了 BRESP 期间改变 awaddr/wdata 时 bresp 保持 SLVERR 稳定。
- 读通道 SLVERR 实现正确(axi_lite_if.sv:89,209-223):`ar_unmapped` 检测 `!(s_axi_araddr[11:8] <= 4'h5)`,未映射地址返回 `2'b10`(SLVERR)。TC2 验证读 0x800 返回 SLVERR。
- 写通道 `aw_unmapped` 检测(axi_lite_if.sv:86-88):覆盖 PCS/PMA/MDIO/INTR/STATS + 解锁寄存器 0xFF0,其余视为未映射。
- 解锁码校验(axi_lite_if.sv:79-80):`is_unlock_write = (awaddr==0xFF0) && (wdata==SEC_UNLOCK_CODE)`,引用 `mac_10g_pkg::SEC_UNLOCK_CODE`,未明文硬编码。

**测试覆盖验证(tb_axi_lite_mi056.sv)**:
- TC1: SLVERR BRESP 期间稳定 — PASS
- TC2: 读未映射地址返回 SLVERR — PASS
- TC3: 写安全关键地址(boot_locked)返回 SLVERR — PASS
- TC4: 解锁后写返回 OKAY — PASS(注:TC4 通过直接拉低 `boot_locked_i` 模拟解锁,**未实际验证解锁码写入流程**,覆盖存在缺口)
- TC5: 写已映射地址返回 OKAY — PASS
- TC6: 读已映射地址返回 OKAY — PASS
- 6/6 PASS 结论可信,但 TC4 未端到端验证解锁码→`sec_boot_protect`→`runtime_unlocked`→`boot_locked_o=0` 的完整链路。

**回归问题(见 P0-001)**: 顶层 `mac_10g_top.sv:873` 实例化 `sec_boot_protect` 时以明文 `32'h5EC4_A001` 覆盖 `UNLOCK_CODE` 参数,绕过了 `mac_10g_pkg` 的混淆存储,导致 CRT-107 的解锁码集中化/混淆目标在集成层失效。

### 重点 2:解锁码混淆机制 — ❌ 混淆在集成层被绕过

**验证结论**: `mac_10g_pkg.sv` 的混淆定义正确,但顶层实例化以明文覆盖参数,混淆机制完全失效。

**pkg 级定义(正确)**:
- `mac_10g_pkg.sv:20-22`:
  - `SEC_UNLOCK_KEY  = 32'hA13D_5EBA`
  - `SEC_UNLOCK_MASK = 32'hFFF9_FE1B`
  - `SEC_UNLOCK_CODE = SEC_UNLOCK_KEY ^ SEC_UNLOCK_MASK` = `0x5EC4A001`
- `sec_boot_protect.sv:26` 默认参数 `UNLOCK_CODE = SEC_UNLOCK_CODE`(引用 pkg,正确)
- `axi_lite_if.sv:80` 比较使用 `SEC_UNLOCK_CODE`(引用 pkg,正确)

**集成层回归(P0-001)**:
- `mac_10g_top.sv:872-874`:
  ```systemverilog
  sec_boot_protect #(
      .UNLOCK_CODE (32'h5EC4_A001)   // ← 明文覆盖,绕过混淆
  ) u_sec_boot_protect (
  ```
- 此覆盖使明文 `0x5EC4_A001` 直接出现在顶层源码中,`mac_10g_pkg` 的 KEY^MASK 混淆形同虚设。攻击者读取 `mac_10g_top.sv` 即可获得解锁码。

**混淆强度评估**: 即使修正上述回归,XOR 混淆本身强度有限——在综合后 netlist 中 `SEC_UNLOCK_CODE` 作为 32-bit 常量可被直接提取。XOR 仅防止源码级 casual reading,无法抵御具备 bitstream/netlist 访问能力的攻击者。真正的保护需依赖器件级 AES-256 bitstream 加密(Security_Design_Spec §5 Phase 2 待办项 1/2),将解锁码包含在加密 bitstream 内。当前 XOR 方案作为 Phase 1 过渡措施可接受,但必须移除顶层明文覆盖。

### 重点 3:安全启动保护(sec_boot_protect)— ✅ 符合 GJB 5435 §5.3

**验证结论**: 安全启动 FSM 实现正确,符合 GJB 5435 上电完整性验证要求。

**实现验证**:
- 启动状态机(sec_boot_protect.sv:63-123):`BOOT_LOCK→BOOT_WAIT→BOOT_OK` 序列,上电默认锁定,等待 `cfg_done_i && sec_boot_ok_i` 双条件校验通过后解锁。符合 GJB 5435 §5.3 上电完整性验证。
- 篡改/故障注入锁定(sec_boot_protect.sv:100-120):`BOOT_WAIT` 和 `BOOT_OK` 状态检测到 `tamper_detect_i || vccint_alarm_i || vccaux_alarm_i` 即跳转 `TAMPER_LOCK`,`TAMPER_LOCK` 不可恢复(需复位)。符合 GJB 5435 §5.4/§5.5。
- 锁存型告警(sec_boot_protect.sv:128-142):`tamper_latched`/`glitch_latched` 一旦触发需复位清除,符合故障注入防护的 fail-safe 原则。
- `boot_locked_o`(sec_boot_protect.sv:169):非 `BOOT_OK` 状态或 `TAMPER_LOCK` 时锁定,正确驱动 AXI-Lite/MDIO 写保护。
- SVA 断言(sec_boot_protect.sv:215-248):5 条断言覆盖启动序列、篡改告警、Glitch 告警、TAMPER_LOCK 粘滞、锁定阻止写入,验证完备。

**GJB 合规性**: 符合 GJB 5435 §5.3(上电完整性验证)。器件级 RSA/AES 签名引导为 Phase 2 待办(Security_Design_Spec §5 项 2),RTL 已预留 `cfg_done_i`/`sec_boot_ok_i` 接口。

### 重点 4:failsafe 真实信号连接 — ❌ 存在严重回归

**验证结论**: CRT-107 声称的"真实信号连接"在顶层集成中部分失效,存在 P0/P1 级回归。

**已验证为真实连接的信号**:
- `stats_snapshot_pulse`(mac_10g_top.sv:276-291):周期性脉冲(每 65536 xgmii_clk 周期),驱动 `mac_core_10g.stats_snapshot_i`,真实有效。✅
- PCS RX block 统计(`pcs_rx_block_valid`/`pcs_rx_block_invalid`)(mac_10g_top.sv:423-424 → 752-753):从 `pcs_pma_wrapper` 连接至 `stats_collector`,真实信号。✅
- `sec_fault_o`/`tamper_alarm_o`/`glitch_alarm_o`(mac_10g_top.sv:884-887):从 `sec_boot_protect` 连接至顶层输出端口,真实信号。✅
- `clk_lost_o`/`clk_mon_failsafe`(mac_10g_top.sv:860-865):从 `clock_monitor` 连接,真实信号。✅

**回归问题 1 — 温度输入硬编码(P0-002)**:
- `mac_10g_top.sv:814`: `thermal_protect.temp_i` 连接为 `16'd250`(25.0°C 硬编码常量)
- `mac_10g_top.sv:129`: `temp_sensor_i` 端口已声明但**全文件未引用**(dangling input)
- 后果:热保护模块永远读到 25°C,低于所有阈值(alarm=85°C/throttle=70°C/crit=100°C),`thermal_alarm_o`/`thermal_shutdown_o` 永不触发。**热保护实际失效**。
- 这直接违反 CRT-107 闭环声明"temp_sensor_i 真实信号连接",违反 GJB 546A §4.2(安全功能默认使能且基于真实输入)。

**回归问题 2 — failsafe_combined 死逻辑(P1-002)**:
- `mac_10g_top.sv:904-905`: `failsafe_combined` 被声明并赋值(`wdt_timeout_o | thermal_shutdown_o | clk_lost_o | sec_fault_o`),但**全文件无任何引用**——既未连接至输出端口,也未接入中断控制器 `intr_sources`。
- `failsafe_o`(mac_10g_top.sv:901)= `clk_mon_failsafe | clk_lost_o | sec_fault_o`,**不包含 `wdt_timeout_o` 和 `thermal_shutdown_o`**。
- 后果:看门狗超时和热关断事件不会通过 `failsafe_o` 综合故障指示上报,也不产生中断。违反 GJB 5435 §5.1(安全相关输出必须可达系统级响应通路)。

**回归问题 3 — 看门狗心跳硬编码(P1-001)**:
- `mac_10g_top.sv:792`: `wdt_hb_monitor.heartbeat_i` 连接为 `1'b0`(硬编码)
- 顶层无 heartbeat 输入端口,无任何心跳源连接
- 后果:超时计数器永不复位,125M 周期(~0.8s @156.25MHz)后 `wdt_timeout_o` 永久置位。看门狗变为"必然超时"而非"异常检测"。

### 重点 5:看门狗/热保护/时钟监控 — ❌ ISS-010/ISS-012 闭环声明不实

**验证结论**: 三模块 RTL 级实现完备,但顶层集成的运行时配置能力与 Issue_Log 闭环声明不符。

**模块级实现(完备)**:
- `thermal_protect.sv`:三级保护(alarm/throttle/shutdown)+ 滞回(`HYSTERESIS` 跟随阈值),支持运行时阈值输入(`thresh_high_i`/`thresh_low_i`/`thresh_crit_i`/`ctrl_i`)。SVA 7 条 + Cover 5 条。✅
- `wdt_hb_monitor.sv`:超时检测 + 心跳频率异常告警,支持运行时配置(`timeout_i`/`hb_thresh_i`/`ctrl_i`)。SVA 7 条 + Cover 5 条。✅
- `clock_monitor.sv`:xgmii/pcs 双时钟丢失检测,2-FF 边沿检测 + `ASYNC_REG` 属性。SVA 7 条 + Cover 5 条。✅

**ISS-010 闭环声明不实(P1-003)**:
- Issue_Log ISS-010 闭环结论:"运行时 CSR 配置已具备,默认阈值需 10G 热测试数据后更新,Deferred 至板级热测试"
- 实际验证:`csr_reg_map.sv` 地址映射为 PCS(0x000)/PMA(0x100)/MDIO(0x200)/INTR(0x300)/STATS(0x400)/MAC(0x600),**无热保护 CSR 区域**(ISS-010 提及的 0x618-0x624 不存在)。
- `mac_10g_top.sv:815-818`:热保护阈值硬编码(`thresh_high_i=16'd850`/`thresh_low_i=16'd700`/`thresh_crit_i=16'd1000`/`ctrl_i=4'b0111`),**无 CSR 路径**。
- 结论:"运行时 CSR 配置已具备"声明不成立,模块支持但集成未提供。

**ISS-012 闭环声明不实(P1-003)**:
- Issue_Log ISS-012 闭环结论:"运行时配置已具备,默认超时值需 10G 处理延迟分析后更新,Deferred 至板级阶段"
- 实际验证:`csr_reg_map.sv` **无 WDT CSR 区域**(ISS-012 提及的 0x610 不存在)。
- `mac_10g_top.sv:793-795`:WDT 参数硬编码(`timeout_i=32'd125000000`/`hb_thresh_i=32'd1000000`/`ctrl_i=2'b11`),**无 CSR 路径**。
- 结论:同 ISS-010,"运行时配置已具备"声明不成立。

### 重点 6:MDIO Clause 45 安全 — ✅ 基本符合(Phase 1 可接受)

**验证结论**: MDIO 写保护机制实现正确,读操作不限为可接受的设计权衡。

**实现验证**:
- 写保护(mdio_master_45.sv:108-111):`is_write_op` 覆盖 C22 Write(op=01)/C45 Write(op=01)/C45 Addr(op=00),`write_blocked = wr_protect_en_i && is_write_op`,`wr_protect_en_i` 来自 `boot_locked_o`。锁定时拒绝写操作,返回 `err=1, done=1`,不启动传输。✅
- 写拒绝审计(mdio_master_45.sv:111):`wr_denied_o` 输出审计指示。✅
- 顶层连接(mac_10g_top.sv:693):`wr_protect_en_i (boot_locked_o)` 正确连接。✅

**安全评估**:
- 读操作不受限:符合 Security_Design_Spec §2.4.2 设计意图。PHY 寄存器读访问泄露风险较低(PHY 配置信息非高敏感),Phase 1 可接受。
- 缺陷:无 PHY 地址白名单过滤——解锁后任意 PHY 地址(5-bit, 32 个)均可写。Phase 1 可接受,建议 Phase 2 增加 PHY 地址范围限制。
- SVA 断言(mdio_master_45.sv:285-317):7 条安全断言 + 6 条 Cover,覆盖 busy/reset 互斥、FSM 合法状态、done 单周期等。

### 重点 7:信息流安全 — ⚠️ 存在 P1 级问题

**验证结论**: promiscuous 模式硬编码开启,MAC 地址过滤被旁路,违反 GJB 5435 信息流最小化原则。

**问题(P1-004)**:
- `mac_10g_top.sv:341`: `mac_core_10g.promiscuous_i` 硬编码为 `1'b1`
- `mac_10g_top.sv:350-352`: `unicast_en_i=1'b1`/`multicast_en_i=1'b1`/`broadcast_en_i=1'b1` 全部使能
- 后果:MAC 接收所有单播/多播/广播帧,地址过滤逻辑(`mac_addr_i`/`hash_table_i` 虽从 CSR 经 CDC 连接)被 promiscuous 模式旁路。任何网络帧均可进入系统数据通路,违反 GJB 5435 信息流安全"默认拒绝"原则。
- 建议:`promiscuous_i` 应接 CSR 配置位(默认 `1'b0` 关闭),仅在显式配置时开启。

**已存在的分析文档**: `docs/Information_Flow_Security_Analysis.md`(MI-048-D)已完成,本次未展开审阅(非必读文件),建议补充审阅。

### 重点 8:GJB 151B EMC 安全 — ⚠️ Phase 2 待验证(符合当前阶段预期)

**验证结论**: EMC 安全为 Phase 2 硬件验证范围,RTL 级已考虑瞬态保护设计。

**RTL 级 EMC 相关设计**:
- CDC 同步器 3-FF + `ASYNC_REG`(clock_monitor.sv:22-25, mac_10g_top.sv 多处):减少亚稳态传播,符合 GJB 151B 瞬态抗扰要求。
- 时钟监控 Failsafe(clock_monitor.sv):时钟丢失检测可作为 EMC 干扰的间接指示。
- 电源电压告警(sec_boot_protect.sv:39-40):`vccint_alarm_i`/`vccaux_alarm_i` 输入可对接电源监测 IC,覆盖电压瞬态。

**Phase 2 待办**(Security_Design_Spec §5 项 8):GJB 151B EMC 测试矩阵(CE102/CS114/RE102/RS103),需 GTYE4 原语替换后进行。当前 Phase 1 使用行为模型,EMC 测试无法执行,符合项目阶段预期。

### 重点 9:CSR 寄存器访问控制 — ⚠️ 安全关键地址范围过窄

**验证结论**: PCS/PMA 安全关键寄存器受 boot_locked 保护,但 MAC 地址过滤寄存器未受保护。

**已保护范围**(axi_lite_if.sv:78):
- `is_sec_critical = (s_axi_awaddr[11:8] <= 4'h1)` → PCS(0x000-0x0FF)+ PMA(0x100-0x1FF)
- boot_locked 时写这些地址返回 SLVERR,正确。✅

**未保护范围(P2-001)**:
- MAC 地址过滤寄存器(0x600-0x60F):`csr_reg_map.sv:201-219` 可写,但不在 `is_sec_critical` 范围内。boot_locked 时仍可修改 MAC 地址过滤配置。
- 风险:攻击者修改 MAC 过滤规则可改变信息流策略(接受/拒绝特定帧)。当前因 promiscuous=1 过滤被旁路,风险暂不显现,但 promiscuous 修正后将暴露。
- MDIO 配置(0x200):虽不在 is_sec_critical 范围,但 MDIO 写操作在 mdio_master_45 事务级受 `wr_protect_en_i` 二次保护,可接受。

**建议**: 将 `is_sec_critical` 扩展覆盖 MAC 区域(0x600-0x60F),或单独为 MAC 过滤寄存器增加写保护。

### 重点 10:bitstream 安全 — ⚠️ Phase 2 待办(符合当前阶段预期)

**验证结论**: bitstream 当前未加密/未签名,为 Phase 2 已知待办,RTL 已预留器件级安全接口。

**当前状态**:
- P1-045(Issue_Log):bitstream 28.7MB 成功生成,但未启用 AES-256 加密。
- Security_Design_Spec §5 项 1/2/3:Vivado Bitstream AES-256 加密、RSA-2048 签名引导、eFUSE 密钥烧录均为 Phase 2 待办。
- RTL 预留:`sec_boot_protect` 的 `cfg_done_i`/`sec_boot_ok_i` 接口可对接器件级 Secure Boot 状态。

**风险评估**: 当前 bitstream 明文可被逆向提取(包括 SEC_UNLOCK_CODE 常量),XOR 混淆无法提供实际保护。Phase 2 必须完成 bitstream 加密才能使解锁码混淆具备实际意义。此项为已跟踪的 Phase 2 待办,Phase 1 可接受。

---

## 三、发现的问题(P0/P1/P2 分级)

### P0 级(阻断性,影响安全闭环有效性,必须修复后方可通过)

#### P0-001:解锁码明文覆盖,CRT-107 混淆机制在集成层失效

- **位置**: `mac_10g_top.sv:872-874`
- **现象**: `sec_boot_protect` 实例化时 `.UNLOCK_CODE(32'h5EC4_A001)` 以明文覆盖参数,绕过 `mac_10g_pkg::SEC_UNLOCK_CODE`(KEY^MASK)的混淆存储。
- **影响**: CRT-107 闭环声明"解锁码集中化(SEC_UNLOCK_CODE=KEY^MASK 混淆存储)"在模块级成立,但在顶层集成被明文覆盖完全绕过。攻击者读取 `mac_10g_top.sv` 即可获得解锁码明文。
- **GJB 违反**: GJB 5435 信息安全(安全校验码不得以明文形式在多处硬编码)
- **修复建议**: 移除 `.UNLOCK_CODE(32'h5EC4_A001)` 参数覆盖,使用模块默认值 `SEC_UNLOCK_CODE`。
- **闭环验证回归**: 此为 CRT-107 闭环后的回归,表明 TR-2026-003 闭环验证未检查顶层实例化参数覆盖。

#### P0-002:热保护温度输入硬编码,temp_sensor_i 端口悬空

- **位置**: `mac_10g_top.sv:814`(`.temp_i(16'd250)`)、`mac_10g_top.sv:129`(`temp_sensor_i` 声明但未使用)
- **现象**: `thermal_protect.temp_i` 连接为常量 `16'd250`(25.0°C),`temp_sensor_i` 顶层输入端口悬空(dangling)。
- **影响**: 热保护模块永远读到 25°C,低于所有阈值,`thermal_alarm_o`/`thermal_shutdown_o`/`thermal_throttle` 永不触发。**热保护实际失效**。`failsafe_combined` 中的 `thermal_shutdown_o` 分量永远为 0。
- **GJB 违反**: GJB 546A §4.2(安全功能默认使能且基于真实输入)、GJB 5435 §5.5(故障注入防护——温度 Glitch 检测失效)
- **闭环验证回归**: CRT-107 闭环声明"temp_sensor_i 真实信号连接"为虚假声明。
- **修复建议**: `.temp_i(temp_sensor_i)`。

### P1 级(严重影响,需在本次评审里程碑内修复)

#### P1-001:看门狗心跳硬编码为 0,无心跳源连接

- **位置**: `mac_10g_top.sv:792`(`.heartbeat_i(1'b0)`)
- **现象**: `wdt_hb_monitor.heartbeat_i` 硬编码为 `1'b0`,顶层无 heartbeat 输入端口。
- **影响**: 超时计数器永不复位,约 0.8s(@156.25MHz)后 `wdt_timeout_o` 永久置位。看门狗从"异常检测"退化为"必然超时"。
- **GJB 违反**: GJB 5435 §5.2(安全功能默认使能但须有效)、GJB 7400 §6.3(可靠性监控)
- **修复建议**: 增加 heartbeat 顶层输入端口(接软件/系统心跳),或从 `mac_core_10g` 的帧处理活动派生心跳。

#### P1-002:failsafe_combined 死逻辑,WDT/热关断未接入 Failsafe 输出或中断

- **位置**: `mac_10g_top.sv:904-905`(声明赋值但无引用)、`mac_10g_top.sv:901`(`failsafe_o` 不含 WDT/热)、`mac_10g_top.sv:713-722`(`intr_sources` 不含 WDT/热)
- **现象**: `failsafe_combined` 计算后未连接至任何输出端口或中断源。`failsafe_o` 仅含 `clk_mon_failsafe | clk_lost_o | sec_fault_o`。
- **影响**: 看门狗超时和热关断事件无法通过综合故障指示上报系统,也不产生中断。系统只能通过单独轮询 `wdt_timeout_o`/`thermal_shutdown_o` 端口获知。
- **GJB 违反**: GJB 5435 §5.1(安全相关输出必须可达系统级响应通路)
- **修复建议**: 将 `failsafe_combined` 接入 `failsafe_o`,或将 `wdt_timeout_o`/`thermal_shutdown_o` 接入 `intr_sources`。

#### P1-003:ISS-010/ISS-012 闭环声明"运行时 CSR 配置已具备"不成立

- **位置**: `mac_10g_top.sv:815-818`(热阈值硬编码)、`mac_10g_top.sv:793-795`(WDT 参数硬编码)、`csr_reg_map.sv`(无热/WDT CSR 区域)
- **现象**: Issue_Log 声明 ISS-010/ISS-012 Deferred 且"运行时 CSR 配置已具备",但 `csr_reg_map.sv` 中不存在热保护(0x618-0x624)和 WDT(0x610)CSR 区域,顶层以硬编码常量连接。
- **影响**: 闭环声明误导后续评审,Deferred 状态的依据(运行时可配)不成立。板级热测试后无法通过 CSR 调整阈值,必须重新综合。
- **GJB 违反**: GJB 5000B PMC(闭环状态与实际不符)
- **修复建议**: 在 `csr_reg_map` 增加热保护/WDT CSR 区域并连接至模块输入,或修正 Issue_Log 闭环声明为"运行时 CSR 配置待 Phase 2 实现"。

#### P1-004:promiscuous 模式硬编码开启,MAC 地址过滤被旁路

- **位置**: `mac_10g_top.sv:341`(`.promiscuous_i(1'b1)`)
- **现象**: MAC 核 promiscuous 模式硬编码为开启,所有帧无条件接收。
- **影响**: MAC 地址过滤逻辑(虽已从 CSR 经 CDC 正确连接)被旁路,任何网络帧可进入系统数据通路。违反信息流安全"默认拒绝"原则。
- **GJB 违反**: GJB 5435 信息流安全(最小化原则)
- **修复建议**: `promiscuous_i` 接 CSR 配置位(默认 `1'b0`)。

### P2 级(非阻塞,建议后续修复)

#### P2-001:安全关键地址范围未覆盖 MAC 过滤寄存器

- **位置**: `axi_lite_if.sv:78`(`is_sec_critical` 仅覆盖 0x000-0x1FF)
- **现象**: MAC 地址过滤寄存器(0x600-0x60F)不在 boot_locked 写保护范围内。
- **影响**: boot_locked 时仍可修改 MAC 过滤配置(当前因 promiscuous=1 风险暂不显现)。
- **修复建议**: 扩展 `is_sec_critical` 覆盖 0x600-0x60F。

#### P2-002:解锁码无尝试次数限制,存在暴力破解风险

- **位置**: `sec_boot_protect.sv:148`(`unlock_match = (sec_unlock_data_i == UNLOCK_CODE)`)
- **现象**: 解锁码为 32-bit 等值比较,无尝试次数限制/锁定机制。攻击者可反复写入暴力枚举 2^32 种可能。
- **影响**: 虽 2^32 次写操作需较长时间,但无锁定机制不符合高安全等级要求。
- **修复建议**: 增加尝试计数器,超过阈值(如 3 次)后触发 `TAMPER_LOCK`。

#### P2-003:运行时解锁为永久态,无时间窗口/重锁定机制

- **位置**: `sec_boot_protect.sv:150-163`(`runtime_unlocked` 一旦置 1 保持到复位)
- **现象**: 解锁后安全关键寄存器永久可写,直到复位或篡改触发。
- **影响**: 解锁后若 CSR 被攻破,安全配置可被任意修改且不会自动恢复锁定。
- **修复建议**: 增加解锁时间窗口(如 N 个时钟周期后自动重锁定)。

#### P2-004:顶层 SVA 引用未声明信号,安全相关断言可能未运行

- **位置**: `mac_10g_top.sv:920-921`(`axi_rst_n`)、`mac_10g_top.sv:932/947/956`(`axi_rst_n`)
- **现象**: SVA 断言引用 `axi_rst_n` 和 `gt_rst_n`,但模块仅声明 `s_axi_rst_n`(line 151),`gt_rst_n` 已按 MI-052-G 移除。这些 SVA 在 XSim 下会编译失败或引用 X 值。
- **影响**: 顶层集成级 SVA 断言(含安全相关)可能未实际执行,安全验证覆盖存在盲区。
- **修复建议**: 将 `axi_rst_n` 改为 `s_axi_rst_n`,移除 `gt_rst_n` 相关断言。

#### P2-005:TC4 未端到端验证解锁链路

- **位置**: `tb_axi_lite_mi056.sv:306-318`(TC4 直接拉低 `boot_locked_i` 模拟解锁)
- **现象**: TC4 通过直接置 `boot_locked_i=0` 模拟解锁,未验证"写解锁码→sec_boot_protect 解锁→boot_locked_o=0"完整链路。
- **影响**: 解锁码写入至 `sec_boot_protect.runtime_unlocked` 的端到路径未测试。
- **修复建议**: 增加端到端 TB,实例化 `sec_boot_protect` + `axi_lite_if`,验证写 0xFF0=SEC_UNLOCK_CODE 后 `boot_locked_o` 变化。

#### P2-006:统计清零写使能硬编码关闭

- **位置**: `mac_10g_top.sv:759`(`.csr_wr_en(1'b0)`)
- **现象**: `stats_collector.csr_wr_en` 硬编码为 `1'b0`,统计计数器无法通过 CSR 清零。CRT-107 声称的"csr_stats_wr_en"连接未实现。
- **影响**: 统计计数器只能递增无法复位,长时间运行后溢出。`csr_reg_map` 已预留 `stats_csr_wr_en_o` 但未连接至顶层。
- **修复建议**: 将 `csr_reg_map.stats_csr_wr_en_o` 经 CDC 连接至 `stats_collector.csr_wr_en`。

---

## 四、评审结论

### 4.1 结论:**反对通过**(附条件修复后可重审)

### 4.2 理由

TR-2026-003 安全闭环(CRT-105/CRT-107)在**模块级**实现有效且验证完备,但**顶层集成层**存在 2 项 P0 级回归,直接导致 CRT-107 闭环声明失效:

1. **P0-001(解锁码明文覆盖)**: `mac_10g_top.sv:873` 以明文 `0x5EC4_A001` 覆盖 `UNLOCK_CODE` 参数,使 CRT-107 的 KEY^MASK 混淆存储在集成层完全失效。这是对已闭环 CRT-107 的直接回归,表明 TR-2026-003 闭环验证未覆盖顶层参数覆盖路径。

2. **P0-002(热保护温度硬编码)**: `mac_10g_top.sv:814` 将 `thermal_protect.temp_i` 硬编码为 25°C,`temp_sensor_i` 端口悬空,热保护实际失效。CRT-107 闭环声明"temp_sensor_i 真实信号连接"为虚假声明。

此外,P1 级问题(failsafe_combined 死逻辑、看门狗心跳硬编码、ISS-010/012 闭环声明不实、promiscuous 硬编码)表明安全信号集成存在系统性缺陷,多处的"真实信号连接"声明与实际代码不符。

### 4.3 通过条件(修复后重审)

本次评审**反对通过**,但以下 P0 项修复后可进入快速重审流程(无需全量复审):

| 优先级 | 问题编号 | 修复项 | 验证方法 |
|--------|---------|--------|---------|
| **P0(必须)** | P0-001 | 移除 `mac_10g_top.sv:873` 的 `.UNLOCK_CODE(32'h5EC4_A001)` 覆盖 | grep 确认无明文;综合确认引用 `SEC_UNLOCK_CODE` |
| **P0(必须)** | P0-002 | `mac_10g_top.sv:814` 改为 `.temp_i(temp_sensor_i)` | grep 确认 `temp_sensor_i` 被引用;TB 注入高温验证告警触发 |
| **P1(本次里程碑)** | P1-001 | 增加 heartbeat 输入端口或内部心跳源 | TB 验证心跳到达后 wdt_timeout 清除 |
| **P1(本次里程碑)** | P1-002 | `failsafe_combined` 接入 `failsafe_o` 或 `intr_sources` | 确认 WDT/热事件可达系统级响应 |
| **P1(本次里程碑)** | P1-003 | 修正 Issue_Log ISS-010/012 闭环声明,或补齐 CSR 配置路径 | 文档与代码一致性审查 |
| **P1(本次里程碑)** | P1-004 | `promiscuous_i` 接 CSR 配置位(默认关闭) | TB 验证默认拒绝非匹配帧 |
| **P2(后续)** | P2-001~006 | 按优先级后续修复 | — |

### 4.4 持续有效项确认

以下 TR-2026-003 闭环项经验证**持续有效**:
- CRT-105 SLVERR 锁存机制(axi_lite_if.sv 模块级):`wr_err_latched` + 读通道 `ar_unmapped`/`aw_unmapped` 检测实现正确,6/6 TB PASS。
- CRT-107 解锁码集中化(mac_10g_pkg.sv + sec_boot_protect.sv 默认参数 + axi_lite_if.sv):模块级引用 `SEC_UNLOCK_CODE` 正确(仅顶层覆盖为回归)。
- 安全启动 FSM(sec_boot_protect.sv):`BOOT_LOCK→BOOT_WAIT→BOOT_OK` + `TAMPER_LOCK` 实现完备,SVA 5 条覆盖。
- MDIO 写保护(mdio_master_45.sv + mac_10g_top.sv):事务级 `wr_protect_en_i` 双重保护有效。
- CDC 安全(clock_monitor ASYNC_REG + 多处 3-FF 同步器):符合 GJB 7400 深度防御。

### 4.5 建议

1. **强化闭环验证流程**: TR-2026-003 闭环仅验证模块级,未检查顶层实例化参数覆盖和端口连接,导致 P0 回归。建议后续闭环验证增加"顶层集成连接审查"检查项。
2. **Issue_Log 真实性审查**: ISS-010/ISS-012 闭环声明与代码不符,建议对全部 Deferred 项进行代码级核实。
3. **Phase 2 安全优先级**: bitstream AES-256 加密和 RSA 签名引导应列为 Phase 2 首要待办,当前 XOR 混淆在明文 bitstream 下无实际保护意义。

---

> **评审人(安全专家)签字**: ____________________
> **日期**: 2026-08-13
> **评审状态**: 反对通过(待 P0 修复后重审)
