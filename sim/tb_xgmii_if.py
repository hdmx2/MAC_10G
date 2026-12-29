#!/usr/bin/env python3
# OBSOLETE (0015): 仅测死模块 xgmii_if（顶层未例化），已从回归清单移除，勿再执行。
"""TB: xgmii_if — XGMII接口适配 cocotb测试"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles


@cocotb.test()
async def test_tx_path_mapping(dut):
    """TC-001: TX通路映射 — xgmii_txd→axis_tx_tdata直通"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.xgmii_clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.xgmii_clk, 3)

    dut.xgmii_txd.value = 0xDEADBEEF12345678
    dut.xgmii_txc.value = 0x00
    await ClockCycles(dut.xgmii_clk, 2)

    assert dut.axis_tx_tdata.value == dut.xgmii_txd.value, \
        f"TX data mismatch: {dut.axis_tx_tdata.value:#x} vs {dut.xgmii_txd.value:#x}"


@cocotb.test()
async def test_rx_path_mapping(dut):
    """TC-002: RX通路映射 — axis_rx→xgmii_rxd直通"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.xgmii_clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.xgmii_clk, 3)

    dut.axis_rx_tdata.value = 0xCAFEBABE87654321
    dut.axis_rx_tkeep.value = 0xFF
    await ClockCycles(dut.xgmii_clk, 2)

    assert dut.xgmii_rxd.value == dut.axis_rx_tdata.value, \
        "RX data mismatch"


@cocotb.test()
async def test_tkeep_txc_mapping(dut):
    """TC-003: tkeep/txc映射 — txc非全0 / tkeep非全1 / 部分字节控制"""
    cocotb.start_soon(Clock(dut.xgmii_clk, 6.4, units="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.xgmii_clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.xgmii_clk, 3)

    # 场景1: txc非全0（控制字符出现），tkeep应反映有效数据字节
    dut.xgmii_txd.value = 0x1122334455667788
    dut.xgmii_txc.value = 0x01  # 仅最低字节为控制字符
    await ClockCycles(dut.xgmii_clk, 2)
    # txc[0]=1时，tkeep[0]应为0（控制字节不是数据）
    assert (dut.axis_tx_tkeep.value & 1) == 0, \
        f"txc[0]=1时tkeep[0]应为0, 实际tkeep={dut.axis_tx_tkeep.value:#x}"

    # 场景2: txc非全0，验证非控制字节的tkeep正确性
    dut.xgmii_txd.value = 0xAABBCCDDEEFF0011
    dut.xgmii_txc.value = 0x0F  # 低4字节为控制字符
    await ClockCycles(dut.xgmii_clk, 2)
    # 低4字节(txc=1)对应的tkeep应为0
    assert (dut.axis_tx_tkeep.value & 0x0F) == 0, \
        f"txc[3:0]=1时tkeep[3:0]应全0, 实际tkeep={dut.axis_tx_tkeep.value:#x}"
    # 高4字节(txc=0)对应的tkeep应为1
    assert (dut.axis_tx_tkeep.value & 0xF0) == 0xF0, \
        f"txc[7:4]=0时tkeep[7:4]应全1, 实际tkeep={dut.axis_tx_tkeep.value:#x}"

    # 场景3: tkeep非全1时（混合控制/数据字节），验证映射一致性
    # 低2字节数据、高6字节控制
    dut.xgmii_txd.value = 0x000000000000A5A5
    dut.xgmii_txc.value = 0xFC  # 仅bit[1:0]为数据字节
    await ClockCycles(dut.xgmii_clk, 2)
    assert (dut.axis_tx_tkeep.value & 0x03) == 0x03, \
        f"txc[1:0]=0时tkeep[1:0]应为0x3, 实际tkeep={dut.axis_tx_tkeep.value:#x}"
    assert (dut.axis_tx_tkeep.value & 0xFC) == 0x00, \
        f"txc[7:2]=1时tkeep[7:2]应全0, 实际tkeep={dut.axis_tx_tkeep.value:#x}"
