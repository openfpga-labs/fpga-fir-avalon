"""fir_core tests. Every output is compared bit-exactly with the Python model."""
import math
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge

from fir_model import FirModel, round_and_saturate

# Sizes come from the run script so the same tests cover several configurations.
DATA_W = int(os.getenv("FIR_DATA_W", "16"))
COEF_W = int(os.getenv("FIR_COEF_W", "16"))
N_TAPS = int(os.getenv("FIR_N_TAPS", "32"))
LATENCY = math.ceil(math.log2(N_TAPS)) + 3  # clock edges from accepting a sample to its output
FULL_NEG = -(1 << (DATA_W - 1))
DATA_MAX = (1 << (DATA_W - 1)) - 1
COEF_MAX = (1 << (COEF_W - 1)) - 1


def random_coefs(rng, n, limit):
    return [rng.randint(-limit, limit) for _ in range(n)]


async def setup(dut, coefs):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.rst_n.value = 0
    dut.en.value = 1
    dut.in_valid.value = 0
    dut.in_data.value = 0
    for k, h in enumerate(coefs):
        dut.coef[k].value = h
    for _ in range(3):
        await FallingEdge(dut.clk)
    dut.rst_n.value = 1
    await FallingEdge(dut.clk)


async def stream(dut, samples, rng=None):
    """Drive samples and collect (output, saturated) pairs.

    With rng, also insert random input gaps and pipeline stalls.
    """
    pending = list(samples)
    results = []
    idle = 0
    while idle < 2 * LATENCY:
        en = 1 if rng is None else int(rng.random() > 0.3)
        valid = bool(pending) and (rng is None or rng.random() > 0.3)
        dut.en.value = en
        dut.in_valid.value = int(valid)
        if valid:
            dut.in_data.value = pending[0]
        await FallingEdge(dut.clk)
        if en:
            if valid:
                pending.pop(0)
            if int(dut.out_valid.value):
                results.append((dut.out_data.value.to_signed(), int(dut.out_sat.value)))
        if not pending:
            idle += en
    return results


def check(results, coefs, samples):
    model = FirModel(coefs, data_w=DATA_W)
    expected = []
    for s in samples:
        before = model.sat_count
        value = model.step(s)
        expected.append((value, model.sat_count - before))
    assert len(results) == len(expected)
    for i, (got, exp) in enumerate(zip(results, expected)):
        assert got == exp, f"output {i}: got {got}, expected {exp}"


@cocotb.test()
async def impulse_response(dut):
    n = len(dut.coef)
    coefs = random_coefs(random.Random(2), n, COEF_MAX)
    await setup(dut, coefs)
    # -32768 is exactly -1.0 in Q1.15, so the output is the negated coefficients.
    samples = [FULL_NEG] + [0] * (n + 4)
    results = await stream(dut, samples)
    check(results, coefs, samples)
    if DATA_W == 15 + 1 and COEF_W == 16:  # exactly -1.0 in Q1.15 only for 16-bit data
        assert [v for v, _ in results[:n]] == [-h for h in coefs]


@cocotb.test()
async def step_response(dut):
    n = len(dut.coef)
    coefs = random_coefs(random.Random(3), n, COEF_MAX // 20)
    await setup(dut, coefs)
    level = DATA_MAX * 6 // 10
    samples = [level] * (2 * n)
    results = await stream(dut, samples)
    check(results, coefs, samples)
    settled, _ = round_and_saturate(level * sum(coefs), DATA_W, 15)
    assert all(v == settled for v, _ in results[n - 1:])


@cocotb.test()
async def latency_matches(dut):
    n = len(dut.coef)
    await setup(dut, [1000] * n)
    dut.in_valid.value = 1
    dut.in_data.value = 1000
    edges = 0
    while not int(dut.out_valid.value):
        await FallingEdge(dut.clk)
        dut.in_valid.value = 0
        edges += 1
        assert edges <= 20
    dut._log.info("measured latency: %d cycles", edges)
    assert edges == LATENCY


@cocotb.test()
async def random_with_gaps_stalls_and_saturation(dut):
    rng = random.Random(4)
    n = len(dut.coef)
    coefs = random_coefs(rng, n, COEF_MAX)  # large enough to saturate often
    await setup(dut, coefs)
    samples = [rng.randint(FULL_NEG, DATA_MAX) for _ in range(2000)]
    results = await stream(dut, samples, rng)
    check(results, coefs, samples)
    saturated = sum(s for _, s in results)
    dut._log.info("saturated outputs: %d of %d", saturated, len(results))
    # Saturation is only possible if the largest possible sum exceeds the output range.
    can_saturate = n * (1 << (DATA_W - 1)) * (1 << (COEF_W - 1)) >> 15 > DATA_MAX
    assert saturated < len(results)
    assert saturated > 0 or not can_saturate
