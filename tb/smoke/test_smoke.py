"""Toolchain smoke test: cocotb driving a trivial DUT."""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge


@cocotb.test()
async def adder_adds(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    for a, b in [(0, 0), (1, 2), (200, 100), (255, 255)]:
        await FallingEdge(dut.clk)
        dut.a.value = a
        dut.b.value = b
        await FallingEdge(dut.clk)
        assert int(dut.sum.value) == a + b
