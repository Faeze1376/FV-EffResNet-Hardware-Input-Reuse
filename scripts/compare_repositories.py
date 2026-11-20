"""Compare the matched variants using archived reports or completed fresh runs."""
import argparse
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_metrics(root, fresh):
    archive = root / ('reports/board' if fresh else 'reports/archive/board')
    qualification = dict(line.split('\t', 1) for line in (archive / 'qualification.tsv').read_text().splitlines())
    assert qualification['status'] == 'passed' and float(qualification['core_clock_periods_ns']) == 25
    log_path = root / ('build/manual_system/manual_system.sim/sim_1/behav/xsim/simulate.log' if fresh else 'reports/archive/axi_system.log')
    log = log_path.read_text()
    assert not re.search(r'Failure:|Fatal:|ERROR:', log)
    passes = re.findall(r'MANUAL_SYSTEM_PASS class=(\d+) cycles=([0-9A-F]+) operators=(\d+)', log)
    memory = re.findall(r'MANUAL_SYSTEM_MEMORY_PASS logits=(\d+) reads=(\d+) writes=(\d+)', log)
    assert len(passes) == len(memory) == 1 and passes[0][0] == '184' and passes[0][2] == '123'
    assert memory[0][0] == '600'
    resources = {}
    for name in ('Slice LUTs', 'Slice Registers', 'Block RAM Tile', 'DSPs'):
        match = re.search(r'^\|\s*' + re.escape(name) + r'\s*\|\s*([\d.]+)\s*\|', (archive / 'utilization.rpt').read_text(), re.M)
        assert match, name
        resources[name] = float(match[1])
    cycles = int(passes[0][1], 16)
    return {'cycles': cycles, 'modeled_seconds_at_40mhz': cycles / 40_000_000,
            'axi_reads': int(memory[0][1]), 'axi_writes': int(memory[0][2]),
            'class': 184, 'bit_exact_logits': 600, 'resources': resources}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--baseline', type=Path, default=ROOT.parent / 'FV-EffResNet-Hardware-Baseline')
    parser.add_argument('--reuse', type=Path, default=ROOT.parent / 'FV-EffResNet-Hardware-Input-Reuse')
    parser.add_argument('--fresh', action='store_true', help='Require completed new outputs and actual model files in both repositories')
    args = parser.parse_args()
    left = sorted(p.name for p in (args.baseline / 'rtl').glob('*.vhd'))
    right = sorted(p.name for p in (args.reuse / 'rtl').glob('*.vhd'))
    assert left and left == right
    for name in left:
        assert (args.baseline / 'rtl' / name).read_bytes() == (args.reuse / 'rtl' / name).read_bytes(), name
    baseline_assets = json.loads((args.baseline / 'config/required_assets.json').read_text())
    reuse_assets = json.loads((args.reuse / 'config/required_assets.json').read_text())
    assert baseline_assets == reuse_assets
    if args.fresh:
        for root in (args.baseline, args.reuse):
            for asset in baseline_assets:
                assert hashlib.sha256((root / asset['file']).read_bytes()).hexdigest() == asset['sha256'], asset['file']
    before, after = read_metrics(args.baseline, args.fresh), read_metrics(args.reuse, args.fresh)
    assert before['axi_writes'] == after['axi_writes']
    result = {'scope': 'Fresh completed reports' if args.fresh else 'Existing archived reports; no experiment rerun',
              'rtl_files_equal': len(left), 'baseline': before, 'input_reuse': after,
              'cycle_reduction_pct': 100 * (1 - after['cycles'] / before['cycles']),
              'off_cycles_over_on_cycles': before['cycles'] / after['cycles'],
              'axi_reads_saved': before['axi_reads'] - after['axi_reads']}
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
