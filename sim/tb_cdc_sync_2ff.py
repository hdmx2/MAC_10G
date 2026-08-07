#!/usr/bin/env python3
"""
TB: cdc_sync_2ff — 2-FF同步器 cocotb测试
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles
import random


@cocotb.test()
async def test_basic_sync_positive_edge(dut):
    """TC-001: 正跳变同步 — signal_in从0到1，输出延迟2~3周期"""
    cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

    dut.rst_n_dst.value = 0
    dut.signal_in.value = 0
    await ClockCycles(dut.clk_dst, 5)
    dut.rst_n_dst.value = 1
    await ClockCycles(dut.clk_dst, 3)

    # 输入正跳变
    dut.signal_in.value = (1 << dut.N) - 1  # 全1
    await ClockCycles(dut.clk_dst, 1)

    # 第1个周期：输出可能还是0
    # 第2-3个周期：输出应稳定
    await ClockCycles(dut.clk_dst, 2)
    assert dut.signal_out.value == dut.signal_in.value, \
        f"2周期后输出应与输入一致: exp={dut.signal_in.value}, got={dut.signal_out.value}"


@cocotb.test()
async def test_basic_sync_negative_edge(dut):
    """TC-002: 负跳变同步 — signal_in从1到0"""
    cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

    dut.rst_n_dst.value = 0
    dut.signal_in.value = (1 << dut.N) - 1
    await ClockCycles(dut.clk_dst, 5)
    dut.rst_n_dst.value = 1
    await ClockCycles(dut.clk_dst, 5)

    # 输入负跳变
    dut.signal_in.value = 0
    await ClockCycles(dut.clk_dst, 3)

    assert dut.signal_out.value == 0, "3周期后输出应=0"


@cocotb.test()
async def test_reset_behavior(dut):
    """TC-003: 复位行为 — 复位时输出=0"""
    cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

    dut.signal_in.value = (1 << dut.N) - 1
    dut.rst_n_dst.value = 0
    await ClockCycles(dut.clk_dst, 3)

    assert dut.signal_out.value == 0, "复位时输出应=0"


@cocotb.test()
async def test_param_sweep_N1(dut):
    """TC-004: 参数化N=1测试 — 默认1-bit同步"""
    cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

    dut.rst_n_dst.value = 0
    await ClockCycles(dut.clk_dst, 3)
    dut.rst_n_dst.value = 1
    await ClockCycles(dut.clk_dst, 3)

    for _ in range(10):
        dut.signal_in.value = random.randint(0, 1)
        await ClockCycles(dut.clk_dst, 3)
        assert dut.signal_out.value == dut.signal_in.value, \
            "同步后应一致"


# ============================================================
# AT-03: 参数化测试 — N width sweep (2/4/8/16/32)
# ============================================================
for test_n in [2, 4, 8, 16, 32]:
    @cocotb.test(skip=False)
    async def _param_n_test(dut, n=test_n):
        """参数化: N={n} — 多bit同步正跳变后输出与输入一致"""
        cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

        dut.rst_n_dst.value = 0
        dut.signal_in.value = 0
        await ClockCycles(dut.clk_dst, 5)
        dut.rst_n_dst.value = 1
        await ClockCycles(dut.clk_dst, 3)

        # 正跳变: 所有bit翻转
        dut.signal_in.value = (1 << n) - 1
        await ClockCycles(dut.clk_dst, 3)

        assert dut.signal_out.value == (1 << n) - 1, \
            f"N={n}: 正跳变输出应为全1, got={dut.signal_out.value:#x}"

        # 负跳变: 全部清零
        dut.signal_in.value = 0
        await ClockCycles(dut.clk_dst, 3)

        assert dut.signal_out.value == 0, \
            f"N={n}: 负跳变输出应为0, got={dut.signal_out.value}"

        # 随机模式
        for _ in range(5):
            val = random.randint(0, (1 << n) - 1)
            dut.signal_in.value = val
            await ClockCycles(dut.clk_dst, 3)
            assert dut.signal_out.value == val, \
                f"N={n}: 随机值同步不一致"

    _param_n_test.__name__ = f"test_param_N{n}"
    _param_n_test.__qualname__ = _param_n_test.__name__
    globals()[_param_n_test.__name__] = _param_n_test
