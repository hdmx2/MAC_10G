`timescale 1ns / 1ps
//=============================================================================
// sec_boot_protect.sv — 安全启动 / 防篡改 / 故障注入防护 (MI-048-A)
// 项目: MAC_10G Phase 1 安全设计补充
// 标准: GJB 5435 / GJB 546A / GJB 7400
// 闭环: CRT-010 (SEC-CRT-003) — 无安全启动/防篡改/故障注入防护设计
// MI-056 (CRT-107 P0-014): 解锁码默认值引用 mac_10g_pkg::SEC_UNLOCK_CODE,
//   不再以明文硬编码 (GJB 5435 信息安全)
//
// 功能:
//   1. 安全启动状态机: 上电后等待 FPGA 配置完成 + 安全启动校验通过,
//      锁定安全关键 CSR 直到启动验证完成
//   2. 防篡改检测: 监测 Zynq UltraScale+ Tamper Monitor 输入,
//      篡改触发后锁定设计并产生告警接入 Failsafe 通路
//   3. 故障注入防护: 监测内核/辅助电压告警, 配合 clock_monitor/thermal_protect
//      覆盖电压/时钟/温度 Glitch 检测
//   4. 安全解锁: 写入解锁码可临时解锁安全关键寄存器写权限 (审计)
//   5. 安全状态: CSR 可读回当前安全状态
//
// 复位风格: 异步复位 (negedge rst_n), 与项目统一风格一致
//=============================================================================
import mac_10g_pkg::*;

module sec_boot_protect #(
    // MI-056 (CRT-107 P0-014): 默认值引用集中化混淆常量, 不再明文硬编码
    parameter logic [31:0] UNLOCK_CODE = SEC_UNLOCK_CODE
) (
    input  logic        clk,
    input  logic        rst_n,

    //--- 安全启动状态输入 ---
    input  logic        cfg_done_i,         // FPGA 配置完成 (INIT_B 或 DONE)
    input  logic        sec_boot_ok_i,      // 安全启动校验通过 (外部/PMU/FSBL)

    //--- 防篡改输入 ---
    input  logic        tamper_detect_i,    // 篡改检测 (来自器件 Tamper Monitor)

    //--- 故障注入防护输入 ---
    input  logic        vccint_alarm_i,     // 内核电压告警 (VCCINT Glitch)
    input  logic        vccaux_alarm_i,     // 辅助电压告警 (VCCAUX Glitch)

    //--- CSR 解锁接口 ---
    input  logic        sec_unlock_wr_i,    // 安全解锁写使能
    input  logic [31:0] sec_unlock_data_i,  // 安全解锁码

    //--- 安全状态输出 ---
    output logic        boot_locked_o,      // 启动锁定 (高=锁定, 安全关键寄存器不可写)
    output logic        tamper_alarm_o,     // 篡改告警 (接入 Failsafe)
    output logic        glitch_alarm_o,     // 故障注入告警 (接入 Failsafe)
    output logic        sec_fault_o,        // 综合安全故障 (接入 Failsafe)

    //--- CSR 状态读取 ---
    output logic [31:0] sec_status_o        // 安全状态寄存器
);

    //=========================================================================
    // 安全启动状态机
    //=========================================================================
    // BOOT_LOCK: 上电初始状态, 安全关键寄存器锁定
    // BOOT_WAIT:  等待 cfg_done + sec_boot_ok
    // BOOT_OK:    启动验证完成, 解除锁定 (正常运行)
    // TAMPER_LOCK: 篡改/故障触发, 永久锁定直到复位
    typedef enum logic [1:0] {
        BOOT_LOCK   = 2'b00,  // 初始锁定
        BOOT_WAIT   = 2'b01,  // 等待安全启动校验
        BOOT_OK     = 2'b10,  // 启动完成, 正常运行
        TAMPER_LOCK = 2'b11   // 篡改锁定 (不可恢复, 需复位)
    } boot_state_t;

    boot_state_t boot_state, boot_state_next;

    //--- 篡改/故障告警寄存器 (锁定型, 需复位清除) ---
    logic tamper_latched;
    logic glitch_latched;

    //--- 运行时解锁 (临时解锁, 仅在 BOOT_OK 状态有效) ---
    logic runtime_unlocked;

    //=========================================================================
    // 安全启动状态机 — 状态寄存器
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            boot_state <= BOOT_LOCK;
        end else begin
            boot_state <= boot_state_next;
        end
    end

    //=========================================================================
    // 安全启动状态机 — 次态逻辑
    //=========================================================================
    always_comb begin
        boot_state_next = boot_state;
        case (boot_state)
            BOOT_LOCK: begin
                // 上电后立即进入等待状态
                boot_state_next = BOOT_WAIT;
            end
            BOOT_WAIT: begin
                // 等待配置完成 + 安全启动校验通过
                if (cfg_done_i && sec_boot_ok_i) begin
                    boot_state_next = BOOT_OK;
                end
                // 启动期间检测到篡改 → 直接锁定
                if (tamper_detect_i || vccint_alarm_i || vccaux_alarm_i) begin
                    boot_state_next = TAMPER_LOCK;
                end
            end
            BOOT_OK: begin
                // 正常运行期间检测到篡改 → 锁定
                if (tamper_detect_i || vccint_alarm_i || vccaux_alarm_i) begin
                    boot_state_next = TAMPER_LOCK;
                end
                // 其他状态保持不变
            end
            TAMPER_LOCK: begin
                // 篡改锁定不可恢复, 需复位
                boot_state_next = TAMPER_LOCK;
            end
            default: boot_state_next = BOOT_LOCK;
        endcase
    end

    //=========================================================================
    // 篡改/故障告警锁存 (异步触发, 同步锁存)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tamper_latched <= 1'b0;
            glitch_latched <= 1'b0;
        end else begin
            // 篡改告警锁存 (一旦触发, 需复位清除)
            if (tamper_detect_i) begin
                tamper_latched <= 1'b1;
            end
            // 电压 Glitch 告警锁存
            if (vccint_alarm_i || vccaux_alarm_i) begin
                glitch_latched <= 1'b1;
            end
        end
    end

    //=========================================================================
    // 运行时解锁 (仅在 BOOT_OK 状态, 写入正确解锁码可临时解锁)
    //=========================================================================
    logic unlock_match;
    assign unlock_match = (sec_unlock_data_i == UNLOCK_CODE);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            runtime_unlocked <= 1'b0;
        end else begin
            if (boot_state != BOOT_OK) begin
                // 非正常运行状态, 强制锁定
                runtime_unlocked <= 1'b0;
            end else if (sec_unlock_wr_i && unlock_match) begin
                // 写入正确解锁码 → 解锁
                runtime_unlocked <= 1'b1;
            end
            // 注: 解锁后保持解锁, 直到复位或篡改触发
        end
    end

    //=========================================================================
    // 输出逻辑
    //=========================================================================
    // 启动锁定: 非 BOOT_OK 状态或运行期尚未解锁时锁定; 解锁码参与门控
    assign boot_locked_o = (boot_state != BOOT_OK) || !runtime_unlocked;

    // 篡改告警: 锁存型
    assign tamper_alarm_o = tamper_latched;

    // 故障注入告警: 电压 Glitch 锁存型
    assign glitch_alarm_o = glitch_latched;

    // 综合安全故障: 篡改或 Glitch
    assign sec_fault_o = tamper_latched || glitch_latched;

    //=========================================================================
    // 安全状态寄存器 (CSR 可读)
    //=========================================================================
    // [0]   boot_locked      — 启动锁定状态
    // [1]   boot_ok          — 启动完成
    // [2]   tamper_alarm     — 篡改告警 (锁存)
    // [3]   glitch_alarm     — 故障注入告警 (锁存)
    // [4]   sec_fault        — 综合安全故障
    // [5]   runtime_unlocked — 运行时解锁状态
    // [6]   cfg_done         — FPGA 配置完成 (实时)
    // [7]   sec_boot_ok      — 安全启动校验通过 (实时)
    // [8]   tamper_detect    — 篡改检测输入 (实时)
    // [9]   vccint_alarm     — 内核电压告警 (实时)
    // [10]  vccaux_alarm     — 辅助电压告警 (实时)
    // [31:11] reserved (read 0)
    assign sec_status_o = {
        21'b0,                          // [31:11] reserved
        vccaux_alarm_i,                 // [10]
        vccint_alarm_i,                 // [9]
        tamper_detect_i,                // [8]
        sec_boot_ok_i,                  // [7]
        cfg_done_i,                     // [6]
        runtime_unlocked,               // [5]
        sec_fault_o,                    // [4]
        glitch_latched,                 // [3]
        tamper_latched,                 // [2]
        (boot_state == BOOT_OK),        // [1]
        boot_locked_o                   // [0]
    };

    //=========================================================================
    // SVA 断言
    //=========================================================================
    // 1. 上电后必须经过 BOOT_LOCK → BOOT_WAIT → BOOT_OK 序列
    //    (除非篡改触发跳转 TAMPER_LOCK)
    property boot_sequence;
        @(posedge clk) disable iff (!rst_n)
        $fell(rst_n) ##0 (boot_state == BOOT_LOCK) |-> ##[1:2] (boot_state == BOOT_WAIT);
    endproperty

    // 2. 篡改检测必须产生告警
    property tamper_to_alarm;
        @(posedge clk) disable iff (!rst_n)
        tamper_detect_i |-> ##[1:2] tamper_alarm_o;
    endproperty

    // 3. 电压 Glitch 必须产生告警
    property glitch_to_alarm;
        @(posedge clk) disable iff (!rst_n)
        (vccint_alarm_i || vccaux_alarm_i) |-> ##[1:2] glitch_alarm_o;
    endproperty

    // 4. TAMPER_LOCK 状态不可恢复 (需复位)
    property tamper_lock_sticky;
        @(posedge clk) disable iff (!rst_n)
        (boot_state == TAMPER_LOCK) |=> (boot_state == TAMPER_LOCK);
    endproperty

    // 5. boot_locked 时安全关键寄存器不可写 (由 axi_lite_if 保证)
    property locked_blocks_write;
        @(posedge clk) disable iff (!rst_n)
        boot_locked_o |-> !runtime_unlocked;
    endproperty

    assert property (boot_sequence)    else $error("SEC: Boot sequence violation");
    assert property (tamper_to_alarm)  else $error("SEC: Tamper alarm not generated");
    assert property (glitch_to_alarm)  else $error("SEC: Glitch alarm not generated");
    assert property (tamper_lock_sticky) else $error("SEC: TAMPER_LOCK not sticky");
    assert property (locked_blocks_write) else $error("SEC: Write not blocked during lock");

endmodule
