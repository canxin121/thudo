#!/usr/bin/env python3
"""Offline unit tests for tools/thudo_logs.py."""

from __future__ import annotations

import io
import subprocess
import sys
import unittest
from contextlib import redirect_stderr
from pathlib import Path
from unittest import mock

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import thudo_logs  # noqa: E402


class ThudoLogsTest(unittest.TestCase):
    def test_has_adb_device_returns_false_on_timeout(self) -> None:
        with (
            mock.patch.object(thudo_logs.shutil, "which", return_value="/usr/bin/adb"),
            mock.patch.object(
                thudo_logs.subprocess,
                "run",
                side_effect=subprocess.TimeoutExpired(cmd=["adb", "devices"], timeout=3),
            ),
        ):
            self.assertFalse(thudo_logs.has_adb_device())

    def test_has_adb_device_returns_false_on_os_error(self) -> None:
        with (
            mock.patch.object(thudo_logs.shutil, "which", return_value="/usr/bin/adb"),
            mock.patch.object(
                thudo_logs.subprocess,
                "run",
                side_effect=OSError("adb exec failed"),
            ),
        ):
            self.assertFalse(thudo_logs.has_adb_device())

    def test_auto_target_no_desktop_log_and_adb_timeout_prints_candidates_without_traceback(
        self,
    ) -> None:
        stderr = io.StringIO()
        with (
            mock.patch.object(thudo_logs, "find_desktop_log_file", return_value=None),
            mock.patch.object(thudo_logs.shutil, "which", return_value="/usr/bin/adb"),
            mock.patch.object(
                thudo_logs.subprocess,
                "run",
                side_effect=subprocess.TimeoutExpired(cmd=["adb", "devices"], timeout=3),
            ),
            redirect_stderr(stderr),
        ):
            exit_code = thudo_logs.main(["--target", "auto"])

        output = stderr.getvalue()
        self.assertEqual(exit_code, 1)
        self.assertIn("Checked desktop log candidates:", output)
        self.assertIn("thudo.current.log", output)
        self.assertNotIn("Traceback", output)


if __name__ == "__main__":
    unittest.main()
