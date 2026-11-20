"""Independent installed C-model vectors for the real Vivado FP primitives."""
import ctypes
import os
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
local=Path(os.environ['FV_FP_CMODEL_ROOT'])
rng=np.random.default_rng(20261010)
rows=[]
with os.add_dll_directory(str(local)):
    lib=ctypes.CDLL(str(local/'libIp_floating_point_v7_1_bitacc_cmodel.dll'))
    binary=[]
    for name in ['add','mul','div']:
        fn=getattr(lib,f'xip_fpo_{name}_flt')
        fn.argtypes=[ctypes.POINTER(ctypes.c_float),ctypes.c_float,ctypes.c_float]
        fn.restype=ctypes.c_int
        binary.append(fn)
    exp=lib.xip_fpo_exp_flt
    exp.argtypes=[ctypes.POINTER(ctypes.c_float),ctypes.c_float]
    exp.restype=ctypes.c_int
    for i in range(512):
        op=i%4
        a=np.float32(rng.uniform(-30,30)); b=np.float32(rng.uniform(.125,40))
        if i<16: a=np.float32([0,-0.,1,-1.][i//4])
        out=ctypes.c_float()
        if op==3: exp(ctypes.byref(out),float(a))
        else: binary[op](ctypes.byref(out),float(a),float(b))
        bits=[int(np.float32(v).view(np.uint32)) for v in [a,b,out.value]]
        rows.append(f'{op} '+ ' '.join(f'{v:08x}' for v in bits))
(ROOT/'tb/data/floating.hex').write_text('\n'.join(rows)+'\n')
integers=np.concatenate([np.array([0,1,-1,2**31-1,-2**31,2**24-1,2**24,2**24+1],np.int64),
                         rng.integers(-2**31,2**31,size=2048,dtype=np.int64)])
(ROOT/'tb/data/integer_float.hex').write_text('\n'.join(
    f'{int(i)&0xffffffff:08x} {int(np.float32(i).view(np.uint32)):08x}' for i in integers)+'\n')
print('Prepared 512 floating-point and 2056 integer conversion vectors')
