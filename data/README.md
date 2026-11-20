# Local assets

The repository intentionally omits trained weights, biometric test-memory images, model-reference tensors, vendor DLLs and generated bitstreams. `config/required_assets.json` records the byte lengths and SHA-256 hashes of the exact local assets used by the archived runs. Copy those files from the matching existing local project to `data/mmcbnu/` when rerunning full inference or implementation.

| File | Use |
| --- | --- |
| `weights_packed.mem` | Signed W4 codes packed two per ROM byte; needed for synthesis and inference |
| `network_memory.hex` | Initial binary32 word memory, including one preprocessed input; needed for full simulation |
| `logits.hex` | Reference values for all 600 final scores |
| `operator_reference.hex` | Per-operator word comparisons |
| `manifest.json`, `execution_manifest.json` | Model geometry and execution metadata needed by export/test helpers |

Do not combine memories from a different model or quantization contract with the included `rtl/network_program.vhd`. `python scripts/check_release.py --assets` validates the available files against the recorded hashes.

`export_network.py` consumes an existing frozen export rather than training a model. Set `FV_HARDWARE_EXPORT_ROOT` to the prior local hardware-export project containing `models/mmcbnu/reports/manifest.json`, `models/mmcbnu/data/csim_memory.bin`, `models/mmcbnu/data/weight_codes.bin`, and `reports/vendor_oracle/mmcbnu/{operator_reference.hex,logits.hex}`. Those upstream artifacts are not bundled. The exporter updates model-specific RTL tables; do not use it to overwrite the archived design with a new model while claiming the archived reports still apply.

`tb/data/` contains synthetic numerical vectors, not dataset images. They are included for directed unit tests. Their floating-point reference vectors use the installed vendor C model; regeneration requires `FV_FP_CMODEL_ROOT`. The DPI adapter and its Windows dependencies are optional simulation tools, not synthesizable compute logic.
