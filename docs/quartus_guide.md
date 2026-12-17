# Running the build in Quartus by hand

## 1. Open and compile, one stage at a time
File > Open Project > `quartus/fir_core_trial.qpf`.

In the Tasks pane, double-click each stage and read its report before the next.

| Stage | What it does | Look at |
|---|---|---|
| Analysis & Synthesis | Turns SystemVerilog into logic, registers and DSP blocks | Resource Usage Summary |
| Fitter (Place & Route) | This is implementation: places and wires the logic on the chip | Resource Section |
| Assembler | Makes the programming file (not needed without a board) | - |
| Timing Analyzer | Checks every path against the clock | Fmax and Setup Summary |

## 2. Look at the circuit
- Tools > Netlist Viewers > RTL Viewer: your code as drawn hardware.
- Tools > Netlist Viewers > Technology Map Viewer (Post-Fitting): what the chip uses.
- Tools > Chip Planner: where it sits on the chip.

## 3. Find the slowest path
Tools > Timing Analyzer. Run "Update Timing Netlist", then "Report Timing"
(setup, 10 paths). For each path note the start register, end register, slack,
and how much of the delay is logic versus wiring.

Slack = time allowed - time taken. Negative slack means the path is too slow.

## 4. Settings worth finding
- Assignments > Device: the chip, `5CSEMA5F31C6`.
- Assignments > Assignment Editor: the virtual pins.
- `constraints/fir.sdc`: the clock target.

## 5. Experiment
Change the clock period in `constraints/fir.sdc` from 5.000 to 6.000, compile,
and compare the slack and Fmax. Put it back to 5.000 afterwards.

## 6. Save your results
Copy `output_files/fir_core_trial.fit.summary` and
`output_files/fir_core_trial.sta.summary` into `results/`.
