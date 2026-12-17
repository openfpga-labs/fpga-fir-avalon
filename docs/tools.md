# Tools

Checked on 2026-12-17, Windows 11.

| Tool | Version | Location / note |
|---|---|---|
| Quartus Prime Lite | 25.1std.0 Build 1129 | `E:\Quartus\quartus` |
| Cyclone V device support | installed | target part `5CSEMA5F31C6` is listed |
| Questa Altera Starter FPGA Edition | 2025.2 | `E:\Quartus\questa_fse\win64`, licence works |
| Python | 3.12 | project venv in `.venv` |
| cocotb | 2.1.0 | |
| numpy | 2.5.5 | |
| scipy | 1.18.1 | |
| pytest | 9.2.0 | |
| Git | 2.53.0.windows.1 | |

Not available: WSL2, Icarus Verilog, Verilator.

## Checks run

| Check | Result |
|---|---|
| Questa compiles and runs a hello-world testbench | pass, 0 errors |
| cocotb on Windows driving Questa (`tb/smoke`) | pass, 1 of 1 tests |

## Running the smoke test (PowerShell, from the repo root)

```powershell
$env:PATH = "E:\Quartus\questa_fse\win64;$env:PATH"
.venv\Scripts\python.exe tb\smoke\run_smoke.py
```
