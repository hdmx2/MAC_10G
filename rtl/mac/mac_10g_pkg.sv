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

endpackage
