#!/usr/bin/env python3
"""THUdo unified developer log viewer CLI (zero external dependencies).

Supports auto-discovering local desktop log files (/tmp/thudo-dev.log,
macOS Application Support, Linux ~/.local/share), tailing Android adb logcat,
or reading any canonical .log or Rust .jsonl file with live rotation-aware
following and rich filtering.
"""

from __future__ import annotations

import argparse
from collections import deque
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from typing import Dict, Iterable, List, Optional, Tuple

LEVEL_ORDER: Dict[str, int] = {
    "trace": 0,
    "debug": 1,
    "info": 2,
    "warn": 3,
    "warning": 3,
    "error": 4,
    "fatal": 4,
}

CANONICAL_RE = re.compile(
    r"^(?P<ts>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z)\s+"
    r"\[(?P<level>[A-Z]+)\s*\]\s+"
    r"\[(?P<source>[a-zA-Z]+)\s*\]\s+"
    r"\[(?P<tag>[^\]]+)\]\s+"
    r"(?P<rest>.*)$"
)

DIAG_RE = re.compile(r"\bdiag=([^\s]+)")

ANSI_RESET = "\033[0m"
ANSI_DIM = "\033[2m"
ANSI_BOLD = "\033[1m"
ANSI_CYAN = "\033[36m"
ANSI_MAGENTA = "\033[35m"
ANSI_YELLOW = "\033[33m"
ANSI_RED = "\033[31m"
ANSI_GREEN = "\033[32m"
ANSI_BLUE = "\033[34m"
ANSI_GRAY = "\033[90m"


class ParsedRecord:
    __slots__ = ("raw", "ts", "level", "source", "tag", "message", "diag")

    def __init__(
        self,
        raw: str,
        ts: Optional[str] = None,
        level: Optional[str] = None,
        source: Optional[str] = None,
        tag: Optional[str] = None,
        message: str = "",
        diag: Optional[str] = None,
    ) -> None:
        self.raw = raw
        self.ts = ts
        self.level = level
        self.source = source
        self.tag = tag
        self.message = message
        self.diag = diag


def parse_line(line: str) -> ParsedRecord:
    stripped = line.rstrip("\r\n")
    if stripped.startswith("{") and stripped.endswith("}"):
        try:
            obj = json.loads(stripped)
            if isinstance(obj, dict):
                ts = str(obj.get("timestamp") or obj.get("ts") or "")
                level = str(obj.get("level") or "info").lower()
                if level == "warning":
                    level = "warn"
                source = str(obj.get("source") or "rust").lower()
                tag = str(obj.get("tag") or obj.get("target") or obj.get("module") or "rust")
                msg = str(obj.get("message") or obj.get("msg") or "")
                diag = obj.get("diagnostic_id") or obj.get("diag")
                fields = obj.get("fields")
                if isinstance(fields, dict) and fields:
                    kv = " ".join(f"{k}={v}" for k, v in fields.items())
                    msg = f"{msg} {kv}".strip()
                return ParsedRecord(
                    raw=stripped,
                    ts=ts or None,
                    level=level,
                    source=source,
                    tag=tag,
                    message=msg,
                    diag=str(diag) if diag else None,
                )
        except json.JSONDecodeError:
            pass

    match = CANONICAL_RE.match(stripped)
    if match:
        level = match.group("level").strip().lower()
        if level == "warning":
            level = "warn"
        source = match.group("source").strip().lower()
        tag = match.group("tag").strip()
        rest = match.group("rest")
        diag_match = DIAG_RE.search(rest)
        diag = diag_match.group(1) if diag_match else None
        return ParsedRecord(
            raw=stripped,
            ts=match.group("ts"),
            level=level,
            source=source,
            tag=tag,
            message=rest,
            diag=diag,
        )

    # Embedded canonical line (e.g. inside adb logcat flutter: I/flutter (123): ...)
    embedded_idx = stripped.find("20")
    if embedded_idx > 0:
        sub = CANONICAL_RE.match(stripped[embedded_idx:])
        if sub:
            level = sub.group("level").strip().lower()
            source = sub.group("source").strip().lower()
            tag = sub.group("tag").strip()
            rest = sub.group("rest")
            diag_match = DIAG_RE.search(rest)
            diag = diag_match.group(1) if diag_match else None
            return ParsedRecord(
                raw=stripped,
                ts=sub.group("ts"),
                level=level,
                source=source,
                tag=tag,
                message=rest,
                diag=diag,
            )

    diag_match = DIAG_RE.search(stripped)
    return ParsedRecord(
        raw=stripped,
        message=stripped,
        diag=diag_match.group(1) if diag_match else None,
    )


def matches_filters(
    rec: ParsedRecord,
    min_level: Optional[int],
    source: Optional[str],
    module: Optional[str],
    grep_re: Optional[re.Pattern[str]],
    diag: Optional[str],
) -> bool:
    if min_level is not None:
        rec_level = LEVEL_ORDER.get((rec.level or "").lower(), -1)
        if rec_level < min_level:
            return False
    if source is not None:
        if (rec.source or "").lower() != source:
            return False
    if module is not None:
        tag = (rec.tag or "").lower()
        if module not in tag:
            return False
    if diag is not None:
        if not rec.diag or diag.lower() not in rec.diag.lower():
            return False
    if grep_re is not None:
        haystack = f"{rec.tag or ''} {rec.message} {rec.raw}"
        if not grep_re.search(haystack):
            return False
    return True


def format_record(rec: ParsedRecord, use_color: bool) -> str:
    if rec.ts is None or rec.level is None or rec.source is None or rec.tag is None:
        return rec.raw

    lvl_upper = rec.level.upper().ljust(5)
    src_padded = rec.source.ljust(7)
    diag_suffix = ""
    msg = rec.message
    if rec.diag and f"diag={rec.diag}" not in msg:
        diag_suffix = f" diag={rec.diag}"

    if not use_color:
        return f"{rec.ts} [{lvl_upper}] [{src_padded}] [{rec.tag}] {msg}{diag_suffix}"

    level_color = {
        "trace": ANSI_GRAY,
        "debug": ANSI_BLUE,
        "info": ANSI_GREEN,
        "warn": ANSI_YELLOW,
        "error": ANSI_RED + ANSI_BOLD,
    }.get(rec.level, "")
    source_color = ANSI_MAGENTA if rec.source == "rust" else ANSI_CYAN

    colored_msg = DIAG_RE.sub(
        lambda m: f"{ANSI_YELLOW}diag={m.group(1)}{ANSI_RESET}",
        msg,
    )
    if diag_suffix:
        diag_suffix = f" {ANSI_YELLOW}diag={rec.diag}{ANSI_RESET}"

    return (
        f"{ANSI_DIM}{rec.ts}{ANSI_RESET} "
        f"{level_color}[{lvl_upper}]{ANSI_RESET} "
        f"{source_color}[{src_padded}]{ANSI_RESET} "
        f"{ANSI_BOLD}[{rec.tag}]{ANSI_RESET} "
        f"{colored_msg}{diag_suffix}"
    )


def discover_desktop_log_candidates() -> List[Path]:
    home = Path.home()
    candidates: List[Path] = [Path("/tmp/thudo-dev.log")]

    # macOS (unsandboxed + legacy sandboxed container)
    candidates.extend([
        home
        / "Library/Application Support/io.github.canxin121.thudo/local/app/logs/thudo.current.log",
        home
        / "Library/Containers/io.github.canxin121.thudo/Data/Library/Application Support/io.github.canxin121.thudo/local/app/logs/thudo.current.log",
    ])

    # Linux XDG_DATA_HOME / ~/.local/share
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    if xdg:
        xdg_path = Path(xdg)
        candidates.extend([
            xdg_path / "io.github.canxin121.thudo/local/app/logs/thudo.current.log",
            xdg_path / "thudo/local/app/logs/thudo.current.log",
        ])
    candidates.extend([
        home / ".local/share/io.github.canxin121.thudo/local/app/logs/thudo.current.log",
        home / ".local/share/thudo/local/app/logs/thudo.current.log",
    ])

    # Windows
    for env_key in ("APPDATA", "LOCALAPPDATA"):
        val = os.environ.get(env_key, "").strip()
        if val:
            candidates.append(
                Path(val) / "io.github.canxin121.thudo/local/app/logs/thudo.current.log"
            )
            candidates.append(
                Path(val) / "THUdo/local/app/logs/thudo.current.log"
            )

    return candidates


def find_desktop_log_file() -> Optional[Path]:
    existing: List[Tuple[float, Path]] = []
    seen: set[str] = set()
    for candidate in discover_desktop_log_candidates():
        try:
            if candidate.exists() and candidate.is_file():
                resolved = str(candidate.resolve())
                if resolved in seen:
                    continue
                seen.add(resolved)
                existing.append((candidate.stat().st_mtime, candidate))
        except OSError:
            continue
    if not existing:
        return None
    # Prefer /tmp/thudo-dev.log if present and valid, else most recently modified.
    dev_link = Path("/tmp/thudo-dev.log")
    if dev_link.exists():
        return dev_link
    existing.sort(key=lambda item: item[0], reverse=True)
    return existing[0][1]


def has_adb_device() -> bool:
    if shutil.which("adb") is None:
        return False
    try:
        proc = subprocess.run(
            ["adb", "devices"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        lines = [
            line.strip()
            for line in proc.stdout.splitlines()[1:]
            if line.strip() and "\tdevice" in line
        ]
        return len(lines) > 0
    except (subprocess.TimeoutExpired, OSError):
        return False


def format_desktop_candidates_hint() -> str:
    lines = ["Checked desktop log candidates:"]
    for candidate in discover_desktop_log_candidates():
        lines.append(f"  - {candidate}")
    lines.append("Start the THUdo app first or pass an explicit file path.")
    return "\n".join(lines)


def stream_file(
    path: Path,
    tail: int,
    follow: bool,
    min_level: Optional[int],
    source: Optional[str],
    module: Optional[str],
    grep_re: Optional[re.Pattern[str]],
    diag: Optional[str],
    use_color: bool,
) -> int:
    if not path.exists():
        print(f"Error: log file not found: {path}", file=sys.stderr)
        return 1

    def emit_line(raw: str) -> None:
        rec = parse_line(raw)
        if matches_filters(rec, min_level, source, module, grep_re, diag):
            print(format_record(rec, use_color), flush=True)

    with path.open("r", encoding="utf-8", errors="replace") as fh:
        if tail > 0:
            ring: deque[str] = deque(maxlen=tail)
            for line in fh:
                ring.append(line)
            for line in ring:
                emit_line(line)
        else:
            for line in fh:
                emit_line(line)

        if not follow:
            return 0

        try:
            current_inode = os.fstat(fh.fileno()).st_ino
        except OSError:
            current_inode = -1

        while True:
            line = fh.readline()
            if line:
                emit_line(line)
                continue

            time.sleep(0.2)
            try:
                st = path.stat()
                if current_inode != -1 and st.st_ino != current_inode:
                    fh.close()
                    fh = path.open("r", encoding="utf-8", errors="replace")
                    current_inode = os.fstat(fh.fileno()).st_ino
                elif st.st_size < fh.tell():
                    fh.seek(0)
            except OSError:
                # File may be mid-rotation; retry on next poll tick.
                continue


def stream_android(
    tail: int,
    follow: bool,
    min_level: Optional[int],
    source: Optional[str],
    module: Optional[str],
    grep_re: Optional[re.Pattern[str]],
    diag: Optional[str],
    use_color: bool,
) -> int:
    if shutil.which("adb") is None:
        print("Error: 'adb' not found on PATH.", file=sys.stderr)
        return 1

    pid: Optional[str] = None
    try:
        pid_proc = subprocess.run(
            ["adb", "shell", "pidof", "-s", "io.github.canxin121.thudo"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        candidate = pid_proc.stdout.strip()
        if candidate.isdigit():
            pid = candidate
    except (subprocess.TimeoutExpired, OSError):
        pid = None

    cmd = ["adb", "logcat", "-v", "time"]
    if tail > 0:
        cmd.extend(["-T", str(tail)])
    if not follow:
        cmd.append("-d")
    if pid:
        cmd.extend(["--pid", pid])

    proc = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    assert proc.stdout is not None
    try:
        for line in proc.stdout:
            if not pid:
                if (
                    "io.github.canxin121.thudo" not in line
                    and "THUdo" not in line
                    and "flutter" not in line.lower()
                ):
                    continue
            rec = parse_line(line)
            if matches_filters(rec, min_level, source, module, grep_re, diag):
                print(format_record(rec, use_color), flush=True)
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            proc.kill()
    return 0


def build_parser() -> argparse.ArgumentParser:
    epilog = """Examples:
  # Auto-discover and follow the active THUdo desktop dev log
  python3 tools/thudo_logs.py -f

  # Show last 100 WARN/ERROR logs from Rust only
  python3 tools/thudo_logs.py -n 100 -l warn -s rust

  # Filter by module tag and diagnostic ID
  python3 tools/thudo_logs.py -m webview --diag abc12345

  # Inspect an exported .log or Rust .jsonl file with regex grep
  python3 tools/thudo_logs.py --target file ~/Downloads/thudo-logs.log -g "timeout|503"

  # Tail Android adb logcat for THUdo
  python3 tools/thudo_logs.py --target android -f
"""
    parser = argparse.ArgumentParser(
        prog="thudo_logs.py",
        description="Inspect and follow unified THUdo (Flutter + Rust) diagnostic logs.",
        epilog=epilog,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "file",
        nargs="?",
        help="Optional path to a .log or .jsonl file (implies --target file if given).",
    )
    parser.add_argument(
        "--target",
        choices=("auto", "desktop", "android", "file"),
        default="auto",
        help="Log source target (default: auto).",
    )
    parser.add_argument(
        "-f",
        "--follow",
        action="store_true",
        help="Follow live log output (with file rotation awareness).",
    )
    parser.add_argument(
        "-n",
        "--tail",
        type=int,
        default=200,
        help="Number of trailing lines to display (0 for all; default: 200).",
    )
    parser.add_argument(
        "-l",
        "--level",
        choices=("trace", "debug", "info", "warn", "error"),
        help="Minimum log severity level.",
    )
    parser.add_argument(
        "-s",
        "--source",
        choices=("flutter", "rust"),
        help="Filter by log source runtime.",
    )
    parser.add_argument(
        "-m",
        "--module",
        help="Filter by module/tag substring (case-insensitive).",
    )
    parser.add_argument(
        "-g",
        "--grep",
        help="Filter lines matching a Python regular expression (case-insensitive).",
    )
    parser.add_argument(
        "--diag",
        help="Filter by diagnosticId substring.",
    )
    parser.add_argument(
        "--no-color",
        action="store_true",
        help="Disable ANSI color output.",
    )
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    use_color = (not args.no_color) and sys.stdout.isatty() and ("NO_COLOR" not in os.environ)
    min_level = LEVEL_ORDER[args.level] if args.level else None
    source = args.source.lower() if args.source else None
    module = args.module.lower() if args.module else None
    grep_re: Optional[re.Pattern[str]] = None
    if args.grep:
        try:
            grep_re = re.compile(args.grep, re.IGNORECASE)
        except re.error as exc:
            print(f"Error: invalid --grep regex: {exc}", file=sys.stderr)
            return 2

    target = args.target
    if args.file and target == "auto":
        target = "file"

    try:
        if target == "file":
            if not args.file:
                print("Error: --target file requires a file path.", file=sys.stderr)
                return 2
            return stream_file(
                Path(args.file).expanduser(),
                tail=args.tail,
                follow=args.follow,
                min_level=min_level,
                source=source,
                module=module,
                grep_re=grep_re,
                diag=args.diag,
                use_color=use_color,
            )

        if target == "desktop":
            path = find_desktop_log_file()
            if path is None:
                print(
                    "Error: no desktop THUdo log file found.\n"
                    f"{format_desktop_candidates_hint()}",
                    file=sys.stderr,
                )
                return 1
            print(f"# Reading desktop log: {path}", file=sys.stderr)
            return stream_file(
                path,
                tail=args.tail,
                follow=args.follow,
                min_level=min_level,
                source=source,
                module=module,
                grep_re=grep_re,
                diag=args.diag,
                use_color=use_color,
            )

        if target == "android":
            return stream_android(
                tail=args.tail,
                follow=args.follow,
                min_level=min_level,
                source=source,
                module=module,
                grep_re=grep_re,
                diag=args.diag,
                use_color=use_color,
            )

        # target == "auto"
        desktop_path = find_desktop_log_file()
        if desktop_path is not None:
            print(f"# Auto-detected desktop log: {desktop_path}", file=sys.stderr)
            return stream_file(
                desktop_path,
                tail=args.tail,
                follow=args.follow,
                min_level=min_level,
                source=source,
                module=module,
                grep_re=grep_re,
                diag=args.diag,
                use_color=use_color,
            )
        if has_adb_device():
            print("# Auto-detected Android device via adb logcat", file=sys.stderr)
            return stream_android(
                tail=args.tail,
                follow=args.follow,
                min_level=min_level,
                source=source,
                module=module,
                grep_re=grep_re,
                diag=args.diag,
                use_color=use_color,
            )
        print(
            "Error: no active THUdo desktop log file or connected Android device found.\n"
            f"{format_desktop_candidates_hint()}",
            file=sys.stderr,
        )
        return 1
    except KeyboardInterrupt:
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
