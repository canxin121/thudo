"""Offline runner contract tests. No subprocesses, app credentials or network."""
import json
from pathlib import Path
import unittest
from unittest.mock import patch
import credential_lifecycle_check as checks

class LifecycleRunnerTests(unittest.TestCase):
    def report(self, name='lifecycle fixture', result='success', skipped=False, hidden=False):
        return '\n'.join(json.dumps(x) for x in [
            {'type':'testStart','test':{'id':1,'name':name}},
            {'type':'testDone','testID':1,'result':result,'skipped':skipped,'hidden':hidden},
        ])

    def test_actual_completed_success_is_counted(self):
        self.assertEqual(checks.parse_flutter_report(self.report(), {'lifecycle fixture'}), {'lifecycle fixture':'passed'})

    def test_skipped_case_is_not_passed(self):
        self.assertEqual(checks.parse_flutter_report(self.report(skipped=True), {'lifecycle fixture'}), {'lifecycle fixture':'failed'})

    def test_failed_case_is_not_passed(self):
        self.assertEqual(checks.parse_flutter_report(self.report(result='failure'), {'lifecycle fixture'}), {'lifecycle fixture':'failed'})

    def test_hidden_loading_case_is_not_a_contract_success(self):
        self.assertEqual(checks.parse_flutter_report(self.report(hidden=True), {'lifecycle fixture'}), {})

    def test_missing_completion_is_not_a_success(self):
        text=json.dumps({'type':'testStart','test':{'id':1,'name':'lifecycle fixture'}})
        self.assertEqual(checks.parse_flutter_report(text, {'lifecycle fixture'}), {})

    def test_unselected_case_and_console_text_do_not_create_evidence(self):
        text='not json\n'+self.report(name='unselected fixture')
        self.assertEqual(checks.parse_flutter_report(text, {'lifecycle fixture'}), {})

    def test_inventory_contains_both_ui_and_operation_boundaries(self):
        cases=checks.flutter_cases()
        self.assertIn('lifecycle repair: business expiry must synchronize global authentication', cases)
        self.assertIn('lifecycle operation: logout discards late and queued business results', cases)
        self.assertTrue(all(Path(path).is_relative_to('test/auth') for path in cases.values()))

if __name__ == '__main__': unittest.main()
