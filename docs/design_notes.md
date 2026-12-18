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

### Direct form with a pipelined adder tree (`rtl/fir_core.sv`)
The first version used transposed form (partial sums delayed instead of samples).
Milestone 4 explains why it was replaced. The current core:

- keeps the last N samples in a delay line,
- multiplies every sample by its coefficient in one register stage,
- adds the products in a tree of clog2(N) register stages (two values per adder),
- rounds, shifts and saturates in a final stage.

Trade-off: the input delay line is only sample width, and a tree adds only
clog2(N) stages, but it needs all N coefficients at once (they are ports).

### Pipeline
Delay line, multiplier registers, clog2(N) adder levels, output stage. Latency is
clog2(N_TAPS) + 3 cycles: 8 for the default 32 taps. One sample can be accepted
every cycle.

Each stage has a valid bit. A gap in the input cannot corrupt the filter state.

### Widths, rounding, saturation
- Accumulator: DATA_W + COEF_W + clog2(N_TAPS) = 37 bits for the defaults. The
  sum cannot overflow inside the filter.
- Round half up: add half an output LSB, then shift.
- Saturate: clamp to the 16-bit range instead of wrapping around, and flag it.

### Reset
The delay line, valid bits and outputs are reset. The multiplier registers are
not, because their values are only used when a valid bit is set. This lets
Quartus pack them into the DSP blocks. The fitter report shows 16 DSP blocks for
32 multipliers, because one Cyclone V DSP block holds two 18x18 multipliers.

### Parameter sweep
`tb/run_sweep.py` runs the core tests for 8, 16, 32 and 64 taps and for
different data and coefficient widths (see `results/sweep.log`). All are compared
bit for bit with the model.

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
Latency through `fir_avalon` is 9 cycles for 32 taps: 8 in the core and 1 in the buffer.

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

## Milestone 5: Platform Designer system and Quartus build

`quartus/fir_avalon_hw.tcl` describes `fir_avalon` to Platform Designer: its
clock, reset, one Avalon-MM slave (`csr`) and two Avalon-ST interfaces. The
system `quartus/fir_system.qsys` contains a 200 MHz clock source and the filter,
with `csr`, `sink` and `source` exported. `quartus/fir_top.sv` wraps the
generated system so Quartus has a top level.

Simplification: the clock source's reset output feeds the filter directly. A
reset bridge would be the usual choice; `fir_avalon` already synchronises reset
itself, so this is safe here.

The compile was run by hand in the Quartus GUI. Results: `results/fir_top_system.*`
and `docs/timing_log.md`. Every port except the clock is a virtual pin, so
input/output timing is not part of the result.
