#!/usr/bin/env python3
"""TB: axi_lite_if — AXI4-Lite接口适配 cocotb测试"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_write_transaction(dut):
    """TC-001: 写事务 — AW+W → B响应"""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 3)

    # 准备: reg_wr_ack延迟1周期
    # 发起写
    dut.s_axi_awaddr.value = 0x100
    dut.s_axi_awvalid.value = 1
    dut.s_axi_wdata.value = 0xDEADBEEF
    dut.s_axi_wstrb.value = 0xF
    dut.s_axi_wvalid.value = 1
    await ClockCycles(dut.clk, 1)

    # 确认awready和wready
    assert dut.s_axi_awready.value == 1, "awready应=1"

    # 模拟reg_wr_ack
    dut.reg_wr_ack.value = 1
    await ClockCycles(dut.clk, 1)
    dut.reg_wr_ack.value = 0
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0

    # 等待B响应
    dut.s_axi_bready.value = 1
    await ClockCycles(dut.clk, 2)

    assert dut.reg_addr.value == 0x100, "地址应正确转发"
    assert dut.reg_wr_data.value == 0xDEADBEEF, "数据应正确转发"


@cocotb.test()
async def test_read_transaction(dut):
    """TC-002: 读事务 — AR → R响应"""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 3)

    # 发起读
    dut.s_axi_araddr.value = 0x200
    dut.s_axi_arvalid.value = 1
    await ClockCycles(dut.clk, 1)

    assert dut.s_axi_arready.value == 1, "arready应=1"

    # 模拟reg_rd_ack + 数据
    dut.reg_rd_ack.value = 1
    dut.reg_rd_data.value = 0xCAFEBABE
    await ClockCycles(dut.clk, 1)
    dut.reg_rd_ack.value = 0
    dut.s_axi_arvalid.value = 0

    # 等待R响应
    dut.s_axi_rready.value = 1
    await ClockCycles(dut.clk, 2)

    assert dut.s_axi_rdata.value == 0xCAFEBABE, "读取数据应正确"
