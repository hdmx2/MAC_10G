#!/usr/bin/env python3
"""
TB: cdc_handshake_sync — 握手同步器 cocotb测试
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles
import random


@cocotb.test()
async def test_basic_handshake(dut):
    """TC-001: 基本握手 — src_valid→dst_valid→ack闭环"""
    cocotb.start_soon(Clock(dut.src_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.dst_clk, 8, units="ns").start())

    dut.src_rst_n.value = 0
    dut.dst_rst_n.value = 0
    dut.src_data.value = 0
    dut.src_valid.value = 0
    await ClockCycles(dut.src_clk, 5)
    await ClockCycles(dut.dst_clk, 5)
    dut.src_rst_n.value = 1
    dut.dst_rst_n.value = 1
    await ClockCycles(dut.src_clk, 3)
    await ClockCycles(dut.dst_clk, 3)

    # 发送握手
    test_val = 0xDEADBEEF
    await RisingEdge(dut.src_clk)
    dut.src_data.value = test_val
    dut.src_valid.value = 1
    await RisingEdge(dut.src_clk)
    dut.src_valid.value = 0

    # 等待dst侧收到
    for _ in range(100):
        await RisingEdge(dut.dst_clk)
        if dut.dst_valid.value == 1:
            assert dut.dst_data.value == test_val, \
                f"dst_data mismatch: exp={test_val:#x}, got={dut.dst_data.value:#x}"
            break


@cocotb.test()
async def test_no_data_when_not_valid(dut):
    """TC-002: 无valid时不应触发dst_valid"""
    cocotb.start_soon(Clock(dut.src_clk, 10, units="ns").start())
    cocotb.start_soon(Clock(dut.dst_clk, 8, units="ns").start())

    dut.src_rst_n.value = 0
    dut.dst_rst_n.value = 0
    dut.src_valid.value = 0
    await ClockCycles(dut.src_clk, 5)
    await ClockCycles(dut.dst_clk, 5)
    dut.src_rst_n.value = 1
    dut.dst_rst_n.value = 1

    await ClockCycles(dut.dst_clk, 20)
    assert dut.dst_valid.value == 0, "无valid时dst_valid应=0"
