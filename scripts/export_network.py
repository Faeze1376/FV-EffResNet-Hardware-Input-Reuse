"""Export frozen model data, without generating a compute datapath.

The instruction/weight tables are model assets. All execution logic remains
handwritten VHDL. BatchNorm's constant channel multiplier is evaluated once
using the original float32 operation order; its subtraction is not folded.
"""
import hashlib
import json
import os
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(os.environ.get('FV_HARDWARE_EXPORT_ROOT', ROOT.parent / 'FVEffResNet-Hardware'))
DEST = ROOT / 'data/mmcbnu'
FIELDS = 'kind src src2 dst n ch h w cin ih iw cpg kh kw ph pw sh sw groups qbase qstride scale bias pa pb cache_save cache_load cache_tag'.split()

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    original = SOURCE / 'models/mmcbnu'
    m = json.loads((original / 'reports/manifest.json').read_text())
    memory = np.fromfile(original / 'data/csim_memory.bin', np.float32)
    weights = np.fromfile(original / 'data/weight_codes.bin', np.int8)
    assert len(memory) == m['memory_floats'] and len(weights) == m['weight_code_count']
    assert np.all((weights >= -8) & (weights <= 7))
    # Pair adjacent weights from the same output channel in one ROM byte.
    # An odd channel gets one unused high nibble so a two-lane request never
    # crosses a byte boundary or an output-channel boundary.
    aligned = []
    padding = 0
    for op in m['instructions']:
        op['qstride'] = 0
        if op['kind'] not in (0, 6):
            continue
        terms = op['cin'] if op['kind'] == 6 else op['cpg'] * op['kh'] * op['kw']
        old_base = op['qbase']
        assert old_base + op['ch'] * terms <= len(weights)
        op['qbase'] = len(aligned)
        op['qstride'] = terms + (terms & 1)
        for channel in range(op['ch']):
            start = old_base + channel * terms
            aligned.extend((weights[start:start + terms].astype(np.int16) & 15).tolist())
            if terms & 1:
                aligned.append(0)
                padding += 1
    aligned = np.asarray(aligned, dtype=np.uint8)
    assert len(aligned) % 2 == 0
    assert len(aligned) <= 262144, 'Packed ROM exceeds the tested 32-BRAM geometry'
    packed_bytes = aligned[0::2] | (aligned[1::2] << 4)
    folded = []
    for pc, op in enumerate(m['instructions']):
        if op['kind'] == 1:
            n = op['ch']
            multiplier = memory[op['scale']:op['scale']+n] / np.sqrt(
                memory[op['pb']:op['pb']+n] + np.float32(op['eps']))
            folded.append({'pc': pc, 'original_scale_address': op['scale'],
                           'constant_multiplier_address': len(memory), 'channels': n})
            op['scale'] = len(memory)
            memory = np.concatenate([memory, multiplier])
    m['memory_floats'] = len(memory)
    m['original_weight_codes'] = len(weights)
    m['aligned_weight_codes'] = len(aligned)
    m['packed_weight_words'] = len(packed_bytes)
    m['weight_padding_codes'] = padding
    m['batchnorm_constant_folding'] = folded
    DEST.mkdir(parents=True, exist_ok=True)
    (DEST / 'execution_manifest.json').write_text(json.dumps(m, indent=2))
    memory.tofile(DEST / 'network_memory.bin')
    np.savetxt(DEST / 'network_memory.hex', memory.view(np.uint32), fmt='%08x')
    text = ['library ieee;', 'use ieee.std_logic_1164.all;', 'use ieee.numeric_std.all;',
            'use work.numeric_contract.all;', 'package network_program is',
            f"  constant OP_COUNT : positive := {m['instruction_count']};",
            f"  constant MEMORY_WORDS : positive := {len(memory)};",
            f"  constant INPUT_CODES : positive := {m['max_input_codes']};",
            f"  constant WEIGHT_CODES : positive := {len(aligned)};",
            f"  constant LOGITS_BASE : natural := {m['logits_base']};",
            f"  constant CLASS_COUNT : positive := {m['classes']};", '  type instruction_t is record']
    text += [f'    {f} : integer;' for f in FIELDS]
    text += ['    out_per_group : natural;', '    act_scale : word_t;',
             '    gap_divisor : word_t;', '  end record;',
             '  type program_t is array (0 to OP_COUNT-1) of instruction_t;',
             '  constant PROGRAM : program_t := (']
    for pc, op in enumerate(m['instructions']):
        scale = int(np.float32(op.get('act_scale', 1)).view(np.uint32))
        # The GAP area is invariant for an instruction. Export its exact
        # binary32 encoding so the controller does not build a runtime
        # integer-to-float converter in the ALU operand path.
        gap_divisor = int(np.float32(op['ih'] * op['iw'] if op['kind'] == 5 else 0).view(np.uint32))
        vals = ', '.join(f'{f} => {op[f]}' for f in FIELDS)
        out_per_group = op['ch']//op['groups'] if op['kind']==0 else op['ch']
        text += [f'    {pc} => ({vals}, out_per_group => {out_per_group}, act_scale => x"{scale:08X}", gap_divisor => x"{gap_divisor:08X}")' + (',' if pc+1 < len(m['instructions']) else '')]
    text += ['  );', 'end package;']
    (ROOT / 'rtl/network_program.vhd').write_text('\n'.join(text)+'\n')
    np.savetxt(DEST / 'weights_packed.mem', packed_bytes, fmt='%02x')
    oracle = SOURCE / 'reports/vendor_oracle/mmcbnu'
    for name in ['operator_reference.hex', 'logits.hex']:
        (DEST / name).write_bytes((oracle / name).read_bytes())
    report = {'source_checkpoint_sha256': m['checkpoint_sha256'],
              'batchnorm_channels_folded': sum(r['channels'] for r in folded),
              'operators': m['instruction_count'], 'memory_words': len(memory),
              'weights': len(weights), 'aligned_weight_codes': len(aligned),
              'packed_weight_words': len(packed_bytes), 'weight_padding_codes': padding,
              'oracle': 'original independent vendor exponential oracle',
              'sources': {str(p): sha(p) for p in [original/'reports/manifest.json',
                  original/'data/csim_memory.bin', original/'data/weight_codes.bin',
                  oracle/'operator_reference.hex']}}
    (ROOT / 'reports/network_export.json').write_text(json.dumps(report, indent=2))
    print(json.dumps({k:v for k,v in report.items() if k != 'sources'}))

if __name__ == '__main__':
    main()
