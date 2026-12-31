# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
"""Tests with stand-in transports. They are not a qualification of any real host or panel."""
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
import urllib.error
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'remote'))
import rustremote as m

KEY = 'ptlc_' + 'a' * 40


class Remote(unittest.TestCase):
    def setUp(self):
        self.temp = Path(tempfile.mkdtemp())
        patcher = patch.object(m, 'HOME', self.temp / 'home')
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(shutil.rmtree, self.temp, True)

    def ssh_profile(self, **extra):
        m.add('vps', 'ssh-linux', dict(host='vps.example.com', user='admin', port='2222', **extra))

    def test_profiles_are_validated_and_stored_privately(self):
        self.ssh_profile()
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        self.assertEqual(m.load()['vps']['port'], 2222)
        if os.name == 'posix':
            self.assertEqual((m.HOME / 'remote.json').stat().st_mode & 0o777, 0o600)
            self.assertEqual(m.HOME.stat().st_mode & 0o777, 0o700)
        bad = [('ssh-linux', dict(host='-oProxyCommand=x', user='a')), ('ssh-linux', dict(host='h h', user='a')),
               ('ssh-linux', dict(host='h', user='a b')), ('ssh-linux', dict(host='h', user='a', port='0')),
               ('ssh-linux', dict(host='h', user='a', instance='x; y')),
               ('ssh-windows', dict(host='h', user='a', root='C:\\a" & calc')), ('ssh-windows', dict(host='h', user='a', root='C:\\a\\..\\b')),
               ('ssh-windows', dict(host='h', user='a', root='C:\\a\\')), ('ssh-windows', dict(host='h', user='a', root='C:\\a\\\\b')),
               ('ssh-windows', dict(host='h', user='a', root='C:\\a ')), ('ssh-windows', dict(host='h', user='-oX', root='C:\\a')),
               ('pterodactyl', dict(url='http://panel.example.com', server='1a7ce997')),
               ('pterodactyl', dict(url='https://u:p@panel.example.com', server='1a7ce997')),
               ('pterodactyl', dict(url='https://panel.example.com/x?a=b', server='1a7ce997')),
               ('pterodactyl', dict(url='https://panel.example.com', server='../x')), ('telnet', {})]
        for kind, fields in bad:
            with self.assertRaises(ValueError, msg=(kind, fields)):
                m.add('bad', kind, fields)
        for word in ('list', 'key'):
            with self.assertRaises(ValueError):
                m.add(word, 'ssh-linux', dict(host='h', user='a'))
        m.add('office', 'ssh-windows', dict(host='h', user='DOMAIN\\john.smith', root='C:\\Users\\a\\AppData\\Local\\Rust Server'))
        for name in ('../victim', 'vps', 'missing'):
            with self.assertRaises(ValueError):
                m.store_key(name, KEY)
        with self.assertRaises(ValueError):
            m.add('Bad Name', 'ssh-linux', dict(host='h', user='a'))
        with self.assertRaises(ValueError):
            self.ssh_profile()

    def test_ssh_commands_are_built_from_checked_words_only(self):
        self.ssh_profile(instance='second')
        profile = m.load()['vps']
        command = m.ssh_command(profile, ('status',))
        self.assertEqual(command[-3:], ['--', 'vps.example.com', 'sudo rustctl --instance second status'])
        self.assertEqual(command[:2], [m.program('ssh'), '-t'])
        self.assertLess(command.index('-l'), command.index('--'))
        for word in ('x; reboot', '$(id)', '`id`', 'a b', '-oProxyCommand=x', '--instance', ''):
            with self.assertRaises(ValueError, msg=word):
                m.ssh_command(profile, ('status', word))
        m.add('win', 'ssh-windows', dict(host='h', user='a', root='C:\\Users\\a\\AppData\\Local\\RustServer'))
        windows = m.ssh_command(m.load()['win'], ('verify', '-Snapshot', '20260101-000000-001'))[-1]
        self.assertEqual(windows, 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File '
                         '"C:\\Users\\a\\AppData\\Local\\RustServer\\management\\Manage-RustServer.ps1" verify -InstallRoot '
                         '"C:\\Users\\a\\AppData\\Local\\RustServer" -Snapshot 20260101-000000-001')

    def test_capabilities_are_enforced_and_every_attempt_is_audited_without_secrets(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        m.store_key('panel', KEY)
        for action in ('wipe', 'restore', 'config', 'update', 'framework'):
            with self.assertRaisesRegex(ValueError, 'control panel'):
                m.run('panel', action)
        calls = []
        with patch.object(m, 'panel_request', lambda *args: calls.append(args) or {}):
            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                m.run('panel', 'restart', ask=lambda prompt: 'no')
            self.assertEqual(calls, [])
            m.run('panel', 'restart', ask=lambda prompt: 'CHANGE panel')
            m.run('panel', 'console', ('say', 'hello'), ask=lambda prompt: 'CHANGE panel')
        self.assertEqual(calls[0][1:], ('panel', 'POST', '/servers/1a7ce997/power', {'signal': 'restart'}))
        self.assertEqual(calls[1][3:], ('/servers/1a7ce997/command', {'command': 'say hello'}))
        log = (m.HOME / 'remote-audit.log').read_text()
        self.assertIn('"action": "restart"', log)
        self.assertNotIn(KEY, log)
        self.assertNotIn('hello', log)
        for line in ('a\nb', 'é', 'x' * 201):
            with patch.object(m, 'panel_request', lambda *args: {}), self.assertRaises(ValueError):
                m.run('panel', 'console', (line,), ask=lambda prompt: 'CHANGE panel')

    def test_ssh_failure_is_reported_as_unknown_and_the_remote_exit_code_is_returned(self):
        self.ssh_profile()
        seen = []

        def fake(command, **options):
            seen.append(command)
            return SimpleNamespace(returncode=fake.code)

        fake.code = 0
        self.assertEqual(m.run('vps', 'status', ssh=fake), 0)
        fake.code = 3
        self.assertEqual(m.run('vps', 'backup', ssh=fake), 3)
        fake.code = 255
        with self.assertRaisesRegex(ValueError, 'not known'):
            m.run('vps', 'restart', ssh=fake)
        self.assertIn('outcome unknown', (m.HOME / 'remote-audit.log').read_text().splitlines()[-1])
        with self.assertRaisesRegex(ValueError, 'not a command'):
            m.run('vps', 'console', ssh=fake)

    def test_the_key_is_stored_privately_and_sent_only_over_https_without_redirects(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        with self.assertRaises(ValueError):
            m.store_key('panel', 'not-a-key')
        m.store_key('panel', KEY)
        if os.name == 'posix':
            self.assertEqual((m.HOME / 'keys' / 'panel').stat().st_mode & 0o777, 0o600)
        sent = []

        class Response:
            def __enter__(self): return self
            def __exit__(self, *error): return False
            def read(self, limit): return json.dumps({'attributes': {'current_state': 'running', 'resources': {
                'memory_bytes': 5 << 30, 'disk_bytes': 9 << 30, 'uptime': 120000}}}).encode()

        class Opener:
            def open(self, request, timeout):
                sent.append(request)
                return Response()

        profile = m.load()['panel']
        with patch.object(m.urllib.request, 'build_opener', lambda *handlers: (sent.append(handlers), Opener())[1]):
            text = m.panel(profile, 'panel', 'status', ())
        self.assertIn('running', text)
        request = sent[-1]
        self.assertEqual(request.full_url, 'https://panel.example.com/api/client/servers/1a7ce997/resources')
        self.assertEqual(request.get_header('Authorization'), 'Bearer ' + KEY)
        self.assertIs(sent[0][0], m.Refuse)
        with self.assertRaises(urllib.error.URLError):
            m.Refuse().redirect_request(None, None, 302, 'Found', {}, 'https://elsewhere.example.com')

    def test_panel_errors_are_plain_and_a_failed_change_is_audited(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        m.store_key('panel', KEY)

        def forbidden(*args):
            raise ValueError('The panel answered 403. Check the key and its rights.')

        with patch.object(m, 'panel_request', forbidden):
            with self.assertRaisesRegex(ValueError, '403'):
                m.run('panel', 'stop', ask=lambda prompt: 'CHANGE panel')
        self.assertIn('outcome unknown or failed', (m.HOME / 'remote-audit.log').read_text())
        self.assertEqual(m.main(['panel', 'update']), 1)

    def test_plugin_files_go_only_to_the_plugin_folder_and_only_as_checked_text(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997', framework='carbon'))
        m.add('plain', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        with self.assertRaises(ValueError):
            m.add('bad', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997', framework='../x'))
        self.assertEqual(m.load()['plain']['framework'], 'oxide')
        m.store_key('panel', KEY)
        good = self.temp / 'Mine.cs'
        good.write_text('class Mine {}')
        calls = []
        answer = {'data': [{'attributes': {'name': 'Mine.cs', 'size': 13, 'is_file': True}},
                           {'attributes': {'name': 'x y.cs', 'size': 1, 'is_file': True}},
                           {'attributes': {'name': 'data', 'size': 0, 'is_file': False}}]}

        def fake(profile, name, method, path, body=None, raw=None):
            calls.append((method, path, body, raw))
            return answer if method == 'GET' else {}

        with patch.object(m, 'panel_request', fake):
            # Listing changes nothing, so it asks nothing.
            m.run('panel', 'plugins', ask=lambda prompt: self.fail('asked'))
            self.assertEqual(calls[-1][:2], ('GET', '/servers/1a7ce997/files/list?directory=%2Fcarbon%2Fplugins'))
            self.assertIn('Mine.cs | 13 bytes', m.panel(m.load()['panel'], 'panel', 'plugins', ()))
            self.assertNotIn('x y', m.panel(m.load()['panel'], 'panel', 'plugins', ()))
            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                m.run('panel', 'plugin-put', (str(good),), ask=lambda prompt: 'no')
            count = len(calls)
            m.run('panel', 'plugin-put', (str(good),), ask=lambda prompt: 'CHANGE panel')
            self.assertEqual(calls[count][:2], ('POST', '/servers/1a7ce997/files/write?file=%2Fcarbon%2Fplugins%2FMine.cs'))
            self.assertEqual(calls[count][3], b'class Mine {}')
            m.run('panel', 'plugin-delete', ('Mine.cs',), ask=lambda prompt: 'CHANGE panel')
            self.assertEqual(calls[-1], ('POST', '/servers/1a7ce997/files/delete', {'root': '/carbon/plugins', 'files': ['Mine.cs']}, None))
            count = len(calls)
            bad_text = self.temp / 'Bad.cs'
            bad_text.write_bytes(b'\xff\xfe')
            big = self.temp / 'Big.cs'
            big.write_bytes(b'x' * ((1 << 20) + 1))
            empty = self.temp / 'Empty.cs'
            empty.write_bytes(b'')
            wrong = self.temp / 'notes.txt'
            wrong.write_text('x')
            for words in ((str(bad_text),), (str(big),), (str(empty),), (str(wrong),), (str(self.temp),), (str(self.temp / 'Gone.cs'),),
                          (), (str(good), str(good)), ('..\\..\\x/Mine.cs',)):
                with self.assertRaises(ValueError, msg=words):
                    m.run('panel', 'plugin-put', words, ask=lambda prompt: 'CHANGE panel')
            for words in (('../Mine.cs',), ('a/b.cs',), ('Mine.CS',), ('Mine.cs', 'Other.cs'), (), ('.cs',), ('x' * 70 + '.cs',)):
                with self.assertRaises(ValueError, msg=words):
                    m.run('panel', 'plugin-delete', words, ask=lambda prompt: 'CHANGE panel')
            self.assertEqual(len(calls), count)
            if os.name == 'posix':
                link = self.temp / 'Link.cs'
                link.symlink_to(good)
                with self.assertRaises(ValueError):
                    m.run('panel', 'plugin-put', (str(link),), ask=lambda prompt: 'CHANGE panel')
        text = m.panel_plugins.__doc__
        self.assertTrue(text)
        self.assertNotIn(KEY, (m.HOME / 'remote-audit.log').read_text())
        self.assertIn('"action": "plugin-put"', (m.HOME / 'remote-audit.log').read_text())

    def test_files_and_backups_are_fetched_checked_and_restored_only_after_a_typed_phrase(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        m.store_key('panel', KEY)
        uuid = '0a1b2c3d-1111-2222-3333-444455556666'
        calls = []

        def fake(profile, name, method, path, body=None, raw=None):
            calls.append((method, path, body))
            if path.startswith('/servers/1a7ce997/files/list'):
                return {'data': [{'attributes': {'name': 'cfg', 'size': 0, 'is_file': False}},
                                 {'attributes': {'name': 'users.cfg', 'size': 5, 'is_file': True}}]}
            if '/download' in path:
                return {'attributes': {'url': 'https://node.example.com/download/file?token=abc'}}
            if path.endswith('/backups'):
                return {'data': [{'attributes': {'uuid': uuid, 'name': 'Nightly', 'bytes': 3 << 20, 'completed_at': 'x'}}]}
            return {}

        got = []

        def saved(url, limit, folder, filename):
            got.append((url, limit, folder, filename))
            return folder / filename, 12, 'ab' * 32, True

        with patch.object(m, 'panel_request', fake), patch.object(m, 'fetch_signed', saved):
            self.assertIn('cfg/ | 0 bytes', m.panel(m.load()['panel'], 'panel', 'files', ('/server/rust',)))
            self.assertEqual(calls[-1][1], '/servers/1a7ce997/files/list?directory=%2Fserver%2Frust')
            self.assertIn(uuid, m.panel(m.load()['panel'], 'panel', 'backups', ()))
            # Reading and fetching ask nothing and change nothing on the server.
            m.run('panel', 'download', ('/server/rust/cfg/users.cfg',), ask=lambda prompt: self.fail('asked'))
            self.assertEqual(got[-1][3], 'users.cfg')
            self.assertEqual(got[-1][1], m.FILE_LIMIT)
            m.run('panel', 'backup-download', (uuid,), ask=lambda prompt: self.fail('asked'))
            self.assertEqual(got[-1][3], f'backup-{uuid}.tar.gz')
            for action, words in (('files', ('relative',)), ('files', ('/a/../b',)), ('files', ('/a b',)), ('download', ('/',)),
                                  ('download', ()), ('download', ('/a', '/b')), ('backup-download', ('nope',)), ('backup-restore', ())):
                with self.assertRaises(ValueError, msg=(action, words)):
                    m.run('panel', action, words, ask=lambda prompt: 'RESTORE x')
            count = len(calls)
            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                m.run('panel', 'backup-restore', (uuid,), ask=lambda prompt: 'CHANGE panel')
            self.assertEqual(len(calls), count)
            m.run('panel', 'backup-restore', (uuid,), ask=lambda prompt: f'RESTORE {uuid}')
            self.assertEqual(calls[-1], ('POST', f'/servers/1a7ce997/backups/{uuid}/restore', {'truncate': False}))
        self.assertNotIn(KEY, (m.HOME / 'remote-audit.log').read_text())

    def test_a_signed_download_is_https_only_limited_never_overwritten_and_carries_no_key(self):
        sent = []
        body = [b'a' * 10, b'b' * 10]

        class Response:
            headers = {}
            def __enter__(self): return self
            def __exit__(self, *error): return False
            def read(self, size): return body.pop(0) if body else b''

        class Opener:
            def open(self, request, timeout):
                sent.append(request)
                return Response()

        folder = self.temp / 'dl'
        with patch.object(m.urllib.request, 'build_opener', lambda *handlers: Opener()):
            for bad in ('http://node.example.com/x', 'https://user:pw@node.example.com/x', 'ftp://node.example.com/x'):
                with self.assertRaises(ValueError):
                    m.fetch_signed(bad, 100, folder, 'f')
            target, size, digest, whole = m.fetch_signed('https://node.example.com/x?token=t', 100, folder, 'f.bin')
            self.assertFalse(whole)
            self.assertEqual((size, target.read_bytes()), (20, b'a' * 10 + b'b' * 10))
            self.assertEqual(digest, hashlib.sha256(b'a' * 10 + b'b' * 10).hexdigest())
            self.assertIsNone(sent[-1].get_header('Authorization'))
            # A file that is already there is never touched, even when two fetches would share a second and a name.
            existing = folder / '20260101-000000-abcdef-f.bin'
            existing.write_bytes(b'precious')
            with patch.object(m.time, 'strftime', lambda pattern: '20260101-000000-'), patch.object(m.secrets, 'token_hex', lambda n: 'abcdef'):
                body[:] = [b'x' * 5]
                with self.assertRaises(FileExistsError):
                    m.fetch_signed('https://node.example.com/x', 100, folder, 'f.bin')
            self.assertEqual(existing.read_bytes(), b'precious')
            body[:] = [b'c' * 60, b'd' * 60]
            before = sorted(p.name for p in folder.iterdir())
            with self.assertRaisesRegex(ValueError, 'larger'):
                m.fetch_signed('https://node.example.com/x', 100, folder, 'g.bin')
            self.assertEqual(sorted(p.name for p in folder.iterdir()), before)

    def test_a_file_only_host_gets_only_checked_file_commands_under_its_own_folder(self):
        with self.assertRaises(ValueError):
            m.add('bad', 'sftp', dict(host='files.example.com', user='a b', root='/'))
        for root in ('relative', '/a/../b', '/a b'):
            with self.assertRaises(ValueError, msg=root):
                m.add('bad', 'sftp', dict(host='files.example.com', user='rust.1a2b', root=root))
        m.add('files', 'sftp', dict(host='files.example.com', user='rust.1a2b', port='2022', root='/home/rust/server', framework='carbon'))
        m.add('jail', 'sftp', dict(host='files.example.com', user='rust'))
        self.assertEqual((m.load()['files']['root'], m.load()['jail']['root'], m.load()['jail']['framework']), ('/home/rust/server', '/', 'oxide'))
        sent = []
        listing = ('drwxr-xr-x    2 rust rust  4096 Dec 15 08:00 cfg\n-rw-r--r--    1 rust rust    13 Dec 15 08:00 Mine.cs\n'
                   '-rw-r--r--    1 rust rust     5 Dec 15 2025 My Plugin.cs\n')

        def fake(profile, commands, folder=None, runner=None):
            sent.append((profile['user'], list(commands), folder))
            if commands[0].startswith('ls -l "/home/rust/server/server/cfg/users.cfg"'):
                return '-rw-r--r--    1 rust rust     5 Dec 15 08:00 /home/rust/server/server/cfg/users.cfg\n'
            if commands[0].startswith('get '):
                (m.HOME / 'downloads' / 'files').mkdir(parents=True, exist_ok=True)
                (folder / commands[0].split('"')[3]).write_bytes(b'hello')
                return ''
            return listing

        with patch.object(m, 'sftp_run', fake):
            self.assertIn('cfg/ | 4096 bytes', m.panel_sftp(m.load()['files'], 'files', 'files', ()))
            self.assertEqual(sent[-1][1], ['ls -l "/home/rust/server/"'])
            self.assertEqual(m.panel_sftp(m.load()['files'], 'files', 'plugins', ()), 'Mine.cs | 13 bytes')
            self.assertEqual(sent[-1][1], ['ls -l "/home/rust/server/carbon/plugins"'])
            m.run('files', 'files', ('/server',), ask=lambda prompt: self.fail('asked'))
            out = m.panel_sftp(m.load()['files'], 'files', 'download', ('/server/cfg/users.cfg',))
            self.assertIn('Saved 5 bytes', out)
            self.assertIn(hashlib.sha256(b'hello').hexdigest(), out)
            good = self.temp / 'Mine.cs'
            good.write_text('class Mine {}')
            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                m.run('files', 'plugin-put', (str(good),), ask=lambda prompt: 'no')
            count = len(sent)
            m.run('files', 'plugin-put', (str(good),), ask=lambda prompt: 'CHANGE files')
            self.assertEqual(sent[count][1], ['put "payload" "/home/rust/server/carbon/plugins/Mine.cs"'])
            self.assertEqual(list((m.HOME / 'sftp-stage').iterdir()), [])
            m.run('files', 'plugin-delete', ('Mine.cs',), ask=lambda prompt: 'CHANGE files')
            self.assertEqual(sent[-1][1], ['rm "/home/rust/server/carbon/plugins/Mine.cs"'])
            count = len(sent)
            for action, words in (('files', ('relative',)), ('files', ('/a/../b',)), ('files', ('/a"b',)), ('download', ('/',)),
                                  ('download', ()), ('plugin-delete', ('../x.cs',)), ('plugin-delete', ('a"b.cs',)), ('plugin-put', ())):
                with self.assertRaises(ValueError, msg=(action, words)):
                    m.run('files', action, words, ask=lambda prompt: 'CHANGE files')
            for action in ('start', 'status', 'console', 'backup', 'restart'):
                with self.assertRaises(ValueError, msg=action):
                    m.run('files', action, (), ask=lambda prompt: 'CHANGE files')
            self.assertEqual(len(sent), count)
            self.assertEqual(m.panel_sftp(m.load()['jail'], 'jail', 'files', ('/server',)).count('cfg'), 1)
            self.assertEqual(sent[-1][1], ['ls -l "/server"'])

    def test_upload_keeps_a_copy_of_the_file_it_replaces(self):
        m.add('files', 'sftp', dict(host='h.example.com', user='rust', root='/srv'))
        local = self.temp / 'server.cfg'
        local.write_bytes(b'new')
        sent = []
        state = {'listing': '-rw-r--r--    1 rust rust     3 Dec 15 08:00 /srv/cfg/server.cfg\n', 'probe': None, 'missing': False}

        def fake(profile, commands, folder=None, runner=None):
            sent.append(commands[0])
            words = commands[0].split('"')
            if commands[0].startswith('get '):
                (folder / words[3]).write_bytes(b'old')
            elif commands[0].startswith('put '):
                self.assertEqual((folder / words[1]).read_bytes(), b'new')
            elif words[1] != '/srv/cfg':
                if state['missing']:
                    raise ConnectionError(f'The file connection failed or was refused: Can\'t ls: "{words[1]}" not found.')
                return 'sftp> ' + commands[0] + '\n' + (state['listing'] if state['probe'] is None else state['probe'])
            return 'sftp> ' + commands[0] + '\n' + state['listing'] if commands[0].startswith('ls ') else ''

        with patch.object(m, 'sftp_run', fake):
            def upload(name='server.cfg'):
                sent.clear()
                return m.panel_sftp(m.load()['files'], 'files', 'upload', (str(local), '/cfg/' + name))

            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                m.run('files', 'upload', (str(local), '/cfg/server.cfg'), ask=lambda prompt: 'no')
            self.assertEqual(sent, [])
            out = upload()
            self.assertEqual([command.split()[0] for command in sent], ['ls', 'ls', 'get', 'put'])
            self.assertEqual(sent[-1], 'put "payload" "/srv/cfg/server.cfg"')
            copy = next((m.HOME / 'downloads' / 'files').iterdir())
            self.assertEqual(copy.read_bytes(), b'old')
            self.assertIn(str(copy), out)
            self.assertEqual(list((m.HOME / 'sftp-stage').iterdir()), [])
            copy.unlink()
            # Absent only when the folder does not name it and the host says the path is not found.
            state.update(listing='', missing=True)
            self.assertIn('no file of that name', upload())
            self.assertEqual([command.split()[0] for command in sent], ['ls', 'ls', 'put'])
            row = '-rw-r--r--    1 rust rust     3 Dec 15 08:00 '
            for listing, missing, name in (
                    (row + 'Server.cfg\n', True, 'server.cfg'), (row + 'server.cfg.\n', True, 'server.cfg'),
                    (row + 'server.cfg \n', True, 'server.cfg'), ('server.cfg\n', True, 'server.cfg'),
                    (row + 'server.cfg\n', True, 'server.cfg'), ('', False, 'server.cfg'),
                    ('lrwxrwxrwx    1 rust rust     9 Dec 15 08:00 server.cfg -> /etc/x\n', False, 'server.cfg'),
                    ('drwxr-xr-x    2 rust rust  4096 Dec 15 08:00 server.cfg\n', False, 'server.cfg'),
                    ('-rw-r--r--    1 rust rust     3 15 dec 08:00 server.cfg\n', False, 'server.cfg'),
                    (row + 'server.cfg\n', False, 'server.cfg.')):
                state.update(listing=listing, missing=missing)
                with self.assertRaises((ValueError, ConnectionError), msg=repr(listing)):
                    upload(name)
                self.assertFalse([c for c in sent if c.startswith('put ')], repr(listing))
            # A copy of another size than listed is not trusted.
            state.update(listing=row.replace('     3 ', '     9 ') + 'server.cfg\n', missing=False)
            with self.assertRaisesRegex(ValueError, 'not the size'):
                upload()
            self.assertFalse([c for c in sent if c.startswith('put ')])
            for words in ((str(local),), (str(local), '/cfg/.env'), (str(local), '/cfg/'), (str(local), '/'),
                          (str(local), '/a/../b'), (str(self.temp), '/cfg/x')):
                sent.clear()
                with self.assertRaises(ValueError, msg=words):
                    m.panel_sftp(m.load()['files'], 'files', 'upload', words)
                self.assertEqual(sent, [])

    def test_panel_upload_copies_first_and_sends_nothing_if_it_cannot(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        local = self.temp / 'users.cfg'
        local.write_bytes(b'new')
        calls = []
        entry = dict(name='users.cfg', is_file=True, is_symlink=False, size=3)

        def request(profile, name, method, path, body=None, raw=None):
            calls.append((method, path.split('?')[0].rsplit('/', 1)[1], raw))
            if '/files/list' in path:
                return dict(data=[dict(attributes=entry)])
            return dict(attributes=dict(url='https://node.example.com/once'))

        saved = self.temp / 'copy'
        with patch.object(m, 'panel_request', request), patch.object(m, 'fetch_signed', lambda *a: (saved, 3, 'x', True)):
            out = m.panel(m.load()['panel'], 'panel', 'upload', (str(local), '/server/cfg/users.cfg'))
            self.assertIn(str(saved), out)
            self.assertEqual([call[1] for call in calls], ['list', 'download', 'write'])
            self.assertEqual(calls[-1][2], b'new')

        def broken(*arguments):
            raise ConnectionError('no')

        calls.clear()
        with patch.object(m, 'panel_request', request), patch.object(m, 'fetch_signed', broken):
            with self.assertRaises(ConnectionError):
                m.panel(m.load()['panel'], 'panel', 'upload', (str(local), '/server/cfg/users.cfg'))
        self.assertNotIn('write', [call[1] for call in calls])

    def test_a_download_that_stops_early_is_not_kept(self):
        class Response(io.BytesIO):
            headers = {'Content-Length': '10'}

            def __enter__(self):
                return self

            def __exit__(self, *a):
                return False

        class Opener:
            def open(self, request, timeout):
                return Response(b'half')

        folder = self.temp / 'downloads'
        with patch.object(m.urllib.request, 'build_opener', lambda *a: Opener()):
            with self.assertRaisesRegex(ValueError, 'stopped early'):
                m.fetch_signed('https://node.example.com/once', m.FILE_LIMIT, folder, 'a.cfg')
        self.assertEqual(list(folder.iterdir()), [])

    def test_a_growing_download_is_stopped_at_the_limit(self):
        grow = 'import time,sys\nwith open("grows","wb") as f:\n  while True:\n    f.write(b"x"*4096); f.flush(); time.sleep(0.05)'
        with patch.object(m, 'FILE_LIMIT', 8192), self.assertRaisesRegex(ValueError, 'larger'):
            m.watched_run([sys.executable, '-c', grow], 'get "/a" "grows"\n', cwd=self.temp, timeout=20,
                          capture_output=True, text=True)

    def test_listings_from_openssh_and_failed_writes(self):
        # OpenSSH 10 prints ? for the link count of a single file.
        line = '-rw-rw-r--    ? 1000     1000            4 Dec 31 02:29 /srv/cfg/f.cfg\n'
        self.assertEqual(m.sftp_entries(line), [('-', 4, '/srv/cfg/f.cfg')])
        with self.assertRaisesRegex(ValueError, 'saved as /tmp/copy'):
            with m.keeping('/tmp/copy'):
                m.json.loads('not json')

    def test_listings_with_access_marks_are_read_and_hyphen_names_refused(self):
        self.assertEqual(m.sftp_entries('-rw-r--r--+   1 rust rust     5 Dec 15 08:00 a.cfg\n'), [('-', 5, 'a.cfg')])
        self.assertFalse(m.PLUGIN.fullmatch('-r.cs'))
        local = self.temp / 'x'
        local.write_text('x')
        with self.assertRaisesRegex(ValueError, 'hyphen'):
            m.checked_upload((str(local), '/cfg/-r'), 100)

    def test_windows_takes_ssh_from_the_path_only(self):
        (self.temp / 'bin').mkdir()
        (self.temp / 'bin' / 'ssh.exe').write_text('')
        (self.temp / 'ssh.exe').write_text('')
        here = os.getcwd()
        self.addCleanup(os.chdir, here)
        os.chdir(self.temp)
        paths = os.pathsep.join(['', '.', 'bin', str(self.temp / 'bin')])
        self.assertEqual(m.program('ssh', windows=True, paths=paths), os.path.join(str(self.temp / 'bin'), 'ssh.exe'))
        with self.assertRaisesRegex(ValueError, 'not installed'):
            m.program('ssh', windows=True, paths=os.pathsep.join(['', '.']))
        self.assertEqual(m.program('ssh', windows=False), 'ssh')

    def test_the_sftp_command_uses_keys_known_hosts_and_a_batch_from_this_program_only(self):
        profile = dict(type='sftp', host='files.example.com', user='rust.1a2b', port=2022, root='/', framework='oxide')
        seen = {}

        def runner(arguments, **options):
            seen['arguments'], seen['options'] = arguments, options
            return SimpleNamespace(returncode=0, stdout='ok', stderr='')

        self.assertEqual(m.sftp_run(profile, ['ls -l "/x"'], None, runner), 'ok')
        self.assertEqual(seen['arguments'][:3], [m.program('sftp'), '-b', '-'])
        self.assertIn('StrictHostKeyChecking=yes', seen['arguments'])
        self.assertEqual(seen['arguments'][-2:], ['--', 'rust.1a2b@files.example.com'])
        self.assertEqual(seen['options']['input'], 'ls -l "/x"\n')
        self.assertNotIn('shell', seen['options'])
        failing = lambda arguments, **options: SimpleNamespace(returncode=255, stdout='', stderr='Host key verification failed.\n')
        with self.assertRaisesRegex(ConnectionError, 'host key is known'):
            m.sftp_run(profile, ['ls'], None, failing)

    def test_amp_signs_in_per_command_never_stores_the_password_and_logs_out(self):
        for fields in (dict(url='http://amp.example.com', user='admin'), dict(url='https://amp.example.com/x', user='admin'),
                       dict(url='https://amp.example.com', user='a b'), dict(url='https://amp.example.com', user='admin', instance='../x')):
            with self.assertRaises(ValueError, msg=fields):
                m.add('bad', 'amp', fields)
        m.add('amp1', 'amp', dict(url='https://amp.example.com:8080', user='admin', instance='1a2b3c4d-1111'))
        profile = m.load()['amp1']
        self.assertNotIn('password', json.dumps(profile).lower())
        calls = []

        def fake(profile, path, body):
            calls.append((path, dict(body)))
            return {'Core/Login': {'success': True, 'sessionID': 'abcd1234-5678'}, 'Core/GetStatus': {'State': 20, 'Metrics': {'CPU Usage': {'RawValue': 12}, 'Active Users': {'RawValue': 3}}},
                    'LocalFileBackupPlugin/GetBackups': [{'Title': 'one', 'Id': 'x-1'}]}.get(path, {})

        self.assertEqual(m.amp(profile, 'amp1', 'status', (), 'pw', fake), 'Ready | cpu usage 12 | active users 3')
        self.assertEqual(calls[0], ('Core/Login', {'username': 'admin', 'password': 'pw', 'token': '', 'rememberMe': False}))
        self.assertEqual(calls[-1][0], 'Core/Logout')
        self.assertEqual(m.amp(profile, 'amp1', 'backups', (), 'pw', fake), 'one | x-1')
        calls.clear()
        m.amp(profile, 'amp1', 'restart', (), 'pw', fake)
        self.assertEqual([c[0] for c in calls], ['Core/Login', 'Core/Restart', 'Core/Logout'])
        with self.assertRaisesRegex(ValueError, 'did not accept'):
            m.amp(profile, 'amp1', 'status', (), 'bad', lambda p, path, b: {'success': False})
        # Through run(): a change asks for the phrase before the password, a refused action asks for neither.
        asked = []
        with patch.object(m, 'amp', lambda *a, **k: asked.append(a[3:5]) or 'done'):
            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                m.run('amp1', 'restart', (), ask=lambda p: 'no', secret=lambda p: self.fail('password asked before the phrase'))
            m.run('amp1', 'restart', (), ask=lambda p: 'CHANGE amp1', secret=lambda p: 'pw')
            m.run('amp1', 'status', (), ask=lambda p: self.fail('asked'), secret=lambda p: 'pw')
            for action in ('files', 'download', 'wipe', 'backup-restore', 'plugins'):
                with self.assertRaises(ValueError, msg=action):
                    m.run('amp1', action, (), ask=lambda p: 'CHANGE amp1', secret=lambda p: self.fail('asked'))
        self.assertEqual(len(asked), 2)

    def test_the_amp_request_uses_https_posts_json_to_the_instance_and_refuses_redirects(self):
        profile = dict(type='amp', url='https://amp.example.com:8080', user='admin', instance='1a2b')
        seen = {}

        class Ctx:
            def __init__(self, body): self.body = body
            def __enter__(self): return self
            def __exit__(self, *a): return False
            def read(self, n): return self.body

        with patch.object(m.urllib.request, 'build_opener', lambda *a: SimpleNamespace(open=lambda r, timeout=None: (seen.update(url=r.full_url, data=r.data, method=r.get_method()) or Ctx(b'{"State": 0}')))):
            self.assertEqual(m.amp_call(profile, 'Core/GetStatus', {'SESSIONID': 's'}), {'State': 0})
            self.assertEqual(seen['url'], 'https://amp.example.com:8080/API/ADSModule/Servers/1a2b/API/Core/GetStatus')
            self.assertEqual(seen['method'], 'POST')
            m.amp_call(profile, 'Core/Login', {})
            self.assertEqual(seen['url'], 'https://amp.example.com:8080/API/Core/Login')

    def panel_profile(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        m.store_key('panel', KEY)
        return m.load()['panel']

    def said(self, call):
        with patch('sys.stdout', io.StringIO()) as out:
            call()
        return out.getvalue()

    def test_panel_capabilities_only_read_and_say_what_is_missing_and_why(self):
        self.panel_profile()
        calls = []
        server = {'attributes': {'feature_limits': {'backups': 0}},
                  'meta': {'is_server_owner': False, 'user_permissions': ['control.start', 'file.read', 'backup.read', 'backup.create']}}

        def fake(profile, name, method, path, body=None, raw=None):
            calls.append((method, path))
            if 'oxide' in path:
                raise ValueError('The panel answered 404. Nothing was changed.')
            return server if path == '/servers/1a7ce997' else {'data': []}

        with patch.object(m, 'panel_request', fake):
            out = self.said(lambda: m.run('panel', 'capabilities', ask=lambda prompt: self.fail('asked')))
            self.assertEqual({method for method, path in calls}, {'GET'})
            self.assertIn('Available: backups, files, start, status', out)
            self.assertIn('the key lacks control.stop', out)
            self.assertIn('backup - the panel allows this server no backups', out)
            self.assertIn('plugins - /oxide/plugins could not be listed', out)
            self.assertIn('upload - the key lacks file.read-content, file.create', out)
            self.assertNotIn('Available: backups, files, start, status, upload', out)
            server['meta'] = {}
            out = self.said(lambda: m.run('panel', 'capabilities'))
            self.assertIn('the panel did not list permissions', out)
            server.update(meta={'is_server_owner': True}, attributes={'is_suspended': True})
            out = self.said(lambda: m.run('panel', 'capabilities'))
            self.assertIn('the server is suspended', out)
            self.assertIn('Available: status\n', out)
        with patch.object(m, 'panel_request', lambda *args: ['odd']):
            self.assertIn('the server could not be read', self.said(lambda: m.run('panel', 'capabilities')))
        self.assertEqual(m.pending(), {})

    def test_ssh_capabilities_read_the_manager_without_prompts(self):
        self.ssh_profile()
        m.add('win', 'ssh-windows', dict(host='h', user='a', root='C:\\Rust Server'))
        seen = []

        def answer(code, out, error=''):
            def fake(command, **options):
                seen.append((command, options))
                return SimpleNamespace(returncode=code, stdout=out, stderr=error)
            return fake

        found = "manager=present\nPRODUCT = 'WildCat Studio | Rust Server Installer | 2.1.0-alpha.2'\nMANAGER_REVISION = 15\nsudo=ok\n"
        out = self.said(lambda: m.run('vps', 'capabilities', ssh=answer(0, found)))
        self.assertIn('version 2.1.0-alpha.2, revision 15', out)
        self.assertIn('Available: backup', out)
        command, options = seen[-1]
        for option in ('BatchMode=yes', 'StrictHostKeyChecking=yes', 'ForwardAgent=no', 'ForwardX11=no'):
            self.assertIn(option, command)
        self.assertNotIn('-t', command)
        self.assertEqual(options['timeout'], 60)
        self.assertNotIn('"', command[-1])
        self.assertIn('sudo may ask', self.said(lambda: m.run('vps', 'capabilities', ssh=answer(0, found.replace('sudo=ok', 'sudo=ask')))))
        self.assertIn('Not available: backup', self.said(lambda: m.run('vps', 'capabilities', ssh=answer(0, 'manager=absent\nsudo=ask\n'))))
        out = self.said(lambda: m.run('vps', 'capabilities', ssh=answer(255, '', 'Permission denied (publickey).\x1b[2J\n')))
        self.assertIn('Permission denied', out)
        self.assertNotIn('\x1b', out)
        self.assertIn('Unknown: backup', out)

        def slow(command, **options):
            raise m.subprocess.TimeoutExpired(command, 60)

        self.assertIn('did not answer in time', self.said(lambda: m.run('vps', 'capabilities', ssh=slow)))
        out = self.said(lambda: m.run('win', 'capabilities', ssh=answer(0, "manager=present\r\n$Product = 'A | B | 2.0.0'\r\n$ManagementRevision = 15\r\n")))
        self.assertIn('version 2.0.0, revision 15', out)
        script = m.base64.b64decode(seen[-1][0][-1].split()[-1]).decode('utf-16-le')
        self.assertIn("$m='C:\\Rust Server\\management'", script)
        for word in ('Set-', 'Remove-', 'New-', '&', 'Manage-RustServer.ps1 '):
            self.assertNotIn(word, script)

    def test_sftp_and_amp_capabilities_report_unknown_for_what_only_doing_would_show(self):
        m.add('files', 'sftp', dict(host='h.example.com', user='rust', root='/srv'))
        sent = []

        def fake(profile, commands, folder=None, runner=None):
            sent.append(commands[0])
            if 'oxide' in commands[0]:
                raise ConnectionError('The file connection failed or was refused: stat "/srv/oxide/plugins": No such file or directory.')
            return ''

        with patch.object(m, 'sftp_run', fake):
            out = self.said(lambda: m.run('files', 'capabilities'))
        self.assertEqual(sent, ['cd "/srv"', 'cd "/srv/oxide/plugins"'])
        self.assertIn('Available: download, files', out)
        self.assertIn('there is no folder /srv/oxide/plugins', out)
        self.assertIn('Unknown: upload', out)
        m.add('amp1', 'amp', dict(url='https://amp.example.com', user='admin'))
        calls = []

        def amp_fake(profile, path, body):
            calls.append(path)
            if path == 'LocalFileBackupPlugin/GetBackups':
                raise ValueError('AMP refused: Unauthorized Access')
            return {'Core/Login': {'success': True, 'sessionID': 'abcd1234-5678'}, 'Core/GetStatus': {'State': 20}}.get(path, {})

        with patch.object(m, 'amp_call', amp_fake):
            out = self.said(lambda: m.run('amp1', 'capabilities', secret=lambda prompt: 'pw'))
        self.assertEqual(calls, ['Core/Login', 'Core/GetStatus', 'LocalFileBackupPlugin/GetBackups', 'Core/Logout'])
        self.assertIn('Available: status', out)
        self.assertIn('backups - AMP refused', out)
        self.assertIn('Unknown: backup, console, restart, start, stop', out)

    def test_a_partial_sftp_transfer_is_noted_and_checked_before_a_retry(self):
        m.add('files', 'sftp', dict(host='h.example.com', user='rust', root='/srv'))
        local = self.temp / 'server.cfg'
        local.write_bytes(b'new content')
        host = {'data': None, 'cut': True}

        def fake(profile, commands, folder=None, runner=None):
            words = commands[0].split('"')
            if words[0] == 'put ':
                data = (folder / words[1]).read_bytes()
                host['data'] = data[:4] if host['cut'] else data
                if host['cut']:
                    raise ConnectionError('The host did not finish in time. What happened there is not known.')
                return ''
            if words[0] == 'get ':
                (folder / words[3]).write_bytes(host['data'])
                return ''
            if host['data'] is None:
                if words[1] == '/srv/cfg':
                    return ''
                raise ConnectionError(f'Can\'t ls: "{words[1]}" not found')
            return f'-rw-r--r--    1 r r {len(host["data"])} Dec 15 08:00 /srv/cfg/server.cfg\n'

        words = (str(local), '/cfg/server.cfg')
        with patch.object(m, 'sftp_run', fake):
            with self.assertRaisesRegex(ValueError, 'not known'):
                m.run('files', 'upload', words, ask=lambda prompt: 'CHANGE files')
            self.assertEqual(m.pending()['files']['path'], '/cfg/server.cfg')
            out = self.said(lambda: m.run('files', 'recheck', ask=lambda prompt: self.fail('asked')))
            self.assertIn('has 4 bytes, not the 11', out)
            self.assertIn('files', m.pending())
            seen = []

            def ask(prompt):
                seen.append(sys.stdout.getvalue())
                return 'no'

            with self.assertRaisesRegex(ValueError, 'Cancelled'):
                self.said(lambda: m.run('files', 'upload', words, ask=ask))
            self.assertIn('not your file', seen[0])
            self.assertIn('files', m.pending())
            host['data'] = b'new content'
            out = self.said(lambda: m.run('files', 'recheck'))
            self.assertIn('the change happened', out)
            self.assertEqual(m.pending(), {})
            self.assertEqual(list((m.HOME / 'recheck').iterdir()), [])
            self.assertIn('Nothing is waiting', self.said(lambda: m.run('files', 'recheck')))

    def test_a_panel_timeout_is_noted_but_a_refusal_is_not(self):
        profile = self.panel_profile()
        failure = [TimeoutError('timed out')]

        def opening(request, timeout):
            raise failure[0]

        with patch.object(m.urllib.request, 'build_opener', lambda *a: SimpleNamespace(open=opening)):
            with self.assertRaisesRegex(ValueError, 'may still have happened'):
                m.run('panel', 'stop', ask=lambda prompt: 'CHANGE panel')
            self.assertEqual(m.pending()['panel']['action'], 'stop')
            # A later refusal says nothing about the earlier change, which stays noted.
            failure[0] = urllib.error.HTTPError('u', 403, 'no', {}, None)
            out = io.StringIO()
            with patch('sys.stdout', out), self.assertRaisesRegex(ValueError, '403'):
                m.run('panel', 'start', ask=lambda prompt: 'CHANGE panel')
            self.assertIn('The state could not be read', out.getvalue())
            self.assertEqual(m.pending()['panel']['action'], 'stop')
            m.set_pending('panel', None)
            with self.assertRaisesRegex(ValueError, '403'):
                m.run('panel', 'start', ask=lambda prompt: 'CHANGE panel')
            self.assertEqual(m.pending(), {})
            failure[0] = urllib.error.HTTPError('u', 502, 'bad', {}, None)
            with self.assertRaises(ConnectionError):
                m.panel(profile, 'panel', 'backup', ())
            self.assertIn('panel', m.pending())
        m.remove('panel')
        self.assertEqual(m.pending(), {})

    def test_a_dropped_ssh_change_asks_for_retry_after_showing_the_status(self):
        self.ssh_profile()
        codes, ran = [255], []

        def fake(command, **options):
            ran.append(command[-1])
            return SimpleNamespace(returncode=codes.pop(0))

        with self.assertRaisesRegex(ValueError, 'recheck'):
            m.run('vps', 'update', ssh=fake)
        codes[:] = [0]
        with self.assertRaisesRegex(ValueError, 'Cancelled'):
            self.said(lambda: m.run('vps', 'update', ssh=fake, ask=lambda prompt: 'no'))
        self.assertEqual(ran[-1], 'sudo rustctl status')
        codes[:] = [0, 0]
        self.said(lambda: m.run('vps', 'update', ssh=fake, ask=lambda prompt: 'RETRY vps'))
        self.assertEqual(ran[-2:], ['sudo rustctl status', 'sudo rustctl update'])
        self.assertEqual(m.pending(), {})
        codes[:] = [255]
        with self.assertRaises(ValueError):
            m.run('vps', 'update', ssh=fake)
        # A listing, finished or dropped, neither settles nor replaces the note.
        for action, words, code in (('plugins', (), 0), ('config', ('show',), 0), ('plugins', (), 255)):
            codes[:] = [0, code]
            with contextlib.suppress(ValueError):
                self.said(lambda: m.run('vps', action, words, ssh=fake, ask=lambda prompt: 'RETRY vps'))
            self.assertEqual(m.pending()['vps']['action'], 'update')
        # Bare config, map and framework open editors that can change the server, so a dropped one is noted.
        for action in ('config', 'map', 'framework'):
            m.set_pending('vps', dict(action='update', time=1))
            codes[:] = [0, 255]
            with contextlib.suppress(ValueError):
                self.said(lambda: m.run('vps', action, ssh=fake, ask=lambda prompt: 'RETRY vps'))
            self.assertEqual(m.pending()['vps']['action'], action)

    def test_a_panel_copy_of_the_wrong_size_or_an_odd_listing_stops_the_upload(self):
        profile = self.panel_profile()
        local = self.temp / 'users.cfg'
        local.write_bytes(b'new')
        entry = dict(name='users.cfg', is_file=True, size=9)
        methods = []

        def request(profile, name, method, path, body=None, raw=None):
            methods.append(method)
            if '/files/list' in path:
                return dict(data=[dict(attributes=entry)])
            return dict(attributes=dict(url='https://node.example.com/once'))

        with patch.object(m, 'panel_request', request), patch.object(m, 'fetch_signed', lambda *a: (self.temp / 'copy', 3, 'x', False)):
            with self.assertRaisesRegex(ValueError, 'not the size'):
                m.panel(profile, 'panel', 'upload', (str(local), '/cfg/users.cfg'))
            for size in ('9', None, -1, True):
                entry['size'] = size
                with self.assertRaisesRegex(ValueError, 'not understood'):
                    m.panel(profile, 'panel', 'upload', (str(local), '/cfg/users.cfg'))
            del entry['size']
            with self.assertRaisesRegex(ValueError, 'not understood'):
                m.panel(profile, 'panel', 'upload', (str(local), '/cfg/users.cfg'))
            self.assertNotIn('POST', methods)
            self.assertIn('could not be checked', m.panel(profile, 'panel', 'download', ('/cfg/users.cfg',)))
        for bad in ([], {'data': 'x'}, {'data': [1]}, {'data': [{'attributes': None}]}):
            for action in ('files', 'plugins', 'backups'):
                with patch.object(m, 'panel_request', lambda *a: bad), self.assertRaisesRegex(ValueError, 'not understood'):
                    m.panel(profile, 'panel', action, ())

    def test_text_from_the_panel_and_over_ssh_cannot_drive_the_terminal(self):
        profile = self.panel_profile()
        nasty = 'a\x1b]0;title\x07\x1b[2J\x9b\n'
        row = dict(uuid=nasty, name=nasty, bytes=1, size=1, is_file=True)
        with patch.object(m, 'panel_request', lambda *a: dict(data=[dict(attributes=row)])):
            for action in ('files', 'backups'):
                out = m.panel(profile, 'panel', action, ())
                self.assertNotRegex(out, '[\x00-\x1f\x7f-\x9f]')
        screen = m.Screen()
        self.assertEqual(screen.clean('ok\x1b[3'), 'ok')
        self.assertEqual(screen.clean('1mred\x1b[0m\r\n\ttab\x1b[6n\x1b[2;5H\x1b]52;c;x'), '\x1b[31mred\x1b[0m\r\n\ttab\x1b[2;5H')
        self.assertEqual(screen.clean('y\x07z\x07\x9b\u202eq'), 'zq')
        if os.name == 'nt':
            return
        program = 'import sys; sys.stdout.buffer.write(b"\\x1b]0;t\\x07\\x1b[chi\\tthere\\x07\\n"); sys.exit(3)'
        codes = []
        out = self.said(lambda: codes.append(m.relayed_ssh([sys.executable, '-c', program]).returncode))
        self.assertEqual((out, codes), ('hi\tthere\n', [3]))

    def test_an_unfinished_title_does_not_hide_later_output(self):
        for opener in (']', 'P', 'X', '^', '_'):
            screen = m.Screen()
            shown = screen.clean('a\x1b' + opener + 'junk') + screen.clean(' more\r\nPassword: ')
            self.assertTrue(shown.endswith('\r\nPassword: '), repr(shown))
            self.assertNotIn('\x1b', shown)
            self.assertIn('Password: ', m.Screen().clean('\x1b' + opener + 'x' * 300 + 'Password: '))

    def test_on_windows_ssh_keeps_the_console_and_says_output_is_not_filtered(self):
        ran = []
        with patch.object(m.os, 'name', 'nt'), patch.object(m.subprocess, 'run', lambda command: ran.append(command) or SimpleNamespace(returncode=3)):
            out = self.said(lambda: self.assertEqual(m.relayed_ssh(['ssh', 'x']).returncode, 3))
        self.assertEqual(ran, [['ssh', 'x']])
        self.assertIn('without filtering', out)

    def test_ssh_and_sftp_forward_nothing(self):
        self.ssh_profile()
        seen = []

        def runner(arguments, **options):
            seen.append(arguments)
            return SimpleNamespace(returncode=0, stdout='', stderr='')

        m.sftp_run(dict(host='h', user='u', port=22), ['ls'], None, runner)
        for command in (seen[0], m.ssh_command(m.load()['vps'], ('status',))):
            self.assertIn('ForwardAgent=no', command)
            self.assertIn('ForwardX11=no', command)

    def test_the_menu_only_offers_what_a_profile_can_do_and_goes_through_run(self):
        m.add('files', 'sftp', dict(host='files.example.com', user='rust'))
        m.add('vps', 'ssh-linux', dict(host='h.example.com', user='u'))
        with self.assertRaises(ValueError):
            m.add('menu', 'sftp', dict(host='files.example.com', user='rust'))
        seen = []
        script = iter(['9', '1', 'x', '2', '/server', '', 'b', '1', '1', '', '', 'b', '2', 'b', 'q'])
        text = io.StringIO()
        with patch('sys.stdout', text):
            self.assertEqual(m.menu(lambda prompt: next(script), lambda name, action, words, asker: seen.append((name, action, words))), 0)
        out = text.getvalue()
        self.assertEqual(seen, [('files', 'files', ['/server']), ('files', 'download', [])])
        self.assertIn('Choose one of the numbers, S or Q.', out)
        self.assertIn('Choose one of the numbers or B.', out)
        sftp_part = out.split('Remote servers')[2]
        self.assertIn('List a folder', sftp_part)
        self.assertNotIn('Start the server', sftp_part)
        self.assertIn('Send a plugin file  (asks you to confirm)', sftp_part)
        self.assertNotIn('List plugin files  (asks', sftp_part)
        self.assertIn('Start the server  (asks you to confirm)', out)

    def test_guided_setup_asks_in_plain_words_and_stores_the_same_checked_profile(self):
        calls = []
        record = lambda *args: calls.append(args) or 0
        answers = iter(['3', 'shop', 'https://panel.example.com', '1a7ce997', 'carbon', 'y'])
        self.assertEqual(m.setup(lambda prompt: next(answers), secret=lambda prompt: KEY, test=record), 0)
        self.assertEqual(m.load()['shop']['framework'], 'carbon')
        self.assertEqual(m.read_key('shop'), KEY)
        self.assertEqual(calls[-1][:3], ('shop', 'status', ()))
        answers = iter(['1', 'vps', 'vps.example.com', 'admin', '', '', 'n'])
        self.assertEqual(m.setup(lambda prompt: next(answers), test=record), 0)
        self.assertEqual((m.load()['vps']['port'], m.load()['vps']['instance']), (22, 'default'))
        self.assertEqual(len(calls), 1)
        answers = iter(['2', 'office', 'h.example.com', 'DOMAIN\\me', '2200', 'C:\\Users\\a\\RustServer', 'n'])
        m.setup(lambda prompt: next(answers), test=record)
        self.assertEqual(m.load()['office']['root'], 'C:\\Users\\a\\RustServer')
        for given in (['9'], ['1', 'Bad Name', 'h', 'a', '', '', 'n'], ['1', 'x', 'h h', 'a', '', '', 'n'],
                      ['3', 'p2', 'http://panel.example.com', '1a7ce997', '', 'n'], ['3', 'p3', 'https://panel.example.com', '1a7ce997', 'x', 'n'],
                      ['1', 'setup', 'h', 'a', '', '', 'n']):
            answers = iter(given)
            with self.assertRaises(ValueError, msg=given):
                m.setup(lambda prompt: next(answers), secret=lambda prompt: KEY, test=record)
        answers = iter(['3', 'nokey', 'https://panel.example.com', '1a7ce997', '', 'n'])
        with self.assertRaisesRegex(ValueError, 'saved without a key. Run: key nokey'):
            m.setup(lambda prompt: next(answers), secret=lambda prompt: 'bad', test=record)
        m.remove('nokey')
        self.assertEqual(sorted(m.load()), ['office', 'shop', 'vps'])
        self.assertEqual(m.main(['setup', 'extra']), 1)

    def test_removing_a_profile_removes_its_key(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        m.store_key('panel', KEY)
        m.main(['remove', 'panel'], ask=lambda prompt: 'REMOVE panel')
        self.assertEqual(m.load(), {})
        self.assertFalse((m.HOME / 'keys' / 'panel').exists())


if __name__ == '__main__':
    unittest.main()
