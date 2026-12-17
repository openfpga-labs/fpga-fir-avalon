"""Build and run the cocotb tests. SIM selects the simulator (default: questa)."""
import os
import sys
from pathlib import Path

from cocotb_tools.check_results import get_results
from cocotb_tools.runner import get_runner

tb = Path(__file__).resolve().parent
root = tb.parent
sys.path.insert(0, str(root / "model"))  # the runner passes sys.path to the simulator

runner = get_runner(os.getenv("SIM", "questa"))
build_dir = tb / "sim_build"
runner.build(sources=[root / "rtl" / "fir_core.sv"], hdl_toplevel="fir_core",
             build_dir=build_dir, always=True)
results = runner.test(hdl_toplevel="fir_core", test_module="test_fir_core", build_dir=build_dir)
total, failed = get_results(results)
print(f"cocotb: {total} tests, {failed} failed")
sys.exit(1 if failed else 0)
