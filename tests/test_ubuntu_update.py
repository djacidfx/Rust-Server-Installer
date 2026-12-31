# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""The Ubuntu Update Center against a temporary tree, a fake download server and a faked service manager."""
import base64
import contextlib
import fcntl
import hashlib
import http.client
import http.server
import io
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import threading
import time
from types import SimpleNamespace
import unittest
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'ubuntu'))
# The installer tests reuse test_ubuntu, which sits beside this file, so no PYTHONPATH is needed.
if str(ROOT / 'tests') not in sys.path:
    sys.path.insert(0, str(ROOT / 'tests'))
import rustctl as r  # noqa: E402

SOURCE = 'https://updates.example.test/update-index.json'
KEY = {name: int(value, 16) for name, value in
       json.loads((ROOT / 'tests/fixtures/update-test-key.json').read_text()).items() if name in ('n', 'e', 'd')}
TRUST = json.dumps(dict(format=1, keys=[dict(id='test-only', n=f'{KEY["n"]:x}', e=65537)], sources=[SOURCE])).encode()
EMPTY_TRUST = json.dumps(dict(format=1, keys=[], sources=[SOURCE])).encode()
MANAGER = (ROOT / 'ubuntu/rustctl.py').read_text(encoding='utf-8')
OLD_VERSION = re.search(r"^PRODUCT = '.* \| (.*)'$", MANAGER, re.M).group(1)
OLD_REVISION = r.MANAGER_REVISION
NEW = '2.0.1-rc.90'
UNITS = sorted(path.name for path in (ROOT / 'ubuntu').glob('rust-*.*') if path.suffix in ('.service', '.timer'))


def sign(data, block=None):
    """PKCS#1 v1.5 with the test key. `block` replaces the padded message, for the strictness tests."""
    size = (KEY['n'].bit_length() + 7) // 8
    if block is None:
        digest = bytes.fromhex('3031300d060960864801650304020105000420') + hashlib.sha256(data).digest()
        block = b'\x00\x01' + b'\xff' * (size - len(digest) - 3) + b'\x00' + digest
    return base64.b64encode(pow(int.from_bytes(block, 'big'), KEY['d'], KEY['n']).to_bytes(size, 'big')) + b'\n'


def manager_source(version, revision, schema=1, migrations='{}'):
    text = MANAGER.replace(f"| {OLD_VERSION}'", f"| {version}'", 1)
    text = re.sub(r'^MANAGER_REVISION = .*$', f'MANAGER_REVISION = {revision}', text, count=1, flags=re.M)
    text = re.sub(r'^CONFIG_SCHEMA = .*$', f'CONFIG_SCHEMA = {schema}', text, count=1, flags=re.M)
    return re.sub(r'^MIGRATIONS = .*$', lambda _: f'MIGRATIONS = {migrations}', text, count=1, flags=re.M)


def package_files(version=NEW, revision=OLD_REVISION + 1, schema=1, migrations='{}', trust=TRUST):
    files = {'ubuntu/rustctl.py': manager_source(version, revision, schema, migrations).encode(),
             'ubuntu/update-trust.json': trust, 'ubuntu-install.sh': b'#!/bin/bash\n',
             'LICENSE': f'licence of {version}'.encode(), 'THIRD_PARTY.md': f'third party of {version}'.encode(),
             r.HANDBOOK: f'handbook of {version}'.encode(), 'SOURCE.txt': f'Version {version}\nCommit 0\n'.encode()}
    for name in UNITS:
        files['ubuntu/' + name] = f'# {name} of {version}\n'.encode()
    return files


def build_zip(files, version=NEW, manifest=None, extra=()):
    """An archive laid out as tools/package.py lays one out. `extra` adds raw (ZipInfo or name, bytes) entries."""
    files = dict(files)
    if manifest is None:
        manifest = ''.join(f'{hashlib.sha256(blob).hexdigest()}  {name}\n' for name, blob in sorted(files.items())).encode()
    files['MANIFEST.sha256'] = manifest
    out = io.BytesIO()
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as archive:
        for name, blob in sorted(files.items()):
            archive.writestr(f'Rust-Server-Installer-{version}-ubuntu/{name}', blob)
        for name, blob in extra:
            archive.writestr(name, blob)
    return out.getvalue()


def release(version, revision, data, schema=1, restart=False):
    return dict(version=version, revision=revision, config_schema=schema, notes=f'Notes of {version}',
                notes_url='https://updates.example.test/notes',
                assets=dict(ubuntu=dict(url=f'https://updates.example.test/{version}.zip', size=len(data),
                                        sha256=hashlib.sha256(data).hexdigest(), restart_required=restart,
                                        restart_reason='The service file changed.' if restart else '')))


class Response(io.BytesIO):
    def __init__(self, data, status=200, headers=None, breaks_after=None):
        super().__init__(data)
        self.status, self.headers, self.breaks_after = status, headers or {}, breaks_after

    def read(self, size=-1):
        if self.breaks_after is not None:
            if self.tell() >= self.breaks_after:
                raise http.client.IncompleteRead(b'')
            size = min(size, self.breaks_after - self.tell())
        return super().read(size)


# Runs a manager file as the health check does, with its paths moved into the temporary tree.
HARNESS = '''
import importlib.machinery, importlib.util, os, sys
from pathlib import Path
path, base, args = sys.argv[1], Path(sys.argv[2]), sys.argv[3:]
loader = importlib.machinery.SourceFileLoader('manager_under_test', path)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(m)
m.CONFIG, m.DEFAULT_HOME, m.INSTANCES = base / 'etc', base / 'opt/rustserver', base / 'opt/rustserver-instances'
m.RUN, m.SYSTEMD, m.TOOL, m.STATE = base / 'run', base / 'systemd', base / 'bin/rustctl', base / 'state'
os.getuid = lambda: 0
m.refuse_unfinished = lambda action: None
try:
    m.main('update-center', *args)
except (ValueError, OSError, KeyError) as error:
    sys.exit(str(error))
'''


class Tree(unittest.TestCase):
    """Two installed servers with worlds, backups and private files, and a manager one revision behind NEW."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = base = Path(tmp.name).resolve()
        for name in ('etc/templates', 'run', 'systemd', 'bin', 'state', 'opt/rustserver', 'usb'):
            (base / name).mkdir(parents=True)
        (base / 'state').chmod(0o700)
        self.calls, self.states, self.requests, self.served, self.server_calls, self.sent = [], {}, [], {}, [], []
        saved = {key: getattr(r, key) for key in r.layout('default')}
        for patcher in (
                patch.multiple(r, CONFIG=base / 'etc', DEFAULT_HOME=base / 'opt/rustserver',
                               INSTANCES=base / 'opt/rustserver-instances', RUN=base / 'run', SYSTEMD=base / 'systemd',
                               TOOL=base / 'bin/rustctl', STATE=base / 'state', **saved),
                patch.object(r, 'run', self.fake_run), patch.object(r, 'unit_state', self.fake_state),
                patch.object(r, 'uc_open', self.fake_open), patch.object(r, 'uc_run_manager', self.run_manager),
                patch.object(r, 'uc_server_command', self.fake_server_command),
                patch.object(r, 'notify', self.fake_notify), patch.object(r, 'uc_boot_id', lambda: 'boot-one'),
                patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 40)),
                patch('builtins.input', self.answer), patch.dict(os.environ)):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.addCleanup(os.umask, os.umask(0o077))
        quiet = contextlib.redirect_stdout(io.StringIO())
        self.output = quiet.__enter__()
        self.addCleanup(quiet.__exit__, None, None, None)
        self.answers = None
        r.select('default')
        r.TOOL.write_text(manager_source(OLD_VERSION, OLD_REVISION), encoding='utf-8')
        r.TOOL.chmod(0o755)
        for name in UNITS:
            if '@' in name:
                (r.CONFIG / 'templates' / name).write_text(f'old template {name}')
            (r.SYSTEMD / name).write_text(f'old {name}')
        (r.CONFIG / 'update-trust.json').write_bytes(TRUST)
        (r.CONFIG / 'LICENSE').write_text('old licence')
        defaults = {key: field[1] for key, field in r.FIELDS.items()}
        configs = {'default': defaults,
                   'second': dict(defaults, identity='second', port='28025', queryport='28027', rcon='28026')}
        for name, c in configs.items():
            item = r.layout(name)
            item['SETTINGS'].parent.mkdir(parents=True, exist_ok=True)
            item['SETTINGS'].write_text(json.dumps(c, indent=2) + '\n')
            (item['SETTINGS'].parent / 'notify.json').write_text(json.dumps(dict(url='https://hooks.example.test/secret')))
            (item['SETTINGS'].parent / 'wipes.json').write_text('{"plan": 1}')
            world = item['GAME'] / 'server' / c['identity']
            (world / 'cfg').mkdir(parents=True)
            (world / 'map.sav').write_bytes(os.urandom(512))
            (world / 'cfg/server.cfg').write_text('rcon.password "private"\n')
            (world / 'cfg/users.cfg').write_text('ownerid 76561198000000001 "" ""\n')
            (item['GAME'] / 'oxide/data').mkdir(parents=True)
            (item['GAME'] / 'oxide/data/plugin.json').write_text('{}')
            (item['BACKUPS'] / 'one').mkdir(parents=True)
            (item['BACKUPS'] / 'one/map.sav').write_bytes(os.urandom(256))
        self.data_before = self.data()
        self.managed_before = self.managed()

    def fake_run(self, *args, **kwargs):
        self.calls.append(args)
        return SimpleNamespace(stdout='', returncode=0)

    def fake_state(self, unit):
        return self.states.get(unit, 'inactive')

    def fake_server_command(self, name, action):
        self.server_calls.append((name, action))
        self.states[r.layout(name)['UNIT']] = 'inactive' if action == 'stop' else 'active'

    def fake_notify(self, event):
        self.sent.append(event)
        return True

    def fake_open(self, url, headers):
        self.requests.append((url, headers))
        found = self.served.get(url)
        if found is None:
            raise urllib.error.URLError('not served')
        if callable(found):
            return found(headers)
        if 'Range' in headers:
            start = int(re.fullmatch(r'bytes=(\d+)-', headers['Range']).group(1))
            return Response(found[start:], 206, {'Content-Range': f'bytes {start}-{len(found) - 1}/{len(found)}'})
        return Response(found)

    def run_manager(self, path, *args):
        return subprocess.run([sys.executable, '-B', '-I', '-c', HARNESS, str(path), str(self.base), *args],
                              capture_output=True, text=True, timeout=60)

    def answer(self, prompt=''):
        if self.answers is not None:
            return self.answers.pop(0)
        match = re.fullmatch(r'Type (.*) to continue: ', prompt)
        return match.group(1) if match else ''

    def data(self):
        """Every byte of everything an update must never touch."""
        found = {}
        for root in (self.base / 'opt',):
            for path in sorted(root.rglob('*')):
                if path.is_file():
                    found[str(path)] = path.read_bytes()
        for name in ('default', 'second'):
            folder = r.layout(name)['SETTINGS'].parent
            for file in ('settings.json', 'notify.json', 'wipes.json'):
                found[str(folder / file)] = (folder / file).read_bytes()
        return found

    def managed(self):
        """Contents and modes of the management files."""
        paths = [r.TOOL, *r.SYSTEMD.glob('rust-*'), *(r.CONFIG / 'templates').iterdir(),
                 *(r.CONFIG / name for name in (*r.UC_DOCUMENTS, 'update-trust.json'))]
        return {str(path): (path.read_bytes(), stat.S_IMODE(path.stat().st_mode))
                for path in paths if path.is_file()}

    def publish(self, releases, sequence=5, channels=None, source=SOURCE, expires='2099-01-01T00:00:00Z',
                next_source=None, archives=(), **overrides):
        index = dict(format=1, product='wildcat-rust-server-installer', sequence=sequence,
                     published='2026-01-01T00:00:00Z', expires=expires, next_source=next_source,
                     channels=channels or dict(stable=None, recommended=releases[-1]['version'] if releases else None,
                                               beta=None, alpha=None), releases=releases)
        index.update(overrides)
        data = json.dumps(index).encode()
        self.served[source], self.served[source + '.sig'] = data, sign(data)
        for item, blob in zip(releases, archives):
            self.served[item['assets']['ubuntu']['url']] = blob
        return data

    def offer(self, restart=False, **kwargs):
        data = build_zip(package_files(**kwargs))
        item = release(NEW, OLD_REVISION + 1, data, kwargs.get('schema', 1), restart)
        self.publish([item], archives=[data])
        return item, data

    def command(self, *args):
        return r.uc_command(args)

    def refused(self, text, *args):
        with self.assertRaises(ValueError) as caught:
            self.command(*(args or ('install',)))
        self.assertIn(text, str(caught.exception))
        return str(caught.exception)

    def assert_unchanged(self):
        self.assertEqual(self.managed(), self.managed_before)
        self.assertEqual(self.data(), self.data_before)
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())
        self.assertFalse((r.CONFIG / 'update/previous').exists())
        self.assertEqual(list(self.base.rglob('.*.rsi-update')), [])

    def assert_updated(self):
        files = package_files()
        self.assertEqual(r.TOOL.read_bytes(), files['ubuntu/rustctl.py'])
        self.assertEqual(stat.S_IMODE(r.TOOL.stat().st_mode), 0o755)
        for name in UNITS:
            self.assertEqual((r.SYSTEMD / name).read_bytes(), files['ubuntu/' + name], name)
            if '@' in name:
                self.assertEqual((r.CONFIG / 'templates' / name).read_bytes(), files['ubuntu/' + name], name)
        for name in r.UC_DOCUMENTS:
            self.assertEqual((r.CONFIG / name).read_bytes(), files[name], name)
        self.assertEqual(self.data(), self.data_before)


class Success(Tree):
    def test_update_replaces_management_files_and_nothing_else(self):
        self.offer()
        self.command('install')
        self.assert_updated()
        self.assertIn(('systemctl', 'daemon-reload'), self.calls)
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())
        self.assertFalse((r.CONFIG / 'update/transaction').exists())
        meta = json.loads((r.CONFIG / 'update/previous/meta.json').read_text())
        self.assertEqual((meta['from_version'], meta['version']), (OLD_VERSION, NEW))
        self.assertEqual(list(r.uc_staging().iterdir()), [])
        self.assertEqual(stat.S_IMODE((r.CONFIG / 'update').stat().st_mode), 0o700)
        self.assertEqual(list(self.base.rglob('.*.rsi-update')), [])
        self.command('history')
        self.assertIn(f'Installed {NEW}', self.output.getvalue())
        self.assertIn('No world, setting or backup was changed.', self.output.getvalue())

    def test_several_running_servers_are_never_stopped_started_or_restarted(self):
        self.states.update({'rust-dedicated.service': 'active', 'rust-dedicated@second.service': 'active'})
        self.offer()
        self.command('install')
        self.assert_updated()
        self.assertEqual(self.server_calls, [])
        self.assertEqual(self.calls, [('systemctl', 'daemon-reload')])
        self.assertEqual(self.states, {'rust-dedicated.service': 'active', 'rust-dedicated@second.service': 'active'})

    def test_new_files_are_added_and_templates_stay_out_of_systemd_without_a_second_server_unit(self):
        for name in UNITS:
            if '@' in name or name.startswith('rust-manager-update'):
                (r.SYSTEMD / name).unlink()
        self.offer()
        self.command('install')
        self.assertTrue((r.SYSTEMD / 'rust-manager-update.timer').is_file())
        self.assertFalse((r.SYSTEMD / 'rust-dedicated@.service').exists())
        self.command('rollback')
        self.assertFalse((r.SYSTEMD / 'rust-manager-update.timer').exists())

    def test_without_confirmation_nothing_is_downloaded(self):
        item, _ = self.offer()
        self.answers = ['yes']
        self.refused('Cancelled')
        self.assertNotIn(item['assets']['ubuntu']['url'], [url for url, _ in self.requests])
        self.assert_unchanged()

    def test_version_skipping(self):
        data = build_zip(package_files(revision=OLD_REVISION + 7))
        between = [release(f'2.0.1-rc.{80 + n}', OLD_REVISION + 1 + n, b'x') for n in range(3)]
        self.publish([*between, release(NEW, OLD_REVISION + 7, data)])
        self.served[f'https://updates.example.test/{NEW}.zip'] = data
        self.command('install')
        self.assertEqual(r.uc_installed()['revision'], OLD_REVISION + 7)
        self.assertEqual([url for url, _ in self.requests if url.endswith('.zip')], [f'https://updates.example.test/{NEW}.zip'])

    def test_a_process_running_the_old_manager_keeps_working(self):
        # What a supervisor does: the code was loaded before the update and is used after it.
        code = ('import importlib.machinery, importlib.util, sys\n'
                'loader = importlib.machinery.SourceFileLoader("old", sys.argv[1])\n'
                'm = importlib.util.module_from_spec(importlib.util.spec_from_loader("old", loader))\n'
                'loader.exec_module(m)\n'
                'held = open(sys.argv[1], "rb")\n'
                'print("ready", flush=True)\n'
                'sys.stdin.readline()\n'
                'print(m.MANAGER_REVISION, m.valid("port", "28015"), m.uc_identity(held.read())["revision"])\n')
        child = subprocess.Popen([sys.executable, '-B', '-I', '-c', code, str(r.TOOL)], text=True,
                                 stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        try:
            self.assertEqual(child.stdout.readline(), 'ready\n')
            inode = r.TOOL.stat().st_ino
            self.offer()
            self.command('install')
            self.assertNotEqual(r.TOOL.stat().st_ino, inode, 'the manager must be replaced by rename, not rewritten')
            out, _ = child.communicate('\n', timeout=30)
        finally:
            child.kill()
        self.assertEqual(out, f'{OLD_REVISION} True {OLD_REVISION}\n')


class Signatures(Tree):
    def altered(self, change):
        self.offer()
        change(self.served)
        message = self.refused('Nothing was changed')
        self.assertFalse([url for url, _ in self.requests if url.endswith('.zip')])
        self.assert_unchanged()
        return message

    def test_altered_index(self):
        def change(served):
            served[SOURCE] = served[SOURCE].replace(b'"revision"', b'"revision" ')
        self.assertIn('not signed by a trusted key', self.altered(change))

    def test_garbage_and_oversized_signatures(self):
        for value in (b'not base64!!', base64.b64encode(b'\x01' * 384), b'', base64.b64encode(b'\xff' * 384), b'A' * 5000):
            self.altered(lambda served: served.update({SOURCE + '.sig': value}))

    def test_oversized_index(self):
        self.offer()
        self.served[SOURCE] = b' ' * ((1 << 20) + 1)
        self.refused('larger than allowed')

    def test_only_the_exact_padded_block_is_accepted(self):
        data = b'index bytes'
        key = dict(n=KEY['n'], e=65537)
        info = bytes.fromhex('3031300d060960864801650304020105000420')
        digest = hashlib.sha256(data).digest()
        good = info + digest
        no_null = bytes.fromhex('302f300b0609608648016503040201' + '0420') + digest
        blocks = {
            'short padding with trailing garbage': b'\x00\x01' + b'\xff' * 8 + b'\x00' + good + b'\x00' * (384 - 11 - len(good)),
            'block type 2': b'\x00\x02' + b'\xff' * (381 - len(good)) + b'\x00' + good,
            'non-ff padding': b'\x00\x01' + b'\xfe' + b'\xff' * (380 - len(good)) + b'\x00' + good,
            'DigestInfo without NULL': b'\x00\x01' + b'\xff' * (381 - len(no_null)) + b'\x00' + no_null,
            'bare hash': b'\x00\x01' + b'\xff' * (381 - 32) + b'\x00' + digest,
        }
        raw = lambda text: base64.b64decode(text)
        self.assertTrue(r.uc_signed_by(data, raw(sign(data)), key))
        self.assertFalse(r.uc_signed_by(data + b'.', raw(sign(data)), key))
        self.assertFalse(r.uc_signed_by(data, raw(sign(data))[1:], key))
        self.assertFalse(r.uc_signed_by(data, raw(sign(data)) + b'\x00', key))
        self.assertFalse(r.uc_signed_by(data, KEY['n'].to_bytes(384, 'big'), key))
        for name, block in blocks.items():
            self.assertFalse(r.uc_signed_by(data, raw(sign(data, block)), key), name)

    def test_signature_is_checked_before_the_index_is_parsed(self):
        self.offer()
        self.served[SOURCE] = b'{ not json'
        self.refused('not signed by a trusted key')

    def test_short_keys_and_other_exponents_are_not_trusted(self):
        for key in (dict(id='short', n=f'{(1 << 2047) + 1:x}', e=65537), dict(id='e3', n=f'{KEY["n"]:x}', e=3),
                    dict(id='bool', n=f'{KEY["n"]:x}', e=True)):
            (r.CONFIG / 'update-trust.json').write_text(json.dumps(dict(format=1, keys=[key], sources=[SOURCE])))
            with self.assertRaises(ValueError):
                r.uc_trust()

    def test_any_of_several_trusted_keys_may_sign(self):
        other = dict(id='other', n=f'{(1 << 3071) + 12345:x}', e=65537)
        (r.CONFIG / 'update-trust.json').write_text(json.dumps(dict(
            format=1, keys=[other, json.loads(TRUST)['keys'][0]], sources=[SOURCE])))
        self.offer()
        self.command('check')
        self.assertIn(NEW, self.output.getvalue())


class FailClosed(Tree):
    def test_published_verification_keys_and_source(self):
        data = (ROOT / 'ubuntu/update-trust.json').read_bytes()
        self.assertEqual(data, (ROOT / 'windows/update-trust.json').read_bytes())
        config = json.loads(data)
        self.assertEqual(set(config), {'format', 'keys', 'sources'})
        for key in config['keys']:
            self.assertEqual(set(key), {'id', 'n', 'e'})
        keys, sources = r.uc_trust_data(data)
        self.assertEqual(sources, [r.UC_SOURCE, 'https://wildcatstudio.us/rust-server-installer/update/v1/update-index.json'])
        self.assertEqual([key['id'] for key in keys], ['wildcat-1', 'wildcat-2'])
        self.assertEqual([hashlib.sha256(key['n'].to_bytes(384, 'big')).hexdigest() for key in keys], [
            '4e4b081f740c0b84b148796d3eafb747a0b24344065a96d1ececeb5b944f1c6a',
            'e1411fe6b9385fe5f422a60cc9cd8556d330c870f7922b79ee4bb02ccfe264bb',
        ])

    def test_published_keys_reject_the_test_signer(self):
        self.offer()
        (r.CONFIG / 'update-trust.json').write_bytes((ROOT / 'ubuntu/update-trust.json').read_bytes())
        with self.assertRaisesRegex(ValueError, 'not signed by a trusted key'):
            r.uc_verify_index(self.served[SOURCE], self.served[SOURCE + '.sig'])
        self.assertEqual(self.requests, [])

    def test_no_keys_refuses_online_and_offline_without_any_request(self):
        item, data = self.offer()
        (r.CONFIG / 'update-trust.json').write_bytes(EMPTY_TRUST)
        self.managed_before = self.managed()
        (self.base / 'usb/update.zip').write_bytes(data)
        for args in (('check',), ('install',), ('notes',), ('from', str(self.base / 'usb/update.zip')),
                     ('schedule', '05:00'), ('auto', 'on')):
            self.refused('no update signing key', *args)
        self.assertEqual(self.requests, [])
        self.assert_unchanged()

    def test_missing_trust_file(self):
        (r.CONFIG / 'update-trust.json').unlink()
        self.managed_before = self.managed()
        self.refused('is missing')
        self.assertEqual(self.requests, [])

    def test_status_history_and_diagnose_need_no_network(self):
        for action in ('status', 'history', 'diagnose', 'channel', 'schedule', 'auto', 'notifications'):
            self.command(action)
        self.assertEqual(self.requests, [])
        self.assertIn(OLD_VERSION, self.output.getvalue())


class IndexRules(Tree):
    def test_replay(self):
        item, data = self.offer()
        self.command('check')
        self.publish([item], sequence=4)
        self.refused('older than one already accepted')
        self.assert_unchanged()

    def test_sequence_round_trip_at_windows_limit(self):
        item, _ = self.offer()
        self.publish([item], sequence=(1 << 63) - 1)
        self.command('check')
        self.assertEqual(r.uc_sequence(), (1 << 63) - 1)
        self.command('check')
        self.publish([item], sequence=10**18)
        self.refused('older than one already accepted')

    def test_unsupported_sequence_cannot_poison_replay_state(self):
        item, _ = self.offer()
        self.command('check')
        self.publish([item], sequence=1 << 63)
        self.refused('sequence')
        self.assertEqual(r.uc_sequence(), 5)
        (r.CONFIG / 'update/sequence').write_text(str(1 << 63))
        self.publish([item], sequence=6)
        self.refused('damaged')

    def test_same_sequence_is_accepted_again(self):
        self.offer()
        self.command('check')
        self.command('check')

    def test_damaged_sequence_record_refuses(self):
        self.offer()
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/sequence').write_text('??')
        self.refused('damaged')

    def test_expired(self):
        item, data = self.offer()
        self.publish([item], expires='2020-01-01T00:00:00Z', next_source='https://elsewhere.example.test/i.json')
        self.refused('expired')
        self.assertIsNone(r.uc_settings()['source'])
        self.assert_unchanged()

    def test_fields_and_types(self):
        data = build_zip(package_files())
        good = release(NEW, OLD_REVISION + 1, data)

        def with_release(**changes):
            return dict(releases=[dict(good, **changes)])

        def with_asset(**changes):
            return dict(releases=[dict(good, assets=dict(ubuntu=dict(good['assets']['ubuntu'], **changes)))])

        cases = [dict(format=2), dict(format=True), dict(product='something-else'), dict(sequence='5'), dict(sequence=True),
                 dict(expires='soon'), dict(published=None), dict(next_source='http://insecure.example.test/'),
                 dict(channels=dict(stable=None)), dict(channels=dict(stable=None, recommended='9.9.9', beta=None, alpha=None)),
                 dict(releases={}), dict(releases=[good, good]), with_release(revision='12'), with_release(config_schema=None),
                 with_release(notes='x' * 4001), with_release(notes_url='http://insecure.example.test/'),
                 with_release(assets=[]), with_asset(url='http://insecure.example.test/a.zip'),
                 with_asset(url='https://user@evil.example.test/a.zip'), with_asset(size=-1), with_asset(sha256='abc'),
                 with_asset(restart_required='no'), with_asset(restart_reason=None)]
        for case in cases:
            index = dict(format=1, product='wildcat-rust-server-installer', sequence=5, published='2026-01-01T00:00:00Z',
                         expires='2099-01-01T00:00:00Z', next_source=None,
                         channels=dict(stable=None, recommended=NEW, beta=None, alpha=None), releases=[good])
            index.update(case)
            raw = json.dumps(index).encode()
            self.served[SOURCE], self.served[SOURCE + '.sig'] = raw, sign(raw)
            with self.subTest(case=str(case)[:200]):
                self.refused('not usable' if 'expires' not in case and 'published' not in case else 'invalid date')
        self.assertFalse(os.path.lexists(r.CONFIG / 'update/sequence'))

    def test_next_source_is_recorded_and_used(self):
        item, data = self.offer()
        moved = 'https://new-home.example.test/index.json'
        self.publish([item], next_source=moved)
        self.command('check')
        self.assertEqual(r.uc_settings()['source'], moved)
        self.assertIn(moved, (r.CONFIG / 'update/history.jsonl').read_text())
        self.publish([item], sequence=6, source=moved)
        self.requests.clear()
        self.command('check')
        self.assertEqual([url for url, _ in self.requests], [moved, moved + '.sig'])

    def test_unreachable_saved_source_falls_back_to_the_trusted_one(self):
        self.offer()
        r.uc_save(source='https://gone.example.test/index.json')
        self.command('check')
        self.assertIn(NEW, self.output.getvalue())

    def test_latest_release_endpoint_is_never_asked(self):
        self.offer()
        self.command('install')
        self.assertFalse([url for url, _ in self.requests if 'latest' in url or 'api.github.com' in url])

    def test_redirects_away_from_https_are_refused(self):
        with self.assertRaises(ValueError):
            r.HttpsOnly().redirect_request(None, None, 302, '', {}, 'http://insecure.example.test/')


class Channels(Tree):
    def setUp(self):
        super().setUp()
        self.data_new = build_zip(package_files())
        beta_version = '2.0.1-beta.90'
        self.beta = build_zip(package_files(version=beta_version, revision=OLD_REVISION + 2), version=beta_version)
        self.releases = [release(NEW, OLD_REVISION + 1, self.data_new), release(beta_version, OLD_REVISION + 2, self.beta),
                         release('1.0.0', OLD_REVISION - 1, b'old')]
        self.publish(self.releases, channels=dict(stable=None, recommended=NEW, beta=beta_version, alpha='1.0.0'),
                     archives=[self.data_new, self.beta, b'old'])

    def test_default_is_recommended(self):
        self.command('install')
        self.assertEqual(r.uc_installed()['version'], NEW)

    def test_chosen_channel(self):
        self.command('channel', 'beta')
        self.command('install')
        self.assertEqual(r.uc_installed()['version'], '2.0.1-beta.90')
        self.assertEqual(r.uc_settings()['channel'], 'beta')

    def test_empty_channel_does_nothing(self):
        self.command('channel', 'stable')
        self.command('install')
        self.assertIn('no release at the moment', self.output.getvalue())
        self.assert_unchanged()

    def test_channel_that_is_not_newer_does_nothing(self):
        self.command('channel', 'alpha')
        self.command('install')
        self.assertIn('not newer', self.output.getvalue())
        self.assert_unchanged()

    def test_manual_choice(self):
        self.command('install', '2.0.1-beta.90')
        self.assertEqual(r.uc_installed()['revision'], OLD_REVISION + 2)

    def test_downgrade_is_refused(self):
        self.refused('Downgrades are refused', 'install', '1.0.0')
        self.assert_unchanged()

    def test_unlisted_version(self):
        self.refused('not listed', 'install', '9.9.9')

    def test_unknown_channel(self):
        self.refused('Channels:', 'channel', 'nightly')

    def test_notes(self):
        self.command('notes')
        self.assertIn(f'Notes of {NEW}', self.output.getvalue())
        self.command('notes', '2.0.1-beta.90')
        self.assertIn('Notes of 2.0.1-beta.90', self.output.getvalue())
        self.assert_unchanged()


class Downloads(Tree):
    def test_bad_checksum(self):
        item, data = self.offer()
        self.served[item['assets']['ubuntu']['url']] = data[:-1] + bytes([data[-1] ^ 1])
        self.refused('does not match the SHA-256')
        self.assertEqual(list(r.uc_staging().iterdir()), [])
        self.assert_unchanged()

    def test_more_bytes_than_signed(self):
        item, data = self.offer()
        self.served[item['assets']['ubuntu']['url']] = data + b'more'
        self.refused('larger than the signed size')
        self.assert_unchanged()

    def test_interrupted_download_resumes(self):
        item, data = self.offer()
        url = item['assets']['ubuntu']['url']
        self.served[url] = lambda headers: Response(data, breaks_after=1000)
        self.refused('run the same command again to resume')
        partial = r.uc_staging() / (item['assets']['ubuntu']['sha256'] + '.zip.partial')
        self.assertEqual(partial.stat().st_size, 1000)
        self.assert_unchanged()
        self.served[url] = data
        self.requests.clear()
        self.command('install')
        self.assertIn((url, {'Range': 'bytes=1000-'}), self.requests)
        self.assert_updated()

    def test_short_answer_keeps_what_arrived(self):
        item, data = self.offer()
        self.served[item['assets']['ubuntu']['url']] = data[:500]
        self.refused('interrupted')
        self.assertEqual((r.uc_staging() / (item['assets']['ubuntu']['sha256'] + '.zip.partial')).stat().st_size, 500)

    def test_a_server_that_ignores_the_range_starts_over(self):
        item, data = self.offer()
        url = item['assets']['ubuntu']['url']
        self.served[url] = data[:500]
        self.refused('interrupted')
        self.served[url] = lambda headers: Response(data)
        self.command('install')
        self.assert_updated()

    def test_wrong_range_in_the_answer(self):
        item, data = self.offer()
        url = item['assets']['ubuntu']['url']
        self.served[url] = data[:500]
        self.refused('interrupted')
        self.served[url] = lambda headers: Response(data[7:], 206, {'Content-Range': 'bytes 7-9/10'})
        self.refused('wrong range')
        self.assert_unchanged()

    def test_unsatisfiable_range_starts_over(self):
        item, data = self.offer()
        url = item['assets']['ubuntu']['url']
        self.served[url] = data[:500]
        self.refused('interrupted')

        failed = Response(b'unsatisfiable')

        def answer(headers):
            if headers:
                raise urllib.error.HTTPError(url, 416, 'range', {}, failed)
            self.assertTrue(failed.closed, 'close the error response before retrying')
            return Response(data)
        self.served[url] = answer
        self.command('install')
        self.assert_updated()

    def test_http_error_on_full_retry_closes_both_responses(self):
        item, data = self.offer()
        url = item['assets']['ubuntu']['url']
        self.served[url] = data[:500]
        self.refused('interrupted')
        errors = [Response(b'range'), Response(b'temporarily unavailable')]

        def answer(headers):
            code, body = (416, errors[0]) if headers else (503, errors[1])
            raise urllib.error.HTTPError(url, code, 'unavailable', {}, body)
        self.served[url] = answer
        self.refused('interrupted')
        self.assertTrue(all(response.closed for response in errors))
        self.assert_unchanged()

    def test_low_disk_space(self):
        item, data = self.offer()
        with patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 20)):
            self.refused('Not enough free disk space')
        self.assertFalse([url for url, _ in self.requests if url.endswith('.zip')])
        self.assert_unchanged()

    def test_low_disk_space_before_extraction(self):
        self.offer()
        with patch.object(r.shutil, 'disk_usage', side_effect=[SimpleNamespace(free=1 << 40), SimpleNamespace(free=0)]):
            self.refused('Not enough free disk space')
        self.assert_unchanged()


class Mirrors(Tree):
    """An asset may list fallback download addresses. The signed size and SHA-256 are the only authority."""
    MIRROR_ONE = 'https://mirror.example.test/one/update.zip'
    MIRROR_TWO = 'https://mirror.example.test/two/update.zip'

    def setUp(self):
        super().setUp()
        self.data_zip = build_zip(package_files())
        self.item = release(NEW, OLD_REVISION + 1, self.data_zip)
        self.url = self.item['assets']['ubuntu']['url']
        self.item['assets']['ubuntu']['mirrors'] = [self.MIRROR_ONE, self.MIRROR_TWO]
        self.publish([self.item], archives=[self.data_zip])
        self.served[self.MIRROR_ONE] = self.served[self.MIRROR_TWO] = self.data_zip

    def history(self):
        return (r.uc_folder() / 'history.jsonl').read_text()

    def asked(self):
        return [url for url, _ in self.requests if url.endswith('.zip')]

    def staging_is_empty(self):
        self.assertEqual(list(r.uc_staging().iterdir()), [])

    def test_the_primary_is_used_first_and_recorded(self):
        self.command('install')
        self.assert_updated()
        self.assertEqual(self.asked(), [self.url])
        self.assertIn(f'The archive came from {self.url}.', self.history())

    def test_a_mirror_delivers_when_the_primary_fails(self):
        del self.served[self.url]
        self.command('install')
        self.assert_updated()
        self.assertEqual(self.asked(), [self.url, self.MIRROR_ONE])
        self.assertIn(f'The archive came from {self.MIRROR_ONE}.', self.history())
        self.assertIn(f'The download from {self.url} failed', self.history())
        self.staging_is_empty()

    def test_a_primary_error_status_falls_back(self):
        def failing(headers):
            raise urllib.error.HTTPError(self.url, 503, 'unavailable', {}, io.BytesIO(b'down'))
        self.served[self.url] = failing
        self.command('install')
        self.assert_updated()
        self.assertEqual(self.asked(), [self.url, self.MIRROR_ONE])

    def test_wrong_bytes_at_each_address_in_turn(self):
        self.served[self.url] = self.data_zip[:-1] + bytes([self.data_zip[-1] ^ 1])
        self.served[self.MIRROR_ONE] = self.data_zip + b'more'
        self.served[self.MIRROR_TWO] = self.data_zip[:500]
        message = self.refused('any of its signed addresses')
        for text in (self.url, self.MIRROR_ONE, self.MIRROR_TWO, 'does not match the SHA-256', 'larger than the signed size',
                     'interrupted'):
            self.assertIn(text, message)
        self.assertEqual(self.asked(), [self.url, self.MIRROR_ONE, self.MIRROR_TWO])
        self.assert_unchanged()
        self.staging_is_empty()
        self.served[self.MIRROR_TWO] = self.data_zip
        self.command('install')
        self.assert_updated()
        self.assertIn(f'The archive came from {self.MIRROR_TWO}.', self.history())

    def test_wrong_bytes_then_a_good_mirror(self):
        self.served[self.url] = self.data_zip[:-1] + bytes([self.data_zip[-1] ^ 1])
        self.command('install')
        self.assert_updated()
        self.assertIn(f'The archive came from {self.MIRROR_ONE}.', self.history())

    def test_a_mirror_starts_from_zero_after_a_broken_download(self):
        self.served[self.url] = lambda headers: Response(self.data_zip, breaks_after=1000)
        self.command('install')
        self.assert_updated()
        mirror = [headers for url, headers in self.requests if url == self.MIRROR_ONE]
        self.assertEqual(mirror, [{}])

    def test_what_one_address_left_is_not_continued_from_another(self):
        self.served[self.url] = lambda headers: Response(self.data_zip, breaks_after=1000)
        self.served[self.MIRROR_ONE] = lambda headers: Response(self.data_zip, breaks_after=700)
        self.served[self.MIRROR_TWO] = lambda headers: Response(self.data_zip, breaks_after=300)
        self.refused('any of its signed addresses')
        self.assertEqual([headers for url, headers in self.requests if url != SOURCE and url.endswith('.zip')], [{}, {}, {}])
        self.staging_is_empty()

    def test_all_fail_reports_each_address_and_leaves_nothing(self):
        for url in (self.url, self.MIRROR_ONE):
            del self.served[url]
        self.served[self.MIRROR_TWO] = b''
        message = self.refused('Nothing was changed')
        for text in (self.url, self.MIRROR_ONE, self.MIRROR_TWO, 'not served'):
            self.assertIn(text, message)
        self.assert_unchanged()
        self.staging_is_empty()
        self.assertIn('failed', self.history())
        self.assertNotIn('The archive came from', self.history())

    def test_a_mirror_cannot_override_the_signed_size_or_hash(self):
        del self.served[self.url]
        other = build_zip(package_files(version='9.9.9'), version='9.9.9')
        for blob in (other, bytes(len(self.data_zip)), self.data_zip[:-1] + b'x'):
            self.served[self.MIRROR_ONE] = self.served[self.MIRROR_TWO] = blob
            self.refused('any of its signed addresses')
            self.assert_unchanged()
            self.staging_is_empty()

    def test_a_good_archive_with_the_wrong_version_is_refused_whichever_address_gave_it(self):
        wrong = build_zip(package_files(version='2.0.1-rc.91'), version='2.0.1-rc.91')
        item = release(NEW, OLD_REVISION + 1, wrong)
        item['assets']['ubuntu']['mirrors'] = [self.MIRROR_ONE]
        self.publish([item], sequence=6)
        del self.served[item['assets']['ubuntu']['url']]
        self.served[self.MIRROR_ONE] = wrong
        self.refused('SOURCE.txt')
        self.assert_unchanged()

    def test_a_bad_index_is_never_followed_to_a_mirror(self):
        self.served[SOURCE + '.sig'] = sign(b'other')
        self.refused('No usable update index')
        self.assertEqual(self.asked(), [])

    def test_a_kept_verified_copy_is_named_in_the_history(self):
        self.served[self.url] = lambda headers: Response(self.data_zip, breaks_after=1000)
        del self.served[self.MIRROR_ONE], self.served[self.MIRROR_TWO]
        self.refused('any of its signed addresses')
        target = r.uc_staging() / (self.item['assets']['ubuntu']['sha256'] + '.zip')
        target.write_bytes(self.data_zip)
        self.requests.clear()
        self.command('install')
        self.assert_updated()
        self.assertEqual(self.asked(), [])
        self.assertIn('a verified copy kept from an earlier download', self.history())

    def test_an_index_without_mirrors_behaves_as_before(self):
        item = release(NEW, OLD_REVISION + 1, self.data_zip)
        self.publish([item], sequence=6, archives=[self.data_zip])
        self.assertNotIn('mirrors', item['assets']['ubuntu'])
        self.served[item['assets']['ubuntu']['url']] = self.data_zip[:500]
        self.refused('run the same command again to resume')
        self.assertEqual((r.uc_staging() / (item['assets']['ubuntu']['sha256'] + '.zip.partial')).stat().st_size, 500)

    def test_an_offline_install_ignores_mirrors(self):
        folder = self.base / 'usb'
        (folder / 'update.zip').write_bytes(self.data_zip)
        index = self.publish([self.item])
        (folder / 'update-index.json').write_bytes(index)
        (folder / 'update-index.json.sig').write_bytes(sign(index))
        self.requests.clear()
        self.command('from', str(folder / 'update.zip'))
        self.assert_updated()
        self.assertEqual(self.requests, [])
        self.assertIn('The archive came from a local file.', self.history())

    @staticmethod
    def mirror_cases():
        """The cases the Windows tests read too, from one file."""
        text = (ROOT / 'tests/fixtures/update-mirror-cases.json').read_text()
        return json.loads(text.replace('@PRIMARY@', 'https://updates.example.test/u.zip'))

    @classmethod
    def invalid_mirror_lists(cls):
        return cls.mirror_cases()['invalid']

    def indexed(self, mirrors):
        asset = dict(INDEX['releases'][0]['assets']['ubuntu'], mirrors=mirrors)
        return dict(INDEX, releases=[dict(INDEX['releases'][0], assets=dict(ubuntu=asset))])

    def test_the_manager_refuses_invalid_mirror_fields(self):
        for name, mirrors in self.invalid_mirror_lists().items():
            with self.subTest(name), self.assertRaisesRegex(ValueError, 'asset mirrors'):
                r.uc_parse_index(json.dumps(self.indexed(mirrors)).encode())
        for mirrors in self.mirror_cases()['valid']:
            parsed = r.uc_parse_index(json.dumps(self.indexed(mirrors)).encode())
            self.assertEqual(parsed['releases'][0]['assets']['ubuntu']['mirrors'], mirrors)
        r.uc_parse_index(json.dumps(INDEX).encode())

    def test_mirrors_spelled_with_capitals_are_refused_by_the_manager(self):
        for key in self.mirror_cases()['capitals']:
            asset = dict(INDEX['releases'][0]['assets']['ubuntu'], **{key: ['https://m.example.test/a']})
            index = dict(INDEX, releases=[dict(INDEX['releases'][0], assets=dict(ubuntu=asset))])
            with self.subTest(key), self.assertRaisesRegex(ValueError, 'asset mirrors'):
                r.uc_parse_index(json.dumps(index).encode())

    def test_the_time_for_all_addresses_together_is_bounded(self):
        clock = [0.0]
        self.assertEqual(r.UC_DOWNLOAD_SECONDS, 1800)

        def slow(headers):
            clock[0] += 2000
            return Response(self.data_zip)
        self.served[self.url] = slow
        with patch.object(r, 'uc_clock', lambda: clock[0]):
            message = self.refused('any of its signed addresses')
        self.assertIn('ran out', message)
        self.assertIn(f'{self.MIRROR_ONE}: not tried', message)
        self.assertEqual(self.asked(), [self.url])
        self.assert_unchanged()
        self.staging_is_empty()

    def test_a_single_address_has_no_overall_time_limit(self):
        item = release(NEW, OLD_REVISION + 1, self.data_zip)
        self.publish([item], sequence=6, archives=[self.data_zip])
        clock = [0.0]

        def slow(headers):
            clock[0] += 10**6
            return Response(self.data_zip)
        self.served[item['assets']['ubuntu']['url']] = slow
        with patch.object(r, 'uc_clock', lambda: clock[0]):
            self.command('install')
        self.assert_updated()

    def test_control_characters_from_a_server_never_reach_the_message(self):
        def failing(headers):
            raise urllib.error.HTTPError(self.url, 503, 'down\x1b[31m\x07red' + 'x' * 300, {}, io.BytesIO(b''))
        self.served[self.url] = failing
        del self.served[self.MIRROR_ONE], self.served[self.MIRROR_TWO]
        message = self.refused('any of its signed addresses')
        self.assertNotIn('\x1b', message)
        self.assertNotIn('\x07', message)
        self.assertLess(len(message), 1500)
        self.assertNotIn('\x1b', self.history())

    def test_an_unlisted_index_refusal_names_nothing_else(self):
        self.served[SOURCE] = json.dumps(self.indexed(['http://m.example.test/a'])).encode()
        self.served[SOURCE + '.sig'] = sign(self.served[SOURCE])
        self.refused('No usable update index', 'check')

    def test_end_to_end_over_local_sockets(self):
        """Two real local servers behind the harness transport: the primary is down, the mirror serves with ranges."""
        archive = self.data_zip
        seen = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                seen.append((self.server.name, self.path))
                if self.server.name == 'primary':
                    self.send_error(503)
                    return
                body = archive
                self.send_response(200)
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        servers = {}
        for name in ('primary', 'mirror'):
            server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
            server.name = name
            threading.Thread(target=server.serve_forever, daemon=True).start()
            self.addCleanup(server.server_close)
            self.addCleanup(server.shutdown)
            servers[name] = server.server_address[1]
        item = release(NEW, OLD_REVISION + 1, archive)
        item['assets']['ubuntu'].update(url='https://primary.example.test/u.zip', mirrors=['https://mirror.example.test/u.zip'])
        self.publish([item])
        index_requests = []

        def local_open(url, headers):
            parts = urllib.parse.urlsplit(url)
            if parts.hostname in ('primary.example.test', 'mirror.example.test'):
                port = servers[parts.hostname.split('.')[0]]
                request = urllib.request.Request(f'http://127.0.0.1:{port}{parts.path}', headers=headers)
                return urllib.request.urlopen(request, timeout=10)
            index_requests.append(url)
            return self.fake_open(url, headers)
        with patch.object(r, 'uc_open', local_open):
            self.command('install')
        self.assert_updated()
        self.assertEqual(seen, [('primary', '/u.zip'), ('mirror', '/u.zip')])
        self.assertIn('The archive came from https://mirror.example.test/u.zip.', self.history())
        self.staging_is_empty()


class Archives(Tree):
    """Each archive is signed correctly, so only the archive checks stand between it and the computer."""

    def archive(self, data, text):
        self.publish([release(NEW, OLD_REVISION + 1, data)], archives=[data])
        with patch.object(r, 'uc_run_manager', side_effect=AssertionError('unverified code was run')):
            self.refused(text)
        self.assert_unchanged()
        self.assertFalse(list(r.uc_staging().glob('extract-*')))

    def entry(self, name, blob=b'x', mode=None):
        info = zipfile.ZipInfo(name)
        if mode is not None:
            info.create_system = 3
            info.external_attr = mode << 16
        return info, blob

    def test_not_a_zip(self):
        self.archive(b'this is not an archive', 'damaged')

    def test_truncated(self):
        self.archive(build_zip(package_files())[:3000], 'damaged')

    def test_damaged_member(self):
        data = bytearray(build_zip(package_files()))
        with zipfile.ZipFile(io.BytesIO(bytes(data))) as package:
            info = max(package.infolist(), key=lambda i: i.compress_size)
        start = info.header_offset + 30 + len(info.filename) + 2000
        data[start:start + 64] = b'\xaa' * 64
        self.archive(bytes(data), 'damaged')

    def test_parent_traversal(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/../../evil')]), 'unsafe name')
        self.assertFalse((self.base / 'state/evil').exists())

    def test_absolute_path(self):
        self.archive(build_zip(package_files(), extra=[self.entry('/tmp/evil')]), 'unsafe name')

    def test_drive_letter(self):
        self.archive(build_zip(package_files(), extra=[self.entry('C:/evil')]), 'unsafe name')

    def test_backslash(self):
        self.archive(build_zip(package_files(), extra=[self.entry('top\\evil')]), 'unsafe name')

    def test_symlink(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/link', b'/etc', 0o120777)]),
                     'symbolic link')

    def test_special_file(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/pipe', b'', 0o010644)]),
                     'special or encrypted')

    def test_duplicate_name(self):
        with self.assertWarns(UserWarning):
            data = build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/LICENSE')])
        self.archive(data, 'duplicate or case-colliding')

    def test_case_collision(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/license')]),
                     'duplicate or case-colliding')

    def test_case_colliding_folders(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/UBUNTU/other')]),
                     'case-colliding')

    def test_file_that_is_also_a_folder(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/LICENSE/inside')]),
                     'both a file and a folder')

    def test_two_top_folders(self):
        self.archive(build_zip(package_files(), extra=[self.entry('second/file')]), 'exactly one top folder')

    def test_too_many_entries(self):
        with patch.object(r, 'UC_ENTRY_LIMIT', 5):
            self.archive(build_zip(package_files()), 'more than 5 entries')

    def test_expands_too_far(self):
        files = package_files()
        files['big.bin'] = bytes(8 << 20)
        with patch.object(r, 'UC_EXPANDED_LIMIT', 4 << 20):
            self.archive(build_zip(files), 'expands to more than')

    def test_file_not_in_manifest(self):
        self.archive(build_zip(package_files(), extra=[self.entry(f'Rust-Server-Installer-{NEW}-ubuntu/extra.py')]),
                     'not in its manifest')

    def test_file_missing_from_archive(self):
        files = package_files()
        manifest = ''.join(f'{hashlib.sha256(b).hexdigest()}  {n}\n' for n, b in sorted(files.items())).encode()
        del files['LICENSE']
        self.archive(build_zip(files, manifest=manifest), 'from its manifest is missing')

    def test_file_differs_from_manifest(self):
        files = package_files()
        manifest = ''.join(f'{hashlib.sha256(b).hexdigest()}  {n}\n' for n, b in sorted(files.items())).encode()
        files['ubuntu/rustctl.py'] += b'\n# changed\n'
        self.archive(build_zip(files, manifest=manifest), 'does not match its manifest')

    def test_malformed_manifest(self):
        self.archive(build_zip(package_files(), manifest=b'nonsense\n'), 'MANIFEST.sha256 is malformed')

    def test_source_names_another_version(self):
        files = package_files()
        files['SOURCE.txt'] = b'Version 9.9.9\nCommit 0\n'
        self.archive(build_zip(files), 'SOURCE.txt does not name version')

    def test_manager_missing(self):
        files = package_files()
        del files['ubuntu/rustctl.py']
        self.archive(build_zip(files), 'required files are missing')

    def test_manager_that_does_not_parse(self):
        files = package_files()
        files['ubuntu/rustctl.py'] = b'def broken(:\n'
        self.archive(build_zip(files), 'does not parse')

    def test_manager_with_another_version(self):
        files = package_files()
        files['ubuntu/rustctl.py'] = manager_source('3.3.3', OLD_REVISION + 1).encode()
        self.archive(build_zip(files), 'reports version 3.3.3')

    def test_manager_with_another_revision(self):
        files = package_files()
        files['ubuntu/rustctl.py'] = manager_source(NEW, OLD_REVISION + 9).encode()
        self.archive(build_zip(files), 'has revision')

    def test_invalid_trust_file_in_the_package(self):
        self.archive(build_zip(package_files(trust=b'{}')), 'trust file in this update is invalid')


class TrustRotation(Tree):
    def test_new_keys_arrive_with_an_authenticated_release(self):
        rotated = json.dumps(dict(format=1, keys=[dict(id='next', n=f'{(1 << 3071) + 7:x}', e=65537)], sources=[SOURCE])).encode()
        self.offer(trust=rotated)
        self.command('install')
        self.assertEqual((r.CONFIG / 'update-trust.json').read_bytes(), rotated)

    def test_an_intermediate_release_after_a_rollback_does_not_restore_a_revoked_key(self):
        def trust(*extra):
            data = json.loads(TRUST)
            data['keys'] += [dict(id=name, n=f'{(1 << 3071) + 7:x}', e=65537) for name in extra]
            return json.dumps(data).encode()

        rotated = trust('next')
        def offered(revision, sequence, keys):
            data = build_zip(package_files(revision=revision, trust=keys))
            self.publish([release(NEW, revision, data)], archives=[data], sequence=sequence)

        offered(OLD_REVISION + 2, 1, rotated)
        self.command('install')
        self.answers = [f'ROLLBACK {OLD_VERSION}']
        self.command('rollback')
        offered(OLD_REVISION + 1, 2, trust('revoked'))
        self.answers = [f'INSTALL {NEW}']
        self.command('install')
        self.assertEqual((r.CONFIG / 'update-trust.json').read_bytes(), rotated)
        self.assertEqual((r.uc_folder() / 'trust-revision').read_text(), f'{OLD_REVISION + 2}\n')

    def test_a_signed_release_without_keys_is_refused(self):
        self.offer(trust=EMPTY_TRUST)
        with self.assertRaisesRegex(ValueError, 'carries no update signing key'):
            self.command('install')
        self.assertEqual((r.CONFIG / 'update-trust.json').read_bytes(), TRUST)


class Failures(Tree):
    def test_new_manager_that_does_not_start_changes_nothing(self):
        files = package_files()
        files['ubuntu/rustctl.py'] = b'raise SystemExit(3)\n' + files['ubuntu/rustctl.py']
        data = build_zip(files)
        self.publish([release(NEW, OLD_REVISION + 1, data)], archives=[data])
        self.refused('did not start')
        self.assert_unchanged()
        self.assertIn('failed', (r.CONFIG / 'update/history.jsonl').read_text())

    def test_failed_health_check_after_activation_restores_everything(self):
        self.offer()
        real = r.uc_health

        def health(path, expected, readable):
            if path == r.TOOL:
                raise ValueError('The health check failed: simulated.')
            real(path, expected, readable)
        with patch.object(r, 'uc_health', health):
            self.refused('simulated')
        self.assert_unchanged()
        self.assertEqual(self.calls, [('systemctl', 'daemon-reload')] * 2)

    def test_new_manager_that_cannot_read_the_settings(self):
        files = package_files()
        files['ubuntu/rustctl.py'] = files['ubuntu/rustctl.py'].replace(
            b"    c = json.loads(path.read_text())\n", b"    raise ValueError('cannot read')\n", 1)
        data = build_zip(files)
        self.publish([release(NEW, OLD_REVISION + 1, data)], archives=[data])
        self.refused('cannot read the settings of default, second')
        self.assert_unchanged()

    def test_error_while_renaming_restores_everything(self):
        self.offer()
        real, seen = os.replace, []

        def replace(source, target):
            if str(source).endswith('.rsi-update') and Path(target).parent == r.SYSTEMD and len(seen) < 100:
                seen.append(target)
                if len(seen) == 3:
                    raise OSError('disk on fire')
            real(source, target)
        with patch.object(os, 'replace', replace), self.assertRaises(OSError):
            self.command('install')
        self.assert_unchanged()

    def test_ctrl_c_during_activation_restores_everything(self):
        self.offer()

        def stop(name):
            if name == 'activated-4':
                raise KeyboardInterrupt
        with patch.object(r, 'uc_checkpoint', stop), self.assertRaises(KeyboardInterrupt):
            self.command('install')
        self.assert_unchanged()

    def test_a_linked_management_file_is_preserved(self):
        unit = r.SYSTEMD / UNITS[0]
        unit.unlink()
        unit.symlink_to('/dev/null')
        self.managed_before = self.managed()
        self.offer()
        self.refused('Preserving unexpected')
        self.assertTrue(unit.is_symlink())

    def test_concurrent_update(self):
        self.offer()
        with open(r.RUN / 'rust-manager-update.lock', 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            for args in (('install',), ('status',), ('rollback',)):
                self.refused('Another Update Center operation is running', *args)
        self.assertEqual(self.requests, [])
        self.assert_unchanged()

    def test_other_management_work_on_any_server_blocks_activation(self):
        self.offer()
        for lock in (r.RUN / 'rust-dedicated-install.lock', r.layout('second')['LOCK']):
            with open(lock, 'a') as held:
                fcntl.flock(held, fcntl.LOCK_EX)
                self.refused('Another management operation is running')
            self.assert_unchanged()
        self.command('install')
        self.assert_updated()


class AfterCommit(Tree):
    """A problem after the commit point leaves the change in place and its bookkeeping for the next command."""

    def failing_once(self):
        real, calls = r.uc_finish, []

        def finish(journal):
            calls.append(journal['kind'])
            if len(calls) == 1:
                raise OSError(28, 'No space left on device')
            return real(journal)
        return patch.object(r, 'uc_finish', finish)

    def test_install_is_reported_as_installed_with_a_follow_up(self):
        r.uc_save(notifications=True)
        self.offer()
        with self.failing_once():
            self.command('install')
        out = self.output.getvalue()
        self.assertIn(f'The management software is now {NEW}.', out)
        self.assertIn('cleaning up afterwards failed', out)
        self.assertIn('sudo rustctl update-center status', out)
        self.assertNotIn('not installed', out)
        self.assertIsNone(r.uc_settings()['failed'])
        self.assertEqual(self.sent, ['manager-updated'])
        history = (r.CONFIG / 'update/history.jsonl').read_text()
        self.assertIn('"installed"', history)
        self.assertNotIn('"failed"', history)
        self.assertEqual(json.loads((r.CONFIG / 'update/journal.json').read_text())['state'], 'committed')
        self.command('status')
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())
        self.assertTrue((r.CONFIG / 'update/previous/meta.json').exists())
        self.assert_updated()
        self.command('rollback')
        self.assertEqual(self.managed(), self.managed_before)

    def test_rollback_is_reported_as_done_with_a_follow_up(self):
        self.offer()
        self.command('install')
        with self.failing_once():
            self.command('rollback')
        out = self.output.getvalue()
        self.assertIn(f'The management software is {OLD_VERSION} again.', out)
        self.assertIn('cleaning up afterwards failed', out)
        self.assertEqual(self.managed(), self.managed_before)
        self.command('status')
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())
        self.assertFalse((r.CONFIG / 'update/previous').exists())


class Schema(Tree):
    MIGRATION = "{2: lambda c: dict(c, migrated='yes')}"

    def test_newer_schema_without_a_migration_is_refused(self):
        self.offer(schema=2)
        self.refused('does not ship the migration')
        self.assert_unchanged()

    def test_older_schema_than_the_settings_is_refused(self):
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/schema').write_text('3\n')
        self.offer()
        self.refused('settings here are schema 3')
        self.assert_unchanged()

    def test_index_and_manager_disagree(self):
        data = build_zip(package_files())
        self.publish([release(NEW, OLD_REVISION + 1, data, schema=2)], archives=[data])
        self.refused('settings schema of the manager')
        self.assert_unchanged()

    def test_migration_runs_and_rollback_reverses_it(self):
        self.offer(schema=2, migrations=self.MIGRATION)
        self.command('install')
        for name in ('default', 'second'):
            self.assertEqual(json.loads(r.layout(name)['SETTINGS'].read_text())['migrated'], 'yes')
        self.assertEqual(r.uc_installed()['settings_schema'], 2)
        self.assertIn('The settings file of every server was converted', self.output.getvalue())
        self.assertNotIn('No world, setting or backup was changed.', self.output.getvalue())
        self.command('rollback')
        self.assertEqual(self.managed(), self.managed_before)
        self.assertEqual(self.data(), self.data_before)
        self.assertEqual(r.uc_installed()['settings_schema'], 1)

    def test_failing_migration_is_undone(self):
        self.offer(schema=2, migrations="{2: lambda c: dict(c, migrated=c['identity'] if c['identity'] != 'second' else 1 / 0)}")
        with patch.object(r, 'uc_run_manager', self.crashing):
            self.refused('migration failed')
        self.assert_unchanged()

    def crashing(self, path, *args):
        result = self.run_manager(path, *args)
        if args[0] == 'migrate':
            self.assertNotEqual(json.loads(r.layout('default')['SETTINGS'].read_text()).get('migrated'), None,
                                'the first server was converted before the failure')
            self.assertNotEqual(result.returncode, 0)
        return result

    def test_settings_edited_after_a_migration_need_their_own_confirmation(self):
        self.offer(schema=2, migrations=self.MIGRATION)
        self.command('install')
        path = r.layout('second')['SETTINGS']
        path.write_text(path.read_text().replace('28025', '28035'))
        self.answers = ['no']
        self.refused('Cancelled', 'rollback')
        self.assertIn('28035', path.read_text())
        self.answers = None
        self.command('rollback')
        self.assertEqual(self.data(), self.data_before)


class UnreadableMigration(Tree):
    """A migration whose result the previous version cannot read, as a real change of the settings format would be.

    The registered migration wraps every settings file, and the newer manager unwraps it when reading.
    """
    MIGRATION = "{2: lambda c: dict(v2=c)}"

    def setUp(self):
        super().setUp()
        files = package_files(schema=2, migrations=self.MIGRATION)
        source = files['ubuntu/rustctl.py'].decode()
        reading = '    c = json.loads(path.read_text())\n'
        self.assertEqual(source.count(reading), 1)
        files['ubuntu/rustctl.py'] = source.replace(reading, reading + "    c = c['v2'] if isinstance(c, dict) and 'v2' in c else c\n").encode()
        data = build_zip(files)
        self.publish([release(NEW, OLD_REVISION + 1, data, schema=2)], archives=[data])
        self.command('install')
        for name in ('default', 'second'):
            self.assertIn('v2', json.loads(r.layout(name)['SETTINGS'].read_text()))
        # From here this process stands for the newer manager that a real rollback runs in.
        older = r.read_settings
        folder = self.base / 'usb'

        def newer(path):
            value = json.loads(path.read_text())
            if not (isinstance(value, dict) and set(value) == {'v2'}):
                raise ValueError('not in the newer format')
            (folder / 'unwrapped.json').write_text(json.dumps(value['v2']))
            return older(folder / 'unwrapped.json')
        patcher = patch.object(r, 'read_settings', newer)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_the_previous_version_cannot_read_the_converted_settings(self):
        result = r.uc_run_manager(r.TOOL, 'health')
        self.assertEqual(json.loads(result.stdout.strip().splitlines()[-1])['settings'], ['default', 'second'])
        old = self.base / 'old-manager'
        old.write_text(manager_source(OLD_VERSION, OLD_REVISION))
        result = r.uc_run_manager(old, 'health')
        self.assertEqual(json.loads(result.stdout.strip().splitlines()[-1])['settings'], [])

    def test_rollback_puts_back_the_settings_the_previous_version_reads(self):
        self.command('rollback')
        self.assertEqual(self.managed(), self.managed_before)
        self.assertEqual(self.data(), self.data_before)
        self.assertEqual(r.uc_installed()['settings_schema'], 1)
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())

    def test_a_removed_server_is_not_brought_back(self):
        shutil.rmtree(r.layout('second')['SETTINGS'].parent)
        self.command('rollback')
        self.assertFalse(r.layout('second')['SETTINGS'].parent.exists())
        self.assertEqual(r.registered(), ['default'])
        self.assertEqual(r.layout('default')['SETTINGS'].read_bytes(), self.data_before[str(r.layout('default')['SETTINGS'])])
        self.assertEqual(self.managed(), self.managed_before)
        self.assertIn('removed or renamed', self.output.getvalue())

    def test_a_renamed_server_whose_settings_the_previous_version_cannot_read_stops_the_rollback(self):
        folder = r.layout('second')['SETTINGS'].parent
        folder.rename(folder.parent / 'third')
        after = self.managed()
        self.refused('cannot read the settings of third', 'rollback')
        self.assertIn('Server third was added or renamed after that update', self.output.getvalue())
        self.assertEqual(self.managed(), after)
        self.assertFalse(folder.exists())
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())
        self.assertTrue((r.CONFIG / 'update/previous/meta.json').exists())

    def test_an_interrupted_rollback_after_a_server_was_removed_is_recovered(self):
        shutil.rmtree(r.layout('second')['SETTINGS'].parent)
        after = self.managed()
        child = os.fork()
        if child == 0:
            def end(name):
                if name == 'activated-0':
                    os._exit(77)
            try:
                r.uc_checkpoint = end
                r.uc_command(('rollback',))
            except BaseException:
                os._exit(1)
            os._exit(0)
        _, status = os.waitpid(child, 0)
        self.assertEqual(os.waitstatus_to_exitcode(status), 77)
        self.command('status')
        self.assertIn('was undone', self.output.getvalue())
        self.assertEqual(self.managed(), after)
        self.assertFalse(r.layout('second')['SETTINGS'].parent.exists())


class Rollback(Tree):
    def test_rollback_restores_the_previous_files(self):
        self.offer()
        self.command('install')
        self.command('rollback')
        self.assertEqual(self.managed(), self.managed_before)
        self.assertEqual(self.data(), self.data_before)
        self.assertFalse((r.CONFIG / 'update/previous').exists())
        self.refused('no previous version', 'rollback')

    def test_nothing_to_roll_back(self):
        self.refused('no previous version', 'rollback')

    def test_files_changed_since_the_update_are_not_overwritten(self):
        self.offer()
        self.command('install')
        (r.SYSTEMD / 'rust-wipe.service').write_text('from a later manual upgrade')
        after = self.managed()
        self.refused('changed after that update', 'rollback')
        self.assertEqual(self.managed(), after)

    def test_damaged_saved_copy(self):
        self.offer()
        self.command('install')
        for path in (r.CONFIG / 'update/previous/old').iterdir():
            path.write_text('damaged')
        after = self.managed()
        self.refused('is damaged', 'rollback')
        self.assertEqual(self.managed(), after)

    def test_failed_rollback_leaves_the_update_in_place(self):
        self.offer()
        self.command('install')
        after = self.managed()

        def health(path, expected, readable):
            if path == r.TOOL:
                raise ValueError('simulated')
        with patch.object(r, 'uc_health', health):
            self.refused('simulated', 'rollback')
        self.assertEqual(self.managed(), after)
        self.command('rollback')
        self.assertEqual(self.managed(), self.managed_before)


class Interruption(Tree):
    """A child process is ended without any cleanup at each step, as a kill or power cut would end it."""

    def killed(self, point, *args):
        child = os.fork()
        if child == 0:
            def end(name):
                if name == point:
                    os._exit(77)
            try:
                r.uc_checkpoint = end
                r.uc_command(args)
            except BaseException:
                os._exit(1)
            os._exit(0)
        _, status = os.waitpid(child, 0)
        return os.waitstatus_to_exitcode(status)

    def points(self, *args):
        """Every checkpoint of one run, with only the first, second, middle and last file replacements."""
        seen = []
        with patch.object(r, 'uc_checkpoint', seen.append):
            self.command(*args)
        renames = [name for name in seen if name.startswith('activated-')]
        sampled = {renames[0], renames[1], renames[len(renames) // 2], renames[-1]}
        return [name for name in seen if not name.startswith('activated-') or name in sampled]

    def reset(self):
        shutil.rmtree(r.CONFIG / 'update', ignore_errors=True)
        for path in set(self.managed()) - set(self.managed_before):
            os.unlink(path)
        for path, (data, mode) in self.managed_before.items():
            Path(path).write_bytes(data)
            os.chmod(path, mode)

    def test_kill_at_every_step_of_an_install(self):
        self.offer()
        points = self.points('install')
        for required in ('copied', 'journaled', 'tried', 'activated-0', 'reloaded', 'healthy', 'committed',
                         'promoting', 'promoted'):
            self.assertIn(required, points)
        committed = points.index('committed')
        for number, point in enumerate(points):
            with self.subTest(point=point):
                self.reset()
                self.assertEqual(self.killed(point, 'install'), 77)
                self.assertEqual(self.data(), self.data_before)
                self.command('status')
                if number < committed:
                    self.assertEqual(self.managed(), self.managed_before)
                else:
                    self.assert_updated()
                    self.assertTrue((r.CONFIG / 'update/previous/meta.json').is_file())
                self.assertFalse((r.CONFIG / 'update/journal.json').exists())
                self.assertEqual(list(self.base.rglob('.*.rsi-update')), [])

    def test_kill_between_writing_a_temporary_file_and_renaming_it(self):
        self.offer()
        child = os.fork()
        if child == 0:
            real = os.replace

            def replace(source, target):
                if Path(target) == r.TOOL:
                    os._exit(77)
                real(source, target)
            os.replace = replace
            try:
                r.uc_command(('install',))
            finally:
                os._exit(1)
        self.assertEqual(os.waitstatus_to_exitcode(os.waitpid(child, 0)[1]), 77)
        self.assertTrue(list(self.base.rglob('.*.rsi-update')))
        self.command('status')
        self.assert_unchanged()

    def test_kill_during_recovery_is_recovered_again(self):
        self.offer()
        self.assertEqual(self.killed('healthy', 'install'), 77)
        self.assertEqual(self.killed('undoing', 'status'), 77)
        self.assertTrue((r.CONFIG / 'update/journal.json').exists())
        self.command('status')
        self.assert_unchanged()

    def test_kill_at_every_step_of_a_rollback(self):
        self.offer()
        self.command('install')
        updated = self.managed()
        saved = self.base / 'saved-update'
        shutil.copytree(r.CONFIG / 'update', saved)
        points = self.points('rollback')
        committed = points.index('committed')
        for number, point in enumerate(points):
            with self.subTest(point=point):
                shutil.rmtree(r.CONFIG / 'update')
                shutil.copytree(saved, r.CONFIG / 'update')
                for path, (data, mode) in updated.items():
                    Path(path).write_bytes(data)
                    os.chmod(path, mode)
                self.assertEqual(self.killed(point, 'rollback'), 77)
                self.command('status')
                self.assertEqual(self.managed(), updated if number < committed else self.managed_before)
                self.assertEqual(self.data(), self.data_before)

    def test_unreadable_journal_stops_everything(self):
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/journal.json').write_text('{ torn')
        self.offer()
        self.refused('cannot be read')
        self.assertEqual(self.requests, [])
        self.assertEqual(self.managed(), self.managed_before)

    def test_journal_naming_a_foreign_path_is_refused(self):
        victim = self.base / 'usb/keep'
        victim.write_text('keep')
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/journal.json').write_text(json.dumps(dict(
            state='activating', kind='install', settings=[], units=False,
            files=[dict(path=str(victim), old=None, new='0')])))
        self.refused('cannot be read', 'status')
        self.assertEqual(victim.read_text(), 'keep')


    def test_journal_naming_the_settings_of_a_server_removed_since_is_still_read(self):
        removed = r.CONFIG / 'instances/gone/settings.json'
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/journal.json').write_text(json.dumps(dict(
            state='activating', kind='rollback', version='2.0.0-rc.1', settings=[], units=False,
            files=[dict(path=str(removed), old=None, new='0')])))
        self.command('status')
        self.assertIn('was undone', self.output.getvalue())
        self.assertFalse((r.CONFIG / 'update/journal.json').exists())
        self.assertFalse(removed.exists())

    def test_journal_naming_a_file_that_only_looks_like_settings_is_refused(self):
        for victim in (r.CONFIG / 'instances/settings.json', r.CONFIG / 'instances/Bad Name/settings.json',
                       r.CONFIG / 'instances/second/notify.json', self.base / 'usb/instances/second/settings.json'):
            shutil.rmtree(r.CONFIG / 'update', ignore_errors=True)
            (r.CONFIG / 'update').mkdir(mode=0o700)
            (r.CONFIG / 'update/journal.json').write_text(json.dumps(dict(
                state='activating', kind='install', settings=[], units=False,
                files=[dict(path=str(victim), old=None, new='0')])))
            self.refused('cannot be read', 'status')


class RestartRequired(Tree):
    def setUp(self):
        super().setUp()
        self.states.update({'rust-dedicated.service': 'active', 'rust-dedicated@second.service': 'active'})
        self.offer(restart=True)

    def test_refused_without_confirmation(self):
        def answer(prompt=''):
            return '' if 'RESTART' in prompt else Tree.answer(self, prompt)
        with patch('builtins.input', answer):
            self.refused('Cancelled')
        self.assertIn('The service file changed.', self.output.getvalue())
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()

    def test_turning_down_the_restart_is_a_cancellation_not_a_failure(self):
        r.uc_save(notifications=True)

        def answer(prompt=''):
            return 'no' if 'RESTART' in prompt else Tree.answer(self, prompt)
        with patch('builtins.input', answer):
            message = self.refused('Cancelled')
        self.assertIn(f'schedule-restart {NEW} HH:MM', message)
        self.assertIsNone(r.uc_settings()['failed'])
        self.assertEqual(self.sent, [])
        history = (r.CONFIG / 'update/history.jsonl').read_text()
        self.assertIn('"cancelled"', history)
        self.assertNotIn('"failed"', history)
        self.assert_unchanged()
        # The version is still installed by the daily run once no server is running.
        self.states.clear()
        r.uc_save(schedule='05:00', auto=True)
        self.command('scheduled')
        self.assert_updated()

    def test_a_problem_after_the_commit_still_starts_the_servers_again(self):
        with patch.object(r, 'uc_finish', side_effect=OSError('simulated')):
            self.command('install')
        self.assertEqual(r.TOOL.read_bytes(), package_files()['ubuntu/rustctl.py'])
        self.assertEqual(self.server_calls[-2:], [('default', 'start'), ('second', 'start')])
        self.assertFalse((r.CONFIG / 'update/restart.json').exists())

    def test_confirmed_stops_and_starts_again(self):
        self.command('install')
        self.assert_updated()
        self.assertEqual(self.server_calls, [('default', 'stop'), ('second', 'stop'), ('default', 'start'), ('second', 'start')])
        self.assertFalse((r.CONFIG / 'update/restart.json').exists())

    def test_servers_are_started_again_after_a_failure(self):
        with patch.object(r, 'uc_health', side_effect=ValueError('simulated')):
            self.refused('simulated')
        self.assert_unchanged()
        self.assertEqual(self.server_calls[-2:], [('default', 'start'), ('second', 'start')])

    def test_a_server_that_does_not_stop_cancels_the_update(self):
        def command(name, action):
            self.server_calls.append((name, action))
            if action == 'stop':
                raise subprocess.CalledProcessError(1, 'stop')
        with patch.object(r, 'uc_server_command', command), self.assertRaises(subprocess.CalledProcessError):
            self.command('install')
        self.assertEqual(r.TOOL.read_bytes(), self.managed_before[str(r.TOOL)][0])

    def test_recovery_starts_the_servers_that_a_killed_update_had_stopped(self):
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/restart.json').write_text(json.dumps(dict(servers=['second'], boot='boot-one', time=time.time())))
        self.states['rust-dedicated@second.service'] = 'inactive'
        self.command('status')
        self.assertEqual(self.server_calls, [('second', 'start')])

    def test_unattended_never_stops_a_server(self):
        r.uc_save(schedule='05:00', auto=True, notifications=True)
        self.command('scheduled')
        self.assertEqual(self.server_calls, [])
        self.assertEqual(self.sent, ['manager-update-waiting'])
        self.assertIsNone(r.uc_settings()['failed'])
        self.assert_unchanged()
        self.states.clear()
        self.command('scheduled')
        self.assert_updated()
        self.assertEqual(self.server_calls, [])

    def test_unattended_waits_if_a_server_starts_during_the_download(self):
        self.states.clear()
        r.uc_save(schedule='05:00', auto=True)
        real = r.uc_download

        def download(asset):
            path = real(asset)
            self.states['rust-dedicated.service'] = 'active'
            return path
        with patch.object(r, 'uc_download', download):
            self.command('scheduled')
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()


class StaleRestartNote(Tree):
    """Servers stopped for an update are owed a start only in the same boot and for a short while."""

    def note(self, **changes):
        (r.CONFIG / 'update').mkdir(mode=0o700, exist_ok=True)
        record = dict(servers=['second'], boot='boot-one', time=time.time())
        (r.CONFIG / 'update/restart.json').write_text(json.dumps(dict(record, **changes)))
        self.command('status')
        self.assertFalse((r.CONFIG / 'update/restart.json').exists())

    def test_weeks_later(self):
        self.note(time=time.time() - 21 * 86400)
        self.assertEqual(self.server_calls, [])
        self.assertIn('out of date', self.output.getvalue())

    def test_after_a_reboot(self):
        self.note(boot='boot-before')
        self.assertEqual(self.server_calls, [])

    def test_clock_before_the_note(self):
        self.note(time=time.time() + 600)
        self.assertEqual(self.server_calls, [])

    def test_note_without_boot_or_time(self):
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/restart.json').write_text('["second"]')
        self.command('status')
        self.assertEqual(self.server_calls, [])

    def test_same_boot_shortly_afterwards(self):
        self.note()
        self.assertEqual(self.server_calls, [('second', 'start')])


class HeldAfterRollback(Tree):
    def setUp(self):
        super().setUp()
        self.item, self.blob = self.offer()
        r.uc_save(schedule='05:00', auto=True)
        self.command('scheduled')
        self.assert_updated()

    def test_scheduled_run_does_not_reinstall_a_rolled_back_version(self):
        self.command('rollback')
        self.requests.clear()
        self.command('scheduled')
        self.assertIn('was rolled back here', self.output.getvalue())
        self.assertFalse([url for url, _ in self.requests if url.endswith('.zip')])
        self.assertEqual(r.uc_installed()['version'], OLD_VERSION)

    def test_the_hold_is_recorded_before_the_files_change(self):
        key = f'{NEW} {self.item["assets"]["ubuntu"]["sha256"]}'

        def transaction(*args, **kwargs):
            self.assertEqual(r.uc_settings()['held'], [key])
            raise ValueError('stopped here')
        with patch.object(r, 'uc_transaction', transaction):
            self.refused('stopped here', 'rollback')
        # The rollback did not go through, so the version is not held back, as on Windows.
        self.assertEqual(r.uc_settings()['held'], [])

    def test_a_rollback_that_cannot_be_undone_yet_keeps_the_hold(self):
        key = f'{NEW} {self.item["assets"]["ubuntu"]["sha256"]}'

        def health(path, expected, readable):
            if path == r.TOOL:
                raise ValueError('simulated')
        with patch.object(r, 'uc_health', health), patch.object(r, 'uc_undo', side_effect=ValueError('undo failed')):
            self.refused('undo failed', 'rollback')
        self.assertTrue((r.CONFIG / 'update/journal.json').exists())
        self.assertEqual(r.uc_settings()['held'], [key])

    def test_a_failed_rollback_without_its_package_turns_auto_on_again(self):
        path = r.CONFIG / 'update/previous/meta.json'
        meta = json.loads(path.read_text())
        del meta['release']
        path.write_text(json.dumps(meta))
        r.uc_save(auto=True)
        with patch.object(r, 'uc_transaction', side_effect=ValueError('stopped here')):
            self.refused('stopped here', 'rollback')
        self.assertTrue(r.uc_settings()['auto'])

    def test_an_update_recorded_without_its_package_turns_auto_off(self):
        path = r.CONFIG / 'update/previous/meta.json'
        meta = json.loads(path.read_text())
        del meta['release']
        path.write_text(json.dumps(meta))
        self.command('rollback')
        self.assertFalse(r.uc_settings()['auto'])

    def test_installing_it_by_hand_lifts_the_hold(self):
        self.command('rollback')
        self.command('install')
        self.assertEqual(r.uc_settings()['held'], [])

    def test_a_different_package_of_the_same_version_is_not_held(self):
        self.command('rollback')
        files = package_files()
        files['LICENSE'] = b'republished'
        data = build_zip(files)
        self.publish([release(NEW, OLD_REVISION + 1, data)], sequence=6, archives=[data])
        self.command('scheduled')
        self.assertEqual(r.uc_installed()['version'], NEW)


class RollbackKeepsKeys(Tree):
    def setUp(self):
        super().setUp()
        self.rotated = json.dumps(dict(format=1, keys=[dict(id='next', n=f'{(1 << 3071) + 7:x}', e=65537)],
                                       sources=[SOURCE])).encode()
        self.offer(trust=self.rotated)

    def test_committed_rollback_leaves_the_rotated_keys(self):
        self.command('install')
        self.command('rollback')
        self.assertEqual((r.CONFIG / 'update-trust.json').read_bytes(), self.rotated)
        self.assertEqual(r.uc_installed()['version'], OLD_VERSION)

    def test_an_uncommitted_update_still_restores_the_keys(self):
        real = r.uc_health

        def health(path, expected, readable):
            if path == r.TOOL:
                self.assertEqual((r.CONFIG / 'update-trust.json').read_bytes(), self.rotated)
                raise ValueError('simulated')
            real(path, expected, readable)
        with patch.object(r, 'uc_health', health):
            self.refused('simulated')
        self.assert_unchanged()


class SourceFallback(Tree):
    MOVED = 'https://moved.example.test/index.json'

    def setUp(self):
        super().setUp()
        self.item, _ = self.offer()
        r.uc_save(source=self.MOVED)

    def works(self):
        self.command('check')
        self.assertIn(NEW, self.output.getvalue())

    def test_unsigned_garbage(self):
        self.served[self.MOVED], self.served[self.MOVED + '.sig'] = b'<html>parked</html>', b'<html>parked</html>'
        self.works()

    def test_signed_garbage(self):
        self.served[self.MOVED], self.served[self.MOVED + '.sig'] = b'[]', sign(b'[]')
        self.works()

    def test_expired(self):
        self.publish([self.item], source=self.MOVED, sequence=9, expires='2020-01-01T00:00:00Z')
        self.works()
        self.assertEqual(r.uc_sequence(), 5)

    def test_broken_connection(self):
        self.served[self.MOVED] = lambda headers: Response(b'x' * 100, breaks_after=10)
        self.works()

    def test_built_in_address_is_the_last_resort(self):
        (r.CONFIG / 'update-trust.json').write_text(json.dumps(dict(json.loads(TRUST), sources=[])))
        self.publish([self.item], source=r.UC_SOURCE)
        self.works()

    def test_a_private_trust_file_never_contacts_the_public_address(self):
        self.served.clear()
        self.refused('No usable update index', 'check')
        self.assertEqual({url for url, _ in self.requests}, {self.MOVED, SOURCE})

    def test_diagnose_lists_every_source_in_order_with_a_saved_one_first(self):
        second = 'https://second.example.test/update-index.json'
        (r.CONFIG / 'update-trust.json').write_text(json.dumps(dict(json.loads(TRUST), sources=[SOURCE, second])))
        r.uc_save(source=None)
        self.command('diagnose')
        text = self.output.getvalue()
        self.assertRegex(text, rf'1\. {re.escape(SOURCE)}\n\s+2\. {re.escape(second)}\n')
        r.uc_save(source=self.MOVED)
        self.command('diagnose')
        self.assertRegex(self.output.getvalue(), rf'1\. {re.escape(self.MOVED)}\n\s+2\. {re.escape(SOURCE)}\n\s+3\. {re.escape(second)}\n')

    def test_each_source_is_still_held_to_the_sequence(self):
        (r.CONFIG / 'update/sequence').write_text('99\n')
        message = self.refused('No usable update index', 'check')
        self.assertIn('older than one already accepted', message)


class ShippedSources(Tree):
    """The two addresses of the shipped trust file, with the test signer standing in for the real keys."""
    FIRST, SECOND = json.loads((ROOT / 'ubuntu/update-trust.json').read_text())['sources']

    def setUp(self):
        super().setUp()
        self.item, _ = self.offer()
        (r.CONFIG / 'update-trust.json').write_text(json.dumps(dict(json.loads(TRUST), sources=[self.FIRST, self.SECOND])))
        for suffix in ('', '.sig'):
            self.served[self.SECOND + suffix] = self.served.pop(SOURCE + suffix)

    def missing(self, url):
        raise urllib.error.HTTPError(url, 404, 'Not Found', {}, None)

    def test_a_404_on_the_first_address_falls_through_to_the_second(self):
        self.served[self.FIRST] = lambda headers: self.missing(self.FIRST)
        self.command('check')
        self.assertIn(NEW, self.output.getvalue())
        self.assertEqual([url for url, _ in self.requests][:3], [self.FIRST, self.SECOND, self.SECOND + '.sig'])

    def test_a_good_first_address_is_not_followed_by_the_second(self):
        for suffix in ('', '.sig'):
            self.served[self.FIRST + suffix] = self.served[self.SECOND + suffix]
        self.command('check')
        self.assertNotIn(self.SECOND, {url for url, _ in self.requests})

    def test_the_second_address_is_held_to_the_sequence(self):
        (r.CONFIG / 'update').mkdir(exist_ok=True)
        (r.CONFIG / 'update/sequence').write_text('99\n')
        message = self.refused('No usable update index', 'check')
        self.assertIn('older than one already accepted', message)
        self.assertIn(self.FIRST, message)
        self.assertIn(self.SECOND, message)

    def test_no_index_at_either_address_lists_both_and_changes_nothing(self):
        for suffix in ('', '.sig'):
            self.served.pop(self.SECOND + suffix)
        self.managed_before = self.managed()
        message = self.refused('No usable update index', 'check')
        self.assertIn(self.FIRST, message)
        self.assertIn(self.SECOND, message)
        self.assert_unchanged()


class Recheck(Tree):
    def test_preflight_runs_again_with_the_locks_held(self):
        self.offer()
        real = r.uc_exclusive

        @contextlib.contextmanager
        def upgraded_meanwhile():
            with real():
                r.TOOL.write_text(manager_source('2.0.1-rc.99', OLD_REVISION + 50))
                yield
        with patch.object(r, 'uc_exclusive', upgraded_meanwhile):
            self.refused('not newer than the installed manager')
        self.assertEqual(r.uc_installed()['revision'], OLD_REVISION + 50)
        self.assertFalse((r.CONFIG / 'update/previous').exists())

    def test_schema_raised_meanwhile(self):
        self.offer()
        real = r.uc_exclusive

        @contextlib.contextmanager
        def converted_meanwhile():
            with real():
                (r.CONFIG / 'update/schema').write_text('4\n')
                yield
        with patch.object(r, 'uc_exclusive', converted_meanwhile):
            self.refused('settings here are schema 4')
        self.assertEqual(self.managed(), self.managed_before)


class BootRecovery(Tree):
    def test_unit_runs_before_the_servers_and_only_with_a_journal(self):
        text = (ROOT / 'ubuntu/rust-manager-recover.service').read_text()
        for line in ('Before=basic.target shutdown.target rust-dedicated.service', 'DefaultDependencies=no',
                     'ConditionPathExists=/etc/rust-dedicated/update/journal.json', 'WantedBy=basic.target',
                     'ExecStart=/usr/local/bin/rustctl update-center recover'):
            self.assertIn(line + '\n', text)

    def test_recover_without_a_journal_does_nothing(self):
        self.command('recover')
        self.assertEqual((self.requests, self.calls, self.server_calls), ([], [], []))
        self.assert_unchanged()

    def test_recover_undoes_an_update_cut_off_by_a_power_loss(self):
        self.offer()
        child = os.fork()
        if child == 0:
            r.uc_checkpoint = lambda name: os._exit(77) if name == 'reloaded' else None
            try:
                r.uc_command(('install',))
            finally:
                os._exit(1)
        self.assertEqual(os.waitstatus_to_exitcode(os.waitpid(child, 0)[1]), 77)
        self.assertNotEqual(self.managed(), self.managed_before)
        self.requests.clear()
        with patch.object(r, 'uc_boot_id', lambda: 'boot-two'):
            self.command('recover')
        self.assertEqual(self.requests, [])
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()


class WipeNear(Tree):
    def setUp(self):
        super().setUp()
        self.offer()
        r.uc_save(schedule='05:00', auto=True)
        self.close = {'second'}
        near = patch.object(r, 'wipe_is_close', lambda c, hours=3: r.NAME in self.close)
        near.start()
        self.addCleanup(near.stop)

    def test_unattended_install_waits_for_a_wipe_on_any_server(self):
        self.command('scheduled')
        self.assertIn('scheduled wipe of server second', self.output.getvalue())
        self.assertFalse([url for url, _ in self.requests if url.endswith('.zip')])
        self.assertEqual(r.NAME, 'default')
        self.assertIsNone(r.uc_settings()['failed'])
        self.assert_unchanged()
        self.close.clear()
        self.command('scheduled')
        self.assert_updated()

    def test_a_wipe_that_came_near_during_the_download(self):
        self.close.clear()
        real = r.uc_download

        def download(asset):
            path = real(asset)
            self.close.add('default')
            return path
        with patch.object(r, 'uc_download', download):
            self.command('scheduled')
        self.assert_unchanged()

    def test_an_administrator_may_install_anyway(self):
        self.command('install')
        self.assert_updated()


class ScheduledRestart(Tree):
    def setUp(self):
        super().setUp()
        self.states.update({'rust-dedicated.service': 'active', 'rust-dedicated@second.service': 'active'})
        self.item, _ = self.offer(restart=True)

    def approve(self):
        self.command('schedule-restart', NEW, '04:15')
        return r.uc_approval()

    def due(self, late=60):
        path = r.CONFIG / 'update/restart-approval.json'
        record = json.loads(path.read_text())
        path.write_text(json.dumps(dict(record, at=int(time.time()) - late)))

    def test_approval_sets_a_dated_timer_and_stops_nothing_yet(self):
        record = self.approve()
        self.assertEqual((record['version'], record['sha256']), (NEW, self.item['assets']['ubuntu']['sha256']))
        self.assertGreater(record['at'], time.time())
        dropin = (r.SYSTEMD / 'rust-manager-restart.timer.d/schedule.conf').read_text()
        self.assertRegex(dropin, r'OnCalendar=\d{4}-\d\d-\d\d 04:15:00')
        self.assertEqual(self.calls, [('systemctl', 'daemon-reload'), ('systemctl', 'enable', 'rust-manager-restart.timer'),
                                      ('systemctl', 'restart', 'rust-manager-restart.timer')])
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()

    def test_needs_the_typed_phrase(self):
        self.answers = ['yes']
        self.refused('Cancelled', 'schedule-restart', NEW, '04:15')
        self.assertIsNone(r.uc_approval())
        self.assertEqual(self.calls, [])

    def test_cancel(self):
        self.approve()
        self.command('schedule-restart', 'off')
        self.assertIsNone(r.uc_approval())
        self.assertEqual(self.calls[-1], ('systemctl', 'disable', '--now', 'rust-manager-restart.timer'))
        self.command('scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()

    def test_the_approved_run_stops_and_starts_the_servers(self):
        self.approve()
        self.due()
        self.answers = []
        self.command('scheduled-restart')
        self.assert_updated()
        self.assertEqual(self.server_calls, [('default', 'stop'), ('second', 'stop'), ('default', 'start'), ('second', 'start')])
        self.assertIsNone(r.uc_approval())

    def test_one_approval_is_one_attempt(self):
        self.approve()
        self.due()
        with patch.object(r, 'uc_health', side_effect=ValueError('simulated')):
            self.refused('simulated', 'scheduled-restart')
        self.server_calls.clear()
        self.command('scheduled-restart')
        self.assertEqual(self.server_calls, [])

    def test_too_early(self):
        self.approve()
        self.command('scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assertIsNotNone(r.uc_approval())

    def test_missed(self):
        self.approve()
        self.due(late=3 * 3600)
        self.command('scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assertIsNone(r.uc_approval())
        self.assert_unchanged()

    def test_the_daily_run_does_not_use_the_approval(self):
        self.approve()
        self.due()
        r.uc_save(schedule='05:00', auto=True)
        self.command('scheduled')
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()

    def test_another_package_under_the_same_version_is_not_approved(self):
        self.approve()
        self.due()
        data = build_zip(dict(package_files(), LICENSE=b'republished'))
        self.publish([release(NEW, OLD_REVISION + 1, data, restart=True)], sequence=6, archives=[data])
        self.refused('not the one that was approved', 'scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()

    def test_a_near_wipe_defers_the_approved_run(self):
        self.approve()
        self.due()
        with patch.object(r, 'wipe_is_close', return_value=True):
            self.command('scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()

    def installed_with_a_pending_approval(self):
        self.approve()
        path = r.CONFIG / 'update/restart-approval.json'
        approval = path.read_bytes()
        self.command('schedule-restart', 'off')
        self.command('install')
        path.write_bytes(approval)
        self.server_calls.clear()
        return path, approval

    def test_rollback_cancels_a_pending_approval(self):
        path, _ = self.installed_with_a_pending_approval()
        self.command('rollback')
        self.assertFalse(path.exists())
        self.server_calls.clear()
        self.command('scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assertEqual(r.uc_installed()['version'], OLD_VERSION)

    def test_an_approval_for_a_held_version_is_refused(self):
        path, approval = self.installed_with_a_pending_approval()
        self.command('rollback')
        self.server_calls.clear()
        path.write_bytes(approval)
        self.due()
        self.refused('was rolled back here', 'scheduled-restart')
        self.assertEqual(self.server_calls, [])
        self.assertEqual(r.uc_installed()['version'], OLD_VERSION)

    def test_a_run_that_cannot_get_the_lock_clears_and_reports_its_approval(self):
        self.approve()
        self.due()
        r.uc_save(notifications=True)
        with open(r.RUN / 'rust-manager-update.lock', 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            self.refused('Another Update Center operation is running', 'scheduled-restart')
        self.assertIsNone(r.uc_approval())
        self.assertIn('not installed at its approved time', (r.CONFIG / 'update/history.jsonl').read_text())
        self.assertEqual(self.sent, ['manager-update-waiting'])
        self.assertEqual(self.server_calls, [])

    def test_a_blocked_command_leaves_a_future_approval_alone(self):
        self.approve()
        with open(r.RUN / 'rust-manager-update.lock', 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            self.refused('Another Update Center operation is running', 'scheduled-restart')
            self.refused('Another Update Center operation is running', 'status')
        self.assertIsNotNone(r.uc_approval())

    def test_only_for_releases_that_need_a_restart(self):
        data = build_zip(package_files())
        self.publish([release(NEW, OLD_REVISION + 1, data)], sequence=6)
        self.refused('does not need servers to restart', 'schedule-restart', NEW, '04:15')

    def test_bad_time(self):
        self.refused('HH:MM', 'schedule-restart', NEW, '4 o clock')

    def test_status_shows_it(self):
        self.approve()
        self.command('status')
        self.assertIn(f'Version {NEW} is approved to install at', self.output.getvalue())

    def test_a_time_that_has_passed_is_not_shown_as_still_coming(self):
        self.approve()
        self.due(late=600)
        self.command('status')
        out = self.output.getvalue()
        self.assertNotIn('is approved to install at', out)
        self.assertIn('but it has not started', out)
        self.assertIsNotNone(r.uc_approval())

    def test_a_missed_time_is_withdrawn_and_shown_as_missed(self):
        r.uc_save(notifications=True)
        self.approve()
        self.due(late=2 * 3600)
        self.calls.clear()
        self.command('status')
        out = self.output.getvalue()
        self.assertIn('did not run at that time', out)
        self.assertIn('No update is scheduled to restart servers.', out)
        self.assertNotIn('is approved to install at', out)
        self.assertIsNone(r.uc_approval())
        self.assertIn(('systemctl', 'disable', '--now', 'rust-manager-restart.timer'), self.calls)
        self.assertEqual(self.sent, ['manager-update-waiting'])
        self.assertIn('did not run at that time', (r.CONFIG / 'update/history.jsonl').read_text())
        self.assertEqual(self.server_calls, [])
        self.assert_unchanged()


class Scheduling(Tree):
    def test_off_by_default_and_silent(self):
        saved = r.uc_settings()
        self.assertEqual((saved['channel'], saved['auto'], saved['notifications'], saved['schedule']),
                         ('recommended', False, False, None))
        self.command('scheduled')
        self.assertEqual(self.requests, [])

    def test_schedule_writes_a_dropin_and_enables_only_its_own_timer(self):
        self.command('schedule', '04:45')
        dropin = r.SYSTEMD / 'rust-manager-update.timer.d/schedule.conf'
        self.assertIn('OnCalendar=*-*-* 04:45:00', dropin.read_text())
        self.assertEqual(self.calls, [('systemctl', 'daemon-reload'), ('systemctl', 'enable', 'rust-manager-update.timer'),
                                      ('systemctl', 'restart', 'rust-manager-update.timer')])
        self.command('schedule', 'off')
        self.assertEqual(self.calls[-1], ('systemctl', 'disable', '--now', 'rust-manager-update.timer'))
        self.assertIsNone(r.uc_settings()['schedule'])

    def test_bad_time(self):
        for value in ('25:00', '5', '05:00; reboot', '05:60'):
            self.refused('HH:MM', 'schedule', value)
        self.assertEqual(self.calls, [])

    def test_timer_not_installed(self):
        (r.SYSTEMD / 'rust-manager-update.timer').unlink()
        self.refused('is not installed', 'schedule', '05:00')

    def test_check_only_tells_once(self):
        self.offer()
        r.uc_save(schedule='05:00', notifications=True)
        self.command('scheduled')
        self.command('scheduled')
        self.assertEqual(self.sent, ['manager-available'])
        self.assert_unchanged()

    def test_notifications_stay_off_until_turned_on(self):
        self.offer()
        r.uc_save(schedule='05:00')
        self.command('scheduled')
        self.assertEqual(self.sent, [])
        self.command('notifications', 'on')
        self.assertTrue(r.uc_settings()['notifications'])

    def test_automatic_installation(self):
        self.offer()
        r.uc_save(schedule='05:00', auto=True, notifications=True)
        self.states['rust-dedicated.service'] = 'active'
        self.command('scheduled')
        self.assert_updated()
        self.assertEqual(self.sent, ['manager-updated'])
        self.assertEqual(self.server_calls, [])

    def test_a_release_that_failed_is_not_retried_unattended(self):
        files = package_files()
        files['ubuntu/rustctl.py'] = b'raise SystemExit(3)\n' + files['ubuntu/rustctl.py']
        data = build_zip(files)
        self.publish([release(NEW, OLD_REVISION + 1, data)], archives=[data])
        r.uc_save(schedule='05:00', auto=True, notifications=True)
        with self.assertRaises(ValueError):
            self.command('scheduled')
        self.requests.clear()
        self.command('scheduled')
        self.assertFalse([url for url, _ in self.requests if url.endswith('.zip')])
        self.assertIn('not retried', self.output.getvalue())
        self.assertEqual(self.sent, ['manager-update-failed'])
        self.assert_unchanged()

    def test_failed_check_is_recorded(self):
        r.uc_save(schedule='05:00')
        with self.assertRaises(ValueError):
            self.command('scheduled')
        self.assertIn('check-failed', (r.CONFIG / 'update/history.jsonl').read_text())


class Offline(Tree):
    def setUp(self):
        super().setUp()
        item, self.archive = self.offer()
        self.folder = self.base / 'usb'
        self.file = self.folder / 'update.zip'
        self.file.write_bytes(self.archive)
        self.place()
        self.served.clear()

    def place(self, **kwargs):
        index = self.publish([release(NEW, OLD_REVISION + 1, self.archive)], **kwargs)
        (self.folder / 'update-index.json').write_bytes(index)
        (self.folder / 'update-index.json.sig').write_bytes(sign(index))

    def test_install_from_a_file_uses_no_network(self):
        self.command('from', str(self.file))
        self.assert_updated()
        self.assertEqual(self.requests, [])
        self.assertEqual(self.file.read_bytes(), self.archive)

    def test_turning_down_the_restart_of_a_file_install_names_the_next_step(self):
        index = self.publish([release(NEW, OLD_REVISION + 1, self.archive, 1, True)])
        (self.folder / 'update-index.json').write_bytes(index)
        (self.folder / 'update-index.json.sig').write_bytes(sign(index))
        self.states.update({'rust-dedicated.service': 'active'})

        def answer(prompt=''):
            return 'no' if 'RESTART' in prompt else Tree.answer(self, prompt)
        with patch('builtins.input', answer):
            message = self.refused('Cancelled', 'from', str(self.file))
        self.assertNotIn('schedule-restart', message)
        self.assertIn('update-center from command again', message)
        self.assert_unchanged()

    def test_expired_index_warns_and_continues(self):
        self.place(expires='2020-01-01T00:00:00Z', next_source='https://elsewhere.example.test/i.json')
        self.command('from', str(self.file))
        self.assertIn('expired on 2020-01-01', self.output.getvalue())
        self.assertIsNone(r.uc_settings()['source'])
        self.assert_updated()

    def test_replayed_index(self):
        (r.CONFIG / 'update').mkdir(mode=0o700)
        (r.CONFIG / 'update/sequence').write_text('99\n')
        self.refused('older than one already accepted', 'from', str(self.file))
        self.assert_unchanged()

    def test_index_missing(self):
        (self.folder / 'update-index.json.sig').unlink()
        self.refused('Put update-index.json', 'from', str(self.file))

    def test_bad_signature(self):
        (self.folder / 'update-index.json.sig').write_bytes(sign(b'other bytes'))
        self.refused('not signed by a trusted key', 'from', str(self.file))
        self.assert_unchanged()

    def test_file_that_the_index_does_not_name(self):
        self.file.write_bytes(self.archive + b'x')
        self.refused('does not match the size and SHA-256', 'from', str(self.file))
        self.assert_unchanged()

    def test_no_such_file(self):
        self.refused('There is no file', 'from', str(self.folder / 'none.zip'))

    def test_a_symbolic_link_is_refused(self):
        link = self.folder / 'link.zip'
        link.symlink_to(self.file)
        self.refused('symbolic link', 'from', str(link))
        self.assert_unchanged()

    def test_a_file_that_grows_after_its_size_was_checked_is_copied_only_up_to_that_size(self):
        real = r.uc_space

        def space(folder, needed):
            real(folder, needed)
            with open(self.file, 'ab') as out:
                out.write(b'\0' * (8 << 20))
        with patch.object(r, 'uc_space', space):
            self.command('from', str(self.file))
        self.assert_updated()
        self.assertEqual(list(r.uc_staging().iterdir()), [])


class Commands(Tree):
    def test_menu_entry_help_and_search(self):
        actions = [entry[1] for entry in r.MENU]
        self.assertIn('update-center', actions)
        self.assertEqual(actions[actions.index('update')], 'update')
        self.assertIn(actions.index('update-center') + 1, r.menu_entries('beginner', 'management software'))
        r.help_text()
        self.assertIn('update-center updates this management software', self.output.getvalue())

    def test_main_routes_to_the_update_center_and_leaves_update_alone(self):
        with patch.object(r, 'update_center') as center, patch.object(os, 'getuid', return_value=1000):
            r.main('update-center', 'channel', 'beta')
            center.assert_called_once_with(('channel', 'beta'))
            center.reset_mock()
            with patch.object(r, 'offline') as game:
                r.main('update')
            center.assert_not_called()
            self.assertEqual(game.call_args.args[1], 'update')

    def test_root_is_required(self):
        with patch.object(os, 'getuid', return_value=1000), self.assertRaisesRegex(ValueError, 'sudo'):
            r.update_center(('check',))

    def test_health_reports_version_revision_and_readable_settings(self):
        result = self.run_manager(r.TOOL, 'health')
        self.assertEqual(json.loads(result.stdout), dict(version=OLD_VERSION, revision=OLD_REVISION, schema=1,
                                                         settings=['default', 'second']))
        self.assertFalse((r.CONFIG / 'update').exists())

    def test_migrate_is_refused_outside_a_transaction(self):
        result = self.run_manager(r.TOOL, 'migrate', '1', '2')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('run by the Update Center', result.stderr)

    def test_usage(self):
        self.refused('Usage: update-center', 'nonsense')
        self.refused('Usage: update-center', 'check', 'extra')

    def test_menu(self):
        self.offer()
        self.answers = ['7', 'beta', '1', '']
        r.uc_menu()
        self.assertEqual(r.uc_settings()['channel'], 'beta')
        self.assertIn('no release at the moment', self.output.getvalue())

    def test_menu_survives_a_refusal(self):
        self.answers = ['12', '']
        r.uc_menu()
        self.assertIn('no previous version', self.output.getvalue())


# Found before any test changes PATH.
PWSH = shutil.which('pwsh')
INDEX = dict(format=1, product='wildcat-rust-server-installer', sequence=3, published='2026-01-01T00:00:00Z',
             expires='2099-01-01T00:00:00Z', next_source=None,
             channels=dict(stable=None, recommended='2.0.0-rc.3', beta=None, alpha=None),
             releases=[dict(version='2.0.0-rc.3', revision=12, config_schema=1, notes='Notes',
                            notes_url='https://updates.example.test/notes',
                            assets=dict(ubuntu=dict(url='https://updates.example.test/u.zip', size=10, sha256='a' * 64,
                                                    restart_required=False, restart_reason='')))])


def fixture_key_pem():
    """The fixture key written as a PEM file, as a maintainer might try to use it."""
    secret = json.loads((ROOT / 'tests/fixtures/update-test-key.json').read_text())
    n, e, d = (int(secret[name], 16) for name in ('n', 'e', 'd'))
    k = d * e - 1
    t = (k & -k).bit_length() - 1
    for g in range(2, 100):
        y = pow(g, k >> t, n)
        for _ in range(t):
            x = pow(y, 2, n)
            if x == 1 and y not in (1, n - 1):
                p = __import__('math').gcd(y - 1, n)
                break
            y = x
        else:
            continue
        break
    q = n // p

    def integer(value):
        body = value.to_bytes(value.bit_length() // 8 + 1, 'big')
        return b'\x02' + length(len(body)) + body

    def length(size):
        return bytes([size]) if size < 128 else bytes([0x80 | ((size.bit_length() + 7) // 8)]) + size.to_bytes((size.bit_length() + 7) // 8, 'big')
    body = b''.join(integer(value) for value in (0, n, e, d, p, q, d % (p - 1), d % (q - 1), pow(q, -1, p)))
    der = b'\x30' + length(len(body)) + body
    text = base64.encodebytes(der).decode().replace('\n', '')
    lines = '\n'.join(text[i:i + 64] for i in range(0, len(text), 64))
    return f'-----BEGIN RSA PRIVATE KEY-----\n{lines}\n-----END RSA PRIVATE KEY-----\n'


@unittest.skipUnless(shutil.which('openssl'), 'needs openssl')
class SigningTool(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.tool = [sys.executable, '-B', str(ROOT / 'tools/sign_update_index.py')]
        self.key = self.folder / 'key.pem'
        # A throwaway key that exists only for the length of this test.
        subprocess.run(['openssl', 'genrsa', '-out', str(self.key), '3072'], check=True, capture_output=True)

    def signs(self, index, key=None):
        path = self.folder / 'update-index.json'
        path.write_bytes(index if isinstance(index, bytes) else json.dumps(index).encode())
        (self.folder / 'update-index.json.sig').unlink(missing_ok=True)
        result = subprocess.run([*self.tool, 'sign', str(key or self.key), str(path), '--allow-unlisted-key'], capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, (self.folder / 'update-index.json.sig').exists())
        return result

    def test_only_an_index_the_managers_accept_is_signed(self):
        def changed(**fields):
            return dict(INDEX, **fields)

        def asset(**fields):
            return changed(releases=[dict(INDEX['releases'][0], assets=dict(ubuntu=dict(INDEX['releases'][0]['assets']['ubuntu'], **fields)))])
        bad = [b'{"format": 1}', b'[]', b'not json', changed(product='other'), changed(sequence=0), changed(format=2),
               changed(expires='soon'), changed(next_source='http://plain.example.test/i.json'),
               changed(channels=dict(stable=None)), changed(channels=dict(INDEX['channels'], beta='9.9.9')),
               changed(releases=INDEX['releases'] * 2), asset(sha256='A' * 64), asset(size=0), asset(url='ftp://x'),
               asset(restart_required='no'), changed(releases=[dict(INDEX['releases'][0], notes='x' * 4001)])]
        for index in bad:
            data = index if isinstance(index, bytes) else json.dumps(index).encode()
            with self.subTest(index=data[:80]):
                result = self.signs(index)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('Nothing was signed', result.stderr)
                with self.assertRaises((ValueError, KeyError, TypeError)):
                    r.uc_parse_index(data)
        result = self.signs(changed(expires='2020-01-01T00:00:00Z'))
        self.assertIn('already expired', result.stderr)
        self.assertEqual(self.signs(INDEX).returncode, 0)
        self.assertEqual(self.signs(changed(sequence=10**18 - 1)).returncode, 0)
        self.assertNotEqual(self.signs(changed(sequence=10**18)).returncode, 0)
        r.uc_parse_index(json.dumps(INDEX).encode())

    @staticmethod
    def windows_only_refusals():
        """Indexes Ubuntu reads but Windows refuses as a whole, so the signing tool must refuse them too."""
        def changed(**fields):
            return dict(INDEX, **fields)

        release = INDEX['releases'][0]

        def released(**fields):
            return changed(releases=[dict(release, **fields)])

        def asset(**fields):
            return released(assets=dict(ubuntu=dict(release['assets']['ubuntu'], **fields)))

        def versioned(version):
            return changed(channels=dict(INDEX['channels'], recommended=version), releases=[dict(release, version=version)])
        text = json.dumps(INDEX)
        return [asset(restart_reason='x' * 1001), released(notes='x' * 3999 + '\U0001F600'), versioned('2.0.0rc3'),
                versioned('v2.0.0'), versioned('1234567.0.0'), versioned('2.0.0+build.1'),
                asset(url='https://updates.example.test/a"b.zip'), asset(url='https://updates.example.test/<a>.zip'),
                asset(url='https://updates.example.test/a\\b.zip'), released(notes_url='https://' + 'a' * 1993),
                released(revision=1000000000), released(config_schema=1000000000), changed(sequence=1 << 63),
                changed(releases=[release, dict(release, version='2.0.0-RC.3')]),
                text.replace('"notes": "Notes"', '"notes": "Notes", "Notes": "Again"').encode(),
                text.replace('"notes": "Notes"', '"notes": "Notes", "": 1').encode()]

    def test_an_index_windows_refuses_is_not_signed(self):
        for index in self.windows_only_refusals():
            data = index if isinstance(index, bytes) else json.dumps(index).encode()
            with self.subTest(index=data[:120]):
                result = self.signs(index)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('Nothing was signed', result.stderr)
        self.assertEqual(self.signs(INDEX).returncode, 0)

    def test_mirrors_are_signed_only_when_both_managers_accept_them(self):
        def with_mirrors(mirrors):
            asset = dict(INDEX['releases'][0]['assets']['ubuntu'], mirrors=mirrors)
            return dict(INDEX, releases=[dict(INDEX['releases'][0], assets=dict(ubuntu=asset))])
        for name, mirrors in Mirrors.invalid_mirror_lists().items():
            with self.subTest(name):
                result = self.signs(with_mirrors(mirrors))
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('Nothing was signed', result.stderr)
        for mirrors in Mirrors.mirror_cases()['valid']:
            with self.subTest(mirrors):
                self.assertEqual(self.signs(with_mirrors(mirrors)).returncode, 0)
        for key in Mirrors.mirror_cases()['capitals']:
            with self.subTest(key):
                asset = dict(INDEX['releases'][0]['assets']['ubuntu'], **{key: ['https://m.example.test/a']})
                result = self.signs(dict(INDEX, releases=[dict(INDEX['releases'][0], assets=dict(ubuntu=asset))]))
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('small letters', result.stderr)
        for text in ('https://m.example.test/a"b', 'https://m.example.test/<a>', 'https://m.example.test/a\\b'):
            with self.subTest(text):
                self.assertNotEqual(self.signs(with_mirrors([text])).returncode, 0)

    def test_numbers_nesting_and_dates_powershell_misreads_are_not_signed(self):
        release = INDEX['releases'][0]
        text = json.dumps(INDEX)

        def extra(value):
            return (text[:-1] + ', "extra": ' + value + '}').encode()

        def released(**fields):
            return dict(INDEX, releases=[dict(release, **fields)])

        def asset(**fields):
            return released(assets=dict(ubuntu=dict(release['assets']['ubuntu'], **fields)))
        bad = [extra('NaN'), extra('Infinity'), extra('-Infinity'), extra('1e999'), extra('[[[[[[1]]]]]]'),
               extra('{"a": {"b": {"c": {"d": {"e": {"f": 1}}}}}}'), b'[' * 100000 + b']' * 100000,
               released(notes='2026-12-17T10:00:00Z'), released(notes='2026-12-17T10:00:00.1234567+01:00'),
               released(notes='/Date(0)/'), asset(restart_reason='2026-12-17T10:00:00+0100')]
        for index in bad:
            data = index if isinstance(index, bytes) else json.dumps(index).encode()
            with self.subTest(index=data[-80:]):
                result = self.signs(index)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('Nothing was signed', result.stderr)
        # Text that only begins with a date, nesting the format already has, and ordinary numbers are signed.
        for index in (released(notes='2026-12-17T10:00:00Z: security fixes'), asset(restart_reason='2026-12-17'),
                      extra('[[[[1.5]]]]')):
            with self.subTest(index=index[-80:] if isinstance(index, bytes) else index):
                self.assertEqual(self.signs(index).returncode, 0)

    @unittest.skipUnless(PWSH, 'needs PowerShell to run the Windows index parser')
    def test_the_windows_manager_agrees_with_the_signing_tool(self):
        script = self.folder / 'parse.ps1'
        script.write_text("""param([string]$Repo,[Parameter(ValueFromRemainingArguments=$true)][string[]]$Paths)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $Repo 'windows/Common.ps1')
. (Join-Path $Repo 'windows/UpdateCenter.ps1')
# The signature is not what is tested here, only what the parser accepts after it.
function Get-UpdateSigner { 'test' }
foreach ($path in $Paths) {
    try { $null = ConvertFrom-UpdateIndex ([IO.File]::ReadAllBytes($path)) ([Text.Encoding]::ASCII.GetBytes('AAAA')) ([pscustomobject]@{Keys=@()}); 'accepted' }
    catch { 'refused' }
}
""")
        windows = dict(INDEX['releases'][0]['assets']['ubuntu'], url='https://updates.example.test/w.zip')
        accepted = [INDEX, dict(INDEX, releases=[dict(INDEX['releases'][0], assets=dict(INDEX['releases'][0]['assets'], windows=windows))])]
        cases = [(index, 'accepted') for index in accepted] + [(index, 'refused') for index in self.windows_only_refusals()]
        paths = []
        for number, (index, _) in enumerate(cases):
            path = self.folder / f'index-{number}.json'
            path.write_bytes(index if isinstance(index, bytes) else json.dumps(index).encode())
            paths.append(str(path))
        result = subprocess.run([PWSH, '-NoProfile', '-NonInteractive', '-File', str(script), str(ROOT), *paths],
                                capture_output=True, text=True, timeout=300)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.split(), [expected for _, expected in cases])
        for index, _ in cases[:len(accepted)]:
            self.assertEqual(self.signs(index).returncode, 0)

    def test_the_public_test_key_is_refused(self):
        key = self.folder / 'test-key.pem'
        key.write_text(fixture_key_pem())
        result = self.signs(INDEX, key)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('public test key', result.stderr)
        result = subprocess.run([*self.tool, 'public', str(key), 'test'], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('public test key', result.stderr)

    def test_signature_and_public_key_work_with_the_manager(self):
        with tempfile.TemporaryDirectory() as tmp:
            key, index = Path(tmp) / 'key.pem', Path(tmp) / 'update-index.json'
            # A throwaway key that exists only for the length of this test.
            subprocess.run(['openssl', 'genrsa', '-out', str(key), '3072'], check=True, capture_output=True)
            index.write_text(json.dumps(INDEX))
            tool = [sys.executable, '-B', str(ROOT / 'tools/sign_update_index.py')]
            subprocess.run([*tool, 'sign', str(key), str(index), '--allow-unlisted-key'], check=True, capture_output=True)
            printed = subprocess.run([*tool, 'public', str(key), 'maintainer'], check=True, capture_output=True).stdout
            keys, sources = r.uc_trust_data(printed)
            self.assertEqual((keys[0]['id'], sources), ('maintainer', json.loads((ROOT / 'ubuntu/update-trust.json').read_text())['sources']))
            signature = base64.b64decode((index.parent / 'update-index.json.sig').read_bytes().strip(), validate=True)
            self.assertTrue(r.uc_signed_by(index.read_bytes(), signature, keys[0]))
            spare = Path(tmp) / 'spare.pem'
            subprocess.run(['openssl', 'genrsa', '-out', str(spare), '3072'], check=True, capture_output=True)
            both = subprocess.run([*tool, 'public', str(key), 'main', str(spare), 'spare'], check=True, capture_output=True).stdout
            keys, _ = r.uc_trust_data(both)
            self.assertEqual([item['id'] for item in keys], ['main', 'spare'])
            self.assertTrue(r.uc_signed_by(index.read_bytes(), signature, keys[0]))
            self.assertFalse(r.uc_signed_by(index.read_bytes(), signature, keys[1]))
            twice = subprocess.run([*tool, 'public', str(key), 'main', str(key), 'spare'], capture_output=True)
            self.assertNotEqual(twice.returncode, 0)


class Installer(unittest.TestCase):
    """The real installer script in a temporary tree, with every system command replaced."""

    def setUp(self):
        import test_ubuntu
        self.case = test_ubuntu.UnfinishedInstall('test_upgrade_shows_both_versions')
        self.case.setUp()
        self.addCleanup(self.case.doCleanups)
        self.base = self.case.base
        (self.base / 'opt/rustserver/configured').touch()
        (self.base / 'package/ubuntu/rustctl.py').write_text('pass\n')
        self.trust = self.base / 'etc/rust-dedicated/update-trust.json'

    def test_upgrade_installs_the_trust_file_and_the_timer_without_enabling_it(self):
        code, out, calls = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), (self.base / 'package/ubuntu/update-trust.json').read_bytes())
        self.assertTrue((self.base / 'etc/systemd/system/rust-manager-update.timer').is_file())
        self.assertTrue((self.base / 'etc/systemd/system/rust-manager-update.service').is_file())
        self.assertEqual([line for line in calls.splitlines() if 'enable' in line],
                         ['systemctl enable rust-manager-recover.service'])

    def test_same_revision_keyless_install_gets_the_published_verification_keys(self):
        for manager in (self.base / "bin/rustctl", self.base / "package/ubuntu/rustctl.py"):
            manager.write_text(f"MANAGER_REVISION = {r.MANAGER_REVISION}\n")
        self.trust.write_bytes(EMPTY_TRUST)
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), (ROOT / 'ubuntu/update-trust.json').read_bytes())

    def test_a_package_without_keys_keeps_installed_keys(self):
        (self.base / 'package/ubuntu/update-trust.json').write_bytes(EMPTY_TRUST)
        self.trust.write_bytes(TRUST)
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), TRUST)

    def test_a_package_with_keys_replaces_the_trust_file(self):
        self.trust.write_bytes(EMPTY_TRUST)
        (self.base / 'package/ubuntu/update-trust.json').write_bytes(TRUST)
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), TRUST)

    def test_upgrade_waits_for_an_interrupted_update_to_be_recovered(self):
        (self.base / 'etc/rust-dedicated/update').mkdir()
        (self.base / 'etc/rust-dedicated/update/journal.json').write_text('{}')
        before = (self.base / 'bin/rustctl').read_text()
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 1, out)
        self.assertIn('Finish it first', out)
        self.assertEqual((self.base / 'bin/rustctl').read_text(), before)

    def stubs(self, installed, packaged):
        """An installed and a packaged manager stub with the given revisions."""
        for path, revision in ((self.base / 'bin/rustctl', installed), (self.base / 'package/ubuntu/rustctl.py', packaged)):
            path.write_text(f'#!/bin/sh\necho "rustctl $*" >>{self.base}/calls\nexit 0\nMANAGER_REVISION = {revision}\n')

    def test_resume_refuses_to_downgrade_the_shared_manager(self):
        os.unlink(self.base / 'opt/rustserver/configured')
        self.stubs(12, 11)
        before = (self.base / 'bin/rustctl').read_bytes()
        code, out, calls = self.case.install('FINISH\n')
        self.assertEqual((code, calls), (1, ''), out)
        self.assertIn('newer than this package', out)
        self.assertEqual((self.base / 'bin/rustctl').read_bytes(), before)

    def test_resume_refuses_while_an_update_is_interrupted(self):
        os.unlink(self.base / 'opt/rustserver/configured')
        self.stubs(11, 11)
        (self.base / 'etc/rust-dedicated/update').mkdir()
        (self.base / 'etc/rust-dedicated/update/journal.json').write_text('{}')
        code, out, calls = self.case.install('FINISH\n')
        self.assertEqual((code, calls), (1, ''), out)
        self.assertIn('Finish it first', out)

    def add_instance(self):
        result = subprocess.run(['bash', str(self.base / 'package/ubuntu-install.sh'), '--instance', 'extra'],
                                capture_output=True, text=True)
        return result.returncode, result.stdout + result.stderr

    def test_adding_a_server_refuses_to_downgrade_the_shared_manager(self):
        self.stubs(12, 11)
        before = (self.base / 'bin/rustctl').read_bytes()
        code, out = self.add_instance()
        self.assertEqual(code, 1, out)
        self.assertIn('newer than this package', out)
        self.assertEqual((self.base / 'bin/rustctl').read_bytes(), before)
        self.assertFalse((self.base / 'etc/rust-dedicated/instances').exists())

    def test_adding_a_server_refuses_while_an_update_is_interrupted(self):
        self.stubs(11, 11)
        (self.base / 'etc/rust-dedicated/update').mkdir()
        (self.base / 'etc/rust-dedicated/update/journal.json').write_text('{}')
        code, out = self.add_instance()
        self.assertEqual(code, 1, out)
        self.assertIn('Finish it first', out)

    def test_upgrade_refuses_to_downgrade_the_manager(self):
        self.stubs(12, 11)
        before = (self.base / 'bin/rustctl').read_bytes()
        code, out, calls = self.case.upgrade('UPGRADE\n')
        self.assertEqual((code, calls), (1, ''), out)
        self.assertIn('newer than this package', out)
        self.assertEqual((self.base / 'bin/rustctl').read_bytes(), before)

    def test_keys_stay_after_a_rollback_to_the_packages_revision(self):
        self.trust.write_bytes(TRUST)
        (self.base / 'package/ubuntu/update-trust.json').write_bytes(TRUST.replace(b'test-only', b'revoked'))
        self.stubs(11, 11)
        (self.base / 'etc/rust-dedicated/update').mkdir()
        (self.base / 'etc/rust-dedicated/update/trust-revision').write_text('12\n')
        (self.base / 'package/ubuntu/rustctl.py').write_text('MANAGER_REVISION = 12\n')
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), TRUST)

    def test_an_older_keyed_package_keeps_rotated_keys(self):
        self.trust.write_bytes(TRUST)
        older = TRUST.replace(b'test-only', b'revoked')
        (self.base / 'package/ubuntu/update-trust.json').write_bytes(older)
        (self.base / 'bin/rustctl').write_text('MANAGER_REVISION = 12\n')
        (self.base / 'package/ubuntu/rustctl.py').write_text('MANAGER_REVISION = 11\n')
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 1, out)
        self.assertEqual(self.trust.read_bytes(), TRUST)

    def test_a_keyed_package_of_the_same_revision_keeps_installed_keys(self):
        self.trust.write_bytes(TRUST)
        other = TRUST.replace(b'test-only', b'revoked')
        (self.base / 'package/ubuntu/update-trust.json').write_bytes(other)
        (self.base / 'bin/rustctl').write_text('MANAGER_REVISION = 11\n')
        (self.base / 'package/ubuntu/rustctl.py').write_text('MANAGER_REVISION = 11\n')
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), TRUST)

    def test_a_keyed_package_of_a_newer_revision_replaces_them(self):
        self.trust.write_bytes(TRUST)
        newer = TRUST.replace(b'test-only', b'rotated')
        (self.base / 'package/ubuntu/update-trust.json').write_bytes(newer)
        (self.base / 'bin/rustctl').write_text('MANAGER_REVISION = 11\n')
        (self.base / 'package/ubuntu/rustctl.py').write_text('MANAGER_REVISION = 12\n')
        code, out, _ = self.case.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trust.read_bytes(), newer)

    def test_fresh_install_paths_carry_the_trust_file_and_units(self):
        script = (ROOT / 'ubuntu-install.sh').read_text()
        self.assertIn('manager-update,manager-restart}.{service,timer}', script)
        os.unlink(self.base / 'opt/rustserver/configured')
        stub = f'#!/bin/sh\necho "rustctl $*" >>{self.base}/calls\n'
        (self.base / 'package/ubuntu/rustctl.py').write_text(stub)
        (self.base / 'bin/rustctl').write_text(stub)
        code, out, _ = self.case.install('FINISH\n')
        self.assertEqual(code, 0, out)
        self.assertTrue(self.trust.is_file())


class NewerRule(Tree):
    """The one rule for offering an update, from the table that the Windows tests read too."""
    CASES = json.loads((ROOT / 'tests/fixtures/update-rule-cases.json').read_text())['cases']

    def test_table(self):
        for case in self.CASES:
            installed = dict(version=case['installed'][0], revision=case['installed'][1])
            candidate = dict(version=case['candidate'][0], revision=case['candidate'][1])
            with self.subTest(installed=case['installed'], candidate=case['candidate']):
                self.assertEqual(r.uc_relation(installed, candidate), case['state'])

    def test_choose_follows_the_table(self):
        for case in self.CASES:
            installed = dict(version=case['installed'][0], revision=case['installed'][1], settings_schema=1)
            version, revision = case['candidate']
            item = dict(version=version, revision=revision, assets={'ubuntu': {}})
            index = dict(releases=[item], channels={'recommended': version})
            with self.subTest(installed=case['installed'], candidate=case['candidate']), \
                    patch.object(r, 'uc_installed', return_value=installed):
                self.assertEqual(r.uc_choose(index) is item, case['state'] == 'newer')
                if case['state'] in ('older', 'inconsistent'):
                    with self.assertRaises(ValueError):
                        r.uc_choose(index, version)
                else:
                    self.assertEqual(r.uc_choose(index, version) is item, case['state'] == 'newer')

    def test_a_higher_version_with_a_lower_revision_says_so(self):
        message = r.uc_refusal(dict(version='2.0.0', revision=13), dict(version='2.1.0-alpha.1', revision=10), 'older')
        self.assertIn('is not newer', message)
        self.assertIn('manager revision 10 is not above the installed 13', message)
        self.assertNotIn('is older than', message)

    def test_numeric_identifiers_of_any_length_are_ordered(self):
        big = '9' * 80
        self.assertEqual(r.uc_version_order(f'2.0.0-rc.{big}', f'2.0.0-rc.{big[:-1]}8'), 1)
        self.assertEqual(r.uc_version_order(f'2.0.0-rc.0{big}', f'2.0.0-rc.{big}'), 0)

    def test_unreadable_version_is_refused(self):
        with self.assertRaises(ValueError):
            r.uc_version_order('2.0', '2.0.0')

    def test_a_signed_older_version_with_a_higher_revision_is_refused(self):
        data = build_zip(package_files())
        self.publish([release('1.9.0', OLD_REVISION + 1, data)], archives=[data])
        self.refused('Downgrades are refused', 'install', '1.9.0')
        self.assert_unchanged()

    def test_a_higher_version_with_the_same_revision_is_not_offered(self):
        data = build_zip(package_files())
        self.publish([release(NEW, OLD_REVISION, data)], archives=[data])
        self.refused('not offered', 'install', NEW)
        self.command('check')
        self.assertIn('not newer', self.output.getvalue())
        self.assert_unchanged()

    def test_the_same_version_with_a_higher_revision_is_not_offered(self):
        data = build_zip(package_files())
        self.publish([release(OLD_VERSION, OLD_REVISION + 1, data)], archives=[data])
        self.refused('not offered', 'install', OLD_VERSION)
        self.assert_unchanged()

    def test_an_offline_file_follows_the_same_rule(self):
        data = build_zip(package_files())
        index = self.publish([release('1.9.0', OLD_REVISION + 1, data)])
        folder = self.base / 'usb'
        (folder / 'update.zip').write_bytes(data)
        (folder / 'update-index.json').write_bytes(index)
        (folder / 'update-index.json.sig').write_bytes(sign(index))
        self.refused('Downgrades are refused', 'from', str(folder / 'update.zip'))
        self.assert_unchanged()


if __name__ == '__main__':
    unittest.main()
