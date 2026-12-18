# Timing log

Target: 200 MHz (5.000 ns), Cyclone V 5CSEMA5F31C6, Quartus Prime Lite 25.1.
Core logic only: all ports except `clk` are virtual pins.

## Round 1: clock on a dedicated clock pin

| | Fmax (slow 85 C) | Setup slack |
|---|---|---|
| Before | 198.1 MHz | -0.048 ns |
| After | 205.21 MHz | +0.127 ns |

Cause: no location was given for `clk`, so the Fitter placed it on a pin that
cannot use dedicated clock routing (warning 16406).

Fix: `set_location_assignment PIN_AF14 -to clk`. No RTL or clock target change.

Reports: `results/fir_avalon_before_clock_pin.*`, `results/fir_avalon_after_clock_pin.*`.

## Round 2: adder-tree core with registers

| | Fmax (slow 85 C) | Setup slack | ALMs | Registers | DSP blocks |
|---|---|---|---|---|---|
| Met first time | 206.23 MHz | +0.151 ns | 847 | 2336 | 16 |

Reports: `results/fir_avalon_registers.*`.

## Round 3: full Platform Designer system (`fir_top`)

| | Fmax (slow 85 C) | Setup slack | ALMs | Registers | DSP blocks |
|---|---|---|---|---|---|
| Built by hand in the Quartus GUI | 231.75 MHz | +0.685 ns | 850 | 2334 | 16 |

Same RTL as round 2, wrapped by the generated `fir_system`. Fmax differs from
round 2 because placement changed with the new top level; the logic is the same.

Reports: `results/fir_top_system.*`.
