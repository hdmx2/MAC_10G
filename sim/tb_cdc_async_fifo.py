#!/usr/bin/env python3
"""
TB: cdc_async_fifo — 异步FIFO cocotb测试
TDD RED阶段：先运行此TB确认失败（RTL未编写）
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer, ClockCycles
from cocotb.binary import BinaryValue
import random


async def reset_fifo(dut):
    """复位FIFO"""
    dut.wr_rst_n.value = 0
    dut.rd_rst_n.value = 0
    await ClockCycles(dut.wr_clk, 5)
    dut.wr_rst_n.value = 1
    dut.rd_rst_n.value = 1
    await ClockCycles(dut.wr_clk, 5)
    await ClockCycles(dut.rd_clk, 5)


@cocotb.test()
async def test_reset_behavior(dut):
    """TC-001: 复位行为测试 — 复位后empty=1, full=0"""
    cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

    dut.wr_en.value = 0
    dut.wr_data.value = 0
    dut.rd_en.value = 0

    await reset_fifo(dut)

    assert dut.empty.value == 1, "复位后empty应=1"
    assert dut.full.value == 0, "复位后full应=0"
    assert dut.almost_full.value == 0, "复位后almost_full应=0"
    assert dut.almost_empty.value == 1, "复位后almost_empty应=1"


@cocotb.test()
async def test_basic_write_read(dut):
    """TC-002: 基本写读测试 — 写1个读1个"""
    cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

    dut.wr_en.value = 0
    dut.wr_data.value = 0
    dut.rd_en.value = 0

    await reset_fifo(dut)

    # 写一个数据
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 1
    dut.wr_data.value = 0xABCD1234DEADBEEF
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 0

    # 等待数据同步到读侧
    await ClockCycles(dut.rd_clk, 10)

    # FWFT: 数据应在empty=0时自动出现在输出
    assert dut.empty.value == 0, "写入后empty应=0"

    # 读数据
    await RisingEdge(dut.rd_clk)
    rd_val = dut.rd_data.value.integer
    dut.rd_en.value = 1
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 0

    # 注意：FWFT模式下，第一个数据在读使能前已出现在输出
    # rd_en触发下一次读取


@cocotb.test()
async def test_fifo_full_condition(dut):
    """TC-003: FIFO满条件 — 写满后full=1，不能再写（wr_en被忽略）"""
    cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

    dut.wr_en.value = 0
    dut.wr_data.value = 0
    dut.rd_en.value = 0

    await reset_fifo(dut)

    # 连续写直到满（FIFO_DEPTH=16）
    for i in range(16):
        await RisingEdge(dut.wr_clk)
        while dut.full.value == 1:
            await RisingEdge(dut.wr_clk)
        dut.wr_en.value = 1
        dut.wr_data.value = 0x1000 + i
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 0

    await ClockCycles(dut.wr_clk, 3)
    assert dut.full.value == 1, "写满16个后full应=1"


@cocotb.test()
async def test_fifo_empty_condition(dut):
    """TC-004: FIFO空条件 — 读空后empty=1"""
    cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

    dut.wr_en.value = 0
    dut.wr_data.value = 0
    dut.rd_en.value = 0

    await reset_fifo(dut)

    # 先写1个
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 1
    dut.wr_data.value = 0xAAAA
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 0

    await ClockCycles(dut.rd_clk, 8)

    # 读掉它
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 1
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 0

    await ClockCycles(dut.rd_clk, 5)
    assert dut.empty.value == 1, "读空后empty应=1"


@cocotb.test()
async def test_random_write_read(dut):
    """TC-005: 随机写读 — 随机速率压测"""
    cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

    dut.wr_en.value = 0
    dut.wr_data.value = 0
    dut.rd_en.value = 0

    await reset_fifo(dut)

    written = []
    read_back = []

    for _ in range(100):
        await RisingEdge(dut.wr_clk)
        if not dut.full.value and random.random() < 0.7:
            val = random.randint(0, 0xFFFFFFFFFFFF)
            dut.wr_en.value = 1
            dut.wr_data.value = val
            written.append(val)
        else:
            dut.wr_en.value = 0

        await RisingEdge(dut.rd_clk)
        if not dut.empty.value and random.random() < 0.6:
            dut.rd_en.value = 1
            read_back.append(dut.rd_data.value.integer)
        else:
            dut.rd_en.value = 0
