`timescale 1ns / 1ps
//=============================================================================
// mac_10g_pkg.sv â?10G MAC Shared Package (CRC32 functions + constants)
// Phase 2 | Extracted from tx_engine_10g / rx_engine_10g per QA-STYLE-01
//=============================================================================

package mac_10g_pkg;

    // IEEE 802.3 CRC32 polynomial and init (reflected form)
    //   反射 CRC-32: 0xEDB88320 = bit-reverse(0x04C11DB7)
    //   以太网 FCS 使用 LSB-first 反射算法, 输出取反后按小端序发送
    localparam logic [31:0] CRC32_POLY = 32'hEDB88320;
    localparam logic [31:0] CRC32_INIT = 32'hFFFFFFFF;

    //=========================================================================
    // 0015: 数据面公共常量 — 单一来源 (原分散在 top/rx_engine/crc32_chk)
    //   数值与既有实现保持一致, 不得在此处改变语义
    //=========================================================================
    localparam int XGMII_DATA_W      = 64;     // XGMII 数据位宽 (8 字节)
    localparam int XGMII_CTRL_W      = 8;      // XGMII 控制位宽 (1 bit/lane)
    localparam int TX_CDC_FIFO_DEPTH = 8192;   // MAC→PCS TX CDC 深度 (73bit 条目)
    localparam int RX_CDC_FIFO_DEPTH = 16384;  // PCS→MAC RX CDC 深度 (73bit 条目)

    //=========================================================================
    // XGMII 控制码 (IEEE 802.3 Clause 46, txc bit0 = lane0)
    //   txc[i]=1 表示 lane i 为控制字符, 数据字节为 8'h00 时表示纯数据
    //=========================================================================
    localparam logic [7:0] XGMII_TXC_DATA     = 8'h00;  // 8 data lanes
    localparam logic [7:0] XGMII_TXC_START    = 8'h01;  // lane0 = /S/
    localparam logic [7:0] XGMII_TXC_TERM_4B  = 8'hF0;  // lanes0-3 data, lane4 = /T/
    localparam logic [7:0] XGMII_TXC_TERM_3B  = 8'hF8;  // lanes0-2 data, lane3 = /T/
    localparam logic [7:0] XGMII_TXC_TERM_2B  = 8'hFC;  // lanes0-1 data, lane2 = /T/
    localparam logic [7:0] XGMII_TXC_TERM_1B  = 8'hFE;  // lane0   data, lane1 = /T/
    localparam logic [7:0] XGMII_TXC_TERM_5B  = 8'hE0;  // lanes0-4 data, lane5 = /T/
    localparam logic [7:0] XGMII_TXC_TERM_6B  = 8'hC0;  // lanes0-5 data, lane6 = /T/
    localparam logic [7:0] XGMII_TXC_TERM_7B  = 8'h80;  // lanes0-6 data, lane7 = /T/
    localparam logic [7:0] XGMII_TXC_IDLE     = 8'hFF;  // 8 control lanes

    localparam logic [7:0] XGMII_CHAR_START   = 8'hFB;  // /S/
    localparam logic [7:0] XGMII_CHAR_TERM    = 8'hFD;  // /T/
    localparam logic [7:0] XGMII_CHAR_IDLE    = 8'h07;  // /I/
    localparam logic [7:0] XGMII_CHAR_ORDERED = 8'h9C;  // /O/

    // 终止拍判定: lane n=/T/, lanes n+1..7=/I/ (n=1..4 为本 MAC 实际产生的尾拍)
    function automatic logic xgmii_is_term(input logic [7:0] txc);
        return (txc == XGMII_TXC_TERM_4B) || (txc == XGMII_TXC_TERM_3B) ||
               (txc == XGMII_TXC_TERM_2B) || (txc == XGMII_TXC_TERM_1B) ||
               (txc == XGMII_TXC_TERM_5B) || (txc == XGMII_TXC_TERM_6B) ||
               (txc == XGMII_TXC_TERM_7B);
    endfunction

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
    // IEEE 802.3 CRC32: 8-bit parallel, reflected (LSB-first)
    //   crc = (crc >> 1) ^ POLY  when (crc[0] ^ d[i]) == 1
    //=========================================================================
    function automatic logic [31:0] crc8b(input [31:0] c, input [7:0] d);
        integer i;
        begin
            crc8b = c;
            for (i = 0; i < 8; i++)
                crc8b = (crc8b[0] ^ d[i]) ? {1'b0, crc8b[31:1]} ^ CRC32_POLY
                                          : {1'b0, crc8b[31:1]};
        end
    endfunction

    //=========================================================================
    // IEEE 802.3 CRC32: 64-bit parallel, reflected (lane0 先处理)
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
    // 以太网 CRC32 残差魔数 (反射算法, 数据 + 小端 FCS 后)
    //   反射寄存器残差为 0xDEBB20E3; 位反转后为以太网标准魔数 0xC704DD7B。
    //   RX 在比较前调用 crc32_reverse()，以 0xC704DD7B 作为统一判据。
    //=========================================================================
    localparam logic [31:0] CRC32_MAGIC = 32'hC704DD7B;

    function automatic logic [31:0] crc32_reverse(input logic [31:0] v);
        integer i;
        begin
            for (i = 0; i < 32; i++)
                crc32_reverse[i] = v[31 - i];
        end
    endfunction

endpackage
