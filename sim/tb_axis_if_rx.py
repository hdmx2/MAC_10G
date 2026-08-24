#!/usr/bin/env python3
"""TB: axis_if_rx — AXI4-Stream RX接口适配 cocotb测试

MI-051-D: 适配输出寄存器化 (FWFT 预取, 1 cycle latency)
原组合行为 → 寄存器化后: 数据加载延后 1 拍, 但握手协议保持兼容
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_unpack_format(dut):
    """TC-001: 解包格式 — fifo_rd_data → {m_axis_tdata, m_axis_tkeep}

    MI-051-D: 寄存器化后, 数据需 1 cycle 加载到输出寄存器
    """
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_empty.value = 0
    dut.m_axis_tready.value = 1
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    # 72-bit pack: data=0x1122334455667788, keep=0xFF
    dut.fifo_rd_data.value = (0x1122334455667788 << 8) | 0xFF
    # 寄存器化: pop_fifo 触发, 下一拍数据进入输出寄存器
    await ClockCycles(dut.clk, 2)

    assert dut.m_axis_tdata.value == 0x1122334455667788, "Data unpack mismatch"
    assert dut.m_axis_tkeep.value == 0xFF, "Keep unpack mismatch"
    assert dut.m_axis_tvalid.value == 1, "tvalid should be 1 after preload"


@cocotb.test()
async def test_empty_condition(dut):
    """TC-002: 空条件 — fifo_empty时tvalid=0, rd_en=0

    MI-051-D: 复位后 valid_r=0, FIFO 空时保持 tvalid=0
    """
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_empty.value = 1
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    assert dut.m_axis_tvalid.value == 0, "fifo_empty时tvalid=0"
    assert dut.fifo_rd_en.value == 0, "fifo_empty时不读"


@cocotb.test()
async def test_handshake_consume(dut):
    """TC-003: MI-051-D 新增 — 握手消费后, FIFO 空时 tvalid 拉低"""
    cocotb.start_soon(Clock(dut.clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    dut.fifo_empty.value = 0
    dut.m_axis_tready.value = 1
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    # 加载数据
    dut.fifo_rd_data.value = (0xAABBCCDDEEFF0011 << 8) | 0xFF
    await ClockCycles(dut.clk, 2)
    assert dut.m_axis_tvalid.value == 1, "Preload: tvalid should be 1"

    # FIFO 变空, tready=1 → 消费当前数据, 下一拍 tvalid 应拉低
    dut.fifo_empty.value = 1
    await ClockCycles(dut.clk, 1)
    assert dut.m_axis_tvalid.value == 0, "After consume with empty FIFO, tvalid=0"
