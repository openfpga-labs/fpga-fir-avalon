"""Run the fir_core tests for several sizes. Results go to results/sweep.log."""
import os
import sys
from pathlib import Path

from cocotb_tools.check_results import get_results
from cocotb_tools.runner import get_runner

tb = Path(__file__).resolve().parent
root = tb.parent
sys.path.insert(0, str(root / "model"))

CONFIGS = [  # (N_TAPS, DATA_W, COEF_W)
    (8, 16, 16),
    (32, 16, 16),
    (64, 16, 16),
    (32, 12, 16),
    (16, 12, 10),
]

runner = get_runner(os.getenv("SIM", "questa"))
bad = 0
for n, dw, cw in CONFIGS:
    os.environ.update(FIR_N_TAPS=str(n), FIR_DATA_W=str(dw), FIR_COEF_W=str(cw))
    name = f"core_n{n}_d{dw}_c{cw}"
    build_dir = tb / "sim_build" / name
    runner.build(sources=[root / "rtl" / "fir_core.sv"], hdl_toplevel="fir_core",
                 parameters={"N_TAPS": n, "DATA_W": dw, "COEF_W": cw},
                 build_dir=build_dir, always=True)
    results = runner.test(hdl_toplevel="fir_core", test_module="test_fir_core", build_dir=build_dir)
    total, failed = get_results(results)
    print(f"SWEEP N_TAPS={n} DATA_W={dw} COEF_W={cw}: {total} tests, {failed} failed")
    bad += failed
sys.exit(1 if bad else 0)
