#!/usr/bin/env python3
"""
TB: reset_sync — 复位同步释放 cocotb测试
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_async_reset_assert(dut):
    """TC-001: 异步复位 — async_rst_n_in=0时应立即输出sync_rst_n_out=0"""
    cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

    dut.async_rst_n_in.value = 1
    await ClockCycles(dut.clk_dst, 5)

    dut.async_rst_n_in.value = 0
    await ClockCycles(dut.clk_dst, 2)

    assert dut.sync_rst_n_out.value == 0, "异步复位应在1周期内生效"


@cocotb.test()
async def test_sync_release(dut):
    """TC-002: 同步释放 — async_rst_n_in=1后2~3周期内sync_rst_n_out=1"""
    cocotb.start_soon(Clock(dut.clk_dst, 10, units="ns").start())

    dut.async_rst_n_in.value = 0
    await ClockCycles(dut.clk_dst, 5)

    dut.async_rst_n_in.value = 1
    # 等待2-3周期
    await ClockCycles(dut.clk_dst, 3)

    assert dut.sync_rst_n_out.value == 1, "3周期内应同步释放"
