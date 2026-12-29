#!/usr/bin/env python3
# OBSOLETE (0015): 仅测死模块 clk_gen（顶层未例化），已从回归清单移除，勿再执行。
"""
TB: clk_gen — 时钟生成模块 cocotb测试
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_bypass_mode(dut):
    """TC-001: 旁路模式 — cfg_bypass=1时clk_out跟随clk_in翻转"""
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())

    dut.rst_n_in.value = 0
    dut.cfg_div_ratio.value = 4
    dut.cfg_clk_en.value = 1
    dut.cfg_bypass.value = 1
    await ClockCycles(dut.clk_in, 5)
    dut.rst_n_in.value = 1
    await ClockCycles(dut.clk_in, 20)

    # 验证clk_out跟随clk_in翻转：在连续两个clk_in上升沿采样clk_out，
    # 旁路模式下clk_out应与clk_in同相（或反相，取决于实现），但必须有跳变
    prev_in = dut.clk_in.value
    prev_out = dut.clk_out.value

    # 等待至少一个完整时钟周期后采样
    await RisingEdge(dut.clk_in)
    cur_in = dut.clk_in.value
    cur_out = dut.clk_out.value

    assert cur_in != prev_in, f"clk_in did not toggle: prev={prev_in}, cur={cur_in}"
    assert cur_out != prev_out, f"clk_out did not toggle in bypass mode: prev={prev_out}, cur={cur_out}"


@cocotb.test()
async def test_lock_indicator(dut):
    """TC-002: 锁定指示 — 复位后约8周期clk_locked=1"""
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())

    dut.rst_n_in.value = 0
    dut.cfg_div_ratio.value = 1
    dut.cfg_clk_en.value = 1
    dut.cfg_bypass.value = 0
    await ClockCycles(dut.clk_in, 3)
    dut.rst_n_in.value = 1
    await ClockCycles(dut.clk_in, 10)

    assert dut.clk_locked.value == 1, "10周期后应锁定"
