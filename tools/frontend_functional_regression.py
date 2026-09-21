#!/usr/bin/env python3
"""Run only new/failed functional-page widget tests with a persistent ledger.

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
OUT = ROOT / '.local/flutter-functional-pages-20260918'
OUT.mkdir(parents=True, exist_ok=True)
lock = (OUT / 'runner.lock').open('w')
try:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
except BlockingIOError:
    raise SystemExit('A functional-page test run is already active.')
ledger_path = OUT / 'results.json'
ledger = json.loads(ledger_path.read_text()) if ledger_path.exists() else {'cases': {}, 'runs': []}
passed = [name for name, entry in ledger['cases'].items() if entry['status'] == 'passed']
command = ['flutter', 'test', '--no-pub', '--concurrency=1', '--timeout=30s',
           '--reporter=json', 'test/functional_pages']
if passed:
    command += ['--name', '^(?!(?:' + '|'.join(re.escape(name) for name in passed) + ')$).*']
number = len(ledger['runs']) + 1
log = OUT / ('widget-run-%02d.jsonl' % number)
print('Running new/failed functional-page tests; previously passed skipped:', len(passed), flush=True)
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
for path in sorted((ROOT / 'test/functional_pages').rglob('*.dart')):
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
