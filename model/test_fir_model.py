"""Checks the integer model against scipy's floating-point filter."""
import random

import numpy as np
from scipy.signal import lfilter

from fir_model import FirModel, round_and_saturate


def test_matches_lfilter_within_rounding():
    rng = random.Random(1)
    # Coefficients kept small enough that the output never saturates.
    coefs = [rng.randint(-1000, 1000) for _ in range(32)]
    samples = [rng.randint(-32768, 32767) for _ in range(5000)]

    model = FirModel(coefs)
    got = np.array(model.run(samples), dtype=float)
    ref = lfilter(np.array(coefs, dtype=float), [1.0], np.array(samples, dtype=float)) / 2**15

    assert model.sat_count == 0
    assert np.max(np.abs(got - ref)) <= 0.5


def test_round_half_up():
    half = 1 << 14
    assert round_and_saturate(half) == (1, False)
    assert round_and_saturate(half - 1) == (0, False)
    assert round_and_saturate(-half) == (0, False)
    assert round_and_saturate(-half - 1) == (-1, False)


def test_saturation_limits():
    assert round_and_saturate(32767 << 15) == (32767, False)
    assert round_and_saturate(32768 << 15) == (32767, True)
    assert round_and_saturate(-32768 << 15) == (-32768, False)
    assert round_and_saturate(-32769 << 15) == (-32768, True)
