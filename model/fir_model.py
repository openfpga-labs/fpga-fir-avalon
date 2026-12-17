"""Integer-exact reference model of the FIR filter.

Uses only Python ints. It is written in direct form on purpose: the RTL is
transposed form, so the two do not share a structure (or its mistakes).
"""


def round_and_saturate(acc, data_w=16, out_shift=15):
    """Round half up, shift, then clamp to data_w bits.

    Returns (value, saturated).
    """
    half = (1 << out_shift) >> 1
    value = (acc + half) >> out_shift  # Python >> on ints is arithmetic
    hi = (1 << (data_w - 1)) - 1
    lo = -(1 << (data_w - 1))
    if value > hi:
        return hi, True
    if value < lo:
        return lo, True
    return value, False


class FirModel:
    def __init__(self, coefs, data_w=16, out_shift=15):
        self.coefs = list(coefs)
        self.data_w = data_w
        self.out_shift = out_shift
        self.sat_count = 0
        self.history = [0] * len(self.coefs)  # newest sample first

    def step(self, sample):
        """Accept one input sample and return the matching output sample."""
        self.history = [sample] + self.history[:-1]
        acc = sum(h * x for h, x in zip(self.coefs, self.history))
        value, saturated = round_and_saturate(acc, self.data_w, self.out_shift)
        self.sat_count += saturated
        return value

    def run(self, samples):
        return [self.step(s) for s in samples]
