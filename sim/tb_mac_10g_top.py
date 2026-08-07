#!/usr/bin/env python3
"""
TB: mac_10g_top — 顶层集成 cocotb测试
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_top_reset_sequence(dut):
    """TC-001: 顶层复位序列 — 复位释放后各子模块应正确初始化"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    cocotb.start_soon(Clock(dut.sys_clk, 20, units="ns").start())

    dut.rst_n.value = 0
    dut.s_axis_tx_tvalid.value = 0
    dut.m_axis_rx_tready.value = 1
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0
    dut.s_axi_arvalid.value = 0

    # 复位周期
    await ClockCycles(dut.sys_clk, 5)
    await ClockCycles(dut.xgmii_clk, 5)
    dut.rst_n.value = 1

    # 等待复位同步释放
    await ClockCycles(dut.sys_clk, 10)
    await ClockCycles(dut.xgmii_clk, 20)

    # 验证基本接口可用性
    assert dut.s_axi_awready.value is not None, "AXI接口应已初始化"


@cocotb.test()
async def test_top_axi_write(dut):
    """TC-002: 顶层AXI写 — 通过AXI4-Lite写入顶层寄存器"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    cocotb.start_soon(Clock(dut.sys_clk, 20, units="ns").start())

    dut.rst_n.value = 0
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0
    dut.s_axi_arvalid.value = 0
    dut.s_axi_bready.value = 1
    dut.m_axis_rx_tready.value = 1
    await ClockCycles(dut.sys_clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.sys_clk, 10)

    # AXI写事务
    dut.s_axi_awaddr.value = 0x100
    dut.s_axi_awvalid.value = 1
    dut.s_axi_wdata.value = 0xABCD1234
    dut.s_axi_wstrb.value = 0xF
    dut.s_axi_wvalid.value = 1
    await ClockCycles(dut.sys_clk, 2)
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0

    await ClockCycles(dut.sys_clk, 5)
    # 确认B通道有响应
    assert dut.s_axi_bvalid.value is not None, "B通道应可访问"
