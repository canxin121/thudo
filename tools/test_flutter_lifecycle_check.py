"""Offline Flutter lifecycle runner & static guardrail tests; no subprocesses or network."""
import argparse
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import flutter_lifecycle_check as checks


class FlutterLifecycleRunnerTests(unittest.TestCase):
    def test_exact_selection_used_by_plan_and_runner(self):
        with patch.object(checks, "flutter_cases", return_value={
            "lifecycle selected": "test/auth/selected.dart",
            "lifecycle unrelated": "test/auth/unrelated.dart",
        }):
            self.assertEqual(
                checks.selected_cases(["lifecycle selected", "lifecycle selected"]),
                {"lifecycle selected": "test/auth/selected.dart"},
            )
            self.assertEqual(len(checks.selected_cases(None)), 2)
            with self.assertRaises(ValueError):
                checks.selected_cases(["lifecycle"])

    def report(self, name="lifecycle fixture", result="success", skipped=False, hidden=False):
        return "\n".join(json.dumps(event) for event in [
            {"type": "testStart", "test": {"id": 1, "name": name}},
            {"type": "testDone", "testID": 1, "result": result,
             "skipped": skipped, "hidden": hidden},
        ])

    def test_actual_completed_success_is_counted(self):
        self.assertEqual(
            checks.parse_flutter_report(self.report(), {"lifecycle fixture"}),
            {"lifecycle fixture": "passed"},
        )

    def test_skipped_case_is_not_passed(self):
        self.assertEqual(
            checks.parse_flutter_report(self.report(skipped=True), {"lifecycle fixture"}),
            {"lifecycle fixture": "failed"},
        )

    def test_failed_case_is_not_passed(self):
        self.assertEqual(
            checks.parse_flutter_report(self.report(result="failure"), {"lifecycle fixture"}),
            {"lifecycle fixture": "failed"},
        )

    def test_hidden_loading_case_is_not_a_contract_success(self):
        self.assertEqual(
            checks.parse_flutter_report(self.report(hidden=True), {"lifecycle fixture"}),
            {},
        )

    def test_missing_completion_is_not_a_success(self):
        text = json.dumps({"type": "testStart", "test": {"id": 1, "name": "lifecycle fixture"}})
        self.assertEqual(checks.parse_flutter_report(text, {"lifecycle fixture"}), {})

    def test_unselected_case_and_console_text_do_not_create_evidence(self):
        text = "not json\n" + self.report(name="unselected fixture")
        self.assertEqual(checks.parse_flutter_report(text, {"lifecycle fixture"}), {})

    def test_inventory_contains_single_auth_and_usereg_lifecycle_contracts(self):
        cases = checks.flutter_cases()
        expected_cases = {
            "lifecycle captcha form keeps password editable and submits changed credentials once":
                "test/auth/usereg_editable_revision_test.dart",
            "lifecycle prepared network captcha permits correcting username and password":
                "test/auth/usereg_editable_revision_test.dart",
            "lifecycle concurrent identity auth errors coalesce into a single runtime sync":
                "test/auth/single_auth_architecture_test.dart",
            "lifecycle independent service errors never poke campus identity auth":
                "test/auth/single_auth_architecture_test.dart",
            "lifecycle primary vs service second factor routes to exact matching SDK endpoint":
                "test/auth/single_auth_architecture_test.dart",
            "lifecycle ensureServiceSession coalesces concurrent requests and transitions unified auth":
                "test/auth/single_auth_architecture_test.dart",
        }
        for name, rel_path in expected_cases.items():
            self.assertEqual(cases.get(name), rel_path)
        self.assertTrue(all(Path(path).is_relative_to("test/auth") for path in cases.values()))
        self.assertTrue(all((checks.ROOT / path).is_file() for path in set(cases.values())))


class StaticAuthGuardrailsTests(unittest.TestCase):
    def _write(self, repo: Path, rel: str, content: str) -> Path:
        target = repo / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")
        return target

    def _make_clean_repo(self) -> Path:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        repo = Path(tmp.name)
        self._write(
            repo,
            "lib/state/thukit_client_provider.dart",
            """
            Future<ThuKitClient> createDefaultClient() => ThuKit.createClient();
            Future<void> revalidate(ThuKitClient client) async {
              await client.auth.identity.revalidateRestoredSession();
            }
            """,
        )
        self._write(
            repo,
            "lib/state/campus_auth_controller.dart",
            """
            Future<void> login(ThuKitClient client) async {
              await client.auth.identity.login(username: 'u', password: 'p');
            }
            """,
        )
        self._write(
            repo,
            "lib/features/update/github_release_client.dart",
            """
            import 'dart:io';
            final factory = HttpClient.new;
            final client = HttpClient();
            """,
        )
        self._write(
            repo,
            "lib/features/auth/usereg_login_page.dart",
            """
            void onOpen(WidgetRef ref, UseregGateway gateway) {
              final username = ref.read(campusAuthProvider).value?.username;
              ref.read(campusAuthProvider.notifier).startUseregLogin(username: username ?? '', password: '');
              gateway.logout();
            }
            """,
        )
        self._write(
            repo,
            "lib/features/services/learn_page.dart",
            """
            Future<void> load(ThuKitClient client) async {
              await ThuKitFailure.guard(() => client.learn.courses());
              await ThuKitFailure.guard(
                () => client.overview.day(),
              );
              await ThuKitFailure.guard(
                () async => await client.infoPortal.officialInfoSchoolCalendar(),
              );
              await ThuKitFailure.guard(
                () async {
                  return await client.cloud.repos();
                },
              );
              // Independent domain does not require Identity guard rule.
              await client.laundry.status();
              // Comments with forbidden patterns are ignored:
              // ThuKit.createClient();
              // client.auth.identity.logout();
              // showServiceSecondFactorDialog();
              // HttpClient();
              // await client.mail.folders();
              final url = 'https://id.tsinghua.edu.cn'; // trailing comment
            }
            """,
        )
        # Generated files must be skipped completely.
        self._write(
            repo,
            "lib/features/services/model.g.dart",
            "final c = ThuKit.createClient(); final h = HttpClient(); client.auth.identity.logout();\n",
        )
        self._write(
            repo,
            "lib/features/services/model.freezed.dart",
            "final d = Dio(); showServiceSecondFactorDialog();\n",
        )
        return repo

    def test_clean_repo_passes_all_six_guardrails(self):
        repo = self._make_clean_repo()
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

    def test_rule1_single_thukit_create_client(self):
        repo = self._make_clean_repo()
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

        # Duplicate ThuKit.createClient outside thukit_client_provider.dart fails with file:line.
        self._write(
            repo,
            "lib/features/home/duplicate_client.dart",
            "Future<void> bad() async {\n  // ok\n  await ThuKit.createClient();\n}\n",
        )
        violations = checks.run_static_auth_guardrails(repo)
        self.assertTrue(
            any(v.startswith("lib/features/home/duplicate_client.dart:3:") and "single-client" in v for v in violations),
            violations,
        )

        # Missing ThuKit.createClient in thukit_client_provider.dart (count == 0) also fails.
        repo_missing = self._make_clean_repo()
        self._write(repo_missing, "lib/state/thukit_client_provider.dart", "// no client creation\n")
        missing_violations = checks.run_static_auth_guardrails(repo_missing)
        self.assertTrue(
            any("lib/state/thukit_client_provider.dart:0:" in v and "single-client" in v for v in missing_violations),
            missing_violations,
        )

    def test_rule2_single_auth_identity_authority(self):
        repo = self._make_clean_repo()
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

        self._write(repo, "lib/features/services/bad_feature.dart", "void f(c) {\n  c.auth.identity.interaction();\n}\n")
        self._write(repo, "lib/data/bad_repo.dart", "void f(c) {\n  c.auth\n    .identity.logout();\n}\n")
        self._write(repo, "lib/app.dart", "void f(c) => c.auth.identity.login();\n")
        self._write(repo, "lib/state/other_state.dart", "void f(c) {\n  c.auth.identity.sendCode();\n}\n")

        violations = checks.run_static_auth_guardrails(repo)
        self.assertTrue(any(v.startswith("lib/features/services/bad_feature.dart:2:") for v in violations), violations)
        self.assertTrue(any(v.startswith("lib/data/bad_repo.dart:2:") for v in violations), violations)
        self.assertTrue(any(v.startswith("lib/app.dart:1:") for v in violations), violations)
        self.assertTrue(any(v.startswith("lib/state/other_state.dart:2:") for v in violations), violations)

    def test_rule3_zero_duplicate_per_service_auth_uis(self):
        repo = self._make_clean_repo()
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

        self._write(
            repo,
            "lib/features/services/legacy_auth.dart",
            "\n".join([
                "import 'package:thudo/features/auth/service_second_factor_dialog.dart';",
                "void a() => showServiceSecondFactorDialog();",
                "class _WorkspaceVerificationPage {}",
                "Future<void> _establishServiceSession() async {}",
                "Future<bool> b(ref) => ensureThuKitClientIdentityVerified(ref);",
            ]) + "\n",
        )
        self._write(repo, "lib/features/auth/service_second_factor_dialog.dart", "// empty legacy file\n")

        violations = checks.run_static_auth_guardrails(repo)
        for line_no, symbol in [
            (1, "service_second_factor_dialog.dart"),
            (2, "showServiceSecondFactorDialog"),
            (3, "_WorkspaceVerificationPage"),
            (4, "_establishServiceSession"),
            (5, "ensureThuKitClientIdentityVerified"),
        ]:
            self.assertTrue(
                any(
                    v.startswith(f"lib/features/services/legacy_auth.dart:{line_no}:") and symbol in v
                    for v in violations
                ),
                f"Missing violation for {symbol} at line {line_no}: {violations}",
            )
        self.assertTrue(
            any(v.startswith("lib/features/auth/service_second_factor_dialog.dart:1:") for v in violations),
            violations,
        )

    def test_rule4_zero_direct_campus_http_bypasses(self):
        repo = self._make_clean_repo()
        # Non-matching suffixes like Studio( or CustomHttpClient( must not trigger false positives.
        self._write(repo, "lib/features/services/safe_names.dart", "final s = Studio(); final h = CustomHttpClient();\n")
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

        self._write(
            repo,
            "lib/features/services/bad_http.dart",
            "\n".join([
                "import 'package:http/http.dart' as http;",
                "import 'package:dio/dio.dart';",
                "final a = HttpClient();",
                "final b = HttpClient.new;",
                "final c = Dio();",
            ]) + "\n",
        )
        violations = checks.run_static_auth_guardrails(repo)
        for line_no, label in [
            (1, "package:http/"),
            (2, "package:dio/"),
            (3, "HttpClient("),
            (4, "HttpClient.new"),
            (5, "Dio("),
        ]:
            self.assertTrue(
                any(
                    v.startswith(f"lib/features/services/bad_http.dart:{line_no}:") and label in v
                    for v in violations
                ),
                f"Missing violation for {label} at line {line_no}: {violations}",
            )

    def test_rule5_independent_auth_domain_isolation(self):
        repo = self._make_clean_repo()
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

        self._write(
            repo,
            "lib/features/auth/usereg_bad.dart",
            "\n".join([
                "void bad(WidgetRef ref) {",
                "  ref.read(campusAuthProvider.notifier).logout();",
                "  ref.read(campusAuthProvider.notifier)",
                "    .synchronizeFromRuntime();",
                "}",
            ]) + "\n",
        )
        self._write(
            repo,
            "lib/features/services/yuketang_bad.dart",
            "\n".join([
                "void bad(WidgetRef ref) {",
                "  final auth = ref.read(campusAuthProvider.notifier);",
                "  auth.login(username: 'u', password: 'p');",
                "  auth.requestLogin();",
                "}",
            ]) + "\n",
        )
        self._write(
            repo,
            "lib/features/network/tunet_bad.dart",
            "\n".join([
                "void bad(WidgetRef ref) {",
                "  ref.read(campusAuthProvider.notifier).reconcileSession();",
                "  ref.read(campusAuthProvider.notifier).updateFromStatus(null);",
                "}",
            ]) + "\n",
        )

        violations = checks.run_static_auth_guardrails(repo)
        expected = [
            ("lib/features/auth/usereg_bad.dart:2:", "logout"),
            ("lib/features/auth/usereg_bad.dart:4:", "synchronizeFromRuntime"),
            ("lib/features/services/yuketang_bad.dart:3:", "login"),
            ("lib/features/services/yuketang_bad.dart:4:", "requestLogin"),
            ("lib/features/network/tunet_bad.dart:2:", "reconcileSession"),
            ("lib/features/network/tunet_bad.dart:3:", "updateFromStatus"),
        ]
        for prefix, method in expected:
            self.assertTrue(
                any(v.startswith(prefix) and method in v for v in violations),
                f"Missing violation {prefix} ({method}) in {violations}",
            )

    def test_rule6_no_raw_identity_domain_calls_bypassing_guard(self):
        repo = self._make_clean_repo()
        self.assertEqual(checks.run_static_auth_guardrails(repo), [])

        self._write(
            repo,
            "lib/features/info_portal/unguarded_feature.dart",
            "\n".join([
                "Future<void> bad(ThuKitClient client) async {",
                "  final x = await client.infoPortal.studentNewsChannels();",
                "  // ThuKitFailure.guard in a comment does not count:",
                "  final y = await client.mail.folders();",
                "}",
            ]) + "\n",
        )
        self._write(
            repo,
            "lib/data/unguarded_bridge.dart",
            "\n".join([
                "Future<void> bad(ThuKitClient client) async {",
                "  final s = await client.webview.prepareSession(targetUrl: 'https://x');",
                "}",
            ]) + "\n",
        )

        violations = checks.run_static_auth_guardrails(repo)
        self.assertTrue(
            any(v.startswith("lib/features/info_portal/unguarded_feature.dart:2:") and "infoPortal" in v for v in violations),
            violations,
        )
        self.assertTrue(
            any(v.startswith("lib/features/info_portal/unguarded_feature.dart:4:") and "mail" in v for v in violations),
            violations,
        )
        self.assertTrue(
            any(v.startswith("lib/data/unguarded_bridge.dart:2:") and "webview" in v for v in violations),
            violations,
        )

    def test_cli_static_only_and_normal_run_fail_fast_without_invoking_flutter(self):
        repo = self._make_clean_repo()
        with patch.object(checks, "ROOT", repo), patch.object(sys, "argv", ["flutter_lifecycle_check.py", "--static-only"]):
            buf = io.StringIO()
            with patch("sys.stdout", buf):
                code = checks.main()
            self.assertEqual(code, 0)
            self.assertIn("PASS", buf.getvalue())

        # Introduce a guardrail violation and verify BOTH --static-only and normal run_flutter fail fast with exit code 1.
        self._write(repo, "lib/features/bad.dart", "final h = HttpClient();\n")
        with patch.object(checks, "ROOT", repo), patch.object(sys, "argv", ["flutter_lifecycle_check.py", "--static-only"]):
            buf = io.StringIO()
            with patch("sys.stdout", buf):
                code = checks.main()
            self.assertEqual(code, 1)
            self.assertIn("lib/features/bad.dart:1:", buf.getvalue())

        args = argparse.Namespace(status=False, case=None, current=False)
        with patch.object(checks, "ROOT", repo), patch.object(checks.subprocess, "run") as mock_run:
            buf = io.StringIO()
            with patch("sys.stdout", buf):
                code = checks.run_flutter(args)
            self.assertEqual(code, 1)
            self.assertIn("lib/features/bad.dart:1:", buf.getvalue())
            mock_run.assert_not_called()


if __name__ == "__main__":
    unittest.main()
