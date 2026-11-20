"""Check every exported weight address against the frozen two-port baseline."""
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = Path(os.environ.get('FV_UNPACKED_REFERENCE_ROOT', ROOT.parent / 'FVEffResNet-Manual-VHDL'))
original = json.loads((BASE / 'data/mmcbnu/execution_manifest.json').read_text())
packed = json.loads((ROOT / 'data/mmcbnu/execution_manifest.json').read_text())
# Reading lines directly also checks that exactly one hexadecimal digit is present.
old_lines = (BASE / 'data/mmcbnu/weights.hex').read_text().splitlines()
words = (ROOT / 'data/mmcbnu/weights_packed.mem').read_text().splitlines()
assert len(old_lines) == original['weight_code_count']
assert len(words) == packed['packed_weight_words']
assert all(len(x) == 1 for x in old_lines)
assert all(len(x) == 2 for x in words)
decoded = []
for word in words:
    value = int(word, 16)
    decoded.extend((value & 15, value >> 4))
assert len(decoded) == packed['aligned_weight_codes']
old = [int(x, 16) for x in old_lines]
compared = 0
padding = 0
for pc, (before, after) in enumerate(zip(original['instructions'], packed['instructions'])):
    assert before['kind'] == after['kind']
    if before['kind'] not in (0, 6):
        continue
    terms = before['cin'] if before['kind'] == 6 else before['cpg'] * before['kh'] * before['kw']
    assert after['qbase'] % 2 == 0
    assert after['qstride'] == terms + (terms & 1)
    for channel in range(before['ch']):
        old_start = before['qbase'] + channel * terms
        new_start = after['qbase'] + channel * after['qstride']
        assert new_start % 2 == 0
        assert decoded[new_start:new_start + terms] == old[old_start:old_start + terms], (pc, channel)
        if terms & 1:
            assert decoded[new_start + terms] == 0
            padding += 1
        compared += terms
assert compared == len(old)
assert padding == packed['weight_padding_codes']
print(f'PASS: {compared} weights, {padding} padding nibbles, {len(words)} ROM bytes, {len(packed["instructions"])} operators')
