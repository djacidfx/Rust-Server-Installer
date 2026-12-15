# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""Tests with stand-in transports. They are not a qualification of any real host or panel."""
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
        self.assertEqual(command[:2], ['ssh', '-t'])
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
        for action in ('wipe', 'restore', 'plugins', 'config', 'update'):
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

    def test_removing_a_profile_removes_its_key(self):
        m.add('panel', 'pterodactyl', dict(url='https://panel.example.com', server='1a7ce997'))
        m.store_key('panel', KEY)
        m.main(['remove', 'panel'], ask=lambda prompt: 'REMOVE panel')
        self.assertEqual(m.load(), {})
        self.assertFalse((m.HOME / 'keys' / 'panel').exists())


if __name__ == '__main__':
    unittest.main()
