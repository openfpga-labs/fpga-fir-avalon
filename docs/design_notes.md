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

## Milestone 3: Avalon-ST streaming

### Handshake
A sample moves on a clock edge where valid and ready are both high
(readyLatency = 0). The sender keeps the data unchanged until then.

### Back-pressure
`fir_core` holds completely when its enable is low. `skid_buffer` sits on the
output and provides that enable.

A registered ready reaches the producer one cycle late, so one extra word can
arrive after the output blocks. The skid register stores it. This keeps one
sample per clock when the receiver is ready, with no combinational path from
`aso_ready` to `asi_ready`.

### Reset
`reset_sync` asserts reset immediately and releases it through two flip-flops,
so all registers leave reset on the same clock edge.

### Measured in simulation
Latency through `fir_avalon` is 5 cycles: 4 in the core and 1 in the buffer.

## Milestone 4: registers and coefficient swapping

### Why the core changed from transposed to direct form
In transposed form the adder chain holds partial sums made with earlier
coefficients, so changing coefficients would mix old and new values in one
output. In direct form all products of an output are made on one clock edge, so
each output uses exactly one set. The adders form a pipelined tree. The cost is
latency: 8 cycles in the core, 9 through `fir_avalon`.

### What "atomic" means here
Coefficient writes go to a shadow copy. Writing `swap_coef` copies all of it to
the active copy on one clock edge. Every sample accepted up to and including the
cycle of that write uses the old set; every later sample uses the new set.
If a sample is waiting for the multipliers while the pipeline is stalled, the
copy waits for it.

Do not write new coefficients until STATUS bit 0 has changed, which shows the
swap has happened. The bit flips on every swap.

### Registers
CTRL.enable is 0 after reset, so no samples are accepted until software sets it.
Disabling stops new samples; samples already inside still come out.
