# Build and verification guide

## Requirements

- Vivado 2022.2, including Zynq-7000 support, XSim, XPM and Floating-Point Operator IP v7.1.
- Python 3.11 and `python -m pip install -r requirements.txt` for preparation/verification scripts.
- The board XML preset under `board_files/`; target `xc7z020clg400-1` (PYNQ-Z2).
- Model assets described in `data/README.md` for full inference and routing.

Run commands from the repository root, using a short checkout path on Windows. Put the Vivado executables on PATH or invoke their full local path. No machine-specific drive letter is assumed. The packaged RTL and testbenches are byte-identical to the archived counterpart; wrappers were adjusted for portable paths and variant defaults. That packaging change was checked but does not represent a new routed run.

## Fast packaging checks

```powershell
python scripts/check_release.py
python scripts/check_release.py --assets
```

The first command checks source identity, archived pass markers, cycle counts, output checks, timing qualifications and the repository's variant settings. The second additionally requires the local model memories. Neither command reruns inference.

## Directed simulations

The existing synthetic vectors are already in `tb/data/`:

```powershell
vivado -mode batch -source scripts/test_numeric.tcl
vivado -mode batch -source scripts/test_cache.tcl
vivado -mode batch -source scripts/test_axi_bridge.tcl
vivado -mode batch -source scripts/test_registers.tcl
vivado -mode batch -source scripts/test_floating.tcl
```

`prepare_tests.py` regenerates numeric cases using a local `data/mmcbnu/manifest.json`; `prepare_floating_tests.py` regenerates floating-point vectors using the installed AMD C model. Existing vectors allow directed tests without those regeneration steps. A successful process exit is insufficient: inspect the HDL PASS assertions.

## Complete 123-operator RTL inference

Restore the exact assets, then run the full AXI-Lite/AXI4-memory integration test:

```powershell
vivado -mode batch -source scripts/test_manual_system.tcl
```

The expected markers are `MANUAL_SYSTEM_MEMORY_PASS logits=600` and `MANUAL_SYSTEM_PASS class=184 ... operators=123`. The modeled memory responder introduces stalls. Its timing is not measured external DDR performance.

For engine-level operator-by-operator checks with the real Vivado arithmetic IP:

```powershell
vivado -mode batch -source scripts/test_network.tcl
```

`MANUAL_FIRST_PC` and `MANUAL_LAST_PC` restrict the tested instruction range when explicitly set; the default covers 0 through 122. A partial run must not be reported as full-network verification. `collect_network_evidence.py` freezes input/source identities and checks explicit per-operator pass results for a labeled engine-level run.

## Synthesis and place/route

```powershell
vivado -mode batch -source scripts/build_network_board.tcl
vivado -mode batch -source scripts/qualify_network_board.tcl
```

The board flow uses the PS FCLK at 40 MHz (25 ns), GP0 control and HP0 memory. Reports are written under `reports/board/`. They must independently pass routing, setup, hold, pulse-width, clock coverage and DRC checks. Archived reports live under `reports/archive/board/` and are kept distinct from new outputs. `create_network_project.tcl` creates a core-only project; its constraints are not the archived board-route report.

## Optional functional acceleration

`test_network_functional.tcl` replaces the timing model of the shared arithmetic unit with the simulation-only vendor-C-model/DPI adapter. Set `FV_FP_CMODEL_ROOT` to the installed v7.1 C-model directory and build `tb/dpi/vendor_fp.cpp` into the XSim DPI library using the matching Vivado `xsc` tool. The script expects that library under `build/dpi/xsim.dir/work/xsc`. Vendor libraries must come from the local licensed installation; they are not uploaded.

Functional-mode cycle counts must not be mixed with real-IP latency evidence. For a paired new experiment, use the same model, input, lane count, capacities, tool/IP settings and memory response schedule in both sibling repositories. `compare_repositories.py` performs identity checks and can compare completed fresh outputs after they exist.

No synthesis, place/route or full-network simulation was restarted when preparing this repository. The complete local development folders retain the original generated projects and assets.
