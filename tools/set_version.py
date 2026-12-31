#!/usr/bin/env python3
"""Unified version synchronization & release helper for THUdo.

Keeps all version declarations in sync across:
  - pubspec.yaml                  (version: <ver>+<build>)
  - lib/core/app_version.dart     (kDefaultAppVersion = '<ver>')
  - packaging/windows/thudo.iss   (#define MyAppVersion "<ver>")

Examples:
  python3 tools/set_version.py --check
  python3 tools/set_version.py 0.1.0-alpha.4
  python3 tools/set_version.py 0.1.0-alpha.4 --build 4
  python3 tools/set_version.py 0.1.0 --commit --tag
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PUBSPEC_PATH = ROOT / "pubspec.yaml"
APP_VERSION_PATH = ROOT / "lib/core/app_version.dart"
INNO_PATH = ROOT / "packaging/windows/thudo.iss"

SEMVER_RE = re.compile(
    r"^(?P<core>\d+\.\d+\.\d+)(?:-(?P<pre>[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$"
)
PUBSPEC_VER_RE = re.compile(r"^(version:\s*)([^\s+]+)(?:\+(\d+))?(\s*)$", re.M)
DART_VER_RE = re.compile(r"(const String kDefaultAppVersion = ')([^']+)(';)")
INNO_VER_RE = re.compile(r'(#define MyAppVersion ")([^"]+)(")')


def read_versions() -> dict[str, tuple[str, int | None]]:
    pubspec_text = PUBSPEC_PATH.read_text(encoding="utf-8")
    m_pub = PUBSPEC_VER_RE.search(pubspec_text)
    if not m_pub:
        raise RuntimeError(f"Could not find version line in {PUBSPEC_PATH}")
    pub_ver = m_pub.group(2)
    pub_build = int(m_pub.group(3)) if m_pub.group(3) else None

    dart_text = APP_VERSION_PATH.read_text(encoding="utf-8")
    m_dart = DART_VER_RE.search(dart_text)
    if not m_dart:
        raise RuntimeError(f"Could not find kDefaultAppVersion in {APP_VERSION_PATH}")

    inno_text = INNO_PATH.read_text(encoding="utf-8")
    m_inno = INNO_VER_RE.search(inno_text)
    if not m_inno:
        raise RuntimeError(f"Could not find MyAppVersion in {INNO_PATH}")

    return {
        "pubspec.yaml": (pub_ver, pub_build),
        "lib/core/app_version.dart": (m_dart.group(2), None),
        "packaging/windows/thudo.iss": (m_inno.group(2), None),
    }


def check_versions(expected: str | None = None) -> int:
    versions = read_versions()
    unique = {v for v, _ in versions.values()}
    ok = len(unique) == 1
    if expected is not None:
        normalized = expected.lstrip("vV").strip()
        ok = ok and (normalized in unique)

    for rel, (ver, build) in versions.items():
        suffix = f"+{build}" if build is not None else ""
        print(f"  {rel:30s} -> {ver}{suffix}")

    if not ok:
        if expected is not None:
            print(
                f"ERROR: Versions are out of sync or do not match expected '{expected}'.",
                file=sys.stderr,
            )
        else:
            print(
                "ERROR: Version mismatch across files! Run: python3 tools/set_version.py <version>",
                file=sys.stderr,
            )
        return 1
    print(f"OK: All version files are synchronized at {next(iter(unique))}.")
    return 0


def set_versions(new_version: str, build_number: int | None, dry_run: bool) -> tuple[str, int]:
    normalized = new_version.lstrip("vV").strip()
    if not SEMVER_RE.match(normalized):
        raise SystemExit(
            f"ERROR: Invalid SemVer '{new_version}'. Expected e.g. 0.1.0 or 0.1.0-alpha.4"
        )

    current = read_versions()
    _, current_build = current["pubspec.yaml"]
    resolved_build = build_number if build_number is not None else ((current_build or 0) + 1)

    pubspec_text = PUBSPEC_PATH.read_text(encoding="utf-8")
    new_pubspec, n1 = PUBSPEC_VER_RE.subn(
        rf"\g<1>{normalized}+{resolved_build}\g<4>", pubspec_text, count=1
    )
    assert n1 == 1

    dart_text = APP_VERSION_PATH.read_text(encoding="utf-8")
    new_dart, n2 = DART_VER_RE.subn(rf"\g<1>{normalized}\g<3>", dart_text, count=1)
    assert n2 == 1

    inno_text = INNO_PATH.read_text(encoding="utf-8")
    new_inno, n3 = INNO_VER_RE.subn(rf"\g<1>{normalized}\g<3>", inno_text, count=1)
    assert n3 == 1

    if dry_run:
        print(f"[dry-run] Would set version to {normalized}+{resolved_build} in:")
        print("  - pubspec.yaml")
        print("  - lib/core/app_version.dart")
        print("  - packaging/windows/thudo.iss")
        return normalized, resolved_build

    PUBSPEC_PATH.write_text(new_pubspec, encoding="utf-8")
    APP_VERSION_PATH.write_text(new_dart, encoding="utf-8")
    INNO_PATH.write_text(new_inno, encoding="utf-8")
    print(f"Updated all version files to {normalized}+{resolved_build}.")
    return normalized, resolved_build


def main() -> int:
    parser = argparse.ArgumentParser(description="Synchronize THUdo version across all files.")
    parser.add_argument("version", nargs="?", help="New SemVer version (e.g. 0.1.0-alpha.4 or 0.1.0)")
    parser.add_argument("--build", type=int, default=None, help="Explicit integer build number (defaults to current + 1)")
    parser.add_argument("--check", action="store_true", help="Verify all version files are in sync")
    parser.add_argument("--expect", default=None, help="With --check, also require this exact version")
    parser.add_argument("--dry-run", action="store_true", help="Show changes without writing files")
    parser.add_argument("--commit", action="store_true", help="Commit updated version files")
    parser.add_argument("--tag", action="store_true", help="Create annotated git tag v<version> (implies --commit)")
    args = parser.parse_args()

    if args.check:
        return check_versions(expected=args.expect)

    if not args.version:
        parser.error("Provide a version (e.g. 0.1.0-alpha.4) or pass --check.")

    ver, _ = set_versions(args.version, args.build, args.dry_run)
    if args.dry_run:
        return 0

    if args.commit or args.tag:
        subprocess.run(
            ["git", "add", "pubspec.yaml", "lib/core/app_version.dart", "packaging/windows/thudo.iss"],
            cwd=ROOT,
            check=True,
        )
        subprocess.run(
            ["git", "commit", "-m", f"chore(release): bump version to v{ver}"],
            cwd=ROOT,
            check=True,
        )
    if args.tag:
        tag = f"v{ver}"
        subprocess.run(
            ["git", "tag", "-a", tag, "-m", f"THUdo {tag}"],
            cwd=ROOT,
            check=True,
        )
        print(f"Created tag {tag}. Push with: git push origin main {tag}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
