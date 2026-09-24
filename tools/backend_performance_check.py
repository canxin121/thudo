#!/usr/bin/env python3
"""Offline concurrency/timing regression entry. Never launches real login.

New and failed tests only. Native cases use the existing backend ledger;
Python cases have their own durable ledger. No environment secrets propagate.
"""
from pathlib import Path
import argparse
import datetime
import fcntl
import importlib.util
import json
import os
import re
import subprocess
import sys
import unittest
from tsinghua_kit_source import rust_root

ROOT=Path(__file__).resolve().parents[1]
STATE=ROOT/'.local/backend-performance-regression'
MODULES={
    'telemetry_timing_tests.rs':'telemetry::timing::tests',
    'api/cli_timing_tests.rs':'api::runtime::cli_validation::timing_tests',
    'request_gate.rs':'request_gate::tests',
    'request_gate_latency_tests.rs':'request_gate::latency_tests',
    'api/cli_latency_tests.rs':'api::runtime::cli_validation::latency_tests',
    'telemetry_request_audit_tests.rs':'telemetry::request_audit_tests',
    'learn_todos_request_audit_tests.rs':'learn_todos::request_audit_tests',
    'api/cli_request_audit_tests.rs':'api::runtime::cli_validation::request_audit_tests',
    'api/runtime_reference_recovery_tests.rs':'api::runtime::session_reuse_tests::reference_recovery_tests',
}

def native_cases():
    source = rust_root() / "src"
    return sorted(f'{module}::{name}' for file,module in MODULES.items()
                  for name in re.findall(r'\bfn\s+(backend_repair_(?:perf|latency|request_audit)_\w+)\s*\(', (source/file).read_text()))

def flatten(suite):
    for item in suite:
        if isinstance(item,unittest.TestSuite): yield from flatten(item)
        else: yield item

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    modes=parser.add_mutually_exclusive_group()
    modes.add_argument('--plan',action='store_true');modes.add_argument('--status',action='store_true')
    scopes=parser.add_mutually_exclusive_group()
    scopes.add_argument('--rust-only',action='store_true');scopes.add_argument('--python-only',action='store_true')
    args=parser.parse_args()
    for key in ('THYOU_USERNAME','THYOU_PASSWORD'): os.environ.pop(key,None)
    native=[] if args.status else native_cases()
    spec=importlib.util.spec_from_file_location('test_backend_performance',ROOT/'tools/test_backend_performance.py')
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    tests=list(flatten(unittest.defaultTestLoader.loadTestsFromModule(module)))
    ledger_path=STATE/'results.json'
    ledger=json.loads(ledger_path.read_text()) if ledger_path.exists() else {'cases':{}}
    backend_path=ROOT/'.local/backend-regression/results.json'
    backend=json.loads(backend_path.read_text()).get('cases',{}) if backend_path.exists() else {}
    if args.status:
        native=sorted(case for case in backend if re.search(r'::backend_repair_(?:perf|latency|request_audit)_',case))
    if args.plan or args.status:
        payload={'scope':'offline_fixtures_only','native':{case:backend.get(case,{}).get('status','new') for case in native},
                 'python':{test.id():ledger['cases'].get(test.id(),{}).get('status','new') for test in tests}}
        print(json.dumps(payload,ensure_ascii=False,indent=2));return 0
    STATE.mkdir(parents=True,exist_ok=True,mode=0o700)
    with (STATE/'runner.lock').open('a+') as lock:
        try: fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError: print('Performance regression already running.',file=sys.stderr);return 2
        pending_native=[case for case in native if backend.get(case,{}).get('status')!='passed']
        if not args.python_only and pending_native:
            cmd=[sys.executable,str(ROOT/'tools/backend_regression.py')]
            for case in pending_native: cmd+=['--case',case]
            code=subprocess.call(cmd,cwd=ROOT)
            if code:return code
        elif not args.python_only: print('Native performance regressions already passed; none rerun.')
        pending=[test for test in tests if ledger['cases'].get(test.id(),{}).get('status')!='passed']
        if args.rust_only or not pending:return 0
        if any(isinstance(test,module.PerformanceExecutableTests) for test in pending):
            code=subprocess.call([sys.executable,str(ROOT/'tools/backend_check.py'),'--build-only'],cwd=ROOT)
            if code:return code
        class RecordingResult(unittest.TextTestResult):
            def stopTest(self,test):
                super().stopTest(test)
                failed=any(t is test for t,_ in self.failures+self.errors)
                status='failed' if failed else 'passed'
                history=ledger['cases'].get(test.id(),{}).get('history',[])
                history.append({'status':status,'at':datetime.datetime.now(datetime.timezone.utc).isoformat()})
                ledger['cases'][test.id()]={'status':status,'history':history}
                temporary=ledger_path.with_suffix('.tmp');temporary.write_text(json.dumps(ledger,indent=2)+'\n');temporary.replace(ledger_path)
        result=unittest.TextTestRunner(verbosity=2,resultclass=RecordingResult).run(unittest.TestSuite(pending))
        return 0 if result.wasSuccessful() else 1

if __name__=='__main__':raise SystemExit(main())
