# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
import hashlib
import io
import os
import posixpath
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch
from contextlib import redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import package  # noqa: E402


class PackageCommand(unittest.TestCase):
    def test_help_and_invalid_options_do_not_create_output(self):
        with tempfile.TemporaryDirectory() as folder:
            for option, expected in [('--help', 0), ('--unknown', 2)]:
                result = subprocess.run([sys.executable, package.__file__, option], cwd=folder,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, expected)
                self.assertIn('usage:', (result.stdout + result.stderr).lower())
                self.assertEqual(list(Path(folder).iterdir()), [])

    def test_commit_cannot_be_an_option_after_the_separator(self):
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder, 'unused')
            for ref in ('--help', '--verify', '-n', ''):
                with self.subTest(ref=ref):
                    result = subprocess.run([sys.executable, package.__file__, str(output), '--', ref],
                                            capture_output=True, text=True)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn('expected a commit', result.stderr)
                    self.assertNotIn('Traceback', result.stderr)
                    self.assertFalse(output.exists())

    def test_source_mismatch_is_refused_before_output(self):
        original = package.content
        for path, old, new, reason in (
            ('ubuntu/rustctl.py', f"| {package.VERSION}'".encode(), b"| 0.0.1'", 'version mismatch'),
            ('Start-Installer.bat', f'Installer {package.VERSION}'.encode(), b'Installer 0.0.1', 'version mismatch'),
            ('windows/Common.ps1', b'ManagementRevision = ', b'ManagementRevision = 9', 'revision mismatch'),
        ):
            def changed(commit, name):
                data = original(commit, name)
                return data.replace(old, new, 1) if name == path else data
            with self.subTest(path=path), tempfile.TemporaryDirectory() as tmp, patch.object(package, 'content', changed):
                output = Path(tmp) / 'release'
                with self.assertRaisesRegex(ValueError, reason):
                    package.build(output)
                self.assertFalse(output.exists())


class ReleaseArchives(unittest.TestCase):
    """Built from the last commit, so commit before relying on a result."""

    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.base = Path(tmp.name)
        os.chdir(ROOT)
        with redirect_stdout(io.StringIO()):
            package.build(cls.base / 'first')
            package.build(cls.base / 'second')

    def files(self, platform):
        path = self.base / 'first' / f'WildCat-Rust-Server-Installer-{package.VERSION}-{platform}.zip'
        folder = f'Rust-Server-Installer-{package.VERSION}-{platform}/'
        with zipfile.ZipFile(path) as z:
            self.assertTrue(all(name.startswith(folder) for name in z.namelist()))
            return {name[len(folder):]: z.read(name) for name in z.namelist()}

    def test_remote_maintenance_files_are_shipped(self):
        for platform, names in (('windows', ('Remote-RustServer.ps1', 'windows/Remote.ps1', 'remote/rustremote.py', 'docs/REMOTE.md')),
                                ('ubuntu', ('remote/rustremote.py', 'docs/REMOTE.md'))):
            shipped = self.files(platform)
            for name in names:
                self.assertIn(name, shipped, platform)

    def test_archives_are_repeatable_and_match_their_checksums(self):
        sums = (self.base / 'first/SHA256SUMS').read_text()
        self.assertEqual(sums, (self.base / 'second/SHA256SUMS').read_text())
        self.assertNotIn(b'\r', (self.base / 'first/SHA256SUMS').read_bytes())
        for line in sums.splitlines():
            digest, name = line.split('  ')
            self.assertEqual(hashlib.sha256((self.base / 'first' / name).read_bytes()).hexdigest(), digest)

    def test_windows_archive_has_only_the_current_setup_launcher(self):
        launchers = [name for name in self.files('windows') if '/' not in name and name.lower().endswith('.bat')]
        self.assertEqual(launchers, ['Start-Installer.bat'])

    def test_preflight_guidance_and_platform_script_are_available_offline(self):
        for platform, path in [('windows', 'windows/Test-Prerequisites.ps1'),
                               ('ubuntu', 'ubuntu/check-prerequisites.sh')]:
            with self.subTest(platform=platform):
                files = self.files(platform)
                self.assertIn('docs/SYSTEM_REQUIREMENTS.md', files)
                self.assertIn(f']({path})', files['README.md'].decode())
                self.assertEqual(files[path], subprocess.check_output(['git', 'show', f'HEAD:{path}'], cwd=ROOT))

    def test_each_platform_gets_its_own_complete_set(self):
        tracked = subprocess.check_output(['git', 'ls-files'], cwd=ROOT, text=True).split()
        for platform, other in (('windows', 'ubuntu'), ('ubuntu', 'windows')):
            files = self.files(platform)
            for name in ('LICENSE', 'COPYRIGHT', 'ATTRIBUTION.md', 'THIRD_PARTY.md', 'READ-ME-FIRST.txt', 'docs/PLATFORMS.md',
                         'Rust_Server_Administrator_Handbook.html', 'RELEASE_NOTES.md', 'docs/MIGRATION.md'):
                self.assertIn(name, files)
            self.assertFalse([name for name in files if name.startswith(other + '/')])
            # A new program file must be added to the archive list.
            program = [n for n in tracked if n.startswith(platform + '/') and not n.endswith('.txt')]
            self.assertEqual([n for n in program if n not in files], [])
            manifest = dict(line.split('  ')[::-1] for line in files.pop('MANIFEST.sha256').decode().splitlines())
            self.assertEqual(manifest, {n: hashlib.sha256(b).hexdigest() for n, b in files.items()})
            for name, blob in files.items():
                if name.endswith('.md') and not name.startswith('Plugin_Academy/'):
                    for target in re.findall(r'\]\(([^)\s]+)\)', blob.decode()):
                        if not target.startswith(('https://', '#')):
                            local = posixpath.normpath(posixpath.join(posixpath.dirname(name), target.split('#')[0]))
                            self.assertIn(local, files, f'{platform}: {name}')
        self.assertIn(b'\r\n', self.files('windows')['Start-Installer.bat'])
        self.assertNotIn(b'\r\n', self.files('ubuntu')['ubuntu-install.sh'])

    def test_both_archives_carry_every_handbook_screenshot(self):
        for platform in package.PLATFORMS:
            files = self.files(platform)
            shown = set(re.findall(r'<img src="([^"]+)"', files['Rust_Server_Administrator_Handbook.html'].decode()))
            self.assertTrue(shown)
            self.assertEqual(sorted(shown - set(files)), [], platform)

    def test_the_programs_report_the_packaged_version(self):
        for name in ('ubuntu/rustctl.py', 'windows/Interface.ps1'):
            self.assertIn(f"| {package.VERSION}'", (ROOT / name).read_text(encoding='utf-8'), name)


if __name__ == '__main__':
    unittest.main()
