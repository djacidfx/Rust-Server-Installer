# SPDX-License-Identifier: GPL-3.0-only
"""Keep both managers, launcher and download metadata on one release line."""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class StableRelease(unittest.TestCase):
    def test_release_identity(self):
        def read(name):
            return (ROOT / name).read_text(encoding='utf-8-sig')
        version, = re.findall(r"^VERSION = '([^']+)'$", read('tools/package.py'), re.M)
        self.assertRegex(version, r'\A\d+\.\d+\.\d+(-(alpha|beta|rc)\.\d+)?\Z')
        for path in ('windows/Interface.ps1', 'ubuntu/rustctl.py'):
            self.assertIn(f"Rust Server Installer | {version}'", read(path))
        self.assertIn(f'Rust Server Installer {version}\n', read('Start-Installer.bat'))
        windows, = re.findall(r'^\$ManagementRevision = (\d+)$', read('windows/Common.ps1'), re.M)
        ubuntu, = re.findall(r'^MANAGER_REVISION = (\d+)$', read('ubuntu/rustctl.py'), re.M)
        self.assertEqual(windows, ubuntu)
        self.assertGreater(int(windows), 12, 'A pre-release test install must be able to advance to stable')

    def test_player_limits_disclosed(self):
        for path in ('README.md', 'RELEASE_NOTES.md', 'windows/README.md', 'ubuntu/README.md',
                     'Rust_Server_Administrator_Handbook.html'):
            text = (ROOT / path).read_text()
            for phrase in ('not verified licensed gameplay', 'player connectivity', 'player-visible behavior',
                           'first-time player walkthrough'):
                self.assertIn(phrase, text, path)


class ShippedTrust(unittest.TestCase):
    """The public verification keys that both managers ship."""
    PATHS = ('ubuntu/update-trust.json', 'windows/update-trust.json')

    def test_files_are_identical(self):
        self.pin(*((ROOT / name).read_bytes() for name in self.PATHS))

    @staticmethod
    def pin(first, second):
        """The pin: the two trust files must match to the byte."""
        if first != second:
            raise AssertionError('ubuntu/update-trust.json and windows/update-trust.json differ')

    def test_two_byte_different_files_are_refused(self):
        first = (ROOT / self.PATHS[0]).read_bytes()
        for other in (first[:-1] + b' ' + first[-1:], first.replace(b'\n', b'\r\n'), first + b'\n'):
            with self.subTest(other[-60:]):
                self.assertNotEqual(first, other)
                with self.assertRaisesRegex(AssertionError, 'differ'):
                    self.pin(first, other)
        self.pin(first, first)

    def test_two_sources_in_order(self):
        for name in self.PATHS:
            with self.subTest(name):
                data = json.loads((ROOT / name).read_text(encoding='utf-8'))
                self.assertEqual(data['sources'], [
                    'https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json',
                    'https://wildcatstudio.us/rust-server-installer/update/v1/update-index.json'])

    def test_keys_are_public_and_expected(self):
        for name in self.PATHS:
            with self.subTest(name):
                data = json.loads((ROOT / name).read_text(encoding='utf-8'))
                self.assertEqual(sorted(data), ['format', 'keys', 'sources'])
                self.assertEqual([key['id'] for key in data['keys']], ['wildcat-1', 'wildcat-2'])
                for key in data['keys']:
                    self.assertEqual(sorted(key), ['e', 'id', 'n'])
                    self.assertEqual(key['e'], 65537)
                    self.assertRegex(key['n'], r'\A[0-9a-f]+\Z')
                    self.assertEqual(int(key['n'], 16).bit_length(), 3072)
                self.assertEqual(len({key['n'] for key in data['keys']}), 2)

    def test_no_private_material_and_no_test_key(self):
        test_key = json.loads((ROOT / 'tests/fixtures/update-test-key.json').read_text())
        for name in self.PATHS:
            with self.subTest(name):
                text = (ROOT / name).read_text(encoding='utf-8')
                for marker in ('PRIVATE KEY', 'BEGIN ', '"d"', '"p"', '"q"', '"dp"', '"dq"', '"qi"'):
                    self.assertNotIn(marker, text)
                self.assertNotIn(test_key['n'].lower(), text.lower())
