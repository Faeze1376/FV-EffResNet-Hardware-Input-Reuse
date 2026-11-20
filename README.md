# FV-EffResNet VHDL — Input-code reuse

Private research repository for the completed MMCBNU-6000 hardware experiment. This variant uses `ENABLE_REUSE=true` in its documented full-system simulation and board-build wrappers. The [paired repository](https://github.com/Faeze1376/FV-EffResNet-Hardware-Baseline) uses the opposite setting, with the same RTL, model and two MAC lanes.

The baseline is the **internal implementation of the same compressed FV-EffResNet with reuse disabled**. It is not a reimplementation of Chang, CoDR or ShortcutFusion. Published-paper references identify the network, related concepts and vendor tools; the controlled performance comparison uses the two local configurations.

## Architecture

A central VHDL controller executes a 123-instruction program covering the complete frozen network through its 600-class output. A shared binary32 arithmetic unit supports addition, multiplication, division and exponentiation through Vivado IP. Two integer MAC lanes consume signed 16-bit activation codes and packed signed 4-bit weights. SiLU, residual arithmetic and other floating-point operations remain explicit; this is mixed precision, not an integer-only accelerator.

The retained-code cache stores a quantized **input**, not a computed convolution output. A later consumer may load it only when tag, source address, activation scale, length and validity match. Convolution MAC operations still execute for each consumer. A capacity miss falls back to conversion; state is invalidated between inferences. Two consumers can share a source despite having different weights and outputs. This mechanism does not depend on two unrelated values merely being numerically equal.

Reuse is enabled for the paired experiment. It reduces repeated conversions and associated reads for eligible consumers.

## Recorded matched comparison

The table is transcribed from existing full AXI simulations and qualified post-route reports. It was rechecked during packaging; no hardware run was restarted.

| Metric | Baseline: reuse off | Input reuse on |
| --- | ---: | ---: |
| Full-system simulation cycles per inference | 71,065,732 | 69,696,952 |
| Modeled time at 40 MHz (s) | 1.7766433 | 1.7424238 |
| AXI word reads | 1,385,920 | 1,255,540 |
| AXI word writes | 1,233,205 | 1,233,205 |
| Final scores matching reference bit for bit | 600 | 600 |
| Selected class index | 184 | 184 |
| Post-route LUTs | 9,077 | 9,054 |
| Post-route registers | 6,353 | 6,361 |
| Post-route BRAM tiles | 128.5 | 128.5 |
| Post-route DSPs | 61 | 67 |
| Setup slack (ns), 25 ns clock | 1.184 | 1.010 |
| Hold slack (ns) | 0.042 | 0.020 |

Reuse reduces simulated cycles by **1.9261%** and AXI word reads by **130,380** in this fixture. The ratio baseline cycles / reuse cycles is **1.01964**. BRAM tiles are unchanged in these routed designs; DSP usage increases by six. These tradeoffs must be reported together. The test fixture is one enrolled MMCBNU input, not dataset-wide RTL accuracy. Physical board latency, power and energy were not measured.

See `reports/matched_comparison.json`, `reports/archive/axi_system.log`, and `reports/archive/board/`. The final corrected reuse-side contract record is also retained in that repository. Textual workstation paths in copied evidence were sanitized; original and packaged hashes are preserved in `reports/source_provenance.json`.

## Start here

1. Read [BUILD_AND_TEST.md](BUILD_AND_TEST.md) for requirements, Vivado commands and test scope.
2. Run `python scripts/check_release.py` to check the packaged sources and archived evidence.
3. Restore the model files listed in [data/README.md](data/README.md) before full inference or implementation.
4. Use `python scripts/compare_repositories.py` with both repositories checked out side by side to verify the internal comparison.

The tested toolchain is Vivado 2022.2, Floating-Point Operator v7.1, VHDL-2008 and Python 3.11. The target is PYNQ-Z2 `xc7z020clg400-1`, with a 40 MHz PL clock. The core and tests are handwritten; no HLS compute core is required. Source packaging checks do not replace repeating the hardware flow if RTL, tools, model, wrappers or constraints change.

## Layout

- `rtl/`: unchanged synthesizable sources and frozen model instruction package.
- `tb/`: testbenches, synthetic numerical vectors and optional simulation-only DPI adapter.
- `scripts/`: portable project wrappers, export helpers and verification tools.
- `config/`: variant settings and hashes of required local assets.
- `reports/archive/`: existing simulation and post-route evidence, separated from future runs.
- `reports/`: compact measured comparison, source provenance and release verification.
- `board_files/`: retained PYNQ-Z2 board description.

References are listed with their roles in [REFERENCES.md](REFERENCES.md), with BibTeX in `references.bib`. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for vendor components and attribution. This implementation does not claim invention of the general idea of data reuse or a measured speedup over an independently reproduced literature accelerator.
