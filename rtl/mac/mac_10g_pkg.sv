`timescale 1ns / 1ps
//=============================================================================
// mac_10g_pkg.sv â?10G MAC Shared Package (CRC32 functions + constants)
// Phase 2 | Extracted from tx_engine_10g / rx_engine_10g per QA-STYLE-01
//=============================================================================

package mac_10g_pkg;

    // IEEE 802.3 CRC32 polynomial and init
    localparam logic [31:0] CRC32_POLY = 32'h04C11DB7;
    localparam logic [31:0] CRC32_INIT = 32'hFFFFFFFF;

    //=========================================================================
    // MI-056 (CRT-107 P0-014): 安全解锁码集中化 + 混淆存储
    //   GJB 5435: 安全校验码不得以明文形式在多处硬编码 (信息泄露风险)
    //   方案: 明文 0x5EC4_A001 拆分为 KEY ^ MASK, 任一单独常量无意义
    //   集中定义于 pkg, axi_lite_if / sec_boot_protect / mac_10g_top 统一引用
    //   计算校验: 0xA13D5EBA ^ 0xFFF9FE1B = 0x5EC4A001
    //=========================================================================
    localparam logic [31:0] SEC_UNLOCK_KEY  = 32'hA13D_5EBA;  // 混淆键
    localparam logic [31:0] SEC_UNLOCK_MASK = 32'hFFF9_FE1B;  // 混淆掩码
    localparam logic [31:0] SEC_UNLOCK_CODE = SEC_UNLOCK_KEY ^ SEC_UNLOCK_MASK;

    //=========================================================================
    // IEEE 802.3 CRC32: 8-bit parallel, MSB-first
    //=========================================================================
    function automatic logic [31:0] crc8b(input [31:0] c, input [7:0] d);
        integer i;
        begin
            crc8b = c;
            for (i = 0; i < 8; i++)
                crc8b = (crc8b[31] ^ d[7-i]) ? {crc8b[30:0], 1'b0} ^ CRC32_POLY : {crc8b[30:0], 1'b0};
        end
    endfunction

    //=========================================================================
    // IEEE 802.3 CRC32: 64-bit parallel, MSB-first
    //=========================================================================
    function automatic logic [31:0] crc64b(input [31:0] c, input [63:0] d);
        begin
            crc64b = crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(crc8b(
                c, d[7:0]), d[15:8]), d[23:16]), d[31:24]),
                d[39:32]), d[47:40]), d[55:48]), d[63:56]);
        end
    endfunction

    //=========================================================================
    // MI-061-B3 / CRT-201: keep 感知 64-bit CRC 步进
    //   仅处理 mask[lane]=1 的字节 lane (lane0 在前, 与 crc64b 的字节序一致;
    //   mask=8'hFF 时与 crc64b 完全等价)
    //   背景: 部分 keep beat (如 60B 帧末拍 keep=0x0F) 若以 0 填充无效字节,
    //   0 字节会作为真实数据参与 CRC 计算而污染结果 — 必须跳过无效 lane。
    //   独立参考实现 (Python) 验证: 60B 递增帧正确 FCS=0x53941927,
    //   旧 RTL 零填充输出 0x591747A4 (错误)。
    //=========================================================================
    function automatic logic [31:0] crc64k(input [31:0] c, input [63:0] d, input [7:0] mask);
        logic [31:0] crc;
        integer lane;
        begin
            crc = c;
            for (lane = 0; lane < 8; lane = lane + 1)
                if (mask[lane]) crc = crc8b(crc, d[lane*8 +: 8]);
            crc64k = crc;
        end
    endfunction

    //=========================================================================
    // MI-061-B3 / CRT-201: 非反射 CRC32 数据+FCS 残差魔数
    //   独立参考实现证实: M + FCS(大端补码序, ~crc[31:24] 先送入) 的残差
    //   恒为 0xC704DD7B (= rev32(0xDEBB20E3), 以太网标准魔数)
    //   旧值 0x6904BB59 为错误魔数, 导致所有正确 FCS 帧误判 fcs_err
    //=========================================================================
    localparam logic [31:0] CRC32_MAGIC = 32'hC704DD7B;

endpackage
