"""Qualify explicit RTL test results; functional-model cycles are excluded.

Exit status alone is insufficient because XSim can return zero after an HDL
assertion failure. A final PASS, all ordered operators and source identities
are required. No output tolerance is increased by this collector.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--freeze',action='store_true')
    parser.add_argument('--label',required=True)
    parser.add_argument('--log',required=True)
    parser.add_argument('--mode',required=True,choices=['real_ip','functional'])
    parser.add_argument('--operators',type=int,default=123)
    parser.add_argument('--data-path',type=Path,default=ROOT/'data/mmcbnu')
    args=parser.parse_args()
    destination=ROOT/'reports'/f'{args.label}_evidence.json'
    job_path=ROOT/'reports'/f'{args.label}_job.json'
    if args.freeze:
        sources=list((ROOT/'rtl').glob('*.vhd'))+[ROOT/'tb/tb_manual_network.vhd',
            ROOT/'tb/dpi/fast_floating_alu.vhd',ROOT/'tb/dpi/vendor_fp.cpp',
            ROOT/'tb/dpi/vendor_fp_evaluator.sv',ROOT/'data/floating_ip_configuration.json']
        sources+=list(args.data_path.glob('*.hex'))
        sources+=[ROOT/'data/mmcbnu/execution_manifest.json']
        job={'mode':args.mode,'log':args.log,'operators':args.operators,'data_path':str(args.data_path),
             'frozen_sha256':{str(p):sha(p) for p in sources}}
        job_path.write_text(json.dumps(job,indent=2)); print('Sources frozen'); return
    job=json.loads(job_path.read_text())
    text=Path(args.log).read_text(errors='replace')
    markers=re.findall(r'MANUAL_OPERATOR_PASS pc=(\d+) elements=(\d+)',text)
    finals=re.findall(r'MANUAL_NETWORK_PASS operators=(\d+) cycles=([0-9A-F]+) top1=(\d+) fresh_codes=([0-9A-F]+) reused_codes=([0-9A-F]+)',text)
    failures=[]
    if job['mode'] != args.mode or job['operators'] != args.operators:
        failures.append('Requested scope differs from frozen job')
    if Path(job['log']).resolve() != Path(args.log).resolve():
        failures.append('Requested log differs from frozen job')
    manifest=json.loads((ROOT/'data/mmcbnu/execution_manifest.json').read_text())
    if [int(pc) for pc,n in markers]!=list(range(args.operators)): failures.append('Incomplete or unordered operator evidence')
    if any(int(n)!=manifest['instructions'][int(pc)]['n'] for pc,n in markers): failures.append('Operator dimensions differ')
    if re.search(r'Failure:|Fatal:|ERROR:',text): failures.append('Failure diagnostic present')
    if len(finals)!=1 or int(finals[0][0])!=args.operators: failures.append('Final PASS missing or duplicated')
    changed=[name for name,digest in job['frozen_sha256'].items() if not Path(name).exists() or sha(Path(name))!=digest]
    if changed: failures.append('Frozen sources changed')
    result={'status':'passed' if not failures else 'failed','mode':args.mode,
            'operators':len(markers),'qualification_issues':failures,'changed_sources':changed,
            'log_sha256':sha(Path(args.log)), 'bit_exact_assertions':True,
            'scope':'RTL controller, MAC and memories with vendor arithmetic C-model test double; not hardware latency' if args.mode=='functional' else 'Full RTL core with real floating-point IP simulation; word-memory interface, not physical board execution'}
    if len(finals)==1:
        total,cycles,top,fresh,reused=finals[0]
        result.update(top1=int(top),fresh_codes=int(fresh,16),reused_codes=int(reused,16))
        if args.mode=='real_ip': result['simulation_cycles']=int(cycles,16)
        if args.operators==123:
            import numpy as np
            # Early frozen jobs predate data_path. Recover the exact fixture
            # from their immutable file inventory, without rewriting the job.
            frozen_logits=[Path(name) for name in job['frozen_sha256']
                           if Path(name).name == 'logits.hex']
            if len(frozen_logits) != 1:
                raise ValueError('Frozen job must identify exactly one logits fixture')
            bits=np.loadtxt(frozen_logits[0],dtype=np.uint32,
                            converters=lambda s:int(s,16))
            if int(top)!=int(bits.view(np.float32).argmax()):
                result['qualification_issues'].append('Predicted class does not match independent logits')
                result['status']='failed'
    destination.write_text(json.dumps(result,indent=2))
    print(json.dumps(result)); raise SystemExit(bool(failures))

if __name__=='__main__': main()
