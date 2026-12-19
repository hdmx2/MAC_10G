# MAC_10G IP 核 安全审查报告（静态审查）

| 项目 | 内容 |
|------|------|
| 审查对象 | MAC_10G（GitHub hdmx2/MAC_10G，默认分支 master，当前检出 `64b02cc`） |
| 审查范围 | `rtl/`（49 个 SV 源文件）、`constraints/`、`docs/` 安全相关文档、仓库敏感信息与第三方依赖 |
| 审查方式 | 只读静态审查（无 Vivado/仿真器，未编译、未仿真、未修改任何文件） |
| 审查日期 | 2026-12-20 |
| 依据 | GJB 5435 / GJB 546A / GJB 7400 / GJB 9001C 7.5.3 / GJB 438C |
| 交付物性质 | 新增审查报告（未跟踪文件），供架构师/开发工程师整改使用，不建议直接提交 |

---

## 一、结论摘要

RTL 中**确实存在**安全启动、防篡改、电压/时钟/温度故障检测、AXI-Lite/MDIO 写保护等模块（`rtl/mgmt/sec_boot_protect.sv`、`rtl/interface/axi_lite_if.sv`、`rtl/mgmt/mdio_master_45.sv` 等），这一点与 `docs/Security_Design_Spec.md` 的"已实现"声明基本一致。但静态审查发现 **4 项高风险**问题，核心是**安全机制之间的连接与地址译码层面失效**：中断通路（包含 failsafe 上报）完全不通、AXI-Lite 访问控制可被并发读写绕过、运行时安全关键寄存器实际无写保护（解锁码机制不参与门控）、MAC 地址过滤配置通路被地址守卫拒绝。

即：**模块级"有实现"，集成级"未生效"**。`docs/Security_Design_Spec.md` §6 的 CRT-010 / SEC-CRT-003 闭环声明在集成层面不能成立，建议不认可该闭环。

| 等级 | 数量 | 概要 |
|------|------|------|
| 高 | 4 | 中断通路失效；AXI 写保护可绕过；运行时写保护/解锁码失效；MAC 地址过滤配置不可达 |
| 中 | 9 | 安全状态与审计不可观测；安全输入无同步器（XDC 声明与实现不符）；安全启动仅单比特外部信任；failsafe 仅告警引脚；过温阈值与文档不一致且 TX/RX 默认使能违背 PRD；统计计数器不可清零；CSR 控制位空转与影子 CSR 无门控；文档与实现大面积不一致；RX 满丢帧静默 |
| 低 | 7 | 解锁码仍以源码形态公开；拒绝访问仅记最近一次；读通道未映射判定用实时地址；时钟门控未接入；仓库内部路径与生成物污染；第三方原语无 license 声明、行为模型为死代码；多比特准静态配置直接同步 |

---

## 二、高风险（高）

### H-1 中断控制器地址译码不匹配，`mac_irq_o` 恒为 0，failsafe 事件无法上报 PS

- **证据**
  - `rtl/mgmt/intr_ctrl.sv:43-46`：`ADDR_STATUS/ENABLE/SET/CLEAR = 32'h000/0x004/0x008/0x00C`（相对偏移）
  - `rtl/mgmt/intr_ctrl.sv:51-54`：所有命中判定均用 `csr_addr == 32'h0xx`
  - `rtl/mgmt/csr_reg_map.sv:286`：`assign intr_csr_addr_o = {20'h0, bus_addr};` → 实际送入 `0x300-0x3FF`
  - `rtl/top/mac_10g_top.sv:779`：`.csr_addr(csr_intr_addr)`；`:782`：`.intr_out(mac_irq_o)`
  - `rtl/mgmt/intr_ctrl.sv:86,94-95,102`：`enable` 复位为 0 且仅由 `0x004` 写命中更新 → 永远为 0；`intr_out = |(status & enable)` 恒为 0
- **影响**：`0x300-0x3FF` 的写操作同时落到 `csr_reg_map` 内的本地影子寄存器（`csr_reg_map.sv:268-281`），软件写 `0x304` 后回读"看起来已使能"，但 `intr_ctrl` 内部使能始终为 0。**所有中断（含 `failsafe_combined` 的 bit[6]、link down、hi_ber、rx_lol）都无法到达 PS**（`mac_10g_top.sv:760-769`）。同时 `0x300` 读回的是软件可写的影子状态（`csr_reg_map.sv:276`），存在"伪造中断状态"的可能。GJB 5435 §5.1"安全相关输出必须可达系统级响应通路"不成立。
- **建议**：在 `csr_reg_map` 中把子模块地址统一为相对偏移（`bus_addr[7:0]`）后再下发，或让 `intr_ctrl` 按 `0x300-0x3FF` 译码；删除 `csr_reg_map` 内重复的 `intr_status_reg/intr_enable_reg`（双寄存器文件是本次失效根因）；补顶层端到端 TB：置 `intr_src_i[6]` → 写 `0x304` 使能 → 断言 `mac_irq_o=1`。

### H-2 AXI-Lite 并发读写导致写地址被读地址替换，可绕过 `boot_locked` 写保护

- **证据**
  - `rtl/interface/axi_lite_if.sv:210`：`assign reg_addr = (rd_state == READ) ? s_axi_araddr : s_axi_awaddr;`（读写共用一个地址总线）
  - `rtl/interface/axi_lite_if.sv:211`：`reg_wr_en = (wr_state == WRITE) && !write_err`（与读状态无关）
  - `rtl/interface/axi_lite_if.sv:114-117`：`is_sec_critical = awaddr[11:8] <= 4'h1`，`write_denied = boot_locked_i && is_sec_critical && !is_unlock_write`
- **影响**：AXI4-Lite 的读、写通道相互独立，主设备可合法并发。若 `boot_locked_i=1` 期间对一个**非安全区**地址（如 `0x200` MDIO_CTRL 或 `0x400` STATS）发起写、同时对一个**安全区**地址（如 `0x000` PCS_CTRL）发起读且读等待 ack（STATS 读经 CDC 桥，窗口可达多拍，`mac_10g_top.sv:595-596`），则 `write_denied=0` 而 `reg_addr=araddr` → **写数据被写入被保护的安全关键寄存器**。这是启动锁定写保护唯一的旁路点，属于访问控制绕过。
- **建议**：`csr_reg_map` 侧增加读写地址分离端口（`wr_addr`/`rd_addr`），或锁存写地址（`awaddr` 在 IDLE 握手时锁存）；同时对 `reg_wr_en` 增加"`wr_state` 与读状态互斥"约束；补断言：`reg_wr_en |-> (reg_addr == awaddr_latched)`。

### H-3 安全关键寄存器在正常运行期无写保护，解锁码机制不参与门控

- **证据**
  - `rtl/mgmt/sec_boot_protect.sv:169`：`assign boot_locked_o = (boot_state != BOOT_OK) || (boot_state == TAMPER_LOCK);` → 进入 `BOOT_OK` 后 `boot_locked_o=0`
  - `rtl/interface/axi_lite_if.sv:117`：写保护条件仅为 `boot_locked_i`
  - `rtl/mgmt/sec_boot_protect.sv:150-163`：`runtime_unlocked` 只在 `BOOT_OK` 且解锁码匹配时置 1，但**只输出到状态位 `[5]`**（`:202`），未接入任何写门控
  - `rtl/top/mac_10g_top.sv:943-944`：`sec_unlock_wr/sec_unlock_data` 只送 `sec_boot_protect`，`boot_locked_o` 只送 `axi_lite_if`/`mdio_master_45`
- **影响**：文档 `docs/Security_Design_Spec.md:152,207` 声明"写 `0xFF0` 解锁码后方可写安全关键寄存器"，**实际不成立**——启动完成后 PCS/PMA（`0x000-0x1FF`）与 MDIO（`mdio_master_45.sv:28,109,141-146`）对任意 AXI 主设备完全可写，无需解锁码；解锁码写入除了置一个只读状态位外没有任何效果。任何拿到 AXI 访问权的软件或外设都可在运行期改写 PCS/PMA/PHY 配置（例：`mdio_master_45` 允许运行期改写外部 PHY 寄存器），构成配置篡改与链路 DoS 面。
- **建议**：把 `runtime_unlocked` 纳入门控：`write_denied = is_sec_critical && (boot_locked_i || !runtime_unlocked)`，并让 MDIO 写保护使用同一条件；解锁状态建议增加自动超时（如 N ms 后自动回锁）与 `sec_status` 可见性；同时修正 `sec_boot_protect.sv:239-242` 的断言（当前 `boot_locked_o |-> !runtime_unlocked` 恒真，未验证真实门控）。

### H-4 MAC 地址过滤配置寄存器（0x600 区）被 AXI 地址守卫拒绝，地址过滤配置通路不可用

- **证据**
  - `rtl/mgmt/csr_reg_map.sv:80,201-223`：实现 `0x600-0x60F` MAC 地址/哈希表寄存器，并输出 `mac_addr_o/hash_table_o`
  - `rtl/interface/axi_lite_if.sv:122-125`：`aw_unmapped = !(awaddr[11:8] <= 4'h1 || (awaddr[11:8]>=4'h2 && <=4'h5) || awaddr==0xFF0)`；`ar_unmapped = !(araddr[11:8] <= 4'h5)` → **`0x6xx` 读写均被判为未映射**
  - `rtl/top/mac_10g_top.sv:347,354-355`：`promiscuous_i=0`、`mac_addr_i(mac_addr_xgmii)`、`hash_table_i(hash_table_xgmii)`
- **影响**：`mac_addr_o` 永远保持复位值 0，`addr_filter_10g.sv:92-97` 的单播精确比较恒不成立、`hash_hit` 恒 0（哈希表全 0）。因此**非混杂模式下只剩广播帧能通过**，本站单播帧全部被丢弃；同时 `MI-059-C3 / P2-017`（`mac_10g_top.sv:353`）与 `MI-060-B / CRT-202`（`:347`）声称的"地址过滤可配置、安全默认非混杂"在集成层不成立。写访问还会收到 SLVERR，驱动侧难以定位。
- **建议**：把 `0x6xx` 纳入 `axi_lite_if` 的映射范围（并把它纳入安全关键区判定，或明确其可写策略）；统一地址映射为**单一权威表**并在 `docs/CSR_Register_Map.md` 中登记；补 TB：写 `MAC_ADDR_LOW/HIGH` → 回读一致 → 注入目标单播帧 → 期望 `pass_o=1`。

---

## 三、中风险（中）

### M-1 安全状态与访问审计完全不对外暴露（`sec_status` / `sec_access_denied` / `mdio_wr_denied` 悬空）

- **证据**：`rtl/top/mac_10g_top.sv:586,630`（`sec_access_denied` 仅声明并连到端口）、`:717,731`（`mdio_wr_denied` 同类）、`:930,949`（`sec_status` 只连到 `sec_boot_protect` 输出，无任何消费者）；`rtl/mgmt/csr_reg_map.sv:11-61` 端口列表**没有任何安全状态输入**，也不译码 `0xF00/0xFF0`。
- **影响**：`boot_locked / tamper_alarm / glitch_alarm / sec_fault / runtime_unlocked` 等状态位软件不可读，解 TODO；非法写被拒后只有一次性的组合指示，无计数、无中断、无寄存器，事后无法审计"谁在何时试图越权写"。与 `docs/Security_Design_Spec.md:184-208`（sec_status 位定义、0xFF0 解锁寄存器）声明不一致。
- **建议**：在 `csr_reg_map` 增加 `0xF00 SEC_STATUS`（RO，接 `sec_status`）与 `0xF04 SEC_AUDIT`（拒访计数器 + 最近拒访地址）；把 `sec_access_denied_o`、`mdio_wr_denied_o` 做脉冲合并计数并接入 `intr_ctrl` 的一个中断源；同步更新 `docs/CSR_Register_Map.md`。

### M-2 安全输入端口无同步器，而 XDC 注释声明"已有同步逻辑"

- **证据**：`constraints/mac_10g.xdc:166-188`（`cfg_done_i / sec_boot_ok_i / tamper_detect_i / vccint_alarm_i / vccaux_alarm_i / temp_sensor_i[*] / heartbeat_i` 全部 `set_false_path -from`，注释 `:166` 写"sec_boot_protect 内部已有同步逻辑"）；实际 `rtl/mgmt/sec_boot_protect.sv:128-142` 为单级 `always_ff` 直接采样，`:82-88` 状态机同样直接使用；`rtl/top/mac_10g_top.sv:938-942`、`:874`（`temp_sensor_i` 16 bit 直入 `s_axi_aclk` 域）、`:839`（`heartbeat_i` 直入 `xgmii_clk` 域）均无 `cdc_sync_2ff`。
- **影响**：异步告警/温度/心跳信号直接进入单级寄存器，存在亚稳态传播；`temp_sensor_i` 为 16 位并行总线，多比特偏斜可产生瞬时错误温度值（可能误触发/漏触发关断）；`tamper_detect_i` 脉宽小于一个 `s_axi_aclk` 周期时会漏检（安全告警丢失）。约束与实现相互矛盾的声明本身也是审计缺陷。
- **建议**：对 1 bit 安全输入加 2~3 级同步器（`cdc_sync_2ff` 已在库内）；对 `temp_sensor_i` 采用握手或"信号稳定 ≥N 周期"后再更新的准静态同步（或由板级传感器寄存器经 AXI 读取，避免并行总线跨域）；修正 XDC 注释使其与 RTL 一致。

### M-3 安全启动仅依赖单比特外部信号（fail-open），篡改证据不持久

- **证据**：`rtl/mgmt/sec_boot_protect.sv:100-109`（`if (cfg_done_i && sec_boot_ok_i) → BOOT_OK`）；`rtl/top/mac_10g_top.sv:119-123`（两信号均为顶层输入，无内部校验、无握手、无超时）；`sec_boot_protect.sv:128-142`（`tamper_latched/glitch_latched` 仅存于易失寄存器，`:83-85` 复位即清）。
- **影响**：RTL 内没有任何完整性校验能力（无哈希/签名/挑战应答），"安全启动校验通过"完全等价于一根外部高电平线；该信号若悬空/被上拉/被驱动为常高，则启动校验**默认通过**（fail-open），与 GJB 546A"安全功能默认安全"方向相反。篡改锁定 `TAMPER_LOCK` 与告警锁存均可被一次 `rst_n` 清除，无法作为事后取证证据。
- **建议**：明确该信号的信任来源（PS/PMU 侧 secure boot 结果）并在 `Integration_Guide` 中强制要求"未校验时驱动为 0"，RTL 侧增加 `sec_boot_ok_i` 有效窗口/超时（例如 `cfg_done` 后 N 周期内未收到则进入 `TAMPER_LOCK`）；篡改证据持久化依赖器件级（BBRAM/eFUSE/Tamper Monitor 锁存），需在 Phase 2 器件配置中落实，RTL 侧至少把 `TAMPER_LOCK` 状态经 `sec_status` 与中断对外暴露（见 M-1）。

### M-4 Failsafe 只有对外引脚，篡改/故障后数据面继续收发；WDT 无复位动作

- **证据**：`rtl/top/mac_10g_top.sv:964-965`（`failsafe_o` 仅由若干标志 OR 后送输出端口）、`:859`（`failsafe_combined` 仅作中断源）；`rtl/mgmt/wdt_hb_monitor.sv:20`（`ctrl_i` 声明后**全文未使用**）、`:62-69`（仅置 `wdt_timeout` 标志，无复位输出）；`rtl/mgmt/sec_boot_protect.sv:169`（篡改后仅锁写）。
- **影响**：篡改触发后 TX/RX 数据通路、PCS/PMA、MDIO 读操作继续工作；看门狗超时只点亮一根引脚，未产生任何内部复位或业务停止动作；`PRD S-002.1`（`docs/PRD_10G_MAC_IP.md:643`）"WDT 复位使能默认 1"**未实现**（`ctrl_i` 无效）。若板级未把 `failsafe_o` 接入复位/断电，则安全响应链断裂。
- **建议**：明确 failsafe 的系统级落点（板级 PMIC 断电 / PS 复位 / 数据面闸门），RTL 侧可增加 `failsafe_o` → TX/RX 使能强制拉低（fail-closed）的本地动作；实现或删除 `ctrl_i`（reset_en），避免文档与实现不一致。

### M-5 过温阈值与安全规格不一致；PRD"TX/RX 默认禁止"未实现

- **证据**：`rtl/top/mac_10g_top.sv:866-882`（实例化 `thresh_high_i=850`、`thresh_low_i=700`、`thresh_crit_i=1000`，即 70/85/100 °C；参数 `TEMP_ALARM/TEMP_CRIT/TEMP_RECOVER` 被端口覆盖后失效）；`docs/Security_Design_Spec.md:138-140`（关断 95 °C、迟滞 10 °C）；`docs/PRD_10G_MAC_IP.md:646`（`S-002.4` TX/RX 默认禁止，需软件使能）对比 `rtl/top/mac_10g_top.sv:342-343`（`tx_enable_i=1'b1`、`rx_enable_i=1'b1` 硬连，且无 CSR 使能通路）。
- **影响**：实际关断点 100 °C 高于规格 95 °C（安全裕度收窄 5 °C）；设备上电即开启收发，未经软件使能即可接收/转发帧，与 PRD S-002.4 及"启动校验完成前不放行业务"的安全意图冲突。另 `thermal_protect.sv:138-141` 断言 `throttle_o |-> alarm_o` 与 70<85 的实际阈值关系矛盾（仿真必然误报，掩盖真实告警）。
- **建议**：由 CSR 统一下发阈值并与规格/PRD 对齐（或修正文档）；TX/RX 使能改为 CSR 可配、复位默认 0，并在 `BOOT_OK` 后由软件显式开启；修正该断言为 `alarm_o |-> (temp >= thresh_high)` 之类的真实不变式。

### M-6 统计/审计计数器不可清零、无溢出标志，统计写使能输出悬空

- **证据**：`rtl/mgmt/csr_reg_map.sv:34`（`stats_csr_wr_en_o` 仅声明，**全文无赋值**，顶层也未连接，`mac_10g_top.sv:656-693` 实例化列表无该端口）；`rtl/top/mac_10g_top.sv:806`（`stats_collector.csr_wr_en = 1'b0`，注释"计数清零暂不启用"）；`rtl/mgmt/stats_collector.sv:22`（`csr_wr_en` 端口在模块内未被使用）；`stats_collector.sv:165-187`（64 bit 自由计数，无饱和/溢出标志）。
- **影响**：`MI-056 P0-019`"统计清零写使能"未落地；错误计数（invalid block / hi_ber / lock_loss）无法按会话清零，长期运行回绕后审计数据不可解释；与 `PRD T-003`（计数器可读性与快照）配套的清零语义缺失。
- **建议**：补 `0x5F8 STATS_CLEAR`（写 1 清零）通路并在 CDC 桥中加入写命令通道；增加 `STATS_OVERFLOW` 粘滞标志并接入中断；删除或实现 `stats_csr_wr_en_o`（悬空输出应清理）。

### M-7 PCS_CTRL/PMA_CTRL 写入无任何效果；调试/旁路通路未实现或未受控

- **证据**：`rtl/mgmt/csr_reg_map.sv:143-149,172-185`（`pcs_regs[0]/pma_regs[0]` 仅存储与回读，**无任何输出端口**驱动 PCS/PMA）；`rtl/top/mac_10g_top.sv:432`（`.loopback_i(2'b00)` 常量）；`rtl/mgmt/pcs_csr_if.sv:365-400`（另一套 CSR 实现，含 `bypass_scrambler`、`bypass_gearbox`、`force_hi_ber`、`tx_disable/rx_disable`、`soft_reset`、`loopback_mode` 等强力控制，但**仅被 `sim/tb_mgmt/tb_pcs_csr_if.sv` 使用，未集成**，且模块内无任何 `boot_locked` 门控）。
- **影响**：当前写入 `0x000`/`0x100` 会被 ACK 但不产生任何硬件行为（"看似可控、实际空转"），易使集成方误判；`PRD T-002`（环回模式经 CSR 配置）**未实现**。风险点在于 `pcs_csr_if` 这类影子 CSR：一旦被复用到顶层（关闭扰码/强制 hi_ber/软复位都属于单点瘫痪链路的能力），将直接引入无门控的调试攻击面。
- **建议**：明确 `PCS_CTRL/PMA_CTRL` 的处置（实现 + 纳入 `boot_locked`/解锁门控，或删除并在寄存器手册标注"保留"）；对 `pcs_csr_if` 做出取舍：删除或在集成时同步接入访问控制与审计。

### M-8 文档与实现大面积不一致（寄存器映射、安全端口、安全闭环声明）

- **证据**
  - `docs/User_Manual_10G_MAC_IP.md:202-343` 描述的寄存器映射（`0x400 MAC_CONTROL`、`0x520 MDIO_CTRL`、`0x6A0 PCS_STATUS`、`0xA04 IRQ_CLEAR`/`0xA44 WDT_CTRL`、`0xE00 DEBUG_CONTROL`、`0xE04 LOOPBACK_MODE`、CAM `0x420-0x51F`）与 RTL（`rtl/mgmt/csr_reg_map.sv:66-80`：PCS `0x000`、PMA `0x100`、MDIO `0x200`、INTR `0x300`、STATS `0x400-0x5FF`、MAC `0x600`）**几乎无交集**；`0xA40-0xA7F`、`0xE00-0xFFF` 在 RTL 中不存在（访问将返回 SLVERR）。
  - `docs/Integration_Guide_10G_MAC_IP.md` 与 `User_Manual` 均**未出现** `cfg_done_i/sec_boot_ok_i/tamper_detect_i/vccint_alarm_i/vccaux_alarm_i/boot_locked_o/sec_fault_o/failsafe_o/0xFF0` 任何一处（grep 无匹配），而这些都是顶层端口。
  - `docs/CSR_Register_Map.md` 无 `0xF00/0xFF0` 安全寄存器条目，与 `docs/Security_Design_Spec.md:184-208` 冲突。
- **影响**：集成方按用户手册接线/写寄存器将得到 SLVERR 或空转寄存器；安全端口未文档化极易悬空（叠加 M-3 的 fail-open 后，"安全启动校验"可能根本未被任何信号驱动）；文档间自相矛盾使 GJB 9001C 7.5.3 成文信息控制与 GJB 438C 交付要求不满足。
- **建议**：以 RTL 为唯一权威，重写 `docs/CSR_Register_Map.md` 与 `User_Manual` §4 寄存器章节；在 `Integration_Guide` 增加"安全端口连接要求"表（含未使用时的推荐接法）；删改 `Security_Design_Spec` 中与实现不符的"✅"条目（见第四节）。

### M-9 RX FIFO 满时静默丢拍、`axis_tready` 恒 1，无丢帧计数与告警

- **证据**：`rtl/top/mac_10g_top.sv:274`（`rx_fifo_wr_en = mac_rx_axis_tvalid && !rx_fifo_full`，满即丢，无记录）、`:335`（`.axis_tready_i(1'b1)` 恒就绪，MAC→FIFO 无背压）；`rtl/top/mac_10g_top.sv:799-802`（统计只统计 PCS block，不含 FIFO 丢帧）。
- **影响**：队列满时可能丢失帧内某一拍（含承载 `tlast` 的末拍），下游 `axis_if_rx` 会出现帧拼接/无 `tlast` 的畸形流（`axis_if_rx.sv:53-72`），且无任何计数器或中断记录丢弃事件；属于可被对端高速注流触发的可用性/数据完整性缺陷，且不可审计。
- **建议**：增加 `rx_fifo_drop_cnt` 与 `rx_fifo_overflow` 中断源；`tlast` 丢失时主动插入错误标记或整帧丢弃（避免帧拼接）；必要时向 MAC 侧回压（`axis_tready` 参与流控）而非丢弃。

---

## 四、低风险（低）

| 编号 | 问题 | 证据 | 说明与建议 |
|------|------|------|-----------|
| L-1 | 解锁码以源码/文档形态公开，XOR 混淆不具防护力 | `rtl/mac/mac_10g_pkg.sv:20-22`；`docs/Lessons_Learned_TR-2026-003.md:260-273`、`docs/GJB_Review_TR-2026-004/Role_Sec_TR-2026-004.md:67-71` 等仍含明文换算过程 | 与 TR-2026-004/005 既有结论一致（Phase 2 bitstream 加密前可接受），但**文档中持续保留"KEY^MASK=明文"的换算说明**，等于把密钥写在文档里；且综合后 netlist 可提取常量。建议文档只保留"集中定义于 pkg"的表述，删除等式与常数值；解锁码本身应由板级/PS 提供或纳入加密 bitstream |
| L-2 | 拒访审计仅记最近一次、无清零、无计数 | `rtl/interface/axi_lite_if.sv:145-160` | `denied_r` 一旦置 1 永不清除，无 CSR 可读；建议并入 M-1 的 SEC_AUDIT 寄存器（地址 + 计数 + W1C） |
| L-3 | 读通道"未映射"判定使用实时 `araddr` | `rtl/interface/axi_lite_if.sv:125,260` | `s_axi_rresp` 在应答时重新计算，若主设备在握手后改变 `araddr`，未映射地址可能被回 OKAY；建议锁存 `araddr` 后判定 |
| L-4 | 时钟门控/高温降频未接入实际时钟 | `rtl/mgmt/clk_gate_ctrl.sv:33-39`；`rtl/top/mac_10g_top.sv:888-903`（`mac_core_clk_en/stats_clk_en/mdio_clk_en/intr_clk_en/gate_status` **均无消费者**） | `MI-050-C / MAJ-013` 的"高温降频"仅生成使能信号，无 `BUFGCE` 例化，功耗收益为零；建议接入门控单元或删除该模块/文档声明，避免功耗与热分析依据失真 |
| L-5 | 仓库敏感信息与卫生 | 703 个文件含 `C:\work\MAC_10G` 等内部路径（如 `docs/High_Level_Design.md:12-17`、`docs/Phase5_Development_Plan.md:536-540`）；根目录跟踪大量 Vivado 生成物（`*.wdb/*.log/*.jou`、`mi050_verify.xpr`）与游离文件 `&1`（内容 `The syntax of the command is incorrect.`）；`vivado_*.backup.log` 暴露完整工具调用与参数 | 未发现口令、私钥、token、内网 IP。建议统一替换内部路径为相对路径、清理生成物与 `&1`、扩展 `.gitignore` 至根目录产物；备份日志中的参数值含 `SEC_UNLOCK_ADDR` 等安全参数绑定（`vivado_14776.backup.log:978`），建议一并清理 |
| L-6 | 第三方/硬核使用合规：仅按名例化 Xilinx 原语，无 license/notice 声明；行为模型为死代码 | `rtl/pma/pma_gtys_wrapper.sv:69-122`（`ifdef BEHAVIORAL` 选择 `pma_gtys_behavioral`，但 `synth/*.tcl` 与 `sim/Makefile` 均未定义该宏，`synth/run_vivado.tcl:101` 明确只排除 SVA）；`rtl/pma/pma_gthe4_real.sv:1-21`、`rtl/pma/pma_qpll_wrapper.sv:1-13`、`rtl/top/mac_10g_top.sv:744-749`（`IOBUF`） | 未发现拷贝的 Xilinx 源码，例化 `GTHE4_CHANNEL/GTHE4_COMMON/IBUFDS_GTE4/IOBUF` 属正常原语使用，合规性依赖 Vivado 授权（属已知前提）。建议：①在 `docs/` 增加第三方依赖与授权说明（器件原语、Vivado 版本、不可综合的行为模型清单）；②明确 `BEHAVIORAL` 宏的启用方式（当前无人定义，行为模型不可达），避免"仿真用假数据"的误解 |
| L-7 | 多比特准静态配置直接 3-FF 同步，无握手 | `rtl/top/mac_10g_top.sv:698-709`（48/64 bit `cdc_sync_2ff`） | 位偏斜会造成运行期改 MAC 地址/哈希表的瞬态错配（短时丢帧或误通过）。鉴于该通路当前不可写（H-4），实际暴露面为 0；修复 H-4 时建议改为"配置影子寄存器 + 提交位 + 握手"或要求软件写后延时 |

---

## 五、安全需求 ↔ 实现对照

| 需求 | 文档位置 | 实现状态 | 证据 |
|------|---------|---------|------|
| AXI-Lite 启动期写保护（PCS/PMA） | `Security_Design_Spec.md:150-153` | 部分实现（仅 `TAMPER_LOCK`/启动窗口；运行期无保护，且有并发绕过） | `axi_lite_if.sv:114-117,210` |
| 解锁码 0xFF0 门控写权限 | `Security_Design_Spec.md:152,207` | **未实现**（写入仅置状态位） | `sec_boot_protect.sv:150-163`，`axi_lite_if.sv:115-116,216` |
| sec_status CSR 可读 | `Security_Design_Spec.md:184-199` | **未实现**（无 CSR 映射，信号悬空） | `mac_10g_top.sv:930,949`；`csr_reg_map.sv:11-61` |
| MDIO 写保护 | `Security_Design_Spec.md:155-161` | 部分实现（仅 `boot_locked` 期间；审计输出悬空） | `mdio_master_45.sv:107-111,141-146`；`mac_10g_top.sv:730-731` |
| 防篡改 → TAMPER_LOCK + 告警 | `Security_Design_Spec.md:105-114` | 实现（锁写 + 引脚），但告警不进中断，锁定可被复位清除 | `sec_boot_protect.sv:106-120,128-142`；`mac_10g_top.sv:964` |
| 电压 Glitch 检测 | `Security_Design_Spec.md:118-125` | 实现（锁存 + failsafe 引脚），输入无同步器 | `sec_boot_protect.sv:138-140`；`mac_10g_top.sv:941-942` |
| 时钟丢失 / 温度保护 | `Security_Design_Spec.md:127-140` | 实现，但温度阈值与规格不符（100 °C vs 95 °C） | `mac_10g_top.sv:866-882` |
| Failsafe 传播（GJB 5435 §5.1） | `Security_Design_Spec.md:163-178,215` | 部分实现（仅引脚 + 中断源；中断通路失效见 H-1，数据面无动作） | `mac_10g_top.sv:859,964-965`；`intr_ctrl.sv:43-54` |
| WDT 复位使能默认 1（S-002.1） | `PRD_10G_MAC_IP.md:643` | **未实现**（`ctrl_i` 未使用，无复位输出） | `wdt_hb_monitor.sv:20,62-69` |
| 过温保护默认使能（S-002.2/3） | `PRD_10G_MAC_IP.md:644-645` | 实现（`ctrl_i=4'b0111`、WDT 常开） | `mac_10g_top.sv:878,833-846` |
| TX/RX 默认禁止（S-002.4） | `PRD_10G_MAC_IP.md:646` | **未实现**（硬连 1） | `mac_10g_top.sv:342-343` |
| 中断全部默认禁止（S-002.5） | `PRD_10G_MAC_IP.md:647` | 默认值符合（使能复位 0），但中断通路本身失效 | `intr_ctrl.sv:86`；H-1 |
| RST 速率限制（S-001） | `PRD_10G_MAC_IP.md:621-632` | **未实现**（属 TCP/TOE 层，`rtl/` 无 TOE） | 全仓无相关 RTL |
| 环回/BIST 经 CSR 启动（T-001/T-002） | `PRD_10G_MAC_IP.md:664-688` | **未实现**（`loopback_i` 硬连 0，影子 CSR 未集成） | `mac_10g_top.sv:432`；`pcs_csr_if.sv:365-400` |
| 统计计数器可读/快照（T-003） | `PRD_10G_MAC_IP.md:694-701` | 部分实现（快照通路可用，清零与溢出标志缺失） | `stats_cdc_bridge.sv:139`；M-6 |

说明：RTL 中无 TCP/UDP/IP（TOE）实现，`PRD` 中 TOE 相关安全需求（如 S-001）在本次审查范围内一律标注"未实现"，不计入 MAC/PCS/PMA IP 核的安全缺陷，但需在交付边界说明中声明。

---

## 六、建议整改优先级

1. **P0（安全机制失效，先修）**：H-1 中断译码 → H-2 写地址锁存 → H-3 运行期写门控/解锁码接入 → H-4 地址映射统一。
2. **P1（可观测性与输入可靠性）**：M-1 安全状态/审计 CSR、M-2 输入同步器、M-5 阈值与 TX/RX 默认值、M-8 文档一致性（含 `User_Manual` 寄存器章节重写）。
3. **P2（能力完整性与残留风险）**：M-4 failsafe 系统落点、M-6 统计清零/溢出、M-7 CSR 空转与影子 CSR 处置、M-9 RX 丢帧审计、L-1 文档去密钥化。
4. **验收建议（回归项）**：①`boot_locked` 期间对 `0x000` 写被拒且 BRESP=SLVERR，并发读场景同样被拒；②解锁码写入后方可写 `0x000`，且超时自动回锁；③`intr_src_i[6]` 置位 + `0x304` 使能 → `mac_irq_o` 拉高；④`0x600` 写 MAC 地址成功且单播帧通过过滤；⑤`0xF00` 读到 `tamper/glitch/boot_locked` 实时值；⑥篡改后 `failsafe_o` 拉高且（若实现）业务使能关闭。

---

## 七、审查边界声明

- 本次为**静态代码/文档审查**，未运行 Vivado 2020.2、未综合、未仿真、未做时序与 CDC 实际分析，因此不排除存在只在综合/仿真中暴露的问题（如 SVA 断言误报、跨域时序违例）。
- 未评估器件级安全能力（Bitstream AES-256、RSA 签名引导、eFUSE、Tamper Monitor 配置）；`Security_Design_Spec.md:226-238` 已将其列为 Phase 2 待办，本次不作为缺陷计入，但在其完成前"安全启动"不具备真实防护力（见 M-3、L-1）。
- 未对 `sim/`、`synth/` 的 TB 与脚本做功能评审（仅抽取论证项）；未做渗透/故障注入验证。
