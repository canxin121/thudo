"""Environment-mode policy tests use only synthetic secrets; no subprocess login."""
import unittest
import backend_check

class EnvironmentPolicyTests(unittest.TestCase):
    def test_build_environment_never_contains_credentials(self):
        env={'THYOU_USERNAME':'synthetic-user','THYOU_PASSWORD':'synthetic-secret','PATH':'safe'}
        runtime=backend_check.take_runtime_credentials(['--credentials-env','--yes'],env)
        self.assertEqual(env,{'PATH':'safe'})
        self.assertEqual(set(runtime),set(backend_check.CREDENTIAL_KEYS))

    def test_readonly_build_and_lifecycle_modes_discard_credentials(self):
        for mode in ['--plan','--status','--help','--build-only','--lifecycle']:
            env={'THYOU_USERNAME':'synthetic-user','THYOU_PASSWORD':'synthetic-secret'}
            self.assertEqual(backend_check.take_runtime_credentials(['--credentials-env','--yes',mode],env),{})
            self.assertEqual(env,{})

    def test_environment_requires_explicit_mode_and_consent(self):
        for args in [[],['--yes'],['--credentials-env']]:
            env={'THYOU_USERNAME':'synthetic-user','THYOU_PASSWORD':'synthetic-secret'}
            self.assertEqual(backend_check.take_runtime_credentials(args,env),{})
            self.assertEqual(env,{})

if __name__=='__main__':unittest.main()
