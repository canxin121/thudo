"""Resolve the exact public TsinghuaKit source selected by pubspec.lock."""

from __future__ import annotations

import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
REMOTE = "https://github.com/canxin121/TsinghuaKit.git"
CHECKOUT = ROOT / ".local/tsinghua-kit-source"


def _locked_revision() -> str:
    lock_path = ROOT / "pubspec.lock"
    text = lock_path.read_text()
    lines = text.splitlines()
    in_package = False
    is_git = False
    resolved_revision: str | None = None
    for line in lines:
        if line == "  tsinghua_kit:":
            in_package = True
            continue
        if in_package and line.startswith("  ") and not line.startswith("    "):
            break
        if not in_package:
            continue
        if line.strip() == "source: git":
            is_git = True
        match = re.fullmatch(r"\s*resolved-ref:\s*['\"]?([0-9a-f]{40})['\"]?", line)
        if match:
            resolved_revision = match.group(1)
    if resolved_revision and is_git:
        return resolved_revision
    if resolved_revision and not is_git:
        raise RuntimeError("pubspec.lock does not select TsinghuaKit from Git")
    raise RuntimeError("pubspec.lock is missing the pinned TsinghuaKit Git revision; run flutter pub get")


def repository_root() -> Path:
    revision = _locked_revision()
    local = ROOT / ".local"
    if local.is_symlink():
        raise RuntimeError("Unsafe local source cache")
    local.mkdir(mode=0o700, exist_ok=True)
    os.chmod(local, 0o700)

    if CHECKOUT.is_symlink():
        raise RuntimeError("Unsafe TsinghuaKit source checkout")
    if not CHECKOUT.exists():
        subprocess.run(
            ["git", "clone", "--no-checkout", REMOTE, str(CHECKOUT)],
            cwd=ROOT,
            check=True,
        )
    if not (CHECKOUT / ".git").exists():
        raise RuntimeError("TsinghuaKit source cache is not a Git checkout")
    remote = subprocess.run(
        ["git", "-C", str(CHECKOUT), "remote", "get-url", "origin"],
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if remote.returncode or remote.stdout.strip().rstrip("/") not in {
        REMOTE,
        "https://github.com/canxin121/TsinghuaKit",
    }:
        raise RuntimeError("TsinghuaKit source checkout has an unexpected origin")

    dirty = subprocess.run(
        ["git", "-C", str(CHECKOUT), "status", "--porcelain"],
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=True,
    ).stdout
    if dirty:
        raise RuntimeError("TsinghuaKit source checkout has local changes; preserving it")

    current = subprocess.run(
        ["git", "-C", str(CHECKOUT), "rev-parse", "HEAD"],
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if current.returncode or current.stdout.strip() != revision:
        subprocess.run(
            ["git", "-C", str(CHECKOUT), "fetch", "--depth=1", "origin", revision],
            cwd=ROOT,
            check=True,
        )
        subprocess.run(
            ["git", "-C", str(CHECKOUT), "checkout", "--detach", revision],
            cwd=ROOT,
            check=True,
        )

    if not (CHECKOUT / "rust/Cargo.toml").is_file():
        raise RuntimeError("Pinned TsinghuaKit source is missing its Rust crate")
    return CHECKOUT


def rust_root() -> Path:
    return repository_root() / "rust"


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--print-root"], ["--print-rust-root"]):
        raise SystemExit("usage: python3 tools/tsinghua_kit_source.py [--print-root|--print-rust-root]")
    path = rust_root() if sys.argv[1:] == ["--print-rust-root"] else repository_root()
    print(path)
