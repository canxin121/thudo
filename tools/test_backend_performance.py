"""Offline launcher and executable contracts; never log in or read App data."""
from pathlib import Path
from types import SimpleNamespace
from unittest import mock
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('perf_launcher', ROOT/'tools/backend_check.py')
launcher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(launcher)

class PerformanceLauncherTests(unittest.TestCase):
    def test_latency_default_runtime_environment_has_no_synthetic_interval(self):
        env=launcher.runtime_environment({'PATH':'fixture'}, {})
        self.assertNotIn('THYOU_REQUEST_INTERVAL_MS',env)

    def test_latency_explicit_diagnostic_interval_is_preserved_without_changing_source(self):
        original={'PATH':'fixture','THYOU_REQUEST_INTERVAL_MS':'250'}
        result=launcher.runtime_environment(original,{'THYOU_USERNAME':'SYNTHETIC_USER','THYOU_PASSWORD':'SYNTHETIC_SECRET'})
        self.assertEqual(result['THYOU_REQUEST_INTERVAL_MS'],'250')
        self.assertEqual(original,{'PATH':'fixture','THYOU_REQUEST_INTERVAL_MS':'250'})
        self.assertEqual(result['THYOU_PASSWORD'],'SYNTHETIC_SECRET')

    def test_build_time_is_monotonic_and_not_a_network_benchmark(self):
        with tempfile.TemporaryDirectory() as directory:
            state=Path(directory)
            with mock.patch.object(launcher, 'STATE', state), \
                 mock.patch.object(launcher, 'source_revision', return_value='a'*64), \
                 mock.patch.object(launcher.sys, 'argv', ['backend_check.py','--build-only']), \
                 mock.patch.object(launcher.subprocess, 'check_output', return_value='host: aarch64-apple-darwin\n'), \
                 mock.patch.object(launcher.subprocess, 'run', return_value=SimpleNamespace(returncode=0)) as build, \
                 mock.patch.object(launcher.time, 'perf_counter_ns', side_effect=[1_000_000,9_000_000]), \
                 mock.patch.dict(os.environ, {'THYOU_USERNAME':'PRIVATE_USER','THYOU_PASSWORD':'PRIVATE_SECRET'}):
                self.assertEqual(launcher.main(),0)
                report=json.loads((state/'build-result.json').read_text())
                self.assertEqual(report['build_duration_us'],8000)
                self.assertEqual(report['clock'],'monotonic')
                child=build.call_args.kwargs['env']
                self.assertNotIn('THYOU_PASSWORD',child)
                self.assertNotIn('THYOU_USERNAME',child)
                self.assertNotIn('PRIVATE_SECRET',json.dumps(report))

    def test_plan_with_concurrency_never_receives_environment_credentials(self):
        env={'THYOU_USERNAME':'PRIVATE_USER','THYOU_PASSWORD':'PRIVATE_SECRET'}
        result=launcher.take_runtime_credentials(['--credentials-env','--yes','--plan','--mode','app','--concurrency','4'],env)
        self.assertEqual(result,{})
        self.assertEqual(env,{})

class PerformanceExecutableTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path=ROOT/'.local/backend-check-build/build-result.json'
        data=json.loads(path.read_text())
        if data['returncode'] != 0: raise RuntimeError('Build the current verifier first')
        cls.binary=ROOT/'build/macos/Build/Intermediates.noindex/Pods.build/Debug/tsinghua_kit.build'/data['target']/'debug/tsinghua-kit-check'

    def invoke(self,*args):
        env=os.environ.copy()
        env.pop('THYOU_USERNAME',None);env.pop('THYOU_PASSWORD',None)
        result=subprocess.run([str(self.binary),*args],cwd=ROOT,env=env,
            stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=15)
        self.assertNotIn('[进行中]',result.stdout)
        return result

    def test_default_plan_explains_real_parallelism(self):
        result=self.invoke('--plan','--case','learn_courses')
        self.assertEqual(result.returncode,0)
        self.assertIn('App',result.stdout)
        self.assertIn('上限 4',result.stdout)
        self.assertIn('同时执行上限 1',result.stdout)

    def test_serial_baseline_uses_one_admitted_task(self):
        result=self.invoke('--plan','--mode','serial','--case','learn_courses')
        self.assertEqual(result.returncode,0)
        self.assertIn('Serial',result.stdout)
        self.assertIn('上限 1',result.stdout)

    def test_invalid_width_and_modes_fail_before_authentication(self):
        for args in [('--concurrency','0'),('--concurrency','9'),('--concurrency','-1'),
                     ('--mode','serial','--concurrency','4'),('--mode','unknown')]:
            with self.subTest(args=args):
                self.assertEqual(self.invoke('--plan',*args).returncode,2)

    def test_requested_width_and_dependencies_are_visible(self):
        result=self.invoke('--plan','--mode','app','--concurrency','8','--case','library_seats')
        self.assertEqual(result.returncode,0)
        self.assertIn('上限 8',result.stdout)
        for name in ['identity_session','portal_bootstrap','info_session','library_session','library_area_tree','library_day_segments','library_seats']:
            self.assertIn(name+' | ',result.stdout)

    def test_help_describes_all_timing_outputs(self):
        result=self.invoke('--help')
        self.assertEqual(result.returncode,0)
        self.assertIn('--concurrency',result.stdout)
        self.assertIn('timings.csv',result.stdout)

    def test_off_campus_plan_keeps_business_checks_and_labels_unverified_network(self):
        result=self.invoke('--plan','--off-campus')
        self.assertEqual(result.returncode,0)
        self.assertIn('tunet_status | tunet |',result.stdout)
        self.assertIn('unverified: off_campus_network_unverified',result.stdout)
        self.assertIn('未验证',result.stdout)
        for name in ['identity_session','portal_bootstrap','learn_courses','registrar_grades',
                     'info_detail','library_seats','electricity_remainder','campus_card_account']:
            self.assertIn(name+' | ',result.stdout)

    def test_off_campus_conflicting_explicit_network_check_fails_before_authentication(self):
        for args in [('--case','tunet_status'),('--status',)]:
            with self.subTest(args=args):
                result=self.invoke('--off-campus',*args)
                self.assertEqual(result.returncode,2)
                self.assertNotIn('校园密码',result.stdout)

    def test_off_campus_does_not_claim_success_for_network_only_retry(self):
        import tempfile
        with tempfile.TemporaryDirectory(prefix='thyou-network-scope-') as directory:
            report=Path(directory)/'report.json'
            report.write_text(json.dumps({
                'schema':1,'run_id':'fixture','started_at':'2026-09-22T00:00:00Z','finished_at':'2026-09-22T00:00:01Z',
                'mode':'terminal_read_only','graduate':False,'sample_policy':'fixture',
                'cases':{'tunet_status':{'status':'failed','reason':'tunet_status_unconfirmed',
                    'duration_ms':20000,'requests':1,'count':None,'attempts':1}},
                'request_count':1,'session_reusable_after_exit':False,
            }))
            before=report.read_bytes()
            result=self.invoke('--off-campus','--retry-failed',str(report))
            self.assertEqual(result.returncode,3)
            self.assertIn('没有接口通过验证',result.stdout)
            self.assertEqual(report.read_bytes(),before)

    def coverage_fixture(self, directory, cases):
        report=Path(directory)/'report.json'
        report.write_text(json.dumps({
            'schema':1,'run_id':'fixture','started_at':'2026-09-22T00:00:00Z','finished_at':'2026-09-22T00:00:01Z',
            'mode':'terminal_read_only','graduate':True,'sample_policy':'fixture',
            'cases':{name:{'status':status,'reason':reason,'duration_ms':0,'requests':0,'count':None,'attempts':0}
                for name,status,reason in cases},
            'request_count':0,'session_reusable_after_exit':False,
        }))
        return report

    def test_coverage_retry_keeps_legacy_graduate_and_network_gaps(self):
        with tempfile.TemporaryDirectory(prefix='thyou-coverage-') as directory:
            report=self.coverage_fixture(directory,[
                ('identity_session','passed','verified'),
                ('registrar_exams','skipped','graduate_exam_not_implemented'),
                ('tunet_status','skipped','off_campus_not_applicable'),
            ])
            before=report.read_bytes()
            result=self.invoke('--plan','--off-campus','--retry-failed',str(report))
            self.assertEqual(result.returncode,0)
            self.assertIn('registrar_exams | ',result.stdout)
            self.assertIn('unverified: off_campus_network_unverified',result.stdout)
            self.assertNotIn('旧报告没有未通过项',result.stdout)
            self.assertEqual(report.read_bytes(),before)

    def test_coverage_explicit_usereg_adds_previously_omitted_cases(self):
        with tempfile.TemporaryDirectory(prefix='thyou-coverage-') as directory:
            report=self.coverage_fixture(directory,[
                ('identity_session','passed','verified'),('campus_card_account','passed','verified'),
            ])
            before=report.read_bytes()
            result=self.invoke('--plan','--retry-failed',str(report),'--include-usereg')
            self.assertEqual(result.returncode,0)
            for name in ['usereg_session','usereg_account','usereg_balance','usereg_devices']:
                self.assertIn(name+' | ',result.stdout)
            self.assertNotIn('campus_card_account | ',result.stdout)
            self.assertEqual(report.read_bytes(),before)

    def test_coverage_unselected_usereg_stops_incomplete_before_login(self):
        with tempfile.TemporaryDirectory(prefix='thyou-coverage-') as directory:
            report=self.coverage_fixture(directory,[('identity_session','passed','verified')]+[
                (name,'skipped','optional_login_not_selected') for name in
                ['usereg_session','usereg_account','usereg_balance','usereg_devices']])
            result=self.invoke('--retry-failed',str(report))
            self.assertEqual(result.returncode,3)
            self.assertIn('验收仍不完整',result.stdout)
            self.assertNotIn('校园密码',result.stdout)

if __name__ == '__main__': unittest.main()
