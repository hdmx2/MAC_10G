`timescale 1ns / 1ps
//=============================================================================
// sec_boot_protect.sv — 安全启动 / 防篡改 / 故障注入防护 (MI-048-A)
// 项目: MAC_10G Phase 1 安全设计补充
// 标准: GJB 5435 / GJB 546A / GJB 7400
// 闭环: CRT-010 (SEC-CRT-003) — 无安全启动/防篡改/故障注入防护设计
// MI-056 (CRT-107 P0-014): 解锁码默认值引用 mac_10g_pkg::SEC_UNLOCK_CODE,
//   不再以明文硬编码 (GJB 5435 信息安全)
//
// MI-065-SEC (本批) fail-closed 加固:
//   1. sec_boot_ok/cfg_done 需连续稳定 SEC_STABLE_N 拍才认账 (单拍毛刺不再解锁)
//   2. 新增 BOOT_FAIL: 超时 (BOOT_TIMEOUT_CYCLES) 仍未就绪则进入 BOOT_FAIL,
//      锁 PCS/PMA (pcs_lock_o) 并拉失效保护 (sec_fault_o)
//   3. 篡改/电压 Glitch 取证位改为"无复位"寄存器 (仅上电初值 0), 系统复位
//      不再清除取证状态; 只有显式写入正确解锁码才清除并重新走启动校验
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
    parameter logic [31:0] UNLOCK_CODE = SEC_UNLOCK_CODE,
    // MI-065-SEC: 安全启动输入需连续稳定的拍数
    parameter int SEC_STABLE_N         = 8,
    // MI-065-SEC: 启动等待超时 (默认 100 MHz 下 0.5 s), 超时即 BOOT_FAIL (fail-closed)
    parameter logic [31:0] BOOT_TIMEOUT_CYCLES = 32'd50_000_000
) (
    input  logic        clk,
    input  logic        rst_n,

    //--- 安全启动状态输入 (已在顶层 3-FF 同步) ---
    input  logic        cfg_done_i,         // FPGA 配置完成 (INIT_B 或 DONE)
    input  logic        sec_boot_ok_i,      // 安全启动校验通过 (外部/PMU/FSBL)

    //--- 防篡改输入 (已在顶层 3-FF 同步) ---
    input  logic        tamper_detect_i,    // 篡改检测 (来自器件 Tamper Monitor)

    //--- 故障注入防护输入 (已在顶层 3-FF 同步) ---
    input  logic        vccint_alarm_i,     // 内核电压告警 (VCCINT Glitch)
    input  logic        vccaux_alarm_i,     // 辅助电压告警 (VCCAUX Glitch)

    //--- CSR 解锁接口 ---
    input  logic        sec_unlock_wr_i,    // 安全解锁写使能
    input  logic [31:0] sec_unlock_data_i,  // 安全解锁码

    //--- 安全状态输出 ---
    output logic        boot_locked_o,      // 启动锁定 (高=锁定, 安全关键寄存器不可写)
    output logic        boot_fail_o,        // MI-065-SEC: 启动失败 (超时/校验未过)
    output logic        pcs_lock_o,         // MI-065-SEC: 锁 PCS/PMA (保持复位)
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
    // BOOT_WAIT: 等待 cfg_done + sec_boot_ok 连续稳定
    // BOOT_OK:   启动验证完成, 解除锁定 (正常运行)
    // BOOT_FAIL: 启动超时/校验未过 (fail-closed: 锁 PCS/PMA + 失效保护)
    // TAMPER_LOCK: 篡改/故障触发, 粘滞锁定 (仅显式解锁码可清除)
    typedef enum logic [2:0] {
        BOOT_LOCK   = 3'b000,  // 初始锁定
        BOOT_WAIT   = 3'b001,  // 等待安全启动校验
        BOOT_OK     = 3'b010,  // 启动完成, 正常运行
        BOOT_FAIL   = 3'b011,  // 启动失败 (超时, fail-closed)
        TAMPER_LOCK = 3'b100   // 篡改锁定 (粘滞, 仅显式清除)
    } boot_state_t;

    boot_state_t boot_state, boot_state_next;

    localparam int SW = $clog2(SEC_STABLE_N + 1);
    localparam logic [SW-1:0] SEC_STABLE_MAX = SW'(SEC_STABLE_N);

    // 解锁码匹配 (供取证位显式清除与运行时解锁共用)
    logic unlock_match;
    assign unlock_match = (sec_unlock_data_i == UNLOCK_CODE);

    //--- 取证锁存位 (MI-065-SEC: 无复位, 只有显式清除才释放) ---
    //   综合属性: 不接复位端, 上电初值由 bitstream INIT 保证 (Xilinx 支持寄存器初值)
    (* KEEP = "TRUE", DONT_TOUCH = "TRUE" *) logic tamper_forensic;
    (* KEEP = "TRUE", DONT_TOUCH = "TRUE" *) logic glitch_forensic;
    initial begin
        tamper_forensic = 1'b0;
        glitch_forensic = 1'b0;
    end

    //--- 运行时解锁 (临时解锁, 仅在 BOOT_OK 状态有效) ---
    logic runtime_unlocked;

    //--- 稳定计数 (cfg_done / sec_boot_ok 连续 SEC_STABLE_N 拍) ---
    logic [SW-1:0] boot_stable_cnt;
    logic          boot_ready;
    logic [31:0]   boot_wait_cnt;
    logic          boot_timeout;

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
    // MI-065-SEC: 启动输入连续稳定计数 + 超时计数
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            boot_stable_cnt <= '0;
            boot_wait_cnt   <= 32'd0;
        end else begin
            // 配置完成 + 安全启动校验连续 SEC_STABLE_N 拍才认账
            if (cfg_done_i && sec_boot_ok_i) begin
                if (boot_stable_cnt != SEC_STABLE_MAX)
                    boot_stable_cnt <= boot_stable_cnt + 1'b1;
            end else begin
                boot_stable_cnt <= '0;             // 任何一拍不满足即清零 (fail-closed)
            end

            // 启动等待超时计数 (仅在 BOOT_WAIT 且尚未就绪时累加)
            if (boot_state == BOOT_WAIT && !boot_ready) begin
                if (!boot_timeout)
                    boot_wait_cnt <= boot_wait_cnt + 32'd1;
            end else begin
                boot_wait_cnt <= 32'd0;
            end
        end
    end

    assign boot_ready   = (boot_stable_cnt >= SEC_STABLE_MAX);
    assign boot_timeout = (boot_wait_cnt >= BOOT_TIMEOUT_CYCLES);

    //=========================================================================
    // 安全启动状态机 — 次态逻辑
    //=========================================================================
    always_comb begin
        boot_state_next = boot_state;
        case (boot_state)
            BOOT_LOCK: begin
                // MI-065-SEC: 复位后若取证位仍为 1 (复位不清取证), 直接回到锁定态
                boot_state_next = tamper_forensic ? TAMPER_LOCK : BOOT_WAIT;
            end
            BOOT_WAIT: begin
                // 篡改/电压异常优先 → 锁定
                if (tamper_detect_i || vccint_alarm_i || vccaux_alarm_i || tamper_forensic)
                    boot_state_next = TAMPER_LOCK;
                // 配置完成 + 安全启动校验连续稳定 N 拍 → 放行
                else if (boot_ready)
                    boot_state_next = BOOT_OK;
                // 超时未就绪 → fail-closed
                else if (boot_timeout)
                    boot_state_next = BOOT_FAIL;
            end
            BOOT_OK: begin
                if (tamper_detect_i || vccint_alarm_i || vccaux_alarm_i)
                    boot_state_next = TAMPER_LOCK;
            end
            BOOT_FAIL, TAMPER_LOCK: begin
                // MI-065-SEC: 粘滞状态, 只有显式写入正确解锁码才回到 BOOT_WAIT 重新校验
                if (sec_unlock_wr_i && unlock_match)
                    boot_state_next = BOOT_WAIT;
            end
            default: boot_state_next = BOOT_LOCK;
        endcase
    end

    //=========================================================================
    // 取证锁存: 篡改 / 电压 Glitch (无复位端, 显式清除才释放)
    //=========================================================================
    always_ff @(posedge clk) begin
        if (tamper_detect_i)
            tamper_forensic <= 1'b1;
        if (vccint_alarm_i || vccaux_alarm_i)
            glitch_forensic <= 1'b1;
        // 显式清除: 在 TAMPER_LOCK / BOOT_FAIL 状态下写入正确解锁码
        if (sec_unlock_wr_i && unlock_match &&
            (boot_state == TAMPER_LOCK || boot_state == BOOT_FAIL)) begin
            tamper_forensic <= 1'b0;
            glitch_forensic <= 1'b0;
        end
    end

    //=========================================================================
    // 运行时解锁 (仅在 BOOT_OK 状态, 写入正确解锁码可临时解锁)
    //=========================================================================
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

    // MI-065-SEC: 启动失败 (fail-closed)
    assign boot_fail_o   = (boot_state == BOOT_FAIL);

    // MI-065-SEC: 锁 PCS/PMA — 启动未通过 / 失败 / 篡改锁定期间保持 PCS 复位
    assign pcs_lock_o    = (boot_state == BOOT_FAIL) || (boot_state == TAMPER_LOCK) ||
                           tamper_forensic || glitch_forensic;

    // 篡改告警: 取证锁存位 (复位不清)
    assign tamper_alarm_o = tamper_forensic;

    // 故障注入告警: 电压 Glitch 取证锁存位
    assign glitch_alarm_o = glitch_forensic;

    // 综合安全故障: 篡改 / Glitch / 启动失败
    assign sec_fault_o = tamper_forensic || glitch_forensic || boot_fail_o;

    //=========================================================================
    // 安全状态寄存器 (CSR 可读)
    //=========================================================================
    // [0]   boot_locked      — 启动锁定状态
    // [1]   boot_ok          — 启动完成
    // [2]   tamper_alarm     — 篡改告警 (取证锁存)
    // [3]   glitch_alarm     — 故障注入告警 (取证锁存)
    // [4]   sec_fault        — 综合安全故障
    // [5]   runtime_unlocked — 运行时解锁状态
    // [6]   cfg_done         — FPGA 配置完成 (实时)
    // [7]   sec_boot_ok      — 安全启动校验通过 (实时)
    // [8]   tamper_detect    — 篡改检测输入 (实时)
    // [9]   vccint_alarm     — 内核电压告警 (实时)
    // [10]  vccaux_alarm     — 辅助电压告警 (实时)
    // [11]  boot_fail        — 启动失败 (MI-065-SEC)
    // [12]  pcs_lock         — PCS/PMA 锁定 (MI-065-SEC)
    // [13]  boot_ready       — 启动输入连续稳定 (MI-065-SEC)
    // [31:14] reserved (read 0)
    assign sec_status_o = {
        18'b0,                          // [31:14] reserved
        boot_ready,                     // [13]
        pcs_lock_o,                     // [12]
        boot_fail_o,                    // [11]
        vccaux_alarm_i,                 // [10]
        vccint_alarm_i,                 // [9]
        tamper_detect_i,                // [8]
        sec_boot_ok_i,                  // [7]
        cfg_done_i,                     // [6]
        runtime_unlocked,               // [5]
        sec_fault_o,                    // [4]
        glitch_forensic,                // [3]
        tamper_forensic,                // [2]
        (boot_state == BOOT_OK),        // [1]
        boot_locked_o                   // [0]
    };

    //=========================================================================
    // SVA 断言
    //=========================================================================
`ifdef XSIM
    // 1. BOOT_OK 必须晚于安全启动输入连续稳定 SEC_STABLE_N 拍
    property boot_ready_before_ok;
        @(posedge clk) disable iff (!rst_n)
        (boot_state == BOOT_OK) |-> boot_ready ||
            (boot_stable_cnt >= SEC_STABLE_MAX);
    endproperty

    // 2. 启动超时 → 下一拍必须进入 BOOT_FAIL 或 TAMPER_LOCK (fail-closed)
    property timeout_fail_closed;
        @(posedge clk) disable iff (!rst_n)
        (boot_state == BOOT_WAIT && boot_timeout) |=>
            (boot_state inside {BOOT_FAIL, TAMPER_LOCK});
    endproperty

    // 3. TAMPER_LOCK 粘滞 (除显式清除外不可恢复)
    property tamper_lock_sticky;
        @(posedge clk) disable iff (!rst_n)
        (boot_state == TAMPER_LOCK &&
         !(sec_unlock_wr_i && sec_unlock_data_i == UNLOCK_CODE)) |=> (boot_state == TAMPER_LOCK);
    endproperty

    // 4. 取证位一旦置位, 非显式清除不得回 0
    property forensic_no_clear_without_key;
        @(posedge clk) disable iff (!rst_n)
        (tamper_forensic && !(sec_unlock_wr_i && sec_unlock_data_i == UNLOCK_CODE)) |=> tamper_forensic;
    endproperty

    // 5. 启动失败/篡改锁定必须锁 PCS 并拉失效保护
    property fail_closed_outputs;
        @(posedge clk) disable iff (!rst_n)
        (boot_state inside {BOOT_FAIL, TAMPER_LOCK}) |-> (pcs_lock_o && sec_fault_o);
    endproperty

    // 6. boot_locked 时安全关键寄存器不可写 (由 axi_lite_if 保证)
    property locked_blocks_write;
        @(posedge clk) disable iff (!rst_n)
        boot_locked_o |-> !runtime_unlocked;
    endproperty

    assert property (boot_ready_before_ok)       else $error("SEC: BOOT_OK without stable boot inputs");
    assert property (timeout_fail_closed)        else $error("SEC: boot timeout not fail-closed");
    assert property (tamper_lock_sticky)         else $error("SEC: TAMPER_LOCK not sticky");
    assert property (forensic_no_clear_without_key) else $error("SEC: forensic bit cleared without key");
    assert property (fail_closed_outputs)        else $error("SEC: fail-closed outputs not asserted");
    assert property (locked_blocks_write)        else $error("SEC: Write not blocked during lock");
`endif

endmodule
