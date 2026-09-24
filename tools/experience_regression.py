#!/usr/bin/env python3
"""Run only new/failed experience widget tests with a persistent ledger.

All data is supplied by test fixtures. This never launches the installed app
or authenticates a campus account. Historical test suites are not selected.
"""
from pathlib import Path
import datetime
import fcntl
import hashlib
import json
import os
import re
import signal
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / '.local/experience-regression'
OUT.mkdir(parents=True, exist_ok=True)
lock = (OUT / 'runner.lock').open('w')
try:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
except BlockingIOError:
    raise SystemExit('An experience test run is already active.')
ledger_path = OUT / 'results.json'
ledger = json.loads(ledger_path.read_text()) if ledger_path.exists() else {'cases': {}, 'runs': []}
passed = [name for name, entry in ledger['cases'].items() if entry['status'] == 'passed']
# Do not launch Flutter merely to select zero cases on a completed ledger.
# Only take this fast path when every declaration has a simple literal name;
# dynamic/interpolated names fall back to Flutter's normal discovery.
test_source = '\n'.join(path.read_text() for path in sorted((ROOT / 'test/experience').rglob('*.dart')))
declarations = re.findall(r'\btest(?:Widgets)?\s*\(', test_source)
quoted_names = re.findall(r"\btest(?:Widgets)?\s*\(\s*(['\"])([^'\"\\$\n]*)\1\s*,", test_source)
literal_names = [name for _, name in quoted_names]
if literal_names and len(literal_names) == len(declarations) and set(literal_names).issubset(passed):
    print('All', len(literal_names), 'experience cases are already passed; no tests rerun.', flush=True)
    raise SystemExit(0)
# Avoid compiling historical widget files merely to skip their test names.
# Unknown/dynamic declarations still use normal discovery; the negative name
# filter below remains authoritative and guards against running passed cases.
selected_files = []
for path in sorted((ROOT / 'test/experience').rglob('*_test.dart')):
    source = path.read_text()
    declarations_in_file = re.findall(r'\btest(?:Widgets)?\s*\(', source)
    names_in_file = [name for _, name in re.findall(
        r"\btest(?:Widgets)?\s*\(\s*(['\"])([^'\"\\$\n]*)\1\s*,", source)]
    if (len(names_in_file) != len(declarations_in_file)
            or not names_in_file or not set(names_in_file).issubset(passed)):
        selected_files.append(str(path.relative_to(ROOT)))
command = ['flutter', 'test', '--no-pub', '--concurrency=1', '--timeout=30s',
           '--reporter=json', *(selected_files or ['test/experience'])]
if passed:
    command += ['--name', '^(?!(?:' + '|'.join(re.escape(name) for name in passed) + ')$).*']
number = len(ledger['runs']) + 1
log = OUT / ('widget-run-%02d.jsonl' % number)
print('Running new/failed experience tests; previously passed skipped:', len(passed), flush=True)
env = os.environ.copy()
env['FLUTTER_SUPPRESS_ANALYTICS'] = 'true'
with log.open('w') as output:
    process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=output,
                               stderr=subprocess.STDOUT, start_new_session=True)
    try:
        code = process.wait(timeout=120)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGTERM)
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        code = 124

now = datetime.datetime.now(datetime.timezone.utc).isoformat()
digest = hashlib.sha256()
for path in sorted((ROOT / 'lib').rglob('*.dart')):
    digest.update(str(path.relative_to(ROOT)).encode())
    digest.update(path.read_bytes())
for path in sorted((ROOT / 'test/experience').rglob('*.dart')):
    digest.update(str(path.relative_to(ROOT)).encode())
    digest.update(path.read_bytes())
tests = {}
errors = {}
finished = []
for line in log.read_text(errors='replace').splitlines():
    try:
        event = json.loads(line)
    except ValueError:
        continue
    kind = event.get('type')
    if kind == 'testStart':
        tests[event['test']['id']] = event['test']['name']
    elif kind == 'error':
        errors.setdefault(event.get('testID'), []).append(event.get('error', 'Test failed'))
    elif kind == 'testDone' and not event.get('hidden') and not event.get('skipped'):
        name = tests.get(event['testID'])
        if not name or name.startswith('loading '):
            continue
        if name in passed:
            raise SystemExit('Runner selected an already-passed test; refusing to overwrite ledger.')
        status = 'passed' if event.get('result') == 'success' else 'failed'
        entry = ledger['cases'].setdefault(name, {'history': []})
        entry.update(status=status, source_sha256=digest.hexdigest())
        entry['history'].append({'status': status, 'timestamp': now, 'log': log.name})
        finished.append((name, status))
        print(status.upper(), name, flush=True)
        if status != 'passed':
            for message in errors.get(event['testID'], []):
                print(message[:7000], flush=True)
ledger['runs'].append({'returncode': code, 'log': log.name, 'timestamp': now,
                       'executed': len(finished), 'historical_passed_skipped': len(passed)})
ledger['updated_at'] = now
temporary = ledger_path.with_suffix('.tmp')
temporary.write_text(json.dumps(ledger, ensure_ascii=False, indent=2) + '\n')
temporary.replace(ledger_path)
failed = [name for name, entry in ledger['cases'].items() if entry['status'] != 'passed']
print('Recorded:', len(ledger['cases']), 'tests; pending failures:', len(failed), 'process exit:', code, flush=True)
if not finished and code:
    print('\n'.join(log.read_text(errors='replace').splitlines()[-30:]), flush=True)
sys.exit(code if code else (1 if failed else 0))
