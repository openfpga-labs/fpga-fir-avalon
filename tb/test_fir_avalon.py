"""Avalon-ST tests: back-pressure and throughput, checked against the model."""
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge

from fir_model import FirModel


async def setup(dut, coefs):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.reset_n.value = 0
    dut.asi_valid.value = 0
    dut.asi_data.value = 0
    dut.aso_ready.value = 0
    for k, h in enumerate(coefs):
        dut.coef[k].value = h
    for _ in range(3):
        await FallingEdge(dut.clk)
    dut.reset_n.value = 1
    for _ in range(3):
        await FallingEdge(dut.clk)


async def stream(dut, samples, rng=None):
    """Send samples and collect outputs.

    With rng, asi_valid has gaps and aso_ready has pauses. Returns the outputs
    and the cycle numbers at which inputs and outputs transferred.
    """
    pending = list(samples)
    outputs, in_cycles, out_cycles = [], [], []
    offering = False
    held = None  # output word waiting for aso_ready
    cycle = 0
    idle = 0
    while idle < 50:
        # Avalon-ST: once valid is raised it stays up until accepted.
        if not offering:
            offering = bool(pending) and (rng is None or rng.random() > 0.3)
        ready = 1 if rng is None else int(rng.random() > 0.4)
        dut.asi_valid.value = int(offering)
        if offering:
            dut.asi_data.value = pending[0] & 0xFFFF
        dut.aso_ready.value = ready

        valid = int(dut.aso_valid.value)
        if held is not None:
            assert valid and int(dut.aso_data.value) == held, "output changed while stalled"
        accepted = offering and int(dut.asi_ready.value)
        if accepted:
            pending.pop(0)
            in_cycles.append(cycle)
            offering = False
        if valid and ready:
            outputs.append(dut.aso_data.value.to_signed())
            out_cycles.append(cycle)
        held = int(dut.aso_data.value) if valid and not ready else None

        await FallingEdge(dut.clk)
        cycle += 1
        idle = 0 if pending or valid else idle + 1
        assert cycle < 20 * len(samples) + 1000, "stream hung"
    return outputs, in_cycles, out_cycles


def make_case(dut, seed, count):
    rng = random.Random(seed)
    coefs = [rng.randint(-32767, 32767) for _ in range(len(dut.coef))]
    samples = [rng.randint(-32768, 32767) for _ in range(count)]
    return rng, coefs, samples


@cocotb.test()
async def random_backpressure_loses_nothing(dut):
    rng, coefs, samples = make_case(dut, 11, 3000)
    await setup(dut, coefs)
    outputs, _, _ = await stream(dut, samples, rng)
    assert outputs == FirModel(coefs).run(samples)


@cocotb.test()
async def one_sample_per_clock(dut):
    _, coefs, samples = make_case(dut, 12, 500)
    await setup(dut, coefs)
    outputs, in_cycles, out_cycles = await stream(dut, samples)
    assert outputs == FirModel(coefs).run(samples)
    # No gaps on either side once running.
    assert in_cycles == list(range(in_cycles[0], in_cycles[0] + len(samples)))
    assert out_cycles == list(range(out_cycles[0], out_cycles[0] + len(samples)))
    dut._log.info("latency: %d cycles", out_cycles[0] - in_cycles[0])
