# fpga-fir-avalon

A streaming FIR filter for Intel Cyclone V, with Avalon-ST data interfaces and an
Avalon-MM register interface, packaged as a Platform Designer component.

> **Simulation and Quartus implementation only; not run on hardware.
> I/O timing not covered; core logic only.**

## What it does
Takes 16-bit samples in, applies a 32-tap filter (Q1.15 coefficients), and
returns 16-bit samples, one per clock. Output is rounded and saturates instead of
wrapping (a flag counts saturated samples). Coefficients can be replaced while
streaming, atomically: every sample uses either the complete old set or the
complete new set.

```
 Avalon-ST sink --> [ fir_core: delay line -> 32 multipliers -> adder tree -> round/saturate ] --> skid buffer --> Avalon-ST source
                              ^ coefficients (active bank)
 Avalon-MM csr --> [ avmm_regs: control, status, counters, shadow coefficients ]
 reset_n --> [ reset_sync ]
```

## Interfaces
| Interface | Type | Notes |
|---|---|---|
| `sink` | Avalon-ST sink | valid/ready/data[16], readyLatency 0 |
| `source` | Avalon-ST source | valid/ready/data[16], readyLatency 0 |
| `csr` | Avalon-MM slave | 32-bit data, word addresses, read latency 1, no waitrequest |
| `clock`, `reset` | clock / active-low reset | reset released synchronously |

## Register map (word addresses)
| Addr | Name | Description |
|---|---|---|
| 0x00 | CTRL | bit0 enable (0 after reset); bit1 clear counters (self-clearing); bit2 swap coefficients (self-clearing) |
| 0x01 | STATUS | bit0 toggles each time a swap is applied |
| 0x02 | IN_COUNT | samples accepted |
| 0x03 | OUT_COUNT | samples delivered |
| 0x04 | SAT_COUNT | saturated outputs |
| 0x05 | ID | 0x0F1A0001 |
| 0x40+k | COEF[k] | write-only shadow coefficient k |

Write new coefficients, then set CTRL bit2. Wait for STATUS bit0 to change before
writing the next set.

## Layout
`rtl/` SystemVerilog · `model/` Python golden model · `tb/` cocotb tests ·
`quartus/` project, Platform Designer component and system · `constraints/` SDC ·
`results/` saved tool output · `docs/` design notes, timing log, Quartus guide.

## Run the tests
Needs Python with `cocotb` and `pytest`, and Questa. Add Questa to `PATH`, then:

```
python tb/run_tests.py      # fir_core and fir_avalon suites
python tb/run_sweep.py      # several sizes of fir_core
python -m pytest -q model   # model self-checks
```

## Results
All numbers come from saved logs and reports in `results/`.

| What | Result | Source |
|---|---|---|
| Model tests (incl. comparison with `scipy.signal.lfilter`) | 3 passed | `pytest` |
| `fir_core` and `fir_avalon` cocotb suites (Questa) | 8 of 8 passed, bit-exact against the model | `results/questa_run.log` |
| Size sweep: 8/16/32/64 taps, 12- and 16-bit data, 10- and 16-bit coefficients | 5 configurations, 4 tests each, all passed | `results/sweep.log` |
| Latency | 8 cycles in the core, 9 through `fir_avalon` (32 taps) | `results/questa_run.log` |
| Throughput | one sample per clock, no gaps | `results/questa_run.log` |
| Quartus 25.1 Lite, Cyclone V 5CSEMA5F31C6, 200 MHz target | **Fmax 231.75 MHz** (slow 85 C), setup slack +0.685 ns, hold +0.189 ns | `results/fir_top_system.sta.*` |
| Resources | 850 ALMs, 2334 registers, 16 DSP blocks, 0 memory bits | `results/fir_top_system.fit.summary` |

Timing history, including the clock pin fix and the move to an adder tree, is in
`docs/timing_log.md`.

## Limits
- Not run on hardware.
- Fmax covers internal logic only: all ports except the clock are virtual pins.
- Only the default size was built in Quartus; the sweep is simulation only.
- The coefficient interface is not a streaming-load protocol; see the register map.

## License
Apache-2.0, copyright 2026 Sanyam Aggarwal. See `LICENSE`.
