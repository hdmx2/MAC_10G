#!/usr/bin/env python3
"""TB: axis_if_rx — AXI4-Stream RX接口适配 cocotb测试"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_unpack_format(dut):
    """TC-001: 解包格式 — fifo_rd_data → {m_axis_tdata, m_axis_tkeep}"""
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_empty.value = 0
    dut.m_axis_tready.value = 1
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    # 72-bit pack: data=0x1122334455667788, keep=0xFF
    dut.fifo_rd_data.value = (0x1122334455667788 << 8) | 0xFF
    await ClockCycles(dut.clk, 2)

    assert dut.m_axis_tdata.value == 0x1122334455667788, "Data unpack mismatch"
    assert dut.m_axis_tkeep.value == 0xFF, "Keep unpack mismatch"


@cocotb.test()
async def test_empty_condition(dut):
    """TC-002: 空条件 — fifo_empty时tvalid=0"""
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_empty.value = 1
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    assert dut.m_axis_tvalid.value == 0, "fifo_empty时tvalid=0"
    assert dut.fifo_rd_en.value == 0, "fifo_empty时不读"
