# MAC_10G P1-06 / P1-07 / P1-08 安全整改报告

| 项目 | 内容 |
|------|------|
| 任务 | 安全写保护范围（P1-06）、解锁码限次（P1-07）、安全启动信任根静态加固（P1-08） |
| 基线 | `64b02cc7e663c5385253dc5486fcc15072dc49f9`（master 未改动） |
| 共享基线补丁 | `remediation-base.patch`，SHA-256 `2f9d245b1a1f25a1c41eb975b752271d1756109062b705b7cd960b8c7d8d9557`（已复核一致） |
| 基线与补丁合成树 | `ba7ce8f03f69ad18d613766a13d15ecb35cbc00b`（与任务给定一致） |
| 整改分支 | `fix/p1-security`（本地分支，未推送、未打 tag、未动 master） |
| 本地提交 | `9b449eb`（应用共享基线补丁）→ `dda998e`（本次 P1-06/07/08） |
| 本次补丁 | `p1-security.patch`，SHA-256 `51a384e8cd533be7818ce62e8c3b6985b33192f89813688d2d1523adfc832657` |
| 补丁基线 | 以 `9b449eb`（64b02cc + remediation-base.patch）为父，`git apply --check` 在独立 worktree 通过 |
| 改动范围 | 4 个文件，+401 / −62；无构建产物、无二进制、无 tag |
| 工具环境 | Linux 沙箱，无 `vivado` / `xvlog` / `xelab` / `xsim` / `iverilog` / `verilator` |
| 动态结论 | **全部 NOT RUN**（未仿真、未综合、未实现、未时序、未 DRC、未上板） |

> 本报告只描述静态代码改动与静态审查结论，不构成“安全启动已通过”“时序已收敛”“上板已验证”的任何结论。

---

## 0. 结论摘要（按风险等级）

| 等级 | 结论 |
|------|------|
| **高（仍开放 / BLOCKED）** | P1-08 的镜像完整性与身份校验、OTP/BootROM 根信任、取证位掉电保持，RTL 内无法闭环，需启动规范 + 密钥存储 + OTP 策略，状态 **BLOCKED**。 |
| **高（仍开放 / BLOCKED）** | P1-07 的“固定 32-bit 解锁码”本质仍是混淆而非密钥，密钥 provisioning / OTP / 每器件唯一密钥 **BLOCKED**；RTL 侧只能做限次、锁定超时与错误上报。 |
| **中（RTL 静态已实现，待验证）** | P1-06：锁定保护范围扩展至 INTR / STATS / MAC / VLAN / STATS_CTRL，并新增显式 0xFF4 re-lock、解锁窗口超时 re-lock、错误超限强制 re-lock。 |
| **中（行为变更，需上板确认）** | P1-08 的静态部分：BOOT_OK 后 `cfg_done/sec_boot_ok` 持续失效即粘滞锁定；要求两信号在 BOOT_OK 期间为**持续有效电平**，若板级为单脉冲语义需集成适配。 |
| **低** | 静态门禁 `python3 ci/run_all.py` 为 2539 + 0 + 57 = 2596，与既有文档整改基线一致，本次未新增 finding。 |

---

## 1. P1-06 写保护范围不足 + 无 re-lock

### 1.1 改动位置

| 文件 | 位置（改后行号） | 改动 |
|------|-----------------|------|
| `rtl/interface/axi_lite_if.sv` | 104–107 | 新增输出 `sec_relock_o`（0xFF4 显式重锁）、`sec_mgmt_wr_o`（受保护区写活动，供解锁窗口续期） |
| `rtl/interface/axi_lite_if.sv` | 113–157 | `is_sec_critical` 由仅 `addr[11:8]≤1` 扩展为 PCS/PMA + INTR(0x3) + STATS(0x4/0x5) + MAC/VLAN/STATS_CTRL(0x6)；新增 `SEC_RELOCK_ADDR='hFF4`、`is_unlock_addr/is_relock_addr/unlock_code_err`，`aw_unmapped` 纳入 0xFF4 |
| `rtl/interface/axi_lite_if.sv` | 259–275 | 0xFF0/0xFF4 不再进入 CSR 寄存器文件；`sec_unlock_wr_o` 改为地址命中即上报（码值由 `sec_boot_protect` 判定）；新增 `sec_relock_o`、`sec_mgmt_wr_o` |
| `rtl/interface/axi_lite_if.sv` | 357–376 | 新增 SVA：锁定态受保护区写必须被拒；0xFF0/0xFF4 永不被安全策略拦截；未锁定时不得误拒 |
| `rtl/mgmt/sec_boot_protect.sv` | 51–58、77–79 | 新增 `UNLOCK_HOLD_CYCLES` 与输入 `sec_relock_i`、`sec_mgmt_wr_i` |
| `rtl/mgmt/sec_boot_protect.sv` | 237–250、325–345 | 解锁窗口计数（无受保护管理写则超时）；`runtime_unlocked` 增加显式重锁 / 窗口超时 / 错误超限三条 re-lock 通道 |
| `rtl/top/mac_10g_top.sv` | 961–966、1010–1016、1528–1530 | 内部连线 `sec_relock` / `sec_mgmt_wr`，仅模块间连线，**无新增顶层端口** |

### 1.2 为什么这样改

- 原实现只保护 0x000–0x1FF（PCS/PMA），MDIO 由 `mdio_master_45` 独立保护；0x300–0x6FF 在锁定态仍可写，攻击者可在启动校验完成前改写 MAC 地址过滤、VLAN、中断屏蔽与统计控制。
- 保险范围按“已映射可写区”划分，**不改变 MDIO 的既有保护点**（`wr_protect_en_i = boot_locked_o`），避免把 `mdio_wr_denied` 审计语义改成 AXI SLVERR。
- re-lock 设计为三条正交通道，且不破坏原有解锁流程：
  1. **写锁定寄存器**：0xFF4 写 bit0=1，任意状态均可写，立即清 `runtime_unlocked`；
  2. **超时**：解锁后若连续 `UNLOCK_HOLD_CYCLES`（默认 10,000,000 拍，100 MHz 下 100 ms）无受保护管理区写，自动 re-lock；任何被接受的受保护区写（`sec_mgmt_wr_i`）续期；
  3. **复位 / 离开 BOOT_OK**：既有行为保留；另加解锁码错误超限强制锁定（见 P1-07）。
- 0xFF0/0xFF4 不属于 `is_sec_critical`，因此锁定态仍可写，解锁流程不被自身写保护破坏（SVA `sec_ctrl_never_denied` 固化该性质）。

### 1.3 静态/安全审查结果

- 覆盖核对：0x000–0x6FF 内所有可写区均被覆盖（PCS/PMA、INTR、STATS、MAC/VLAN/STATS_CTRL 由 AXI 层拦截；MDIO 由既有 MDIO 层拦截）；0x700–0xFFF 与 0xFF1–0xFF3/0xFF5–0xFFF 仍按未映射返回 SLVERR。
- 0x600–0x6FF 内 0x610–0x617 为只读状态，锁定态写现在返回 SLVERR（此前为 OKAY 但被 CSR 忽略）；解锁态写仍为 OKAY 且被忽略，无功能变化。
- 组合逻辑检查：`sec_mgmt_wr_o` 依赖 `write_denied` → `boot_locked_i`，而 `boot_locked_i` 只来自寄存器输出（`boot_state/runtime_unlocked/取证位`），不构成组合环；新增计数器全部为寄存器，无 LUTLP 风险。
- 审计：被拒访问仍由既有 `denied_r`/`sec_access_denied_o`（0x614[0]）粘滞上报；本次未增加新的审计寄存器。
- **残留风险（中）**：0xFF4 是“只收紧”的控制，任何 AXI 主设备都可反复 re-lock/unlock；窗口续期可被有总线权限的攻击者维持。限次与超时只能降低暴力尝试速率，不能替代真实密钥/身份认证（见 P1-07 BLOCKED）。
- **软件集成影响（必须告知）**：启动软件现在必须在访问 INTR（含 CLEAR）、STATS_CTRL、MAC/VLAN 之前先写 0xFF0 解锁；锁定期间中断状态无法清除、中断使能无法修改（电平型中断源仍会持续拉高 IRQ，不会因“清除被拒”产生新的中断风暴）。需在集成指南中明确解锁时序。

### 1.4 仍需 Vivado 2020.2 验收

- `xvlog` 编译 4 个改动文件 + 依赖包，确认新增端口/连线无遗漏；`xelab` 顶层展开无黑盒。
- XSim 执行 `sim/tb_sec_boot_protect_mi062.sv`（新增 SC-8/SC-9）与顶层 TB，验证：解锁→受保护区可写；窗口超时后写被拒且 BRESP=SLVERR；0xFF4 写 1 后下一拍锁定；0xFF4 写 0 无副作用。
- 综合/实现：`check_timing` 组合环 = 0；DRC Critical = 0；WNS/WHS 不因新增 2 个 32-bit 计数器劣化（新增约 80 个 FF + 少量比较器，均位于 100 MHz `s_axi_aclk` 域）。
- 上板：启动软件按新顺序解锁；确认锁定期中断处理策略可接受。

---

## 2. P1-07 固定解锁码 + 无尝试限次

### 2.1 改动位置

| 文件 | 位置（改后行号） | 改动 |
|------|-----------------|------|
| `rtl/interface/axi_lite_if.sv` | 139–157、266–269 | 错误解锁码产生 `write_err` → BRESP=SLVERR（不再“静默无效”）；0xFF0 地址命中即上报，码值判定与计数下移到 `sec_boot_protect` |
| `rtl/mgmt/sec_boot_protect.sv` | 51–54 | 新增 `UNLOCK_FAIL_MAX`（默认 8）、`UNLOCK_LOCKOUT_CYCLES`（默认 10,000,000 拍） |
| `rtl/mgmt/sec_boot_protect.sv` | 141–162、204–235 | `unlock_fail_cnt` 饱和计数、`unlock_lockout` 锁定超时；锁定期间 `unlock_accept` 恒 0（正确码也拒绝）；成功解锁清零计数 |
| `rtl/mgmt/sec_boot_protect.sv` | 156–157、272–303、316–323 | 状态机与取证位清除改用 `unlock_accept`，保证锁定期间不会因“正确码”跳出 TAMPER_LOCK/BOOT_FAIL |
| `rtl/mgmt/sec_boot_protect.sv` | 374–411 | `sec_status[19]=unlock_lockout`，`[18:15]=unlock_fail_cnt`（饱和到 15），供软件读取错误上报 |
| `rtl/mgmt/sec_boot_protect.sv` | 462–470 | SVA：锁定超时期间不得接受解锁 |

### 2.2 为什么这样改

- `SEC_UNLOCK_CODE = KEY ^ MASK` 只是把常量拆成两个常量，综合后仍是固定比较值，属“混淆非密钥”。任务要求不自行发明密钥，因此**不改常量、不引入伪随机/伪密钥**，只在协议层加可静态实现的防护：
  - 错误尝试计数 + 达到上限后的锁定超时（限速暴力尝试）；
  - 错误码通过 AXI SLVERR 与 `sec_status` 双通道上报，避免“写了没反应”；
  - 锁定期间正确码也不接受，防止“先爆破、后正常解锁”掩盖尝试痕迹。
- 锁定超时选择**临时**而非永久：永久锁定可被任一 AXI 主设备用作 DoS（给定固定码且无身份认证时，永久锁定不增加实质安全性）。默认 100 ms 冷却显著降低尝试速率。
- 计数/锁定状态在复位后清零属已知残留：能控制复位的攻击者也可重置计数，这一点与固定码本身同属 BLOCKED 范围，不在此伪造“已解决”。

### 2.3 静态/安全审查结果

- 计数饱和：`unlock_fail_cnt` 为 8 bit，`FAIL_MAX` 限制在 1..255；达到阈值同拍置 `unlock_lockout`，不会回绕。
- 优先级：`unlock_lockout` > `unlock_accept` > `unlock_reject`；锁定期间不计数，避免锁定时间被后续写入无限延长（固定冷却窗口）。
- 失败码路径：AXI 层 `unlock_code_err` 令 `write_err=1`，`wr_err_latched` 在 WRITE→RESP 锁存，BRESP 稳定为 SLVERR；`sec_unlock_wr_o` 仍为单拍，`sec_boot_protect` 恰好计数一次。
- 语义核对：`sec_unlock_wr_o` 由“码匹配”改为“地址命中”，但 `sec_boot_protect` 内部所有解锁/清除动作都要求 `unlock_match`，行为等价；同时使错误码可被计数。
- **残留风险（高，BLOCKED）**：解锁码仍可从 bitstream/网表静态提取；无每器件唯一密钥、无 OTP/eFUSE、无加密 bitstream、无挑战-应答（nonce）；复位可清计数与锁定超时。以上均需要密钥管理与生产流程，不在 RTL 内自造。
- 参数取值影响：`UNLOCK_FAIL_MAX=8`、`UNLOCK_LOCKOUT_CYCLES=10M`、`UNLOCK_HOLD_CYCLES=10M` 为 100 MHz `s_axi_aclk` 下的默认值；若集成时钟不同，需按比例换算并在集成指南登记。

### 2.4 仍需 Vivado 2020.2 验收

- XSim `tb_sec_boot_protect_mi062` SC-10：连续 3 次错误（测试实例参数 `UNLOCK_FAIL_MAX=3`）→ `sec_status[19]=1`；锁定期间正确码仍 `boot_locked=1`；`UNLOCK_LOCKOUT_CYCLES` 到期后可重新解锁。
- `tb_axi_lite_if`（cocotb）或顶层 TB：写 0xFF0 错误码返回 BRESP=SLVERR，且 `0x614[0]` 审计位置位。
- 综合：确认没有把 8-bit 饱和计数/比较综合成意外的大组合链；`report_utilization` 核对新增 FF 约 40–50（本模块）。
- 上板：按实际 `s_axi_aclk` 换算锁定/窗口拍数，验证锁定期间不会误伤正常启动。

---

## 3. P1-08 安全启动信任根片外

### 3.1 改动位置

| 文件 | 位置（改后行号） | 改动 |
|------|-----------------|------|
| `rtl/mgmt/sec_boot_protect.sv` | 57–58、118–129 | 新增参数 `TRUST_LOSS_N`（默认 8）与无复位取证位 `trust_lost_forensic`（`KEEP/DONT_TOUCH`，仅 `initial` 初值 0） |
| `rtl/mgmt/sec_boot_protect.sv` | 252–265 | BOOT_OK 后 `cfg_done_i/sec_boot_ok_i` 连续失效计数（去抖） |
| `rtl/mgmt/sec_boot_protect.sv` | 270–303 | BOOT_WAIT/BOOT_OK/BOOT_LOCK 将信任根丢失纳入 TAMPER_LOCK；BOOT_OK 不再“只认一次” |
| `rtl/mgmt/sec_boot_protect.sv` | 305–323 | 信任根丢失取证锁存；仅“正确解锁码 + TAMPER_LOCK/BOOT_FAIL 下显式清除”会清除（与篡改/Glitch 取证一致） |
| `rtl/mgmt/sec_boot_protect.sv` | 350–371 | 取证位有效期间立即拉高 `boot_locked_o`；`trust_lost_forensic` 接入 `pcs_lock_o` 与 `sec_fault_o`（failsafe 通路） |
| `rtl/mgmt/sec_boot_protect.sv` | 374–411 | `sec_status[20]=trust_root_lost` |
| `rtl/mgmt/sec_boot_protect.sv` | 418–487 | 断言修正/新增：BOOT_OK 进入条件、取证位不可无密钥清除、信任根丢失必须 fail-closed |

### 3.2 为什么这样改

原实现只在启动窗口消费两个布尔脚，进入 BOOT_OK 后不再校验；取证位只靠寄存器 INIT，重载 bitstream 即“洗白”。RTL 内可静态落地的是**失效保护与粘滞告警**：

1. **持续信任**：BOOT_OK 后 `cfg_done/sec_boot_ok` 连续失效 `TRUST_LOSS_N` 拍（默认 8，与 `SEC_STABLE_N` 同量级去抖）→ `trust_lost_forensic=1` → 下一拍进 TAMPER_LOCK；PCS/PMA 保持复位、`sec_fault_o` 拉高、数据面经既有 `failsafe_combined` 关闭。
2. **立即锁定**：`boot_locked_o` 直接并入取证位，避免“状态机晚一拍”期间受保护 CSR 仍可写。
3. **取证粘滞**：`trust_lost_forensic` 无复位端、`KEEP/DONT_TOUCH`，只有显式正确解锁码（且处于 TAMPER_LOCK/BOOT_FAIL）才能清除；清除后仍需重新满足 `SEC_STABLE_N` 才能回 BOOT_OK。
4. **不改顶层端口**：新告警经既有 `sec_fault_o → failsafe_o` 与 `sec_status[20]` 上报，避免影响板级引脚/约束与既有 TB 端口列表。

### 3.3 静态/安全审查结果

- 失效保护链路完整：`trust_lost_forensic` → `pcs_lock_o`（PCS/PMA 复位经既有 `pcs_rst_n_eff`）→ `sec_fault_o` → `failsafe_o`/`failsafe_combined` → 数据面使能关闭；SVA `trust_loss_fail_closed` 固化。
- 时序/CDC：新增逻辑全部在 `s_axi_aclk` 域；`pcs_lock_o` 仍走既有 `cdc_sync_2ff` 到 `pcs_clk`，未新增跨域路径；状态位为静态可读，无 CDC 问题。
- **行为变更（需确认）**：`sec_boot_ok_i` 现在被要求为 **BOOT_OK 期间持续有效电平**。若板级 PMU/FSBL 给出的是单拍脉冲，将触发粘滞锁定。这是有意的 fail-closed 语义，但必须在板级规范/集成指南中固化，并在上板联调时确认（当前 NOT RUN）。
- **残留风险（高，BLOCKED）**：
  - 无镜像完整性/签名校验、无身份认证、无 measured boot：两个布尔脚仍可被板级攻击者伪造；
  - 取证位仅寄存器 INIT，bitstream 重载即清除，无 OTP/BBRAM/单调计数器，无法跨重配置保持；
  - 无防回滚（anti-rollback）与版本计数；
  - 未定义 `sec_boot_ok` 的产生方与判据（PMU/FSBL/CSU 的哪一级、用什么根密钥）。
- 与 `constraints/mac_10g.xdc:201–204`：现有 `set_false_path -from [get_ports cfg_done_i/sec_boot_ok_i/...]` 仍适用（端口未变、同步器未变）；本次**未修改 XDC**，故与 P1-04（XDC 163–176/257–259）零重叠。

### 3.4 仍需 Vivado 2020.2 验收

- XSim `tb_sec_boot_protect_mi062` SC-11（测试实例 `TRUST_LOSS_N=4`）：BOOT_OK 后撤销 `sec_boot_ok` → `sec_status[20]=1`、`boot_locked=1`、`sec_fault=1`；再写正确码 → 回 BOOT_WAIT → 重稳定后 BOOT_OK，取证位清零。
- 顶层 XSim：确认信任根丢失时 `pcs_rst_n_eff` 保持 0、`failsafe_o=1`、`mac_enable_gated=0`。
- 综合/实现：`KEEP/DONT_TOUCH` 与 `initial` 初值在综合后保留（`report_property` 核对 INIT），无新增 DRC（RPBF/HPDR 不涉及，无新 IO）。
- 上板：确认 `cfg_done_i`（DONE）与 `sec_boot_ok_i` 的持续电平语义；测量从失信任到 `failsafe_o` 的响应时间；确认 bitstream 重载后取证位清零的现实行为并纳入残余风险记录。

---

## 4. 静态门禁与自检

| 检查 | 方法 | 结果 |
|------|------|------|
| 结构平衡 | 自写脚本对 4 个改动文件做 `begin/end`、`case/endcase`、括号/花括号/方括号配平 | PASS（4 文件均 0 失衡） |
| 全仓静态门禁 | `python3 ci/run_all.py` | FAIL 2619→**2596**（repo_hygiene 2539 + param_consistency 0 + doc_traceability 57），与既有文档整改基线一致，**本次未新增 finding** |
| 参数一致性 | `ci/param_consistency.py`（门禁子项） | PASS（0 findings） |
| 补丁可应用性 | `git worktree add --detach /tmp/p1check 9b449eb` + `git apply --check` | PASS |
| HDL 编译/仿真/综合 | 无 Vivado/iverilog/verilator | **NOT RUN** |
| 安全启动有效性 | 需镜像签名/身份校验证据 | **不存在，不得声称通过** |

---

## 5. BLOCKED 清单（需要规范/流程，不能由 RTL 自行闭环）

### 5.1 P1-07 密钥管理策略（BLOCKED）

需要明确并落地：

1. 解锁凭据形态：固定码 → **每器件唯一密钥** 或 **挑战-应答（nonce + HMAC/签名）**，禁止把密钥以常量形式放进 RTL/bitstream。
2. 存储：eFUSE/BBRAM/OTP 分区规划、读写权限、生命周期（provisioning → 使用 → 销毁）。
3. 生产与注入：产线 provisioning 流程、密钥托管/备份、报废清零。
4. 策略：尝试上限、锁定策略（临时/永久/递增冷却）、双人授权、解锁审计与告警上传。
5. 威胁模型：能读 bitstream、能控制复位、能访问 AXI 总线的攻击者分别能做什么。

### 5.2 P1-08 安全启动规范（BLOCKED）

需要补齐：

1. 信任根：根公钥/证书、签名算法（如 RSA-3072/ECDSA-P256）、哈希（SHA-256）、boot header 格式与验签位置（CSU/PMU/FSBL）。
2. 镜像完整性：bitstream/FSBL/应用镜像的签名与度量链，失败时的响应（拒绝启动/进入 failsafe/告警）。
3. OTP/eFUSE 映射：根密钥哈希、版本/单调计数器、调试口永久关闭位。
4. 取证保持：BBRAM/电池备份或外部安全 MCU 的取证存储；明确“重载 bitstream 清除取证位”的接受/不接受结论。
5. `cfg_done/sec_boot_ok` 接口规范：产生方、极性、电平/脉冲语义、时序窗口、失效力保护。
6. 防回滚策略与版本管理。

### 5.3 文档同步（本次未改文档）

以下文档在本次 RTL 改动后已过时，需由文档/架构角色更新（本任务只出 RTL 补丁与报告）：

- `docs/GJB_Review_TR-2026-009/Review_Record_2026-12-21.md`：P1-06/07/08 行状态与证据。
- `docs/Security_Design_Spec.md` §3：新增 0xFF4 `SEC_LOCK`；`sec_status[20:15]` 位定义；解锁机制由“保持到复位/篡改”改为“窗口超时/显式重锁/错误超限”。
- `docs/Information_Flow_Security_Analysis.md` M-004/M-005/M-006：INTR/STATS 由“不受限/无风险”改为“锁定态写保护”；M-006 增加限次与锁定超时。
- `docs/Detailed_Design.md` / `docs/Integration_Guide_10G_MAC_IP.md`：0xFF4 寄存器、解锁时序（先解锁再配置 INTR/MAC/VLAN/STATS_CTRL）、`sec_boot_ok` 持续电平要求。

---

## 6. 与其他 P1 项的隔离说明

| 项 | 是否重叠 | 说明 |
|----|---------|------|
| P1-02（RX 块对齐/用户时钟） | 无 | 未改 `rxusrclk2_i`、`pcs_gearbox` 相关行（top 787–788 一带） |
| P1-03（RX 弹性缓冲指针） | 无 | 未改 `pcs_rx_elastic_buffer.sv` |
| P1-04（CDC 约束错域） | 无 | **未修改 XDC**；top 改动集中在 961–966、1010–1016、1528–1530（安全连线），不触及 163–176/257–259 的 CDC 约束对象与时钟/复位逻辑 |
| 其他并行整改 | 无 | 仅 4 个文件：`axi_lite_if.sv`、`sec_boot_protect.sv`、`mac_10g_top.sv`、`tb_sec_boot_protect_mi062.sv` |

---

## 7. 交付物与复现

```bash
# 复现（在 64b02cc 干净仓库）
git checkout 64b02cc
git checkout -b fix/p1-security
git apply /trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/remediation-base.patch
git commit -am "baseline"                       # 对应 9b449eb
git apply /trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/p1-security.patch
git add rtl/interface/axi_lite_if.sv rtl/mgmt/sec_boot_protect.sv \
        rtl/top/mac_10g_top.sv sim/tb_sec_boot_protect_mi062.sv
git commit -m "fix(sec): P1-06/07/08 ..."        # 对应 dda998e
```

| 交付物 | 路径 | 校验 |
|--------|------|------|
| 整改补丁 | `/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/p1-security.patch` | SHA-256 `51a384e8cd533be7818ce62e8c3b6985b33192f89813688d2d1523adfc832657` |
| 整改报告 | `/trae/shared/agv2_2bcbaff2a4a0a0811f9dcc6f02652abfea1dc0ae/mac10g-remediation/p1-security-report.md` | 本文件 |
| 分支/提交 | `fix/p1-security` @ `dda998e`（父 `9b449eb`） | 工作区干净；未推送/tag |

**验收限制重申**：本报告所有动态项（XSim、综合、实现、时序、DRC、CDC、功耗、上板）均为 **NOT RUN**；P1-06/07 仅“静态关闭候选”，P1-08 的根信任与 P1-07 的密钥管理维持 **BLOCKED / Open**，不得据此判定安全启动通过。
