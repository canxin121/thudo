#!/usr/bin/env python3
"""Run only new/failed Flutter lifecycle contracts; no credentials or network."""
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
    "test/auth/credential_lifecycle_test.dart",
    "test/auth/runtime_operation_lifecycle_test.dart",
    "test/auth/usereg_editable_revision_test.dart",
]


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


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
        source = (ROOT / relative).read_text()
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
    parser.add_argument("--case", action="append", help="Select an exact new/failed Flutter lifecycle contract")
    parser.add_argument("--current", action="store_true", help="Explicitly recheck changed-source LOCAL contracts")
    args = parser.parse_args()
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
