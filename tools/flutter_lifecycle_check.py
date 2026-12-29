#!/usr/bin/env python3
"""Run static single-auth guardrails and new/failed Flutter lifecycle contracts; no credentials or network."""
from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT / ".local/flutter-lifecycle-check"
FLUTTER_FILES = [
    "test/auth/usereg_editable_revision_test.dart",
    "test/auth/single_auth_architecture_test.dart",
]

SINGLE_CLIENT_ALLOWED = frozenset({"lib/state/thukit_client_provider.dart"})
IDENTITY_AUTH_ALLOWED = frozenset({
    "lib/state/campus_auth_controller.dart",
    "lib/state/thukit_client_provider.dart",
})
FORBIDDEN_AUTH_UI_SYMBOLS = (
    "showServiceSecondFactorDialog",
    "_WorkspaceVerificationPage",
    "_establishServiceSession",
    "ensureThuKitClientIdentityVerified",
    "service_second_factor_dialog.dart",
)
LOCAL_LOGIN_UI_ALLOWLIST = frozenset({
    "lib/features/auth/login_page.dart",
    "lib/features/auth/account_management_panel.dart",
    "lib/features/auth/reset_local_data_dialog.dart",
})
FORBIDDEN_UNIFIED_LOGIN_UI_PHRASES = (
    "登录后查看",
    "登录后更新",
    "登录后继续查看",
    "连接恢复尚未完成",
    "登录查看",
    "登录并查看",
)
_FORBIDDEN_NEED_LOGIN_RE = re.compile(r"(?<!无)需登录(?!服务)")
DIRECT_HTTP_EXEMPT_PREFIX = "lib/features/update/"
DIRECT_HTTP_PATTERNS = (
    (re.compile(r"\bHttpClient\("), "HttpClient("),
    (re.compile(r"\bHttpClient\.new\b"), "HttpClient.new"),
    (re.compile(r"package:http/"), "package:http/"),
    (re.compile(r"package:dio/"), "package:dio/"),
    (re.compile(r"\bDio\("), "Dio("),
)
INDEPENDENT_DOMAIN_FILE_RE = re.compile(r"usereg|yuketang|tunet", re.IGNORECASE)
CAMPUS_AUTH_MUTATION_METHODS = (
    "logout",
    "login",
    "requestLogin",
    "reconcileSession",
    "synchronizeFromRuntime",
    "updateFromStatus",
)
_CAMPUS_AUTH_MUTATION_GROUP = "|".join(CAMPUS_AUTH_MUTATION_METHODS)
_NOTIFIER_CHAIN_MUTATION_RE = re.compile(
    rf"campusAuthProvider\.notifier\s*\)\s*\.\s*({_CAMPUS_AUTH_MUTATION_GROUP})\s*\("
)
_NOTIFIER_ALIAS_RE = re.compile(
    r"\b(?:final|var|const|CampusAuthController)\s+([A-Za-z_][A-Za-z0-9_]*)\s*=[^;]*campusAuthProvider\.notifier\b"
)
IDENTITY_BACKED_DOMAINS = (
    "overview",
    "learn",
    "registrar",
    "calendar",
    "news",
    "infoPortal",
    "serviceHall",
    "library",
    "classrooms",
    "campusCard",
    "electricity",
    "dorm",
    "program",
    "physicalExam",
    "assessment",
    "invoice",
    "bank",
    "bankPayment",
    "graduateIncome",
    "courseScore",
    "libraryRoom",
    "reserves",
    "sports",
    "cloud",
    "mail",
    "teachingStudyRoom",
    "courseSelection",
    "webview",
)
_RAW_DOMAIN_CALL_RE = re.compile(
    r"\bawait\s+client\.(" + "|".join(re.escape(d) for d in IDENTITY_BACKED_DOMAINS) + r")\."
)
_AUTH_IDENTITY_RE = re.compile(r"\.auth\s*\.\s*identity\b")
_TRAILING_AUTH_RE = re.compile(r"\.auth\s*$")
_LEADING_IDENTITY_RE = re.compile(r"^\s*\.identity\b")


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _strip_line_comment(line: str) -> str:
    """Remove single-line `//` comments outside string literals."""
    in_quote: str | None = None
    raw_string = False
    escaped = False
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if in_quote is not None:
            if escaped:
                escaped = False
                i += 1
                continue
            if not raw_string and ch == "\\":
                escaped = True
                i += 1
                continue
            if line.startswith(in_quote, i):
                i += len(in_quote)
                in_quote = None
                raw_string = False
                continue
            i += 1
            continue
        if ch == "/" and i + 1 < n and line[i + 1] == "/":
            return line[:i]
        if (
            ch == "r"
            and (i == 0 or not (line[i - 1].isalnum() or line[i - 1] in ("_", "$")))
            and i + 1 < n
            and line[i + 1] in ("'", '"')
        ):
            raw_string = True
            quote_char = line[i + 1]
            if line.startswith(quote_char * 3, i + 1):
                in_quote = quote_char * 3
                i += 4
            else:
                in_quote = quote_char
                i += 2
            continue
        if ch in ("'", '"'):
            raw_string = False
            if line.startswith(ch * 3, i):
                in_quote = ch * 3
                i += 3
            else:
                in_quote = ch
                i += 1
            continue
        i += 1
    return line


def _iter_non_generated_lib_dart_files(repo_root: Path) -> list[Path]:
    lib_dir = repo_root / "lib"
    if not lib_dir.is_dir():
        return []
    return sorted(
        path
        for path in lib_dir.rglob("*.dart")
        if not path.name.endswith(".g.dart") and not path.name.endswith(".freezed.dart")
    )


def run_static_auth_guardrails(repo_root: Path) -> list[str]:
    """Enforce single-auth architectural invariants across non-generated lib/**/*.dart files."""
    lib_dir = repo_root / "lib"
    if not lib_dir.is_dir():
        return [f"lib:0: [static-guardrails] Missing lib/ directory under {repo_root}"]

    violations: list[str] = []
    create_client_files: set[str] = set()

    for path in _iter_non_generated_lib_dart_files(repo_root):
        rel = path.relative_to(repo_root).as_posix()
        raw_lines = path.read_text(encoding="utf-8").splitlines()
        code_lines = [_strip_line_comment(line) for line in raw_lines]

        # Rule 3 (file presence): forbidden legacy per-service auth UI file.
        if path.name == "service_second_factor_dialog.dart":
            violations.append(
                f"{rel}:1: [no-duplicate-auth-ui] Forbidden legacy auth UI file "
                f"'service_second_factor_dialog.dart' must be removed"
            )

        is_independent_domain = bool(INDEPENDENT_DOMAIN_FILE_RE.search(rel))
        notifier_aliases: set[str] = set()
        reported_rule5_lines: set[tuple[int, str]] = set()

        for idx, code in enumerate(code_lines, 1):
            # Rule 1: Single ThuKit.createClient
            if "ThuKit.createClient" in code:
                create_client_files.add(rel)
                if rel not in SINGLE_CLIENT_ALLOWED:
                    violations.append(
                        f"{rel}:{idx}: [single-client] ThuKit.createClient is only allowed "
                        f"in lib/state/thukit_client_provider.dart"
                    )

            # Rule 2: Single auth.identity Authority
            if rel not in IDENTITY_AUTH_ALLOWED:
                has_identity_access = bool(_AUTH_IDENTITY_RE.search(code))
                if (
                    not has_identity_access
                    and idx < len(code_lines)
                    and _TRAILING_AUTH_RE.search(code)
                    and _LEADING_IDENTITY_RE.match(code_lines[idx])
                ):
                    has_identity_access = True
                if has_identity_access:
                    violations.append(
                        f"{rel}:{idx}: [single-identity-auth] Direct .auth.identity access is "
                        f"only allowed in lib/state/campus_auth_controller.dart and "
                        f"lib/state/thukit_client_provider.dart"
                    )

            # Rule 3: Zero Duplicate Per-Service Auth UIs
            for symbol in FORBIDDEN_AUTH_UI_SYMBOLS:
                if symbol in code:
                    violations.append(
                        f"{rel}:{idx}: [no-duplicate-auth-ui] Forbidden legacy per-service "
                        f"auth symbol '{symbol}'"
                    )

            # Rule 4: Zero Direct Campus HTTP Bypasses
            if not rel.startswith(DIRECT_HTTP_EXEMPT_PREFIX):
                for pattern, label in DIRECT_HTTP_PATTERNS:
                    if pattern.search(code):
                        violations.append(
                            f"{rel}:{idx}: [no-direct-http] Direct HTTP bypass '{label}' is "
                            f"forbidden outside lib/features/update/"
                        )

            # Rule 5: Independent Auth Domain Isolation (usereg / yuketang / tunet)
            if is_independent_domain:
                if "campusAuthProvider.notifier" in code:
                    alias_window = " ".join(code_lines[max(0, idx - 2) : idx])
                    for alias_match in _NOTIFIER_ALIAS_RE.finditer(alias_window):
                        notifier_aliases.add(alias_match.group(1))
                    # Inspect the statement starting at campusAuthProvider.notifier up to `;`
                    # across up to 4 lines to catch multi-line dartfmt chains cleanly.
                    start_pos = code.index("campusAuthProvider.notifier")
                    stmt_chunks: list[tuple[int, str]] = []
                    for offset in range(0, min(4, len(code_lines) - idx + 1)):
                        chunk = code_lines[idx - 1 + offset]
                        if offset == 0:
                            chunk = chunk[start_pos:]
                        semi = chunk.find(";")
                        if semi != -1:
                            stmt_chunks.append((idx + offset, chunk[:semi]))
                            break
                        stmt_chunks.append((idx + offset, chunk))
                    joined_stmt = " ".join(part for _, part in stmt_chunks)
                    chain_match = _NOTIFIER_CHAIN_MUTATION_RE.search(joined_stmt)
                    if chain_match:
                        method = chain_match.group(1)
                        call_line = idx
                        method_re = re.compile(rf"\.\s*{re.escape(method)}\s*\(")
                        for chunk_line, chunk_text in stmt_chunks:
                            if method_re.search(chunk_text):
                                call_line = chunk_line
                                break
                        key = (call_line, method)
                        if key not in reported_rule5_lines:
                            reported_rule5_lines.add(key)
                            violations.append(
                                f"{rel}:{call_line}: [independent-auth-isolation] Independent "
                                f"auth domain file must not call campusAuthProvider.notifier.{method}("
                            )
                for alias in sorted(notifier_aliases):
                    alias_call_re = re.compile(
                        rf"\b{re.escape(alias)}\s*\.\s*({_CAMPUS_AUTH_MUTATION_GROUP})\s*\("
                    )
                    for alias_call in alias_call_re.finditer(code):
                        method = alias_call.group(1)
                        key = (idx, method)
                        if key not in reported_rule5_lines:
                            reported_rule5_lines.add(key)
                            violations.append(
                                f"{rel}:{idx}: [independent-auth-isolation] Independent auth "
                                f"domain file must not mutate campusAuthProvider.notifier via "
                                f"'{alias}.{method}('"
                            )

            # Rule 7: Zero Local Login UI Prompts on Unified Campus Surfaces
            if (
                rel.startswith("lib/features/")
                and rel not in LOCAL_LOGIN_UI_ALLOWLIST
                and not is_independent_domain
            ):
                for phrase in FORBIDDEN_UNIFIED_LOGIN_UI_PHRASES:
                    if phrase in code:
                        violations.append(
                            f"{rel}:{idx}: [no-local-login-ui] Unified campus surface "
                            f"must not render local login prompt '{phrase}'"
                        )
                if _FORBIDDEN_NEED_LOGIN_RE.search(code):
                    violations.append(
                        f"{rel}:{idx}: [no-local-login-ui] Unified campus surface "
                        f"must not render '需登录' label"
                    )

            # Rule 6: No Raw `await client.<domain>.` Bypassing ThuKitFailure.guard
            if rel.startswith("lib/features/") or rel.startswith("lib/data/"):
                raw_call = _RAW_DOMAIN_CALL_RE.search(code)
                if raw_call:
                    window = code_lines[max(0, idx - 3) : idx]
                    if not any("ThuKitFailure.guard" in line for line in window):
                        domain = raw_call.group(1)
                        violations.append(
                            f"{rel}:{idx}: [guarded-sdk-call] Direct 'await client.{domain}.' "
                            f"must be wrapped in ThuKitFailure.guard"
                        )

    # Complete Rule 1 invariant: ThuKit.createClient must exist in exactly 1 file
    # (lib/state/thukit_client_provider.dart).
    if "lib/state/thukit_client_provider.dart" not in create_client_files:
        violations.append(
            "lib/state/thukit_client_provider.dart:0: [single-client] Expected "
            "ThuKit.createClient in lib/state/thukit_client_provider.dart (found 0 occurrences)"
        )

    return violations


def check_static_guardrails(repo_root: Path | None = None) -> int:
    violations = run_static_auth_guardrails(repo_root or ROOT)
    if violations:
        print(f"Static single-auth guardrails: FAIL ({len(violations)} violations)")
        for item in violations:
            print(f"  {item}")
        return 1
    print("Static single-auth guardrails: PASS (0 violations)")
    return 0


def atomic_json(path: Path, data: dict) -> None:
    fd, name = tempfile.mkstemp(prefix=".ledger-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as stream:
            json.dump(data, stream, indent=2, ensure_ascii=False)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name, path)
    finally:
        if os.path.exists(name):
            os.unlink(name)


def flutter_cases() -> dict[str, str]:
    cases: dict[str, str] = {}
    for relative in FLUTTER_FILES:
        source = (ROOT / relative).read_text(encoding="utf-8")
        for name in re.findall(r'''\b(?:test|testWidgets)\(\s*['"]([^'"]+)['"]''', source):
            if not name.startswith("lifecycle "):
                continue
            if name in cases:
                raise ValueError("Duplicate lifecycle contract name")
            cases[name] = relative
    if not cases:
        raise ValueError("No Flutter lifecycle contracts found")
    return cases


def flutter_revision() -> str:
    digest = hashlib.sha256()
    inputs = sorted(path for path in (ROOT / "lib").rglob("*.dart"))
    inputs += [ROOT / relative for relative in FLUTTER_FILES]
    inputs += [ROOT / "pubspec.yaml", ROOT / "pubspec.lock"]
    for path in inputs:
        digest.update(str(path.relative_to(ROOT)).encode())
        digest.update(path.read_bytes())
    return digest.hexdigest()


def parse_flutter_report(text: str, selected: set[str]) -> dict[str, str]:
    names: dict[int, str] = {}
    results: dict[str, str] = {}
    for line in text.splitlines():
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if event.get("type") == "testStart":
            test = event["test"]
            names[test["id"]] = test["name"]
        elif event.get("type") == "testDone":
            name = names.get(event.get("testID"))
            if name in selected and not event.get("hidden"):
                results[name] = (
                    "passed"
                    if event.get("result") == "success" and not event.get("skipped")
                    else "failed"
                )
    return results


def selected_cases(names: list[str] | None) -> dict[str, str]:
    cases = flutter_cases()
    requested = set(names or cases)
    if requested - cases.keys():
        raise ValueError("Unknown Flutter lifecycle contract")
    return {name: path for name, path in cases.items() if name in requested}


def run_flutter(args: argparse.Namespace) -> int:
    if not args.status and check_static_guardrails(ROOT) != 0:
        return 1
    cases = selected_cases(getattr(args, "case", None))
    revision = flutter_revision()
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(STATE, 0o700)
    with (STATE / "runner.lock").open("a+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        path = STATE / "flutter-results.json"
        ledger = json.loads(path.read_text()) if path.exists() else {
            "schema": 1,
            "scope": "offline_flutter_gateway_contracts",
            "cases": {},
        }
        if ledger.get("schema") != 1 or not isinstance(ledger.get("cases"), dict):
            raise ValueError("Invalid lifecycle ledger; refusing to discard evidence")
        if args.status:
            rows = [ledger["cases"].get(name, {}) for name in cases]
            print(json.dumps({
                "scope": ledger["scope"],
                "total": len(cases),
                "passed_current_source": sum(
                    row.get("status") == "passed" and row.get("source_revision") == revision
                    for row in rows
                ),
                "passed_historical_source": sum(
                    row.get("status") == "passed" and row.get("source_revision") != revision
                    for row in rows
                ),
                "failed": sum(row.get("status") == "failed" for row in rows),
                "not_run": sum(not row for row in rows),
                "source_revision": revision,
            }, indent=2))
            return 0
        selected = {
            name for name in cases
            if ledger["cases"].get(name, {}).get("status") != "passed"
            or (args.current and ledger["cases"][name].get("source_revision") != revision)
        }
        if not selected:
            historical = sum(
                ledger["cases"][name].get("source_revision") != revision for name in cases
            )
            print(
                f"Flutter: 0 newly executed, {len(cases)} prior passes skipped; "
                f"{historical} historical-source records. No live validation."
            )
            return 0
        expression = "^(?:" + "|".join(re.escape(name) for name in sorted(selected)) + ")$"
        command = [
            "flutter", "test", "--no-pub",
            *sorted({cases[name] for name in selected}),
            "--name", expression, "--reporter", "json",
        ]
        logfile = STATE / ("flutter-" + revision[:16] + ".jsonl")
        with logfile.open("w") as output, (STATE / "flutter.stderr.log").open("w") as error:
            completed = subprocess.run(command, cwd=ROOT, stdout=output, stderr=error, timeout=240)
        results = parse_flutter_report(logfile.read_text(), selected)
        failed = 0
        for name in sorted(selected):
            status = results.get(name, "failed")
            previous = ledger["cases"].get(name, {})
            row = {
                "status": status,
                "at": utc_now(),
                "source_revision": revision,
                "attempts": previous.get("attempts", 0) + 1,
                "log": logfile.name,
            }
            row["history"] = (
                previous.get("history", [])
                + [{key: row[key] for key in ["status", "at", "source_revision"]}]
            )[-20:]
            ledger["cases"][name] = row
            failed += status != "passed"
            print(status.upper(), name)
        atomic_json(path, ledger)
        print(f"Flutter lifecycle: newly passed={len(selected) - failed}, failed={failed}; campus requests=0")
        return int(failed > 0 or completed.returncode != 0)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan", action="store_true")
    parser.add_argument("--status", action="store_true")
    parser.add_argument("--static-only", action="store_true", help="Run static single-auth guardrails only")
    parser.add_argument("--case", action="append", help="Select an exact new/failed Flutter lifecycle contract")
    parser.add_argument("--current", action="store_true", help="Explicitly recheck changed-source LOCAL contracts")
    args = parser.parse_args()
    if args.static_only:
        return check_static_guardrails(ROOT)
    if args.plan:
        for name, path in sorted(selected_cases(args.case).items()):
            print(path + ": " + name)
        print("Scope: Flutter-only local contracts; no credentials, campus requests, or Rust tests.")
        return 0
    return run_flutter(args)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, subprocess.SubprocessError):
        print(
            "Flutter lifecycle checks stopped; no unexecuted test was marked passed: "
            + sys.exc_info()[1].__class__.__name__,
            file=sys.stderr,
        )
        raise SystemExit(2)
