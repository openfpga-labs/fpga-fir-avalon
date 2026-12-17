"""Build and run the cocotb tests. SIM selects the simulator (default: questa)."""
import os
import sys
from pathlib import Path

from cocotb_tools.check_results import get_results
from cocotb_tools.runner import get_runner

tb = Path(__file__).resolve().parent
root = tb.parent
sys.path.insert(0, str(root / "model"))  # the runner passes sys.path to the simulator

SUITES = {
    "fir_core": ["fir_core"],
    "fir_avalon": ["reset_sync", "skid_buffer", "avmm_regs", "fir_core", "fir_avalon"],
}

runner = get_runner(os.getenv("SIM", "questa"))
failed_total = 0
for top, modules in SUITES.items():
    build_dir = tb / "sim_build" / top
    runner.build(sources=[root / "rtl" / f"{m}.sv" for m in modules], hdl_toplevel=top,
                 build_dir=build_dir, always=True)
    results = runner.test(hdl_toplevel=top, test_module=f"test_{top}", build_dir=build_dir)
    total, failed = get_results(results)
    print(f"cocotb {top}: {total} tests, {failed} failed")
    failed_total += failed
sys.exit(1 if failed_total else 0)
