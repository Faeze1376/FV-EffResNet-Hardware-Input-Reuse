"""Build a PC 121 fixture from the frozen preceding operator output."""
from __future__ import annotations

import hashlib
import json
import shutil
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data/mmcbnu"
CASE = ROOT / "data/cases/gap_isolated"


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    manifest = json.loads((DATA / "execution_manifest.json").read_text())
    instructions = manifest["instructions"]
    preceding, gap = instructions[120], instructions[121]
    assert preceding["dst"] == gap["src"]
    assert preceding["n"] == gap["ch"] * gap["ih"] * gap["iw"]
    assert gap["kind"] == 5 and gap["ih"] * gap["iw"] == 12

    memory = np.fromfile(DATA / "network_memory.bin", dtype=np.float32).view(np.uint32).copy()
    reference = np.loadtxt(DATA / "operator_reference.hex", dtype=np.uint32,
                           converters=lambda value: int(value, 16))
    before = sum(op["n"] for op in instructions[:120])
    after = before + preceding["n"]
    memory[gap["src"]:gap["src"] + preceding["n"]] = reference[before:after]
    expected = reference[after:after + gap["n"]]

    CASE.mkdir(parents=True, exist_ok=True)
    np.savetxt(CASE / "network_memory.hex", memory, fmt="%08x")
    np.savetxt(CASE / "operator_reference.hex", expected, fmt="%08x")
    shutil.copyfile(DATA / "weights_packed.mem", CASE / "weights_packed.mem")
    provenance = {
        "scope": "GAP instruction 121 with frozen output of instruction 120 as input",
        "reference_logits_count": len(expected),
        "gap_area": gap["ih"] * gap["iw"],
        "source_sha256": {name: sha(DATA / name) for name in
                          ("network_memory.bin", "operator_reference.hex", "weights_packed.mem")},
        "fixture_sha256": {path.name: sha(path) for path in CASE.glob("*.hex")},
    }
    (CASE / "case.json").write_text(json.dumps(provenance, indent=2) + "\n")
    print(f"Prepared GAP fixture: {len(expected)} exact outputs")


if __name__ == "__main__":
    main()
