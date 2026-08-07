#!/usr/bin/env python3
"""TB: axis_if_tx — AXI4-Stream TX接口适配 cocotb测试"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_pack_format(dut):
    """TC-001: 打包格式 — {data, keep} → fifo_wr_data[71:0]"""
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_full.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    dut.s_axis_tdata.value = 0xAABBCCDDEEFF0011
    dut.s_axis_tkeep.value = 0xFF
    dut.s_axis_tvalid.value = 1
    await ClockCycles(dut.clk, 1)
    dut.s_axis_tvalid.value = 0

    await ClockCycles(dut.clk, 1)
    # 检查打包: {data[63:0], keep[7:0]}
    expected = (0xAABBCCDDEEFF0011 << 8) | 0xFF
    assert dut.fifo_wr_data.value == expected, \
        f"Pack mismatch: got {dut.fifo_wr_data.value:#x}, exp {expected:#x}"


@cocotb.test()
async def test_backpressure(dut):
    """TC-002: 反压 — fifo_full时tready=0"""
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_full.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    dut.fifo_full.value = 1
    await ClockCycles(dut.clk, 2)

    assert dut.s_axis_tready.value == 0, "fifo_full时tready应为0"
    assert dut.tx_pause_req.value == 1, "fifo_full时pause_req应为1"
