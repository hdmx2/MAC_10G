# MAC_10G RTL 实现层 Code Review 核验报告

- 仓库：MAC_10G（hdmx2/MAC_10G，master）
- 范围：`rtl/` 下 48 个模块 + package，按 top / mac / pcs / pma / mgmt / cdc / interface 抽样精读
- 方式：**纯静态审查**（本环境无 Vivado / XSim / Verilator，未编译、未仿真、未综合）；CRC/FCS 结论用独立 Python 参考模型计算核对
- 状态：**仅静态审查，全部问题均未经过仿真验证**；本文不声称任何测试通过
- 本次未修改任何 RTL 源文件、未提交

---

## 0. 结论摘要

| 级别 | 数量 | 含义 |
|---|---|---|
| P0 | 8 | 数据通路/协议/时序功能错误，链路必然不通或数据必然错误 |
| P1 | 13 | 明显功能缺陷、鲁棒性/接口一致性问题 |
| P2 | 24 | 规范、可维护性、死代码、文档一致性问题 |

最关键的 3 条：

1. **MAC 与 PCS 的 XGMII 控制码约定不一致**（lane 位序 0x01 vs 0x80 + 编码表缺项），PCS 编解码器又只搬运 2 bit 控制位，RX 侧 `xgmii_rxc_o` 被截断成 2 bit —— 收发帧边界在 PCS 边界上完全丢失（P0-1、P0-2）。
2. **TX FCS 计算有两个独立错误**：最后一个数据拍不进 CRC（`tx_engine_10g.sv` 状态迁移分支吞掉了本拍累加），补齐（pad）字节也不进 CRC；同时 CRC 多项式实现是非反射（MPEG-2 式）CRC-32，不是 IEEE 802.3 FCS（P0-3，含 Python 证据）。
3. **CDC 异步 FIFO 的 FWFT 预取地址取的是"当前指针"而非"下一指针"**，连续读时每个字被重复输出一次、整条流错位（P0-4，影响 TX/RX 两条主数据通路）。

---

## 1. P0 级问题

### P0-1 MAC↔PCS 的 XGMII txc 约定不一致（帧起始/尾拍无法编码）

- **位置**：`rtl/mac/tx_engine_10g.sv:142-144`、`rtl/mac/tx_engine_10g.sv:161-162`、`rtl/pcs/pcs_64b66b_enc.sv:56-78`、`rtl/pcs/pcs_64b66b_dec.sv:64-68`、`rtl/mac/rx_engine_10g.sv:321`
- **证据**：
  - TX 侧 preamble 拍：`xgmii_txd_o = {8'hD5, 48'h55..., 8'hFB}; xgmii_txc_o = 8'h01;`（bit0=1 表示 lane0 是控制字符 `/S/`，IEEE XGMII 语义）。
  - 编码器却把 `8'h80` 当作 `/S/` 起始块（`casez (txc_q) 8'h80: ... enc_block0[9:2] = 8'h78;`），把 `8'h01` 当作 "1C+7D 终止块" → 起始块 `0x78` 永远不会被产生。
  - 解码器输出 `/S/` 时给 `dec_txc = 8'h80`，而 `rx_engine` 进帧条件写的是 `xgmii_rxc_i == 8'h01`（`rx_engine_10g.sv:321`）→ 永远进不了 `ST_PREAMBLE`。
  - 编码器 casez 只覆盖 `00/80/01/03/07/0F/1F/3F/7F/FF/F0/E0`；TX 实际会产生的尾拍码 `0xF8(5B)/0xFC(6B)/0xC0(6B)/0xF8/0xFE(1B)` 落到 `default` → 输出 Error Block（BTF=0xFF）。
- **影响**：经 PCS 的收发帧在链路上无法被识别为帧边界；尾拍 1/2/6/7 字节的帧被编成错误块。自研 MAC 与自研 PCS 之间没有统一的 txc 契约。
- **建议**：在 `mac_10g_pkg` 中集中定义 XGMII 控制码常量（`/S/ /T/ /I/` 与 lane 位序），MAC/PCS 双侧引用；编码器补全 Table 49-1 全部控制块类型并对其做断言覆盖；用同一份 golden 表驱动 enc/dec 的单元测试。

### P0-2 RX 方向 XGMII 控制位被截断为 2 bit（RX 通路不可用）

- **位置**：`rtl/pcs/pcs_pma_wrapper.sv:407`、`rtl/pcs/pcs_pma_wrapper.sv:421`
- **证据**：
  - 弹性缓冲写入：`.wr_data_i({dec_rxc[1:0], dec_rxd[63:0]})` —— 66 bit，只带 2 bit 控制信息。
  - 输出：`assign xgmii_rxc_o = {6'd0, eb_rd_data[65:64]};`
- **影响**：`xgmii_rxc_o` 只能取 0..3，而 `rx_engine` 依赖 `8'hFF`（idle，帧结束）、`8'h01`（preamble）、`8'hFE`（error）做帧边界判断 → 经 PCS 的 RX 永远收不到帧。
- **建议**：弹性缓冲改为 72 bit（64 data + 8 txc），与 TX 侧 CDC FIFO 位宽对齐；`xgmii_rxc_o` 直通 8 bit。

### P0-3 TX FCS 计算错误（漏最后一拍 + 漏 pad 字节 + CRC 算法非 802.3）

- **位置**：`rtl/mac/tx_engine_10g.sv:227-257`（迁移分支）、`rtl/mac/tx_engine_10g.sv:263-271`（稳定分支）、`rtl/mac/tx_engine_10g.sv:268`、`rtl/mac/mac_10g_pkg.sv:27-45`
- **证据 1（漏最后一拍）**：`ST_DATA` 中当 `axis_tlast_i && axis_tvalid_i` 时 `next_state = ST_FCS`，而该 always_ff 是 `if (next_state != state) <迁移动作> else <稳定动作>`；进 `ST_FCS` 的迁移动作只有 `fcs_val <= ~crc_reg;`，**本拍的数据累加 `crc_reg <= crc64b(...)` 位于 else 分支，被整拍跳过**。此时 `axis_tready_o` 仍为 1，本拍已被 AXI 握手消费 → 最后一拍数据既不进 CRC 也没被统计。
- **证据 2（漏 pad）**：`ST_DATA` 稳定分支中 `if (pad_active) byte_cnt <= byte_cnt + 8;` —— pad 拍不对 `crc_reg` 累加，而 pad 字节（0x00，txc=0x00）是帧的一部分，接收侧会算进 CRC。
- **证据 3（算法本身）**：`mac_10g_pkg::crc8b/crc64b` 是"字节 MSB-first、非反射多项式 0x04C11DB7"的 CRC-32/MPEG-2 式实现，不是 IEEE 802.3 FCS。用 Python 参考模型核对 60 字节递增帧：

```
MSB-first(非反射) crc_reg = 0xAC6BE6D8, ~crc = 0x53941927   ← 与 pkg 注释一致
IEEE 802.3(反射)  CRC     = 0xB0EC7FEE，线上 FCS 字节 = EE 7F EC B0
check("123456789"): 反射=0xCBF43926（标准），非反射=0x0376E6E7
```
  即 pkg 里 "残差恒为 0xC704DD7B" 只是该非反射算法的**自洽残差**（正是标准魔数 0xDEBB20E3 的位反转），不能证明符合 802.3。
- **证据 4（字节序自相矛盾）**：`tx_engine_10g.sv:161` 发出的 lane0 = `~crc[7:0]`（小端），而 `crc32_gen_10g.sv:66-67` 与 `rx_engine` 的残差判据 `CRC_MAGIC=0xC704DD7B` 要求 lane0 = `~crc[31:24]`（大端）。用参考模型验证：大端残差 = 0xC704DD7B，小端残差 = 0xFF7F43DE → **TX 与 RX 的 FCS 字节序互斥，MAC 自环必然判 FCS 错**。
- **影响**：外发帧 FCS 全部错误；与标准设备/分析仪 100% FCS 错；MAC 内部自环也不通。
- **建议**：(1) 把累加放进同一拍（迁移时不牺牲稳定分支，或用 `next_state` 层次判断 `axis_tvalid_i`）；(2) pad 拍也累加；(3) 换用 IEEE 802.3 反射式 CRC-32（poly 0xEDB88320，init/xorout=0xFFFFFFFF），并统一 FCS 上线字节序；(4) 用 `check="123456789"→0xCBF43926` 作为强制单元测试向量。

### P0-4 CDC 异步 FIFO FWFT 预取地址错误（每字重复输出）

- **位置**：`rtl/cdc/cdc_async_fifo.sv:324-333`（`rd_addr_prefetch = rptr_bin`）
- **证据**：`rd_data <= mem[rd_addr_prefetch]` 与 `if (rd_en && !empty_comb) rptr_bin <= rptr_bin + 1` 在同一个 `rd_clk` 沿；`rd_data` 取到的是**本拍**指针地址，而指针在本拍末已 +1 → 下一拍"头指针指向 mem[1]，但 rd_data 仍是 mem[0]"。消费者（`mac_10g_top.sv:259` `mac_tx_axis_tvalid = !tx_fifo_empty`，`axis_if_rx.sv:43-60`）在 `!empty` 且 `!full` 的同一拍取数，于是连续读时每个字被取两次、整条流滞后一个字。
- **影响**：TX 侧送出的载荷整体错位/重复；RX 侧向主机输出的数据同样错位。属于两条主通路。
- **建议**：预取地址改为 `rptr_bin + (rd_en && !empty_comb)`（或改成标准 show-ahead + skid buffer），并补一个"连续读 16 字、逐字比对顺序"的定向用例。
- **备注**：该结论为静态推演，需在 Vivado XSim 用连续读场景确认；代码注释显示 MI-041/MI-054 在 `rptr_bin+1` 与 `rptr_bin` 之间反复改过，说明此前未定论。

### P0-5 GTHE4 RX 数据通路被异步复位极性"锁死"

- **位置**：`rtl/pma/pma_gtye4_real.sv:379-391`、`rtl/pma/pma_gtye4_real.sv:407-415`
- **证据**：`rx_reset_i` 注释明确是 GTRXRESET（高有效），但代码写成
  `always_ff @(posedge rxusrclk2_i or negedge rx_reset_i) if (!rx_reset_i) ...`
  —— 敏感表用下降沿（= 复位**释放**沿），条件用 `!rx_reset_i`（= 复位有效）。结果：GT 正常工作时 `rx_reset_i=0`，每个时钟沿都走复位分支 → `rx_data_o` 恒 0、`rx_valid_o` 恒 0。
- **影响**：真实 GTHE4 模式下 RX 数据完全出不来（行为模型 `BEHAVIORAL` 宏下不受影响，所以仿真可能看不出）。
- **建议**：改为 `@(posedge rxusrclk2_i or posedge rx_reset_i) if (rx_reset_i)`，或先把 GTRXRESET 取反成低有效再按现有写法使用。

### P0-6 INTR 子模块地址译码用绝对地址比相对偏移 → 中断永不使能

- **位置**：`rtl/mgmt/csr_reg_map.sv:286` vs `rtl/mgmt/intr_ctrl.sv:43-54`
- **证据**：`csr_reg_map` 透传的是**完整**总线地址：`assign intr_csr_addr_o = {20'h0, bus_addr};`（INTR 区为 0x300/0x304/0x308/0x30C）；`intr_ctrl` 却按 `ADDR_STATUS=0x000 / ENABLE=0x004 / SET=0x008 / CLEAR=0x00C` 比较 → 永远不命中。
- **影响**：`enable` 恒 0 → `intr_out = |(status & enable) = 0` → `mac_irq_o` 永远是 0；INTR_CLEAR 也永远清不掉状态。
- **建议**：统一约定（建议 `intr_ctrl` 内改用 `csr_addr[7:0]` 或由 `csr_reg_map` 传区域偏移），并加一条"写 0x304 后读回 enable"的定向用例。

### P0-7 AXI-Lite 未映射判定未包含 MAC 配置区 0x600-0x6FF

- **位置**：`rtl/interface/axi_lite_if.sv:122-125` vs `rtl/mgmt/csr_reg_map.sv:80`
- **证据**：`aw_unmapped = !(... [11:8]<=4'h1 ... [11:8]<=4'h5 ... || addr==0xFF0)`；`ar_unmapped = !(addr[11:8] <= 4'h5)`。而后续 MI-059-C3 在 `csr_reg_map` 新增了 `in_mac = (bus_addr[11:8] == 4'h6)`（MAC_ADDR_LOW/HIGH、HASH_TABLE_LOW/HIGH）。
- **影响**：写 MAC 地址/哈希表 → `write_err=1` → `reg_wr_en` 被门控为 0 且回 SLVERR；读 → 数据虽由 CSR 给出但 `rresp=SLVERR`。结合 top 中 `promiscuous_i=1'b0`（`mac_10g_top.sv:347`），**单播地址过滤永远无法配置 → 除广播/命中哈希外全部丢弃**。
- **建议**：地址映射表集中为 pkg 常量，`axi_lite_if` 与 `csr_reg_map` 共用；补 0x600 区读写用例。

### P0-8 64B/66B 编码器控制块字节搬运存在位宽截断（尾拍数据丢失）

- **位置**：`rtl/pcs/pcs_64b66b_enc.sv:62-63`、`rtl/pcs/pcs_64b66b_enc.sv:76-78`
- **证据**：
  - `enc_block0[65:18] = txd_q[63:8];` → 左 48 bit，右 56 bit（丢 1 字节）。
  - `8'hF0: ... enc_block0[65:42] = txd_q[63:32];` → 左 24 bit，右 32 bit。
  - `8'hE0: ... enc_block0[65:34] = txd_q[63:24];` → 左 32 bit，右 40 bit。
  - `8'hFF`（idle）只填 `[17:10]`，其余 6 个 idle 字节保持 0（应为 0x07）。
- **影响**：起始块/4D+4C/3C+5D 块内数据被静默截断；idle 块内容非法。xvlog 会报宽度不匹配警告，但不会阻止综合。
- **建议**：按 66 = 2(SH)+8(BTF)+7×8 的固定布局重写映射并用 `$bits`/切片做编译期检查；对每种 BTF 增加"输入 XGMII 8 字节 → 编码 → 解码 → 逐字节比对"的自检 TB。

---

## 2. P1 级问题

| # | 位置 | 证据 | 影响 | 建议 |
|---|---|---|---|---|
| P1-1 | `rtl/mac/tx_engine_10g.sv:88-89,200,252` | `ifg_cnt` 为 4 bit，`ifg_cnt >= IFG_MIN-1` 判 12 **个时钟周期**；一个 XGMII 拍 = 8 字节 | 实际 IFG ≈ 96 字节（应为 12 字节），带宽损失极大；`ifg_delay_i/ifg_deficit_i/jumbo_enable_i/max_frame_len_i` 全部未使用 | IFG 按字节计（2 拍），或把 `IFG_MIN` 折算成 `ceil(12/8)` 拍并删除未用端口 |
| P1-2 | `rtl/mac/tx_engine_10g.sv:220` | `tx_underrun_o` 只在复位赋值，无任何置位逻辑 | 下溢检测缺失，统计/中断拿不到该事件 | 在 `ST_DATA` 且 `!axis_tvalid_i` 时置位并保持到帧尾 |
| P1-3 | `rtl/mac/mac_core_10g.sv:211-219` | `crc32_gen_10g` 的 `fcs_o/fcs_valid_o` 接出后**未使用**；真正上线的 FCS 来自 `tx_engine` 内部 | 两套 CRC 实现并存，MI-061-B3 对 `crc32_gen` 的修复是死代码，易误判"已修复" | 删除其中一套，或让 `tx_engine` 直接消费 `crc32_gen` 的输出 |
| P1-4 | `rtl/mac/mac_core_10g.sv:227-235` | `vlan_tag_10g` 实例的 `data_valid_o/data_o/keep_o` 全悬空，且输入取的是 TX 引擎**之后**的 XGMII | VLAN 插入/移除完全不生效（top 又把 `vlan_mode_i=2'b00` 写死） | 要么把 VLAN 串进 TX/RX 数据通路（需处理 4 字节移位与 FCS 重算），要么删除该实例并在文档中标注不支持 |
| P1-5 | `rtl/mac/vlan_tag_10g.sv:149-152` | 清 `hold_flush` 的条件是 `hold_flush && !data_valid_o`，但 flush 拍本身令 `data_valid_o=1`；且 flush 组合输出在 hold_flush 保持时反复成立 | 插入模式下帧尾 flush 永远无法结束（`data_valid_o` 卡在 1）或永不输出，模块自身不自洽 | 用一次性 flush 状态位 + `data_valid_o` 反馈清零 |
| P1-6 | `rtl/mac/mac_core_10g.sv:354,358` | `tx_byte_count_i/rx_byte_count_i` 硬接 `16'd0` | `tx_byte_cnt_o/rx_byte_cnt_o` 永远为 0（48 bit 计数器形同虚设） | 由 TX/RX 引擎输出本帧字节数（注意 16 bit 装不下 jumbo） |
| P1-7 | `rtl/mac/rx_engine_10g.sv:199,203` | `rx_frame_err_o <= ((byte_cnt - 4) < MIN_FRAME_LEN)`；`byte_cnt` 为 16 bit，可从 0 进入 `ST_CHECK` | `byte_cnt<4` 时下溢成 0xFFFC，runt 误判为正常帧并计入 good | 先判 `byte_cnt >= 4` 再做减法，或改用 `byte_len` 独立计数 |
| P1-8 | `rtl/mac/rx_engine_10g.sv:334`（配合 `mac_10g_top.sv:348` `max_frame_len_i=1518`） | `byte_cnt` 每拍 +8（partial 拍也按 8 计，FCS 拍也计入）；1518 字节帧到 FCS 拍前 `byte_cnt=1520` | `byte_cnt > 1518` 成立 → 合法的 1513~1518 字节帧被判 jabber 并丢帧（`ST_DROP`，不输出 tlast） | `byte_cnt` 按 `popcount(~rxc)` 累加真实字节数，并扣除 FCS 4 字节后与 `max_frame_len` 比较 |
| P1-9 | `rtl/mac/rx_engine_10g.sv:154-165,236-240` | `pre_valid` 只有在 `state==ST_PREAMBLE && 稳定分支 && rxc==0x00` 才会置 1，而同一条件下 `next_state` 已是 `ST_DATA` → 该分支不可达 | 预捕获路径整段是死代码；`$display` 调试语句仍留在 `:155,:167` | 删除死分支与 `$display` |
| P1-10 | `rtl/pcs/pcs_pma_wrapper.sv:147-166` | 编码器 `enc_block1_o` 从未赋值（恒 0），而 wrapper 用 `scram_phase` 每拍额外送入 `enc_block1` 作为第二个块 | 每个 XGMII 字注入一个全 0 块；块速率翻倍，gearbox 溢出丢块 | 删除双块机制，改为 1 块/XGMII 字（pcs_clk 下 2 拍 1 块） |
| P1-11 | `rtl/pcs/pcs_rx_elastic_buffer.sv:104-114,119-120` | `rd_valid_o<=1` 时只要 `rd_level_wire>0` 就每拍有效，但 `rd_ptr_bin` 只在 `drain_tick`（约 1/2 速率）推进；`underflow_o = (level < 2)` 在正常运行时恒为 1 | RX 数据被重复读、速率不够；`rx_lol_o = overflow|underflow` 长期为 1，LOL 状态失去意义 | 改为标准异步 FIFO（Gray 指针 + 真 FWFT），阈值判断按"读空/写满"事件而非电平 |
| P1-12 | `rtl/mgmt/intr_ctrl.sv:91` + `rtl/mac_10g_top.sv:760-769` | `status <= intr_src_i | (status & ~clear) | set;`；而 top 接的是**电平**源（`tx_fifo_empty`、`rx_fifo_full`、`!pcs_ready_axi`、`hi_ber_axi`、`rx_lol_axi`） | 源为高时 CLEAR 无效；`tx_fifo_empty` 是正常工作态 → 中断一旦使能就无法解除（中断风暴） | 电平源改为"上升沿锁存 + CLEAR 生效"或双沿计数；`tx_fifo_empty` 应改为"TX 下溢/欠载"事件 |
| P1-13 | `rtl/mgmt/csr_reg_map.sv:268-281,320-325` | INTR 区有一套本地 `intr_status_reg/intr_enable_reg`（读 0x300/0x304 取自本地），同时又把写透传给 `intr_ctrl` | 软件读到的中断状态与真正产生 `mac_irq_o` 的状态机是两份；对 0x30C 的 CLEAR 只清本地副本 | 删除本地副本，状态/使能统一由 `intr_ctrl` 提供 |

---

## 3. P2 级问题

| # | 位置 | 问题 |
|---|---|---|
| P2-1 | `rtl/cdc/cdc_async_fifo.sv:378-383` | `reset_empty_holds` 断言 `$fell(rd_rst_n) ##1 rd_rst_n` 在单周期内不可能成立，属死断言 |
| P2-2 | `rtl/cdc/cdc_sync_2ff.sv:81-84` | `reset_output_zero` 用 `disable iff(!rst_n_dst)` 又要求 `!rst_n_dst`，永不触发；`:71` 的 `(a, val=b)` 序列内赋值依赖工具支持 |
| P2-3 | `rtl/cdc/cdc_pulse_sync.sv:30` | 源域 `toggle` 打了 `ASYNC_REG`（该属性只应加在目的域同步链） |
| P2-4 | `rtl/pcs/pcs_gearbox.sv:29` | `tx_can_accept = tx_bits <= 100`，而 `({66'd0,block}<<tx_bits)` 存入 132 bit 移位器，最大需 166 bit → 边界条件下高 2~34 bit 被截断；应限制 `tx_bits <= 66` |
| P2-5 | `rtl/pcs/pcs_gearbox.sv:62,87-88` | `offset_cnt` 与 `block_sync_offset_i` 均未使用（死逻辑），对齐完全由 block_sync 完成 |
| P2-6 | `rtl/pcs/pcs_block_sync.sv:120-136` | `LOCK_1..LOCK_5` 五个状态体完全相同（无锁相计数），状态机实际只有 3 个有效状态，属冗余/易误导 |
| P2-7 | `rtl/pcs/pcs_scrambler.sv:42`、`rtl/pcs/pcs_descrambler.sv:42` | LFSR 复位为全 0（非 802.3 规定的 TX 加扰器初值）；解扰器在失锁/重锁时无复位输入，重锁后需 58 bit 才能对齐 |
| P2-8 | `rtl/pcs/pcs_64b66b_enc.sv:111-113`、`:19` | `enc_block1_o` 恒 0、`enc_busy_o` 恒 0（无意义输出） |
| P2-9 | `rtl/pcs/pcs_pma_wrapper.sv:95-103` | FIFO 写侧在 `xgmii_clk` 域却使用 `pcs_rst_n`（`top:408` 传入），复位释放未在写时钟域同步；且 `tx_cdc_full` 被忽略（溢出静默丢数） |
| P2-10 | `rtl/pcs/pcs_pma_wrapper.sv:345-356` | `pcs_ber_monitor` 的 `ctrl_err_i/block_format_err_i` 硬接 0，BER 只统计 SH 错；`ber_threshold_i=16'd16` 硬编码 |
| P2-11 | `rtl/top/mac_10g_top.sv:448-463` | 顶层第二个 `pma_reset_controller` 实例：`tx_userrdy_done/rx_userrdy_done`（`:454-455`）无任何驱动源（仿真为 X），输出 `pma_tx_reset/pma_rx_reset/pma_*userrdy`（`:457-460`）在文件中无人使用 → 整个实例是死逻辑，且与 `pcs_pma_wrapper` 内部那一个形成"双复位控制器" |
| P2-12 | `rtl/pma/pma_reset_controller.sv:169-173`、`:290-294` | `PLL_TIMEOUT_CYCLES`/`pll_timeout_cnt` 未参与判断（PLL 不锁则永久停在 `WAIT_PLL`）；SVA-5 `tx_reset throughout (PMA_RST_PULSE_CYCLES-1)[*1]` 语法无效 |
| P2-13 | `rtl/pma/pma_link_monitor.sv:112` | `link_up_o <= (next_state==LINK_UP)||(next_state==STABILIZING)` → 只要健康一拍就报 link up，`LINK_STABLE_CYCLES=256` 的稳定窗口失效 |
| P2-14 | `rtl/top/mac_10g_top.sv:441-442` | `txusrclk2_i/rxusrclk2_i` 直接接 `pcs_clk`，GTHE4 的 `TXOUTCLK/RXOUTCLK`（`pma_gtye4_real.sv:93-94`）未被 BUFG_GT 使用 → 用户时钟与 GT 输出时钟不同源，上板无法保证 USRCLK2 关系 |
| P2-15 | `rtl/top/mac_10g_top.sv:764` | `intr_sources[4] = tx_fifo_empty`（正常态即 1，电平源），见 P1-12 |
| P2-16 | `rtl/top/mac_10g_top.sv:888-903` | `clk_gate_ctrl` 的 4 路 `*_clk_en` 输出无人使用，文档宣称的"时钟门控降功耗"未实现（死逻辑） |
| P2-17 | `rtl/mgmt/csr_reg_map.sv:34`、`rtl/top/mac_10g_top.sv:806` | `stats_csr_wr_en_o` 从未赋值、顶层也未连接；`stats_collector.csr_wr_en` 接 `1'b0` → 统计计数器无法清零 |
| P2-18 | `rtl/mgmt/csr_reg_map.sv:245-249` | `mdio_data_reg` 在每次 `mdio_done_i && !mdio_err_i` 都被读数据覆盖（写操作完成时也会被 0 覆盖） |
| P2-19 | `rtl/interface/axi_lite_if.sv:175-176` | `IDLE` 只有在 `awvalid && wvalid` 同拍才跳 `WRITE`，但 `awready/wready` 在 IDLE 一直为高 → AW、W 分拍到达时握手已完成而写丢失（AXI-Lite 允许两者独立） |
| P2-20 | `rtl/interface/axi_lite_if.sv:278-296`、`rtl/mac/tx_engine_10g.sv:98-106` 等 | 大量 `assert property` 直接放在可综合 RTL 中（部分无 `` `ifdef XSIM `` 保护），综合时会告警/被忽略，风格不统一 |
| P2-21 | `rtl/interface/axis_if_tx.sv:30,42` | `tx_pause_req` 输出在顶层未连接；`s_axis_tready = !fifo_full`（寄存器版 full，晚 1 拍）→ 满边界仍可能"接收后丢弃" |
| P2-22 | 全仓库多处注释 | 中文注释存在编码损坏（如 `rtl/mac/mac_10g_pkg.sv:3` "mac_10g_pkg.sv â? 10G MAC"、`crc32_gen_10g.sv:3` "鈥?"），GBK/UTF-8 混用；`rtl/pma/pma_gtye4_real.sv` 文件名与模块名 `pma_gthe4_real` 不一致 |
| P2-23 | `rtl/mac/rx_engine_10g.sv:35` | 对输出端口加 `(* DONT_TOUCH = "true" *)`，属误用（该属性应加在寄存器/线网上） |
| P2-24 | `rtl/interface/phy_adapt_10g.sv`、`rtl/interface/xgmii_if.sv`、`rtl/mgmt/pcs_csr_if.sv` | 三个模块在 `rtl/` 内**没有任何实例化**（`mac_10g_top.sv:381` 注释明确 "phy_adapt_10g excluded"），属未接入的孤立代码；其中 `phy_adapt_10g` 自身还有"valid 被 `tx_ready` 直接与掉导致拍丢失"（`:193`）、idle 拍被 `xgmii_rx_captured` 判为无效（`:140-151`）等问题 |

---

## 4. 优先修复建议（按依赖顺序）

**第 1 批：先打通"能不能传数据"（P0-1/P0-2/P0-4/P0-8、P1-10/P1-11）**
1. 在 pkg 中集中定义 XGMII 控制码 + 66B 块类型表，MAC 与 PCS 双侧统一引用（P0-1）。
2. 弹性缓冲与 RX CDC 恢复 72 bit（64+8），`xgmii_rxc_o` 直通 8 bit（P0-2）。
3. 修 FWFT 预取地址（P0-4），补"连续读顺序"用例。
4. 重写 64B/66B 编码映射并对 enc/dec 做逐字节自检；删除 wrapper 的"双块/phantom block1"（P1-10）。

**第 2 批：FCS 与帧长语义（P0-3、P1-6~P1-9）**
5. 换成 IEEE 802.3 反射式 CRC-32 并统一 FCS 上线字节序；用 `"123456789"→0xCBF43926` 断言。
6. 修 TX 最后一拍/pad 拍累加；修 `byte_cnt` 为真实字节数（`popcount(~rxc)`）并重做 runt/jabber/`max_frame_len` 判定。
7. 删除/合并重复的 CRC 与 VLAN 死实例，避免"看起来修过"的假象。

**第 3 批：PMA 上板可用性（P0-5、P2-11/P2-14）**
8. 修 GTHE4 RX 复位极性；用 BUFG_GT 从 TXOUTCLK/RXOUTCLK 生成 USRCLK2；删除顶层重复的 reset controller。

**第 4 批：管理面闭环（P0-6/P0-7、P1-12/P1-13、P2-17）**
9. 统一 CSR 地址映射表（含 0x600 区）；修 intr_ctrl 地址译码与电平中断语义；打通常统计清零；AXI 写通道允许 AW/W 分拍。

**验收方式（需回到 Windows + Vivado 2020.2，本环境无法执行）**
- 单元级：`cd sim && make test_mac`（TX/RX 环回，检查 FCS/长度/顺序）；cocotb FIFO 用例改为连续读 16 字。
- 集成级：`xvlog/xelab/xsim` 跑 PCS 环回（enc→scram→gearbox→loopback→block_sync→descram→dec），逐拍比对 XGMII。
- 综合级：`vivado -mode batch -source synth/run_vivado.tcl`，重点看 `[Synth 8-xxx] width mismatch`（应清零）与 `report_cdc` 的 Unsafe 项。
- 上述任一环节未跑通前，本报告结论均为"静态审查"，不得标记为"已验证/已回归"。

---

## 5. 审查覆盖度说明

已完整精读：`mac`（全部 9 个 + pkg）、`pcs`（enc/dec/scrambler/descrambler/block_sync/gearbox/elastic_buffer/pcs_pma_wrapper/phy_adapt_10g）、`pma`（gtys_wrapper/gtye4_real/reset_controller/link_monitor）、`cdc`（async_fifo/sync_2ff/pulse_sync/reset_sync）、`mgmt`（csr_reg_map/intr_ctrl/clock_monitor/wdt_hb_monitor/mdio_master_45 主体）、`interface`（axi_lite_if/axis_if_tx/axis_if_rx）、`top`（全文）。

未逐行精读（仅结构核对）：`pcs_ber_monitor`、`pma_qpll_wrapper`、`pma_gtys_behavioral`、`pma_loopback_mux`、`mgmt/thermal_protect`、`mgmt/sec_boot_protect`、`mgmt/clk_gate_ctrl`、`mgmt/stats_collector`、`mgmt/pcs_csr_if`、`interface/xgmii_if`。这些模块建议下一轮补审。已确认 `phy_adapt_10g`、`xgmii_if`、`pcs_csr_if` 三者没有任何实例化点（见 P2-24），`pcs_csr_if` 与 `csr_reg_map` 功能重叠也提示存在并行实现未收敛的设计债。

