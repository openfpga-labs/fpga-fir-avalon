"""Build and run the smoke test. SIM selects the simulator (default: questa)."""
import os
from pathlib import Path

from cocotb_tools.runner import get_runner

here = Path(__file__).resolve().parent
runner = get_runner(os.getenv("SIM", "questa"))
build_dir = here / "sim_build"
runner.build(sources=[here / "smoke_dut.sv"], hdl_toplevel="smoke_dut", build_dir=build_dir, always=True)
runner.test(hdl_toplevel="smoke_dut", test_module="test_smoke", build_dir=build_dir)
