# SPDX-License-Identifier: GPL-3.0-only
"""Keep both managers, launcher and download metadata on one release line."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class StableRelease(unittest.TestCase):
    def test_release_identity(self):
        def read(name):
            return (ROOT / name).read_text(encoding='utf-8-sig')
        version, = re.findall(r"^VERSION = '([^']+)'$", read('tools/package.py'), re.M)
        self.assertEqual(version, '2.0.0')
        for path in ('windows/Interface.ps1', 'ubuntu/rustctl.py'):
            self.assertIn(f"Rust Server Installer | {version}'", read(path))
        self.assertIn(f'Rust Server Installer {version}\n', read('Start-Installer.bat'))
        windows, = re.findall(r'^\$ManagementRevision = (\d+)$', read('windows/Common.ps1'), re.M)
        ubuntu, = re.findall(r'^MANAGER_REVISION = (\d+)$', read('ubuntu/rustctl.py'), re.M)
        self.assertEqual(windows, ubuntu)
        self.assertGreater(int(windows), 12, 'An RC3 install must be able to advance to stable')

    def test_player_limits_disclosed(self):
        for path in ('README.md', 'RELEASE_NOTES.md', 'windows/README.md', 'ubuntu/README.md',
                     'Rust_Server_Administrator_Handbook.html'):
            text = (ROOT / path).read_text()
            for phrase in ('not verified licensed gameplay', 'player connectivity', 'player-visible behavior',
                           'first-time player walkthrough'):
                self.assertIn(phrase, text, path)
