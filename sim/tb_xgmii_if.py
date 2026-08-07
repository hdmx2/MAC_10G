#!/usr/bin/env python3
"""TB: xgmii_if — XGMII接口适配 cocotb测试"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_tx_path_mapping(dut):
    """TC-001: TX通路映射 — xgmii_txd→axis_tx_tdata直通"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.xgmii_clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.xgmii_clk, 3)

    dut.xgmii_txd.value = 0xDEADBEEF12345678
    dut.xgmii_txc.value = 0x00
    await ClockCycles(dut.xgmii_clk, 2)

    assert dut.axis_tx_tdata.value == dut.xgmii_txd.value, \
        f"TX data mismatch: {dut.axis_tx_tdata.value:#x} vs {dut.xgmii_txd.value:#x}"


@cocotb.test()
async def test_rx_path_mapping(dut):
    """TC-002: RX通路映射 — axis_rx→xgmii_rxd直通"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.xgmii_clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.xgmii_clk, 3)

    dut.axis_rx_tdata.value = 0xCAFEBABE87654321
    dut.axis_rx_tkeep.value = 0xFF
    await ClockCycles(dut.xgmii_clk, 2)

    assert dut.xgmii_rxd.value == dut.axis_rx_tdata.value, \
        "RX data mismatch"
