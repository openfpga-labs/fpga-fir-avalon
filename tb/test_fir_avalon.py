"""fir_avalon tests: streams, registers and coefficient swapping."""
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge

from fir_model import FirModel

CTRL, STATUS, IN_COUNT, OUT_COUNT, SAT_COUNT, ID = range(6)
COEF_BASE = 0x40
ENABLE, CLEAR, SWAP = 1, 2, 4


async def write(dut, address, value):
    dut.avs_address.value = address
    dut.avs_writedata.value = value & 0xFFFFFFFF
    dut.avs_write.value = 1
    await FallingEdge(dut.clk)
    dut.avs_write.value = 0


async def read(dut, address):
    dut.avs_address.value = address
    dut.avs_read.value = 1
    await FallingEdge(dut.clk)
    dut.avs_read.value = 0
    return int(dut.avs_readdata.value)


async def reset(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    for name in ("reset_n", "asi_valid", "asi_data", "aso_ready",
                 "avs_address", "avs_read", "avs_write", "avs_writedata"):
        getattr(dut, name).value = 0
    for _ in range(3):
        await FallingEdge(dut.clk)
    dut.reset_n.value = 1
    for _ in range(3):
        await FallingEdge(dut.clk)


async def load_shadow(dut, coefs):
    for k, h in enumerate(coefs):
        await write(dut, COEF_BASE + k, h)


async def setup(dut, coefs):
    await reset(dut)
    await load_shadow(dut, coefs)
    await write(dut, CTRL, ENABLE | SWAP)
    await FallingEdge(dut.clk)


async def stream(dut, samples, rng=None, writes=None):
    """Send samples and collect outputs.

    With rng, asi_valid has gaps and aso_ready has pauses. `writes` maps a cycle
    number to (address, value) written in that cycle. Also returns the cycles of
    input and output transfers, and for each write how many samples had been
    accepted by the end of its cycle.
    """
    pending = list(samples)
    writes = writes or {}
    outputs, in_cycles, out_cycles, accepted_at_write = [], [], [], []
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
        dut.avs_write.value = int(cycle in writes)
        if cycle in writes:
            dut.avs_address.value = writes[cycle][0]
            dut.avs_writedata.value = writes[cycle][1]

        valid = int(dut.aso_valid.value)
        if held is not None:
            assert valid and int(dut.aso_data.value) == held, "output changed while stalled"
        if offering and int(dut.asi_ready.value):
            pending.pop(0)
            in_cycles.append(cycle)
            offering = False
        if cycle in writes:
            accepted_at_write.append(len(in_cycles))
        if valid and ready:
            outputs.append(dut.aso_data.value.to_signed())
            out_cycles.append(cycle)
        held = int(dut.aso_data.value) if valid and not ready else None

        await FallingEdge(dut.clk)
        cycle += 1
        idle = 0 if pending or valid else idle + 1
        assert cycle < 20 * len(samples) + 1000, "stream hung"
    return outputs, in_cycles, out_cycles, accepted_at_write


def random_coefs(rng, n, limit=32767):
    return [rng.randint(-limit, limit) for _ in range(n)]


def random_samples(rng, count):
    return [rng.randint(-32768, 32767) for _ in range(count)]


@cocotb.test()
async def random_backpressure_loses_nothing(dut):
    rng = random.Random(11)
    coefs = random_coefs(rng, len(dut.coef))
    samples = random_samples(rng, 3000)
    await setup(dut, coefs)
    outputs, _, _, _ = await stream(dut, samples, rng)
    assert outputs == FirModel(coefs).run(samples)


@cocotb.test()
async def one_sample_per_clock(dut):
    rng = random.Random(12)
    coefs = random_coefs(rng, len(dut.coef))
    samples = random_samples(rng, 500)
    await setup(dut, coefs)
    outputs, in_cycles, out_cycles, _ = await stream(dut, samples)
    assert outputs == FirModel(coefs).run(samples)
    assert in_cycles == list(range(in_cycles[0], in_cycles[0] + len(samples)))
    assert out_cycles == list(range(out_cycles[0], out_cycles[0] + len(samples)))
    dut._log.info("latency: %d cycles", out_cycles[0] - in_cycles[0])


@cocotb.test()
async def swap_mid_stream_switches_at_one_sample(dut):
    """Every sample accepted up to the swap write uses the old coefficients."""
    rng = random.Random(13)
    n = len(dut.coef)
    sets = [random_coefs(rng, n) for _ in range(6)]
    samples = random_samples(rng, 3000)
    await setup(dut, sets[0])

    # Each new set is written one word per cycle, then swapped in mid-stream.
    writes, swap_cycles = {}, []
    for i, coefs in enumerate(sets[1:]):
        start = 200 + 700 * i
        for k, h in enumerate(coefs):
            writes[start + k] = (COEF_BASE + k, h & 0xFFFF)
        writes[start + n + 20] = (CTRL, ENABLE | SWAP)
        swap_cycles.append(start + n + 20)

    outputs, _, _, accepted = await stream(dut, samples, rng, writes)
    ordered = sorted(writes)
    boundaries = [accepted[ordered.index(c)] for c in swap_cycles]

    model = FirModel(sets[0])
    expected = []
    for index, sample in enumerate(samples):
        while boundaries and index == boundaries[0]:
            boundaries.pop(0)
            model.coefs = sets[len(sets) - 1 - len(boundaries)]
        expected.append(model.step(sample))
    assert not boundaries, "a swap happened after the last sample"
    assert outputs == expected


@cocotb.test()
async def registers(dut):
    rng = random.Random(14)
    n = len(dut.coef)
    await reset(dut)
    for address in (CTRL, STATUS, IN_COUNT, OUT_COUNT, SAT_COUNT):
        assert await read(dut, address) == 0
    assert await read(dut, ID) == 0x0F1A0001
    assert int(dut.asi_ready.value) == 0, "must not accept samples while disabled"

    coefs = random_coefs(rng, n)
    await load_shadow(dut, coefs)
    assert await read(dut, STATUS) == 0
    await write(dut, CTRL, ENABLE | SWAP)
    await FallingEdge(dut.clk)
    assert await read(dut, STATUS) == 1
    assert await read(dut, CTRL) == ENABLE, "clear and swap bits clear themselves"

    samples = [32767, -32768] * 100 + random_samples(rng, 300)
    outputs, _, _, _ = await stream(dut, samples, rng)
    model = FirModel(coefs)
    assert outputs == model.run(samples)
    assert model.sat_count > 0
    assert await read(dut, IN_COUNT) == len(samples)
    assert await read(dut, OUT_COUNT) == len(samples)
    assert await read(dut, SAT_COUNT) == model.sat_count

    await write(dut, CTRL, ENABLE | CLEAR)
    for address in (IN_COUNT, OUT_COUNT, SAT_COUNT):
        assert await read(dut, address) == 0
