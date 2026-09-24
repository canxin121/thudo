"""Offline executable checks. Every branch exits before authentication/network."""
from pathlib import Path
import json
import os
import subprocess
import unittest

ROOT=Path(__file__).resolve().parents[1]

class EnvironmentExecutableTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        result=json.loads((ROOT/'.local/backend-check-build/build-result.json').read_text())
        if result['returncode']!=0:raise RuntimeError('Current verifier was not built')
        cls.binary=ROOT/'build/macos/Build/Intermediates.noindex/Pods.build/Debug/tsinghua_kit.build'/result['target']/'debug/tsinghua-kit-check'

    def invoke(self, args, credentials=None):
        env=os.environ.copy()
        for key in ['THYOU_USERNAME','THYOU_PASSWORD']:env.pop(key,None)
        if credentials:env.update(credentials)
        result=subprocess.run([str(self.binary),*args],cwd=ROOT,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=15)
        self.assertNotIn('SYNTHETIC_SECRET_DO_NOT_ECHO',result.stdout)
        self.assertNotIn('SYNTHETIC_USER_DO_NOT_ECHO',result.stdout)
        self.assertNotIn('[进行中]',result.stdout)
        return result

    def test_environment_mode_needs_explicit_confirmation(self):
        result=self.invoke(['--credentials-env'],{'THYOU_USERNAME':'SYNTHETIC_USER_DO_NOT_ECHO','THYOU_PASSWORD':'SYNTHETIC_SECRET_DO_NOT_ECHO'})
        self.assertEqual(result.returncode,2)
        self.assertIn('environment_confirmation_required',result.stdout)

    def test_missing_environment_stops_before_login(self):
        result=self.invoke(['--credentials-env','--yes'])
        self.assertEqual(result.returncode,2)
        self.assertIn('environment_credentials_missing',result.stdout)

    def test_malformed_environment_is_not_echoed(self):
        result=self.invoke(['--credentials-env','--yes'],{'THYOU_USERNAME':'SYNTHETIC_USER_DO_NOT_ECHO\n','THYOU_PASSWORD':'SYNTHETIC_SECRET_DO_NOT_ECHO'})
        self.assertEqual(result.returncode,2)
        self.assertIn('environment_credentials_invalid',result.stdout)

    def test_readonly_plan_needs_no_environment_or_tty(self):
        result=self.invoke(['--credentials-env','--plan','--case','registrar_grades'])
        self.assertEqual(result.returncode,0)
        for case in ['identity_session','portal_bootstrap','learn_session','registrar_session','registrar_grades']:
            self.assertIn(case+' | ',result.stdout)
        self.assertNotIn('library_session | ',result.stdout)

    def test_captcha_service_is_not_silently_automated(self):
        result=self.invoke(['--credentials-env','--yes','--include-usereg'])
        self.assertEqual(result.returncode,2)
        self.assertIn('environment_auth_interaction_required',result.stdout)

    def test_default_mode_still_requires_tty(self):
        result=self.invoke(['--case','registrar_grades'])
        self.assertEqual(result.returncode,2)
        self.assertIn('交互终端',result.stdout)

if __name__=='__main__':unittest.main()
