//=============================================================================
// vlan_tag_10g.sv — IEEE 802.1Q VLAN Tag Insert/Remove/Pass-through
// WBS-2.5 | Phase 2 | TDD RED — stub, all outputs zero
//
// Ports:
//   vlan_mode_i: 2'b00=pass-through, 2'b01=insert, 2'b10=remove
//   vlan_tag_i:  TCI[15:0] for insert (TPID=0x8100 hardcoded)
//
// Insert: inserts 4B {0x81,0x00,TCI[15:8],TCI[7:0]} after src MAC
// Remove: detects 0x8100 at tag position and skips 4B
//=============================================================================

`timescale 1ns / 1ps

module vlan_tag_10g (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        data_valid_i,
    input  logic [63:0] data_i,
    input  logic [7:0]  keep_i,
    input  logic [1:0]  vlan_mode_i,    // 00=pass, 01=insert, 10=remove
    input  logic [15:0] vlan_tag_i,     // TCI for insert
    output logic        data_valid_o,
    output logic [63:0] data_o,
    output logic [7:0]  keep_o
);

    // RED stub: all outputs zero
    assign data_valid_o = 1'b0;
    assign data_o       = 64'h0;
    assign keep_o       = 8'h0;

endmodule
