"""Locate the sibling TsinghuaKit checkout next to the THYou project root."""

from __future__ import annotations

from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
REMOTE = "https://github.com/canxin121/TsinghuaKit.git"
# The SDK is an independent repository checked out as a sibling of THYou, so
# THYou itself stays free of a nested working tree.
CHECKOUT = ROOT.parent / "TsinghuaKit"

def repository_root() -> Path:
    if CHECKOUT.is_symlink():
        raise RuntimeError("TsinghuaKit checkout must not be a symlink")
    if not CHECKOUT.exists():
        raise RuntimeError(
            "Clone the public TsinghuaKit repository next to THYou: "
            f"git clone {REMOTE} {CHECKOUT}"
        )

    top_level = subprocess.run(
        ["git", "-C", str(CHECKOUT), "rev-parse", "--show-toplevel"],
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if top_level.returncode or Path(top_level.stdout.strip()).resolve() != CHECKOUT.resolve():
        raise RuntimeError(f"{CHECKOUT} is not an independent Git checkout")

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
        "git@github.com:canxin121/TsinghuaKit.git",
    }:
        raise RuntimeError("TsinghuaKit source checkout has an unexpected origin")

    if not (CHECKOUT / "rust/Cargo.toml").is_file():
        raise RuntimeError("TsinghuaKit checkout is missing its Rust workspace")
    return CHECKOUT


def rust_root() -> Path:
    return repository_root() / "rust"


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--print-root"], ["--print-rust-root"]):
        raise SystemExit("usage: python3 tools/tsinghua_kit_source.py [--print-root|--print-rust-root]")
    path = rust_root() if sys.argv[1:] == ["--print-rust-root"] else repository_root()
    print(path)
