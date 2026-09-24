#!/usr/bin/env python3
"""Run only new/failed backend-repair regressions, never a full test suite.

The persistent ledger deliberately skips a passed case across invocations.
Cases testing a changed contract must have a new name, rather than silently
invalidating prior successes. All selected regressions use loopback fixtures.
No account credentials, cookies, or real campus data are consumed by this tool.
"""

from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
from tsinghua_kit_source import rust_root
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT / ".local/backend-regression"
TARGET = ROOT / "build/macos/Build/Intermediates.noindex/Pods.build/Debug/tsinghua_kit.build"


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


def source_revision() -> str:
    digest = hashlib.sha256()
    source = rust_root()
    inputs = sorted(path for path in (source / "src").rglob("*")
                    if path.is_file() and path.suffix in {".rs", ".json"})
    for path in inputs + [source / "Cargo.toml", source / "Cargo.lock"]:
        digest.update(str(path.relative_to(source.parent)).encode())
        digest.update(path.read_bytes())
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--status", action="store_true", help="Show the ledger without compiling or running tests")
    parser.add_argument("--case", action="append", default=[], help="Select an exact new/failed case; passed cases still skip")
    parser.add_argument("--group", choices=["lifecycle"], help="Select only credential lifecycle regressions")
    parser.add_argument("--plan", action="store_true", help="Show lifecycle case names without compiling or logging in")
    parser.add_argument("--status-summary", action="store_true", help="Separate current-source evidence from historical passes")
    parser.add_argument("--current", action="store_true", help="Explicitly recheck changed-source LOCAL lifecycle cases; unchanged passes still skip")
    args = parser.parse_args()
    if args.current and args.group != "lifecycle":
        parser.error("--current is restricted to the explicitly selected offline lifecycle group")
    if args.plan:
        if args.group != "lifecycle": parser.error("--plan requires --group lifecycle")
        source = (rust_root() / "src/api/runtime_session_reuse_tests.rs").read_text()
        for name in sorted(set(re.findall(r"fn (backend_repair_lifecycle_[a-z_]+)\(", source))):
            print("api::runtime::session_reuse_tests::" + name)
        return 0
    STATE.mkdir(parents=True, exist_ok=True)
    os.chmod(STATE, 0o700)
    ledger_path = STATE / "results.json"
    with (STATE / "runner.lock").open("a+") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print("Another backend regression run is active; no tests started.", file=sys.stderr)
            return 2
        # A corrupt ledger must stop the run, not cause successful tests to be
        # treated as new and re-executed.
        ledger = json.loads(ledger_path.read_text()) if ledger_path.exists() else {
            "schema": 1, "scope": "local_backend_fixtures_only", "cases": {},
            "live_account_validation": "blocked_no_persisted_authenticated_session",
        }
        if ledger.get("schema") != 1 or not isinstance(ledger.get("cases"), dict):
            raise ValueError("Unknown ledger schema; refusing to discard previous results")
        if args.status or args.status_summary:
            if args.status_summary:
                revision = source_revision()
                selected = {name: row for name, row in ledger["cases"].items()
                            if args.group != "lifecycle" or "::backend_repair_lifecycle_" in name}
                print(json.dumps({"scope": "offline_fixtures_only", "source_revision": revision,
                    "total": len(selected),
                    "passed_current_source": sum(row.get("status") == "passed" and row.get("source_revision") == revision for row in selected.values()),
                    "passed_historical_source": sum(row.get("status") == "passed" and row.get("source_revision") != revision for row in selected.values()),
                    "failed": sum(row.get("status") == "failed" for row in selected.values()),
                    "live_account_validation": "not_performed_by_this_command"}, indent=2))
            else:
                print(json.dumps(ledger, indent=2, ensure_ascii=False))
            return 0

        manifest = rust_root() / "Cargo.toml"
        command = ["cargo", "test", "--offline", "--locked", "--manifest-path", str(manifest),
                   "--lib", "--no-run", "--message-format=json", "--target", "aarch64-apple-darwin",
                   "--target-dir", str(TARGET)]
        print("Compiling backend regression binary (no tests executed during compilation).", flush=True)
        build = subprocess.run(command, cwd=ROOT, text=True, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, timeout=1200)
        (STATE / "build.log").write_text(build.stdout + "\n" + build.stderr)
        if build.returncode:
            print(build.stderr[-10000:], file=sys.stderr)
            for line in build.stdout.splitlines():
                try:
                    message = json.loads(line)
                    if message.get("reason") == "compiler-message" and message["message"].get("level") == "error":
                        print(message["message"].get("rendered", "Compilation error"), file=sys.stderr)
                except (ValueError, KeyError):
                    pass
            print("Build failed; no test success was recorded and no case was rerun.", file=sys.stderr)
            return build.returncode
        binaries = []
        for line in build.stdout.splitlines():
            try:
                message = json.loads(line)
            except ValueError:
                continue
            if message.get("reason") == "compiler-artifact" and message.get("executable") and message.get("profile", {}).get("test"):
                binaries.append(Path(message["executable"]))
        if len(binaries) != 1:
            raise RuntimeError("Expected exactly one backend unit-test binary")
        binary = binaries[0]
        listing = subprocess.run([str(binary), "--list", "--format", "terse"],
                                 cwd=ROOT, text=True, capture_output=True, check=True, timeout=30)
        cases = sorted(line.removesuffix(": test") for line in listing.stdout.splitlines()
                       if line.endswith(": test") and "::backend_repair_" in line)
        if args.group == "lifecycle":
            cases = [case for case in cases if "::backend_repair_lifecycle_" in case]
        if not cases:
            raise RuntimeError("No selected backend-repair tests found; nothing was verified")
        if args.case:
            unknown = set(args.case) - set(cases)
            if unknown:
                raise RuntimeError("Unknown exact backend-repair case: " + ", ".join(sorted(unknown)))
            cases = [case for case in cases if case in args.case]
        revision = source_revision()
        failed = passed = skipped = 0
        for case in cases:
            previous = ledger["cases"].get(case, {})
            if previous.get("status") == "passed" and (not args.current or previous.get("source_revision") == revision):
                skipped += 1
                print(f"SKIP already passed: {case}", flush=True)
                continue
            print(f"RUN new/failed: {case}", flush=True)
            try:
                # Fixtures must never restore or overwrite the App's real session.
                with tempfile.TemporaryDirectory(prefix="fixture-", dir=STATE) as fixture_home:
                    fixture_env = os.environ.copy()
                    fixture_env["THYOU_SESSION_DIR"] = fixture_home
                    fixture_env["HOME"] = fixture_home
                    fixture_env["TMPDIR"] = fixture_home
                    result = subprocess.run([str(binary), case, "--exact", "--nocapture", "--test-threads=1"],
                                            cwd=ROOT, env=fixture_env, text=True, capture_output=True, timeout=60)
                output = result.stdout + result.stderr
                ok = result.returncode == 0 and bool(re.search(r"test result: ok\. 1 passed; 0 failed", output))
            except subprocess.TimeoutExpired:
                output = "The local fixture exceeded its timeout. No success recorded.\n"
                ok = False
            logfile = hashlib.sha256(case.encode()).hexdigest()[:20] + ".log"
            (STATE / logfile).write_text(output)
            attempt = {"at": utc_now(), "status": "passed" if ok else "failed", "source_revision": revision}
            ledger["cases"][case] = {
                **attempt, "attempts": int(previous.get("attempts", 0)) + 1,
                "log": logfile, "history": (previous.get("history", []) + [attempt])[-20:],
            }
            ledger["updated_at"] = utc_now()
            atomic_json(ledger_path, ledger)
            if ok:
                passed += 1
                print(f"PASS {case}", flush=True)
            else:
                failed += 1
                print(output[-6000:], flush=True)
                print(f"FAIL {case}", flush=True)
        print(f"Result: newly passed={passed}, failed={failed}, skipped already-passed={skipped}", flush=True)
        if args.group == "lifecycle":
            historical = sum(ledger["cases"].get(case, {}).get("status") == "passed" and ledger["cases"][case].get("source_revision") != revision for case in cases)
            print(f"Evidence: current-source passed={len(cases)-historical-failed}, historical-source passed={historical}; no live campus validation", flush=True)
        return int(failed > 0)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"Backend regression runner stopped safely: {error}", file=sys.stderr)
        raise SystemExit(2)
