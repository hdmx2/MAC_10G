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


# ============================================================
# AT-06: 背靠背握手 + 反压场景
# ============================================================
@cocotb.test()
async def test_back_to_back_handshake(dut):
    """TC-003: 背靠背握手 — 连续两次握手中间无间隙"""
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

    # 连续两次握手，中间无间隙
    test_vals = [0xDEAD0001, 0xBEEF0002]
    results = []

    for test_val in test_vals:
        await RisingEdge(dut.src_clk)
        dut.src_data.value = test_val
        dut.src_valid.value = 1
        await RisingEdge(dut.src_clk)
        dut.src_valid.value = 0
        # 立即发起下一次（无间隙）
        # 但需等待当前握手完成

    # 收集dst侧收到的数据
    for _ in range(200):
        await RisingEdge(dut.dst_clk)
        if dut.dst_valid.value == 1:
            results.append(dut.dst_data.value.integer)
            if len(results) == 2:
                break

    assert len(results) == 2, f"背靠背: 应收到2次数据, 实际{len(results)}"
    assert results[0] == test_vals[0], \
        f"背靠背第1次: exp={test_vals[0]:#x}, got={results[0]:#x}"
    assert results[1] == test_vals[1], \
        f"背靠背第2次: exp={test_vals[1]:#x}, got={results[1]:#x}"


@cocotb.test()
async def test_backpressure(dut):
    """TC-004: 反压 — src持续valid + dst不定期ready组合场景"""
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

    # src侧持续发送valid（每次握手完成后立即发起下一次）
    num_handshakes = 5
    results = []

    # 在后台持续发起握手
    async def src_driver():
        for i in range(num_handshakes):
            await RisingEdge(dut.src_clk)
            dut.src_data.value = 0xA000 + i
            dut.src_valid.value = 1
            await RisingEdge(dut.src_clk)
            dut.src_valid.value = 0
            # 模拟反压：等待dst侧消化（不等就直接下一次会被阻塞）
            await ClockCycles(dut.src_clk, random.randint(1, 5))

    # 收集dst侧收到的数据
    async def dst_collector():
        collected = 0
        while collected < num_handshakes:
            await RisingEdge(dut.dst_clk)
            if dut.dst_valid.value == 1:
                results.append(dut.dst_data.value.integer)
                collected += 1
                # 模拟dst侧反压：不定期不接收（但实际自动ack）
                if random.random() < 0.3:
                    await ClockCycles(dut.dst_clk, random.randint(2, 5))

    await cocotb.start(src_driver())
    await cocotb.start(dst_collector())
    await ClockCycles(dut.dst_clk, 300)

    assert len(results) == num_handshakes, \
        f"反压场景: 应收到{num_handshakes}次数据, 实际{len(results)}"
    for i, val in enumerate(results):
        assert val == 0xA000 + i, \
            f"反压场景第{i}次数据: exp={0xA000+i:#x}, got={val:#x}"
