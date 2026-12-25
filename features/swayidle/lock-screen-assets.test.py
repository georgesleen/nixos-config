"""hyprlock runs reload_cmd on its event loop, so the command must not wait."""

import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

spec = importlib.util.spec_from_file_location("lock_screen_assets", sys.argv[1])
assets = importlib.util.module_from_spec(spec)
spec.loader.exec_module(assets)


class ReloadCommand(unittest.TestCase):
    def test_returns_the_path_before_the_render_ends(self):
        with tempfile.TemporaryDirectory() as directory:
            image = Path(directory) / "bar 0.png"
            flock = Path(directory) / "flock"
            flock.write_text('#!/bin/sh\nshift 2\nexec "$@"\n')
            flock.chmod(0o755)
            render = ["sh", "-c", 'sleep 2; echo done > "$1"', "render", str(image)]
            started = time.monotonic()
            result = subprocess.run(
                ["sh", "-c", assets.reload_command(str(flock), render, image)],
                capture_output=True,
                text=True,
            )
            self.assertLess(time.monotonic() - started, 1)
            self.assertEqual(result.stdout, f"{image}\n")
            self.assertFalse(image.exists())
            deadline = time.monotonic() + 10
            while not image.exists() and time.monotonic() < deadline:
                time.sleep(0.1)
            self.assertTrue(image.exists())


unittest.main(argv=[sys.argv[0]])
