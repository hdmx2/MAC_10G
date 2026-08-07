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

    written_data = 0xABCD1234DEADBEEF

    # 写一个数据
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 1
    dut.wr_data.value = written_data
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 0

    # 等待数据同步到读侧
    await ClockCycles(dut.rd_clk, 10)

    # FWFT: 数据应在empty=0时自动出现在输出
    assert dut.empty.value == 0, "写入后empty应=0"

    # 验证FWFT模式下数据自动出现在输出端口
    assert dut.rd_data.value == written_data, \
        f"Data mismatch in FWFT: got {dut.rd_data.value:#x}, expected {written_data:#x}"

    # 读数据（触发下一次FWFT输出）
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 1
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 0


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


# ============================================================
# AT-03: 参数化测试 — FIFO_DEPTH sweep (4/8/16/32/64)
# ============================================================
for fifo_depth in [4, 8, 16, 32, 64]:
    @cocotb.test(skip=False)
    async def _param_depth_test(dut, d=fifo_depth):
        """参数化: FIFO_DEPTH={d} — 写满后full=1, 读空后empty=1"""
        cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
        cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

        dut.wr_en.value = 0
        dut.wr_data.value = 0
        dut.rd_en.value = 0

        await reset_fifo(dut)

        # 写满
        for i in range(d):
            await RisingEdge(dut.wr_clk)
            while dut.full.value == 1:
                await RisingEdge(dut.wr_clk)
            dut.wr_en.value = 1
            dut.wr_data.value = 0x1000 + i
        await RisingEdge(dut.wr_clk)
        dut.wr_en.value = 0

        await ClockCycles(dut.wr_clk, 3)
        assert dut.full.value == 1, f"FIFO_DEPTH={d}: 写满后full应=1"

        # 读空
        for _ in range(d):
            await RisingEdge(dut.rd_clk)
            while dut.empty.value == 1:
                await RisingEdge(dut.rd_clk)
            dut.rd_en.value = 1
        await RisingEdge(dut.rd_clk)
        dut.rd_en.value = 0

        await ClockCycles(dut.rd_clk, 5)
        assert dut.empty.value == 1, f"FIFO_DEPTH={d}: 读空后empty应=1"

    _param_depth_test.__name__ = f"test_param_fifo_depth_{fifo_depth}"
    _param_depth_test.__qualname__ = _param_depth_test.__name__
    globals()[_param_depth_test.__name__] = _param_depth_test


# ============================================================
# AT-05: FIFO回绕测试 — 写满→读空→再写满的完整循环
# ============================================================
@cocotb.test()
async def test_fifo_wraparound(dut):
    """TC-006: 回绕测试 — 写满→读空→再写满，验证Gray码指针回绕时满/空判断"""
    cocotb.start_soon(Clock(dut.wr_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.rd_clk, 8, units="ns").start())

    dut.wr_en.value = 0
    dut.wr_data.value = 0
    dut.rd_en.value = 0

    await reset_fifo(dut)

    # 第1轮: 写满16个
    for i in range(16):
        await RisingEdge(dut.wr_clk)
        while dut.full.value == 1:
            await RisingEdge(dut.wr_clk)
        dut.wr_en.value = 1
        dut.wr_data.value = 0xA000 + i
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 0

    await ClockCycles(dut.wr_clk, 3)
    assert dut.full.value == 1, "第1轮: 写满16个后full应=1"

    # 第1轮: 读空16个
    for _ in range(16):
        await RisingEdge(dut.rd_clk)
        while dut.empty.value == 1:
            await RisingEdge(dut.rd_clk)
        dut.rd_en.value = 1
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 0

    await ClockCycles(dut.rd_clk, 5)
    assert dut.empty.value == 1, "第1轮: 读空后empty应=1"

    # 第2轮: 再写满（Gray码指针已回绕）
    for i in range(16):
        await RisingEdge(dut.wr_clk)
        while dut.full.value == 1:
            await RisingEdge(dut.wr_clk)
        dut.wr_en.value = 1
        dut.wr_data.value = 0xB000 + i
    await RisingEdge(dut.wr_clk)
    dut.wr_en.value = 0

    await ClockCycles(dut.wr_clk, 3)
    assert dut.full.value == 1, "第2轮(回绕后): 写满16个后full应=1"
    assert dut.empty.value == 0, "第2轮(回绕后): 有数据时empty应=0"

    # 第2轮: 再读空
    for _ in range(16):
        await RisingEdge(dut.rd_clk)
        while dut.empty.value == 1:
            await RisingEdge(dut.rd_clk)
        dut.rd_en.value = 1
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 0

    await ClockCycles(dut.rd_clk, 5)
    assert dut.empty.value == 1, "第2轮(回绕后): 读空后empty应=1"
    assert dut.full.value == 0, "第2轮(回绕后): 读空后full应=0"
