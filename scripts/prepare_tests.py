"""Generate independent NumPy integer/IEEE32 vectors for handwritten RTL."""
import json
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'tb/data'
DATA.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(20261010)
manifest = json.loads((ROOT / 'data/mmcbnu/manifest.json').read_text())
scales = [np.float32(o['act_scale']) for o in manifest['instructions'] if o['kind'] in (0, 6)]
cases = []
for scale in scales:
    for value in (0, -0.0, 0.5, -0.5, 32767, -32768, 1e-30, -1e-30):
        cases.append((np.float32(value), scale))
for _ in range(6000):
    value = np.float32(rng.uniform(-2, 2))
    cases.append((value, scales[int(rng.integers(len(scales)))]))
# Broad finite IEEE patterns include normal/subnormal operands and overflow.
for _ in range(4000):
    a = int(rng.integers(0, 2**32))
    b = int(rng.integers(1, 0x7f800000))
    if a & 0x7f800000 == 0x7f800000:
        a &= ~0x00800000
    cases.append((np.array([a], np.uint32).view(np.float32)[0],
                  np.array([b], np.uint32).view(np.float32)[0]))
for v in (0.5, 1.5, 2.5, -0.5, -1.5, -2.5, 32766.5, 32767.5, -32767.5, -32768.5):
    for x in (np.nextafter(np.float32(v), np.float32(-np.inf)), np.float32(v),
              np.nextafter(np.float32(v), np.float32(np.inf))):
        cases.append((x, np.float32(1)))
with (DATA / 'quantization.hex').open('w') as stream:
    for a, b in cases:
        with np.errstate(over='ignore', under='ignore'):
            product = np.float32(a*b)
        code = int(np.clip(np.rint(float(product)), -32768, 32767))
        stream.write(f'{a.view(np.uint32):08x} {b.view(np.uint32):08x} {product.view(np.uint32):08x} {code & 65535:04x}\n')
with (DATA / 'mac.hex').open('w') as stream:
    for _ in range(300):
        length = int(rng.integers(1, 40))
        total = 0
        beats = []
        for beat in range(length):
            a = rng.integers(-32768, 32768, size=2)
            w = rng.integers(-8, 8, size=2)
            mask = int(rng.integers(0, 4))
            total += sum(int(a[i])*int(w[i]) for i in range(2) if mask & (1 << i))
            beats.append((int(a[0]) & 65535 | (int(a[1]) & 65535) << 16,
                          int(w[0]) & 15 | (int(w[1]) & 15) << 4, mask))
        for beat, (a, w, mask) in enumerate(beats):
            stream.write(f'{a:08x} {w:02x} {mask:x} {int(beat==0)} {int(beat==length-1)} {total & 0xffffffff:08x}\n')
(ROOT / 'tb/vector_manifest.json').write_text(json.dumps({'quantization_vectors': len(cases),
    'mac_packets': 300, 'seed': 20261010,
    'oracle': 'NumPy float32 multiplication followed by ties-to-even saturation; independent Python integer dot products'}, indent=2))
print('Prepared', len(cases), 'IEEE32 quantizer vectors and 300 MAC packets')
