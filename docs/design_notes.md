# Design notes

## Milestone 2: golden model and filter core

### What a FIR filter does
Each output is a weighted sum of the last N input samples:

    y[n] = h[0]*x[n] + h[1]*x[n-1] + ... + h[N-1]*x[n-N+1]

The weights h are the coefficients. In Q1.15 the integer value 32768 means 1.0,
so the sum is shifted right by 15 bits to get back to the sample scale.

### Golden model (`model/fir_model.py`)
Integer-only Python, so it can be compared bit for bit with the hardware. It
uses the direct form (keep a history of samples, then sum). The RTL uses a
different structure, so a shared mistake is less likely. The model is itself
checked against `scipy.signal.lfilter`.

### Transposed form (`rtl/fir_core.sv`)
Direct form delays the input and then needs one long adder tree. Transposed form
sends each sample to all multipliers at once and delays the partial sums:

    z[k] = h[k]*x + z[k+1]        (z[k+1] is from the previous sample)
    y    = z[0]

- Good: only one adder between two registers, at any number of taps.
- Cost: the input drives every multiplier (high fan-out), and the delay
  registers are full accumulator width instead of sample width.

### Pipeline
Input register, multiplier registers, adder chain, output register. Latency is
4 clock cycles, and one sample can be accepted every cycle.

Each stage has a valid bit. The adder chain advances only for a real sample, so
a gap in the input cannot corrupt the filter state.

### Widths, rounding, saturation
- Accumulator: DATA_W + COEF_W + clog2(N_TAPS) = 37 bits for the defaults. The
  sum cannot overflow inside the filter.
- Round half up: add half an output LSB, then shift.
- Saturate: clamp to the 16-bit range instead of wrapping around, and flag it.

### Reset
The adder chain, valid bits and outputs are reset. The multiplier input and
output registers are not, because their values are only used when a valid bit is
set. This should help Quartus pack them into the DSP blocks; to be confirmed in
the fitter report.

### Not done yet
Coefficients are plain input ports. Avalon interfaces, registers and the two
coefficient banks come later.
