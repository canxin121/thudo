"""Offline planning tests. No real credentials, subprocesses, or network."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

from backend_live import pending_cases, read_ledger


class BackendLivePlanningTests(unittest.TestCase):
    def test_historical_passed_case_is_skipped_and_unchanged(self):
        ledger = {"schema": 1, "cases": {
            "identity_session": {"status": "passed", "attempts": 1},
            "portal_bootstrap": {"status": "failed", "attempts": 1},
        }}
        before = copy.deepcopy(ledger)
        self.assertEqual(pending_cases(ledger, ["identity_session", "portal_bootstrap"]), ["portal_bootstrap"])
        self.assertEqual(ledger, before)

    def test_repeated_selection_and_dependencies_are_not_duplicate_dispatches(self):
        ledger = {"schema": 1, "cases": {"learn_courses": {"status": "blocked", "attempts": 0}}}
        self.assertEqual(pending_cases(ledger, ["learn_courses", "learn_courses"]), ["learn_courses"])

    def test_empty_pending_plan_needs_no_login(self):
        ledger = {"schema": 1, "cases": {"portal_bootstrap": {"status": "passed", "attempts": 1}}}
        self.assertEqual(pending_cases(ledger, ["portal_bootstrap"]), [])

    def test_corrupt_ledger_is_not_replaced_with_empty_evidence(self):
        with tempfile.TemporaryDirectory(prefix="thyou-plan-fixture-") as directory:
            path = Path(directory) / "results.json"
            for content in ["not-json", "[]", '{"schema":99,"cases":{}}',
                            '{"schema":1,"cases":{"portal_bootstrap":null}}']:
                path.write_text(content)
                with self.subTest(content=content), self.assertRaises(ValueError):
                    read_ledger(path)
                self.assertEqual(path.read_text(), content)

    def test_valid_blocked_case_is_preserved_but_fake_pass_is_rejected(self):
        with tempfile.TemporaryDirectory(prefix="thyou-plan-fixture-") as directory:
            path = Path(directory) / "results.json"
            ledger = {"schema": 1, "updated_at": "2026-09-14T00:00:00Z", "cases": {
                "learn_courses": {"status": "blocked", "attempts": 0, "updated_at": "2026-09-14T00:00:00Z"}}}
            path.write_text(json.dumps(ledger))
            self.assertEqual(read_ledger(path), ledger)
            ledger["cases"]["learn_courses"]["status"] = "PASSED"
            path.write_text(json.dumps(ledger))
            with self.assertRaises(ValueError):
                read_ledger(path)


if __name__ == "__main__":
    unittest.main()
