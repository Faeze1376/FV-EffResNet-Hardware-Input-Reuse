"""Check packaging and archived evidence; does not launch an RTL simulation."""
import argparse
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--assets', action='store_true', help='Also require the private model/test assets')
    args = parser.parse_args()
    config = json.loads((ROOT / 'config/design.json').read_text())
    provenance = json.loads((ROOT / 'reports/source_provenance.json').read_text())
    measured = json.loads((ROOT / 'reports/archived_measurement.json').read_text())
    for record in provenance:
        assert digest(ROOT / record['file']) == record['packaged_sha256'], record['file']
        if record['file'].startswith(('rtl/', 'tb/')):
            assert record['archived_sha256'] == record['packaged_sha256'], record['file']

    log = (ROOT / 'reports/archive/axi_system.log').read_text()
    assert not re.search(r'Failure:|Fatal:|ERROR:', log)
    markers = re.findall(r'MANUAL_SYSTEM_PASS class=(\d+) cycles=([0-9A-F]+) operators=(\d+)', log)
    memory = re.findall(r'MANUAL_SYSTEM_MEMORY_PASS logits=(\d+) reads=(\d+) writes=(\d+)', log)
    assert len(markers) == len(memory) == 1
    prediction, cycles, operators = markers[0]
    assert (int(prediction), int(cycles, 16), int(operators)) == (184, measured['simulation']['cycles'], 123)
    assert tuple(map(int, memory[0])) == (600, measured['simulation']['axi_reads'], measured['simulation']['axi_writes'])
    original_log_hash = next(item['archived_sha256'] for item in provenance if item['file'] == 'reports/archive/axi_system.log')
    assert original_log_hash == measured['simulation']['log_sha256']

    qualification = dict(line.split('\t', 1) for line in (ROOT / 'reports/archive/board/qualification.tsv').read_text().splitlines())
    assert qualification['status'] == 'passed'
    assert float(qualification['core_clock_periods_ns']) == 25
    assert float(qualification['setup_slack_ns']) == measured['board']['setup_slack_ns']
    assert float(qualification['hold_slack_ns']) == measured['board']['hold_slack_ns']
    assert float(qualification['setup_slack_ns']) >= 0 and float(qualification['hold_slack_ns']) >= 0
    assert qualification['severe_drc_violations'] == '0'

    flag = str(config['reuse']).lower()
    for name in ('test_manual_system.tcl', 'test_network.tcl'):
        script = (ROOT / 'scripts' / name).read_text()
        assert f'constant TEST_REUSE : boolean := {flag};' in script, name
    board_script = (ROOT / 'scripts/build_network_board.tcl').read_text()
    assert f'set_property CONFIG.ENABLE_REUSE {flag} [get_bd_cells accelerator]' in board_script
    assert 'CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {40}' in board_script
    wrong_flag = 'true' if flag == 'false' else 'false'
    assert not re.search(r'CONFIG\.ENABLE_REUSE\s+\{?' + wrong_flag, board_script)

    if args.assets:
        for item in json.loads((ROOT / 'config/required_assets.json').read_text()):
            assert digest(ROOT / item['file']) == item['sha256'], item['file']
    summary = {'status': 'passed', 'variant': config['variant'],
               'archived_files_verified': len(provenance), 'rtl_and_testbench_identity': True,
               'archived_full_system_pass': True, 'archived_board_qualification': True,
               'private_model_assets_checked': args.assets,
               'scope': 'Packaging/evidence verification; no fresh RTL simulation, synthesis or physical execution.'}
    (ROOT / 'reports/release_verification.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    main()
