# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
import contextlib
import datetime
import fcntl
import hashlib
import http.client
import io
import itertools
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
from types import SimpleNamespace
import unittest
import urllib.error
import zipfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'ubuntu'))
import rustctl as r


class Vanilla(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        self.c = {key: field[1] for key, field in r.FIELDS.items()}
        self.steam = home / 'steam'
        paths = patch.multiple(r, HOME=home, GAME=home / 'game', STEAM=str(self.steam),
                               BACKUPS=home / 'backups', SETTINGS=home / 'settings.json',
                               CONFIG=home / 'etc')
        paths.start()
        self.addCleanup(paths.stop)
        self.cfg = home / 'game/server/rustserver/cfg'
        self.addCleanup(os.umask, os.umask(0o077))
        # Free space on the test host must not decide results; low-space cases patch their own value.
        space = patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 40))
        space.start()
        self.addCleanup(space.stop)

    def install(self):
        self.steam.write_text("""#!/bin/sh
set -eu
echo "$@" > "$2/args"
cp /bin/true "$2/RustDedicated"
cp "$2/RustDedicated" "$2/steamclient.so"
echo "Success! App '258550' fully installed."
""")
        self.steam.chmod(0o700)
        r.download(self.c)

    def test_input(self):
        for key, value in [('port', '028015'), ('port', '65536'), ('identity', '..'),
                           ('hostname', 'a|b'), ('hostname', 'a\nb'), ('owner', '1'),
                           ('seed', '2147483648'), ('worldsize', '999'), ('branch', 'dev')]:
            self.assertFalse(r.valid(key, value), (key, value))
        self.assertTrue(r.valid('hostname', 'São Paulo'))
        with self.assertRaises(ValueError):
            r.available(dict(self.c, port=self.c['rcon']))

    def test_optional_consent(self):
        with patch('builtins.input', side_effect=[EOFError, '', 'no', 'y']):
            for expected in (False, False, False, True):
                self.assertEqual(r.opt_in('Allow'), expected)

    def test_defaults_and_cancel(self):
        dest = r.HOME / 'output'
        with patch('builtins.input', side_effect=['', ' ', '', 'no']), patch.object(r, 'available'):
            r.wizard(dest)
        self.assertFalse(dest.exists())

    def test_credentials(self):
        first, second = r.HOME / 'first', r.HOME / 'second'
        for path in (first, second):
            r.write_credentials(path)
            r.check_credentials(path)
        self.assertTrue(first.read_bytes() != second.read_bytes())
        with self.assertRaises(FileExistsError):
            r.write_credentials(first)
        second.chmod(0o644)
        with self.assertRaises(ValueError):
            r.check_credentials(second)
        first.write_text('')
        with self.assertRaises(ValueError):
            r.check_credentials(first)

    def test_prestart_backup(self):
        self.install()
        (r.HOME / 'backup-before-start').touch()
        with patch.object(r, 'supervise', return_value=0) as launch, (r.HOME / 'lock').open('w') as lock:
            r.serve(self.c, lock)
            launch.assert_called_once()
        name = next(r.BACKUPS.iterdir()).name
        r.verify('rustserver', name)
        with patch.object(r, 'supervise', return_value=0) as launch, patch.object(r, 'backup', side_effect=OSError):
            with self.assertRaises(OSError):
                r.serve(self.c, None)
            launch.assert_not_called()

    def test_install(self):
        self.c['branch'] = 'staging'
        self.install()
        self.assertIn('258550 -beta staging validate', (r.GAME / 'args').read_text())
        secret = self.cfg / 'server.cfg'
        self.assertEqual(secret.stat().st_mode & 0o777, 0o600)
        with self.assertRaises(ValueError):
            r.download(self.c)
        with patch.object(r, 'supervise', return_value=0) as launch, (r.HOME / 'lock').open('w') as lock:
            r.serve(self.c, lock)
            args = launch.call_args.args[0]
            self.assertIn('127.0.0.1', args)
            self.assertIn('My Rust Server', args)
            self.assertNotIn(secret.read_text().split('"')[1], str(args))

    def test_update_and_rollback(self):
        self.install()
        old = r.GAME / 'old-build'
        old.write_text('original')
        save = self.cfg.parent / 'test.sav'
        save.write_text('world')
        with patch('builtins.input', return_value='yes'), self.assertRaises(ValueError):
            r.update(self.c)
        self.assertTrue(old.exists())
        with patch('builtins.input', return_value='UPDATE rustserver'):
            r.update(self.c)
        self.assertFalse(old.exists())
        self.assertEqual(save.read_text(), 'world')
        save.write_text('later')
        with patch('builtins.input', return_value='ROLLBACK rustserver'):
            r.update(self.c, rollback=True)
        self.assertEqual(old.read_text(), 'original')
        self.assertEqual(save.read_text(), 'world')
        self.assertEqual((r.HOME / 'previous/game/server/rustserver/test.sav').read_text(), 'later')
        (r.HOME / 'previous/game/RustDedicated').write_text('bad')
        with self.assertRaises(ValueError):
            r.update(self.c, rollback=True)

    def test_failed_update(self):
        self.install()
        before = r.manifest(r.GAME)
        self.steam.write_text('#!/bin/sh\nexit 1\n')
        with patch('builtins.input', return_value='UPDATE rustserver'), self.assertRaises(subprocess.CalledProcessError):
            r.update(self.c)
        self.assertEqual(before, r.manifest(r.GAME))
        self.assertEqual(len(list(r.BACKUPS.iterdir())), 1)

    def test_failure(self):
        for code in (1, 0):
            self.steam.write_text(f'#!/bin/sh\nexit {code}\n')
            self.steam.chmod(0o700)
            with self.assertRaises((ValueError, subprocess.CalledProcessError)):
                r.download(self.c)
            self.assertFalse(self.cfg.exists())

    def test_admin(self):
        self.install()
        users = self.cfg / 'users.cfg'
        first = b'ownerid 76561198000000000 "Name"'
        users.write_bytes(first)
        for _ in range(2):
            r.add_admin(self.cfg, 'moderatorid', '76561198000000001')
        self.assertEqual(users.read_bytes(), first + b'\nmoderatorid 76561198000000001 "" ""\n')
        with self.assertRaises(ValueError):
            r.add_admin(self.cfg, 'ownerid', '76561198000000001')

    def test_restore(self):
        self.install()
        save = self.cfg.parent / 'map.sav'
        save.write_bytes(b'old')
        r.backup('rustserver')
        name = next(r.BACKUPS.iterdir()).name
        save.write_bytes(b'new')
        with patch('builtins.input', return_value='yes'), self.assertRaises(ValueError):
            r.restore('rustserver', name)
        self.assertEqual(save.read_bytes(), b'new')
        with patch('builtins.input', return_value='RESTORE rustserver'):
            r.restore('rustserver', name)
        self.assertEqual(save.read_bytes(), b'old')
        (r.BACKUPS / name / 'rustserver/map.sav').write_bytes(b'corrupt')
        with self.assertRaises(ValueError):
            r.restore('rustserver', name)
        self.assertEqual(save.read_bytes(), b'old')

    def test_link_and_space(self):
        self.install()
        link = self.cfg / 'link'
        link.symlink_to(self.steam)
        with self.assertRaises(ValueError):
            r.backup('rustserver')
        link.unlink()
        with patch.object(r.shutil, 'disk_usage') as usage, self.assertRaises(ValueError):
            usage.return_value.free = 0
            r.backup('rustserver')

    def test_readiness(self):
        sockets = '\n'.join(f'{proto} LISTEN 0 0 {host}:{port} *:* users:(("Rust",pid=42,fd=2))'
                            for proto, host, port in [('udp', '*', 28015), ('udp', '*', 28017),
                                                      ('tcp', '127.0.0.1', 28016)])
        self.assertTrue(r.listening(self.c, '42', sockets))
        self.assertFalse(r.listening(self.c, '4', sockets))
        with self.assertRaises(ValueError):
            r.listening(self.c, '42', sockets.replace('127.0.0.1', '*'))

    def test_readiness_distinguishes_console_from_game_and_network(self):
        for reply, message in [({'Framerate': 30}, 'local server console answered'),
                               (r.NoConsole('private detail'), 'not confirmed yet'),
                               (TimeoutError('private detail'), 'not confirmed yet')]:
            with patch.object(r, 'run', return_value=SimpleNamespace(stdout='42')), \
                    patch.object(r, 'listening', return_value=True), \
                    patch.object(r, 'journal_match', return_value=True), \
                    patch.object(r, 'console_json', side_effect=[reply]) as probe, \
                    contextlib.redirect_stdout(io.StringIO()) as output:
                r.ready(self.c, tries=1)
                probe.assert_called_once_with('serverinfo', timeout=4)
                text = output.getvalue()
                self.assertIn('Game and query UDP bound.', text)
                self.assertIn(message, text)
                self.assertNotIn('RCON', text)
                self.assertNotIn('private detail', text)

    def test_missing_startup_record_cannot_be_replaced_by_console_reply(self):
        with patch.object(r, 'run', return_value=SimpleNamespace(stdout='42')), \
                patch.object(r, 'listening', return_value=True), \
                patch.object(r, 'journal_match', return_value=False), \
                patch.object(r, 'console_json') as probe, patch.object(r.time, 'sleep'):
            with self.assertRaisesRegex(ValueError, 'Startup timed out'):
                r.ready(self.c, tries=1)
            probe.assert_not_called()

    def test_support(self):
        with patch.object(sys.stdin, 'isatty', return_value=True), patch.object(
                sys.stdout, 'isatty', return_value=True), patch.object(r, 'visit') as visit:
            with patch('builtins.input', side_effect=['', '3', '1', '2', EOFError]) as ask:
                r.support_prompt(False)
                ask.assert_not_called()
                r.support_prompt(True)
                r.support_prompt(True)
                visit.assert_not_called()
                r.support_prompt(True)
                visit.assert_called_once_with('https://wildcatstudio.us/support/')
                r.support_prompt(True)
                visit.assert_called_with('https://wildcatstudio.us/')
                r.support_prompt(True)
                with patch.object(sys.stdin, 'isatty', return_value=False):
                    r.support_prompt(True)
                self.assertEqual(ask.call_count, 5)
            support = 1 + [entry[1] for entry in r.MENU].index('support')
            with patch('builtins.input', side_effect=[str(support), '', '']):
                r.menu(self.c)
                visit.assert_called_with(r.SUPPORT)

    def test_browser(self):
        with patch.dict(os.environ, {}, clear=True), patch.object(r, 'run') as launch, patch.object(
                os, 'getuid', return_value=1000), patch.object(r.shutil, 'which', return_value='/usr/bin/xdg-open'):
            r.visit(r.SUPPORT)
            os.environ.update(DISPLAY=':1', SSH_CONNECTION='remote')
            r.visit(r.SUPPORT)
            launch.assert_not_called()
            del os.environ['SSH_CONNECTION']
            with patch.object(r.shutil, 'which', return_value=None):
                r.visit(r.SUPPORT)
            launch.assert_not_called()
            launch.side_effect = OSError
            r.visit(r.SUPPORT)
            self.assertEqual(launch.call_args.args, ('/usr/bin/xdg-open', 'https://wildcatstudio.us/support/'))
            with self.assertRaises(ValueError):
                r.visit(r.SUPPORT + '?x=1')

    def test_wipes(self):
        self.install()
        world = self.cfg.parent / 'proceduralmap.3500.1337.291.sav'
        bp = self.cfg.parent / 'player.blueprints.20.db'
        other = self.cfg.parent / 'proceduralmap.3500.1338.291.sav'
        for path in (world, bp, other):
            path.write_bytes(b'data')
        with patch('builtins.input', return_value='yes'), self.assertRaises(ValueError):
            r.wipe(self.c, 'map')
        self.assertTrue(world.exists())
        with patch('builtins.input', return_value='WIPE map rustserver'):
            r.wipe(self.c, 'map')
        self.assertFalse(world.exists())
        self.assertTrue(bp.exists())
        with patch('builtins.input', return_value='WIPE blueprints rustserver'):
            r.wipe(self.c, 'blueprints')
        self.assertFalse(bp.exists())
        self.assertTrue(other.exists())
        self.assertEqual(len(list(r.BACKUPS.iterdir())), 2)

    def test_remove_role(self):
        self.install()
        r.add_admin(self.cfg, 'ownerid', '76561198000000001')
        r.add_admin(self.cfg, 'moderatorid', '76561198000000002')
        with patch('builtins.input', return_value='REMOVE 76561198000000002'):
            r.roles('rustserver', '76561198000000002')
        self.assertEqual((self.cfg / 'users.cfg').read_text(), 'ownerid 76561198000000001 "" ""\n')

    def test_wait_save_timeout(self):
        with patch.object(r, 'journal_match', return_value=False), patch.object(r.time, 'sleep'):
            with self.assertRaises(ValueError):
                r.wait_for_save()

    def test_interrupt_exchange(self):
        self.install()
        r.backup('rustserver')
        name = next(r.BACKUPS.iterdir()).name
        (self.cfg / 'marker').write_text('preserve')
        with patch.object(r, 'exchange', side_effect=OSError), patch('builtins.input', return_value='RESTORE rustserver'):
            with self.assertRaises(OSError):
                r.restore('rustserver', name)
        self.assertEqual((self.cfg / 'marker').read_text(), 'preserve')

class Commands(unittest.TestCase):
    def test_repair(self):
        with tempfile.TemporaryDirectory(prefix='server folder ') as base, patch.object(r, 'SETTINGS', Path(base)/'settings.json'):
            r.launchers()
            folder = Path(base)/'commands'
            self.assertEqual(len(list(folder.glob('*.sh'))), 9)
            start = folder/'StartServer.sh'
            start.unlink()
            r.launchers()
            self.assertTrue(os.access(start, os.X_OK))
            self.assertEqual(start.read_text(), '#!/bin/sh\nexec /usr/bin/sudo /usr/local/bin/rustctl start\n')
            start.write_text('custom')
            with self.assertRaises(ValueError):
                r.launchers()
            self.assertEqual(start.read_text(), 'custom')

class Schedules(unittest.TestCase):
    def setUp(self):
        self.c = {key: field[1] for key, field in r.FIELDS.items()}
        self.plan = dict(first='2026-01-31', days=0, last='', enabled=True, time='03:15',
                         scope='map', restart=False, zone='UTC', server=['rustserver', '1337', '3500', 'stable'])

    def test_month_and_intervals(self):
        day = r.date.fromisoformat
        self.assertFalse(r.occurrence(self.plan, day('2026-02-28')))
        self.assertTrue(r.occurrence(self.plan, day('2026-03-31')))
        for interval in (7, 14, 27):
            self.plan.update(days=interval)
            self.assertFalse(r.occurrence(self.plan, day('2026-02-01')))
            self.assertTrue(r.occurrence(self.plan, day('2026-01-31') + r.timedelta(days=interval)))

    def test_wrong_world_or_scope(self):
        for bad in (dict(zone='../UTC'), dict(scope='all'), dict(days=-1), dict(server=[]), dict(time='25:00')):
            with self.assertRaises(ValueError):
                r.clock({**self.plan, **bad}, self.c)

    def test_no_replay(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(r, 'SETTINGS', Path(tmp)/'settings.json'), patch.object(r, 'run') as run:
            r.save_plan({**self.plan, 'days': 1})
            with patch.object(r, 'clock', return_value=r.datetime(2026, 11, 1, 3, 15, fold=1)):
                r.run_due(self.c)
            with patch.object(r, 'clock', return_value=r.datetime(2026, 11, 1, 3, 16)):
                r.run_due(self.c)
            run.assert_not_called()
            with patch.object(r, 'clock', return_value=r.datetime(2026, 11, 1, 3, 15)):
                run.side_effect = OSError
                with self.assertRaises(OSError):
                    r.run_due(self.c)
                r.run_due(self.c)
            run.assert_called_once()

ROOT = Path(__file__).resolve().parents[1]


class Instances(unittest.TestCase):
    def test_backup_refuses_an_edited_server_cfg(self):
        r.select('second')
        cfg = r.GAME / 'server/second/cfg/server.cfg'
        cfg.write_text(cfg.read_text() + 'server.maxplayers 10\n')
        before = self.snapshots()
        with self.assertRaisesRegex(ValueError, 'server.cfg'):
            r.backup('second', prune=True)
        self.assertEqual(before, self.snapshots())
        before = self.snapshots()
        with self.assertRaisesRegex(ValueError, 'server.cfg'):
            r.wipe(r.read_settings(r.SETTINGS), 'both', approved=True)
        self.assertEqual(before, self.snapshots())
        users = cfg.with_name('users.cfg')
        users.write_text('moderatorid 76561198000000000 "Helper"\n')
        with patch('builtins.input', return_value='REMOVE 76561198000000000'):
            with self.assertRaisesRegex(ValueError, 'server.cfg'):
                r.roles('second', '76561198000000000')
        self.assertIn('76561198000000000', users.read_text())
        plan = {'enabled': True, 'time': '05:00', 'scope': 'map', 'restart': True}
        (r.SETTINGS.parent / 'wipe.json').write_text(json.dumps(plan))
        active = SimpleNamespace(stdout='active\n')
        with patch.object(r, 'clock', return_value=datetime.datetime(2026, 1, 1, 5, 0)), \
                patch.object(r, 'occurrence', return_value=True), patch.object(r, 'save_plan'), \
                patch.object(r, 'run', return_value=active), patch.object(r, 'control') as control:
            with self.assertRaisesRegex(ValueError, 'server.cfg'):
                r.run_due(r.read_settings(r.SETTINGS))
        control.assert_not_called()
        # Restore takes this safety copy, so a damaged live file can still be repaired.
        self.assertNotIn(r.backup('second'), before)

    """The original installation and one named instance side by side in a temporary tree."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = base = Path(tmp.name).resolve()
        self.steam = base / 'steam'
        self.steam.write_text("""#!/bin/sh
cp /bin/true "$2/RustDedicated"
cp /bin/true "$2/steamclient.so"
echo "Success! App '258550' fully installed."
""")
        self.steam.chmod(0o700)
        self.disk = base / 'disk'
        for folder in (self.disk, base / 'run', base / 'opt/rustserver', base / 'etc'):
            folder.mkdir(parents=True)
        saved = {key: getattr(r, key) for key in r.layout('default')}
        paths = patch.multiple(r, CONFIG=base / 'etc', DEFAULT_HOME=base / 'opt/rustserver',
                               INSTANCES=base / 'opt/rustserver-instances', RUN=base / 'run',
                               STEAM=str(self.steam), **saved)
        paths.start()
        self.addCleanup(paths.stop)
        self.addCleanup(os.umask, os.umask(0o077))
        # Free space on the test host must not decide results; low-space cases patch their own value.
        space = patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 40))
        space.start()
        self.addCleanup(space.stop)
        ticks = itertools.count()
        real = r.time.strftime
        # Ordered snapshot names; every other caller keeps the real formatting.
        clock = patch.object(r.time, 'strftime', lambda form, *a: f'20260101-{next(ticks):06d}-'
                             if form == '%Y%m%d-%H%M%S-' else real(form, *a))
        clock.start()
        self.addCleanup(clock.stop)
        self.name_clock = clock
        self.quiet = contextlib.redirect_stdout(io.StringIO())
        self.output = self.quiet.__enter__()
        self.addCleanup(self.quiet.__exit__, None, None, None)
        self.configs = {'default': {key: field[1] for key, field in r.FIELDS.items()}}
        self.configs['second'] = dict(self.configs['default'], identity='second', port='28025',
                                      queryport='28027', rcon='28026')
        for name, c in self.configs.items():
            self.register(name, c)
            r.HOME.mkdir(parents=True, exist_ok=True)
            r.download(c)
            r.backup(c['identity'])

    def register(self, name, c):
        r.select(name)
        r.SETTINGS.parent.mkdir(parents=True, exist_ok=True)
        r.SETTINGS.write_text(json.dumps(c))

    def state(self, name):
        item = r.layout(name)
        config = item['SETTINGS'].parent
        return (r.manifest(item['HOME']),
                {p.name: p.read_bytes() for p in config.iterdir() if p.is_file()},
                sorted(p.name for p in config.iterdir()))

    def snapshots(self):
        return sorted(p.name for p in r.BACKUPS.iterdir() if not p.name.startswith('.'))

    def keep(self, value):
        r.SETTINGS.with_name('retention').write_text(value)

    def answer(self, *replies):
        return patch('builtins.input', side_effect=list(replies))

    @contextlib.contextmanager
    def as_account(self):
        account = SimpleNamespace(pw_uid=os.getuid(), pw_gid=os.getgid())
        cwd = os.getcwd()
        with patch.dict(os.environ), patch.object(r.pwd, 'getpwnam', return_value=account):
            try:
                yield
            finally:
                os.chdir(cwd)

    def exercise(self, name):
        c = self.configs[name]
        identity = c['identity']
        r.select(name)
        cfg = r.GAME / 'server' / identity / 'cfg'
        world = cfg.parent / 'proceduralmap.3500.1337.1.sav'
        world.write_text('world')
        self.keep('3')
        for _ in range(4):
            r.backup(identity, prune=True)
        with self.answer('RESTORE ' + identity):
            r.restore(identity, self.snapshots()[-1])
        with self.answer(f'WIPE map {identity}'):
            r.wipe(c, 'map')
        with self.answer('UPDATE ' + identity):
            r.update(c)
        with self.answer('ROLLBACK ' + identity):
            r.update(c, rollback=True)
        r.add_admin(cfg, 'ownerid', '76561198000000001')
        with self.answer('REMOVE 76561198000000001'):
            r.roles(identity, '76561198000000001')
        with patch.object(r, 'supervise', return_value=0), (r.HOME / 'lock-test').open('w') as lock:
            (r.SETTINGS.with_name('backup-before-start')).touch()
            r.serve(c, lock)
        r.record_change(c, dict(c, hostname='Renamed'), 'config set hostname')
        r.write_file(r.SETTINGS, json.dumps(dict(c, hostname='Renamed')).encode(), 0o644)
        with self.answer('4', f'KEEP 4 {identity}'):
            r.set_retention(c)
        r.save_plan(dict(first='2026-01-31', days=7, last='', enabled=True, time='03:15', scope='map',
                         restart=False, zone='UTC', server=[identity, '1337', '3500', 'stable']))
        r.launchers()
        with self.answer('EXPORT ' + identity):
            r.export_snapshot(identity, self.snapshots()[-1], str(self.disk))
        exported = self.snapshots()[-1]
        shutil.rmtree(r.BACKUPS / exported)
        with self.answer('IMPORT ' + identity):
            r.import_snapshot(identity, str(self.disk / exported), (os.getuid(), os.getgid()))
        r.verify(identity, exported)

    def test_operations_leave_the_other_instance_unchanged(self):
        for name, other in (('second', 'default'), ('default', 'second')):
            before = self.state(other)
            self.exercise(name)
            self.assertEqual(before, self.state(other), name)

    def test_default_layout_is_unchanged(self):
        item = r.layout('default')
        self.assertEqual((item['ACCOUNT'], item['UNIT'], item['BACKUP_UNIT'], item['WIPE_UNIT']),
                         ('rustserver', 'rust-dedicated.service', 'rust-offline-backup', 'rust-wipe'))
        self.assertEqual(item['LOCK'].name, 'rust-dedicated-control.lock')
        self.assertEqual(item['HOME'], r.DEFAULT_HOME)
        self.assertEqual(item['SETTINGS'], r.CONFIG / 'settings.json')
        named = r.layout('second')
        for key in ('ACCOUNT', 'HOME', 'GAME', 'BACKUPS', 'SETTINGS', 'UNIT', 'BACKUP_UNIT', 'WIPE_UNIT', 'LOCK'):
            self.assertNotEqual(item[key], named[key], key)

    def test_names(self):
        for good in ('a', 'second', 'pvp-2', 'a' * 24):
            r.layout(good)
        for bad in ('', 'A', '2nd', '-a', 'a-', 'a_b', 'a.b', 'a b', 'a/b', '../a', 'a@b', 'a%i', 'a\n',
                    'a' * 25, 'rustserver', 'con', 'nul', 'com1', 'lpt9', 'é'):
            with self.assertRaises(ValueError, msg=repr(bad)):
                r.layout(bad)
        with self.assertRaises(ValueError):
            r.main('--instance', '../x', 'backup')
        with self.assertRaises(ValueError):
            r.main('--instance', 'missing', 'backup')
        self.assertFalse((r.RUN / 'rust-dedicated-control-missing.lock').exists())

    @unittest.skipIf(os.getuid() == 0, 'Never run the installer from tests as root.')
    def test_installer_names(self):
        script = str(ROOT / 'ubuntu-install.sh')
        for args, expected in ((['--instance', 'pvp-2'], 'Run sudo bash'), ([], 'Run sudo bash'),
                               (['--instance', '../x'], 'Instance name'), (['--instance', 'default'], 'Instance name'),
                               (['--instance', 'com1'], 'Instance name'), (['--instance', 'A'], 'Instance name'),
                               (['--instance'], 'Usage'), (['extra'], 'Usage')):
            result = subprocess.run(['bash', script, *args], capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertIn(expected, result.stdout, args)

    def test_conflicts(self):
        r.select('second')
        r.conflicts(self.configs['second'])
        for bad in (dict(identity='rustserver'), dict(identity='RustServer'), dict(port='28015'),
                    dict(queryport='28016'), dict(rcon='28017'), dict(port='28016')):
            with self.assertRaises(ValueError, msg=bad):
                r.conflicts(dict(self.configs['second'], **bad))
        # The stopped instance's files still reserve them, and start is refused before systemctl.
        clash = dict(self.configs['second'], port='28015')
        with patch.object(r, 'run') as run, patch.object(r, 'available'):
            with self.assertRaises(ValueError):
                r.control('start', clash)
            run.assert_not_called()
        with patch.object(r, 'supervise', return_value=0) as launch, self.assertRaises(ValueError):
            r.serve(clash, None)
        launch.assert_not_called()

    def test_linked_folder(self):
        third = dict(self.configs['default'], identity='third', port='29000', queryport='29001', rcon='29002')
        self.register('third', third)
        r.INSTANCES.mkdir(exist_ok=True)
        r.HOME.symlink_to(r.DEFAULT_HOME)
        with self.assertRaises(ValueError):
            r.conflicts(third)
        r.select('default')
        with self.assertRaises(ValueError):
            r.conflicts(self.configs['default'])

    def test_unexpected_registry_entry(self):
        (r.CONFIG / 'instances/Bad Name').mkdir()
        with self.assertRaises(ValueError):
            r.registered()

    def test_listing_and_selection(self):
        with patch.object(r, 'unit_state', return_value='inactive'), self.answer('2'):
            self.assertEqual(r.choose(), 'second')
        shown = self.output.getvalue()
        for text in ('default', 'identity rustserver', str(r.DEFAULT_HOME), 'identity second',
                     str(r.INSTANCES / 'second'), 'inactive'):
            self.assertIn(text, shown)
        for reply in ('', '3', 'second'):
            with patch.object(r, 'unit_state', return_value='active'), self.answer(reply):
                self.assertIsNone(r.choose())
        with patch.object(os, 'getuid', return_value=0), patch.object(r, 'menu') as menu, patch.object(
                r, 'choose', return_value='second'):
            r.main()
            self.assertEqual((r.NAME, menu.call_args.args[0]['identity']), ('second', 'second'))
            r.main('--instance', 'default', 'menu')
            self.assertEqual(r.NAME, 'default')

    def test_new_instance_wizard(self):
        r.select('third')
        dest = self.base / 'third.json'
        with self.answer('', '', '', 'INSTALL'), patch.object(r, 'available'), patch.object(
                r.socket, 'create_connection'), patch.object(r, 'unit_state', return_value='inactive'), patch.object(
                r.shutil, 'disk_usage') as usage, patch.object(sys.stdin, 'isatty', return_value=False):
            usage.return_value.free = 100 << 30
            r.wizard(dest)
        c = json.loads(dest.read_text())
        self.assertEqual((c['identity'], c['port'], c['queryport'], c['rcon']),
                         ('third', '28035', '28037', '28036'))
        r.select('second')
        with self.assertRaises(ValueError):
            r.wizard(dest)

    def test_launchers_and_schedules_are_scoped(self):
        r.select('second')
        r.launchers()
        script = (r.SETTINGS.parent / 'commands/StartServer.sh').read_text()
        self.assertIn('/usr/local/bin/rustctl --instance second start\n', script)
        with patch.object(r, 'run') as run, patch.object(r, 'opt_in', return_value=True):
            r.control('schedule', self.configs['second'])
            run.assert_called_once_with('systemctl', 'enable', '--now', 'rust-offline-backup@second.timer')
        with patch.object(r, 'run') as run, self.answer('new', 'weekly', '2026-02-01', '03:00', 'UTC', 'map',
                                                        'SCHEDULE map second'), patch.object(
                r, 'opt_in', return_value=False), patch.object(
                r, 'clock', return_value=r.datetime(2026, 1, 30, tzinfo=r.ZoneInfo('UTC'))):
            r.wipe_menu(self.configs['second'])
            run.assert_called_once_with('systemctl', 'enable', '--now', 'rust-wipe@second.timer')
        self.assertFalse((r.CONFIG / 'wipe.json').exists())

    def test_templates(self):
        folder = ROOT / 'ubuntu'
        unit = (folder / 'rust-dedicated@.service').read_text()
        for line in ('User=rust-%i', 'Group=rust-%i', 'ReadWritePaths=/opt/rustserver-instances/%i',
                     'ExecStart=/usr/local/bin/rustctl --instance %i serve'):
            self.assertIn(line + '\n', unit)
        for stem, action in (('rust-offline-backup', 'scheduled'), ('rust-wipe', 'due')):
            self.assertIn(f'rustctl --instance %i {action}\n', (folder / f'{stem}@.service').read_text())
            self.assertTrue((folder / f'{stem}@.timer').is_file())

    def test_independent_locks(self):
        held = (r.DEFAULT_HOME / '.lock').open('a')
        self.addCleanup(held.close)
        fcntl.flock(held, fcntl.LOCK_EX)
        before = self.state('default')
        with self.as_account():
            r.main('--instance', 'second', 'backup')
            self.assertEqual(len(self.snapshots()), 2)
            with self.assertRaises(SystemExit) as busy:
                r.main('backup')
            self.assertEqual(busy.exception.code, 75)
        self.assertEqual(before, self.state('default'))

    def order_manifests(self):
        """Give the ordered fixture names distinct write times, even on coarse guest clocks."""
        for index, name in enumerate(self.snapshots()):
            os.utime(r.BACKUPS / name / 'manifest.json', (946684800 + index,) * 2)

    def test_retention_keeps_tied_manifests_when_name_order_alone_would_prune(self):
        names = self.crashed_history()
        # The last three manifests are tied. Only the first two are certainly older.
        for name in names[-3:]:
            os.utime(r.BACKUPS / name / 'manifest.json', (946685000,) * 2)
        newest = r.backup('second', prune=True)
        self.assertEqual(self.snapshots(), [*names[-3:], newest])
        for name in self.snapshots():
            r.verify('second', name)

    def test_scheduled_and_manual_backups_apply_retention(self):
        r.select('second')
        self.keep('3')
        with self.as_account():
            for action in ('backup', 'scheduled', 'backup', 'scheduled'):
                self.order_manifests()
                r.main('--instance', 'second', action)
        self.assertEqual(len(self.snapshots()), 3)

    def test_retention_keeps_everything_by_default(self):
        r.select('second')
        for _ in range(6):
            r.backup('second', prune=True)
        self.assertEqual(len(self.snapshots()), 7)
        for bad in ('2', '0', '-1', 'all', '', '3.5'):
            self.keep(bad)
            r.backup('second', prune=True)
        self.assertEqual(len(self.snapshots()), 13)
        r.SETTINGS.with_name('retention').unlink()
        r.SETTINGS.with_name('retention').symlink_to(self.steam)
        r.backup('second', prune=True)
        self.assertEqual(len(self.snapshots()), 14)

    def test_retention_removes_only_older_verified_snapshots(self):
        r.select('second')
        for _ in range(6):
            r.backup('second')
        self.order_manifests()
        names = self.snapshots()
        damaged, extra, linked, foreign = names[:4]
        (r.BACKUPS / damaged / 'second/cfg/server.cfg').write_text('changed')
        (r.BACKUPS / extra / 'notes.txt').write_text('mine')
        (r.BACKUPS / linked / 'second/link').symlink_to(self.disk)
        (r.BACKUPS / foreign / 'second').rename(r.BACKUPS / foreign / 'rustserver')
        for folder in ('.partial-20250101-000000-00000000', 'my-copy'):
            (r.BACKUPS / folder).mkdir()
        future = '20990101-000000-00000000'
        shutil.copytree(r.BACKUPS / names[-1], r.BACKUPS / future)
        self.keep('3\n')
        r.backup('second', prune=True)
        newest = [n for n in self.snapshots() if n.startswith('2026')][-1]
        self.assertEqual(self.snapshots(), sorted([damaged, extra, linked, foreign, 'my-copy',
                                                   *names[-2:], newest, future]))
        self.assertTrue((r.BACKUPS / '.partial-20250101-000000-00000000').is_dir())
        self.assertIn('damaged or unverifiable snapshot ' + damaged, self.output.getvalue())

    def test_backups_made_within_one_second_are_ordered_by_creation(self):
        r.select('second')
        now = datetime.datetime.now()  # Not formatted with strftime, which this class fakes.
        prefix = f'{now.year}{now.month:02}{now.day:02}-{now.hour:02}{now.minute:02}{now.second:02}-'
        made = [prefix + end for end in ('ffffffff', 'aaaaaaaa', 'bbbbbbbb', '00000000')]
        with patch.object(r.time, 'strftime', return_value=prefix), \
                patch.object(r.secrets, 'token_hex', side_effect=[name[-8:] for name in made]):
            for name in made[:3]:
                r.backup('second')
                time.sleep(0.02)
            self.assertEqual([n for n in r.snapshot_names() if n in made], made[:3])
            self.keep('3')
            r.backup('second', prune=True)
        self.assertEqual(self.snapshots(), sorted(made[1:]))
        self.assertEqual(r.snapshot_names(), made[1:])

    def aged(self, *hours_old):
        """Verified backups named and written this many hours ago, replacing what is there."""
        self.name_clock.stop()  # Names and file times must be on the same clock here.
        source = self.base / 'source'
        if not source.exists():
            (r.BACKUPS / self.snapshots()[0]).rename(source)
        shutil.rmtree(r.BACKUPS)
        r.BACKUPS.mkdir()
        names = []
        for number, hours in enumerate(hours_old):
            when = datetime.datetime.now().timestamp() - hours * 3600
            t = time.localtime(when)
            name = f'{t.tm_year}{t.tm_mon:02}{t.tm_mday:02}-{t.tm_hour:02}{t.tm_min:02}{t.tm_sec:02}-{number:08x}'
            shutil.copytree(source, r.BACKUPS / name)
            os.utime(r.BACKUPS / name / 'manifest.json', (when, when))
            names.append(name)
        return names

    def test_an_imported_backup_counts_as_made_on_its_date(self):
        r.select('second')
        imported, three_hours, one_hour = self.aged(20, 3, 1)
        (r.BACKUPS / imported).rename(self.disk / imported)
        with self.answer('IMPORT second'):
            r.import_snapshot('second', str(self.disk / imported), (os.getuid(), os.getgid()))
        self.assertLess(r.snapshot_order(imported), r.snapshot_order(three_hours))
        self.keep('3')
        newest = r.backup('second', prune=True)
        self.assertEqual(self.snapshots(), sorted([three_hours, one_hour, newest]))

    def test_the_last_copy_keeps_every_backup_that_could_be_the_latest(self):
        r.select('second')
        for swapped, expected in ((False, 1), (True, 2)):
            old, new = self.aged(20, 1) if not swapped else self.aged(20, 1)
            if swapped:  # Copied folder by folder: the older one was written last.
                os.utime(r.BACKUPS / old / 'manifest.json')
            kept, target = self.base / f'kept/second-{expected}', self.base / f'out{expected}'
            kept.mkdir(parents=True)
            target.mkdir()
            shutil.copytree(r.BACKUPS, kept / 'backups')
            with self.answer(str(target), 'DELETE DATA second'), \
                    patch.object(r, 'KEPT', kept.parent), \
                    patch.object(r, 'destination_outside', return_value=target):  # Tested elsewhere.
                r.offer_to_delete(kept, 'second', None)
            self.assertEqual(sorted(p.name for p in target.iterdir()), sorted([old, new])[-expected:]
                             if expected == 2 else [new])

    def test_copying_the_backups_folder_never_costs_a_newer_backup(self):
        r.select('second')
        names = self.aged(20, 10, 3, 1)
        for name in reversed(names):  # As after cp -r, in an order unrelated to age.
            os.utime(r.BACKUPS / name / 'manifest.json')
            time.sleep(0.02)
        self.keep('3')
        newest = r.backup('second', prune=True)
        self.assertEqual(self.snapshots(), sorted([*names, newest]))
        for _ in range(3):  # Later backups are newer by both, so the copied ones age out.
            time.sleep(0.02)
            newest = r.backup('second', prune=True)
        self.assertEqual(len(self.snapshots()), 3)

    def test_backups_dated_after_the_new_one_count_for_nothing(self):
        r.select('second')
        # Two real ones, two from a clock that was ahead by name, and one by file time.
        old, recent, ahead, further, rewritten = self.aged(20, 10, -24, -48, 30)
        os.utime(r.BACKUPS / rewritten / 'manifest.json', (time.time() + 3600,) * 2)
        self.keep('3')
        newest = r.backup('second', prune=True)
        self.assertEqual(self.snapshots(), sorted([old, recent, ahead, further, rewritten, newest]))

    def test_the_last_copy_includes_the_latest_backup_not_dated_in_the_future(self):
        r.select('second')
        older, real, ahead = self.aged(20, 1, -24)
        kept, target = self.base / 'kept/second-1', self.base / 'out'
        kept.mkdir(parents=True)
        target.mkdir()
        shutil.copytree(r.BACKUPS, kept / 'backups')
        with self.answer(str(target), 'DELETE DATA second'), patch.object(r, 'KEPT', kept.parent), \
                patch.object(r, 'destination_outside', return_value=target):
            r.offer_to_delete(kept, 'second', None)
        self.assertEqual(sorted(p.name for p in target.iterdir()), sorted([real, ahead]))

    def test_newest_survives_a_clock_set_back(self):
        r.select('second')
        for name in ('20990101-000000-00000001', '20990101-000000-00000002', '20990101-000000-00000003'):
            shutil.copytree(r.BACKUPS / self.snapshots()[0], r.BACKUPS / name)
        self.keep('3')
        newest = r.backup('second', prune=True)
        self.assertIn(newest, self.snapshots())
        time.sleep(0.02)
        later = r.backup('second', prune=True)
        self.assertLessEqual({newest, later}, set(self.snapshots()))

    def test_safety_copies_never_prune(self):
        r.select('second')
        self.keep('3')
        for _ in range(4):
            r.backup('second')
        c = self.configs['second']
        (r.GAME / 'server/second/player.blueprints.1.db').write_text('x')
        r.add_admin(r.GAME / 'server/second/cfg', 'ownerid', '76561198000000001')
        with patch.object(r, 'apply_retention') as prune:
            with self.answer('REMOVE 76561198000000001'):
                r.roles('second', '76561198000000001')
            with self.answer('WIPE blueprints second'):
                r.wipe(c, 'blueprints')
            with self.answer('UPDATE second'):
                r.update(c)
            with self.answer('ROLLBACK second'):
                r.update(c, rollback=True)
            with self.answer('RESTORE second'):
                r.restore('second', self.snapshots()[0])
            prune.assert_not_called()
        self.assertEqual(len(self.snapshots()), 10)

    def test_retention_setting(self):
        r.select('second')
        c = self.configs['second']
        path = r.SETTINGS.with_name('retention')
        for replies in (('2',), ('abc',), ('3', 'yes')):
            with self.answer(*replies), self.assertRaises(ValueError):
                r.set_retention(c)
        self.assertFalse(path.exists())
        with self.answer('3', 'KEEP 3 second'):
            r.set_retention(c)
        self.assertEqual((r.retention(), path.stat().st_mode & 0o777), (3, 0o644))
        with self.answer('off', 'KEEP ALL'):
            r.set_retention(c)
        self.assertIsNone(r.retention())

    def test_export_and_import(self):
        r.select('second')
        name = self.snapshots()[0]
        original = r.manifest(r.BACKUPS / name)
        live = r.manifest(r.GAME)
        secret = (r.GAME / 'server/second/cfg/server.cfg').read_text().split('"')[1]
        with self.answer('no'), self.assertRaises(ValueError):
            r.export_snapshot('second', name, str(self.disk))
        self.assertEqual(list(self.disk.iterdir()), [])
        with self.answer('EXPORT second'):
            r.export_snapshot('second', name, str(self.disk))
        copy = self.disk / name
        self.assertEqual(r.manifest(copy), original)
        self.assertEqual(sorted(p.name for p in copy.iterdir()), ['manifest.json', 'second', 'settings.json'])
        self.assertEqual(json.loads((copy / 'settings.json').read_text()), self.configs['second'])
        for path in [copy, *copy.rglob('*')]:
            self.assertEqual(path.stat().st_mode & 0o777, 0o700 if path.is_dir() else 0o600, path)
        self.assertIn('private credentials', self.output.getvalue())
        self.assertNotIn(secret, self.output.getvalue())
        with self.answer('EXPORT second'), self.assertRaises(ValueError):
            r.export_snapshot('second', name, str(self.disk))
        with self.answer('IMPORT second'), self.assertRaises(ValueError):
            r.import_snapshot('second', str(copy), None)
        shutil.rmtree(r.BACKUPS)
        with self.answer('IMPORT second'):
            r.import_snapshot('second', str(copy), (os.getuid(), os.getgid()))
        self.assertEqual(r.manifest(r.BACKUPS / name), original)
        self.assertEqual(r.manifest(r.GAME), live)

    def test_transfer_refusals(self):
        r.select('second')
        name = self.snapshots()[0]
        link = self.base / 'disk-link'
        link.symlink_to(self.disk)
        missing = self.disk / 'missing'
        inside = [r.HOME, r.BACKUPS, r.GAME / 'server', r.DEFAULT_HOME, r.CONFIG, r.INSTANCES]
        for target in [link, missing, self.steam, Path('relative'), *inside]:
            with self.assertRaises(ValueError, msg=target):
                r.export_snapshot('second', name, str(target))
        with self.assertRaises(ValueError):
            r.export_snapshot('second', '../' + name, str(self.disk))
        outside = self.base / 'outside'
        outside.write_text('not yours')
        planted = r.BACKUPS / name / 'second/planted'
        planted.symlink_to(outside)
        with self.answer('EXPORT second'), self.assertRaises(ValueError):
            r.export_snapshot('second', name, str(self.disk))
        self.assertFalse((self.disk / name).exists())
        self.assertFalse((self.disk / ('.partial-' + name) / 'second/planted').exists())
        planted.unlink()
        shutil.rmtree(self.disk / ('.partial-' + name))
        with self.answer('EXPORT second'):
            r.export_snapshot('second', name, str(self.disk))
        copy = self.disk / name
        shutil.rmtree(r.BACKUPS / name)
        with self.assertRaises(ValueError):
            r.import_snapshot('second', str(link / name), None)
        with self.answer('IMPORT rustserver'):
            r.select('default')
            with self.assertRaises(ValueError):
                r.import_snapshot('rustserver', str(copy), None)
            self.assertNotIn(name, self.snapshots())
        r.select('second')
        for damage in (lambda: (copy / 'extra').write_text('x'),
                       lambda: os.mkfifo(copy / 'second/pipe'),
                       lambda: (copy / 'second/link').symlink_to(outside),
                       lambda: (copy / 'second/cfg/server.cfg').write_text('tampered')):
            damage()
            with self.answer('IMPORT second'), self.assertRaises(ValueError):
                r.import_snapshot('second', str(copy), None)
            self.assertEqual(self.snapshots(), [])
            shutil.rmtree(r.BACKUPS / ('.partial-' + name), ignore_errors=True)
            for extra in (copy / 'extra', copy / 'second/pipe', copy / 'second/link'):
                extra.unlink(missing_ok=True)

    def test_failed_service_names_the_recovery_step(self):
        r.select('second')
        with patch.object(os, 'getuid', return_value=0), patch.object(r, 'run') as run:
            run.return_value.stdout = 'failed\n'
            expected = '(?s)rustctl --instance second logs.*pgrep -u rust-second .*reset-failed rust-dedicated@second'
            with self.assertRaisesRegex(ValueError, expected):
                r.main('--instance', 'second', 'backup')

    def test_missing_handbook_does_not_abort_management(self):
        with patch.object(r, 'HANDBOOK', 'absent-handbook.html'), patch.object(r, 'visit') as visit:
            r.handbook()
        visit.assert_not_called()

    def test_export_requires_a_stopped_server(self):
        r.select('second')
        name = self.snapshots()[0]
        with self.as_account(), patch.object(os, 'getuid', return_value=0), patch.object(r, 'run') as run:
            run.return_value.stdout = 'active\n'
            with self.assertRaises(ValueError):
                r.main('--instance', 'second', 'export', name, str(self.disk))
            self.assertEqual(run.call_args.args[-1], 'rust-dedicated@second.service')
            run.return_value.stdout = 'inactive\n'
            with patch.object(os, 'fchown'), self.answer('EXPORT second'):
                r.main('--instance', 'second', 'export', name, str(self.disk))
        self.assertTrue((self.disk / name / 'manifest.json').is_file())
        with self.assertRaises(ValueError):
            r.main('--instance', 'second', 'export', name, str(self.disk))

    def crashed_history(self):
        """Five snapshots, retention of three and before-launch backups on the second instance."""
        r.select('second')
        for _ in range(4):
            r.backup('second')
        self.order_manifests()
        self.keep('3')
        r.SETTINGS.with_name('backup-before-start').touch()
        return self.snapshots()

    def launch(self, c=None):
        with patch.object(r, 'supervise', return_value=0) as execv, patch.object(r, 'available'), (r.HOME / '.lock').open('a') as lock:
            r.serve(c or self.configs['second'], lock)
            execv.assert_called_once()

    def stop(self, active=True, invocations=('a', 'a'), shown='Result=success\nActiveState=inactive', save=None):
        ids = iter(invocations)

        def run(*args, **kwargs):
            out = next(ids) if 'InvocationID' in args else shown
            return SimpleNamespace(stdout=out + '\n')

        with patch.object(r, 'run', side_effect=run), patch.object(r, 'wait_for_save', side_effect=save), patch.object(
                r.subprocess, 'run', return_value=SimpleNamespace(returncode=0 if active else 3)):
            r.control('stop', self.configs['second'])

    def test_automatic_restarts_back_up_once_an_hour_and_keep_free_space(self):
        self.keep('3')
        r.SETTINGS.with_name('backup-before-start').touch()
        r.record_launch()
        record = r.HOME / 'restart-backup'
        with patch.object(r, 'automatic_restart', return_value=True):
            before = len(self.snapshots())
            for _ in range(4):
                self.launch()
            self.assertEqual(len(self.snapshots()), before + 1)
            self.assertIn('less than an hour ago', self.output.getvalue())
            os.utime(record, (time.time() - 7200,) * 2)
            self.launch()
            self.assertEqual(len(self.snapshots()), before + 2)
            os.utime(record, (time.time() - 7200,) * 2)
            with patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=19 << 30)):
                self.launch()
            self.assertEqual(len(self.snapshots()), before + 2)
            self.assertIn('less than 20 GiB would stay free', self.output.getvalue())
        # A start someone asked for is backed up as before.
        self.launch()
        self.assertEqual(len(self.snapshots()), before + 3)

    def test_a_failed_backup_is_not_skipped_by_the_retry(self):
        r.SETTINGS.with_name('backup-before-start').touch()
        before = len(self.snapshots())
        full = patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=0))
        for automatic in (False, True, True):
            with patch.object(r, 'automatic_restart', return_value=automatic), full, \
                    self.assertRaisesRegex(ValueError, 'Insufficient free space'):
                self.launch()
        self.assertEqual(len(self.snapshots()), before)
        with patch.object(r, 'automatic_restart', return_value=True):
            self.launch()
        self.assertEqual(len(self.snapshots()), before + 1)
        self.assertFalse((r.HOME / 'backup-due').exists())

    def test_a_refused_start_still_owes_its_backup(self):
        r.SETTINGS.with_name('backup-before-start').touch()
        before = len(self.snapshots())
        with patch.object(r, 'automatic_restart', return_value=False), \
                patch.object(r, 'check_credentials', side_effect=ValueError('bad mode')), \
                self.assertRaisesRegex(ValueError, 'bad mode'):
            self.launch()
        with patch.object(r, 'automatic_restart', return_value=True), \
                patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=5 << 30)):
            self.launch()
        self.assertEqual(len(self.snapshots()), before + 1)

    def test_the_services_allow_three_restarts_and_maps_means_map(self):
        for unit in ('rust-dedicated.service', 'rust-dedicated@.service'):
            self.assertIn('\nStartLimitBurst=4\n', (ROOT / 'ubuntu' / unit).read_text())
        for name in ('maps', 'seeds'):
            with patch.object(r.os, 'getuid', return_value=0), patch.object(r, 'refuse_unfinished'), \
                    patch.object(r, 'changes_server', return_value=False) as changes, \
                    patch.object(r, 'map_command') as command:
                r.main(name, 'list')
            changes.assert_called_once_with('map', ('list',))
            command.assert_called_once_with(('list',))

    def test_automatic_restart_is_read_from_systemd(self):
        for shown, expected in (({'NRestarts': '2'}, True), ({'NRestarts': '0'}, False), ({}, False)):
            with patch.object(r, 'properties', return_value=shown):
                self.assertEqual(r.automatic_restart(), expected)
        with patch.object(r, 'properties', side_effect=ValueError('no service manager')):
            self.assertFalse(r.automatic_restart())

    def test_crash_restarts_never_prune(self):
        original = self.crashed_history()
        r.record_launch()
        for _ in range(5):
            self.launch()
        with self.as_account():
            r.main('--instance', 'second', 'backup')
            r.main('--instance', 'second', 'scheduled')
        self.assertEqual(self.snapshots()[:5], original)
        self.assertEqual(len(self.snapshots()), 12)
        self.assertIn('did not end with a confirmed save', self.output.getvalue())
        self.assertIn('sudo rustctl --instance second resume-pruning', self.output.getvalue())

    def test_first_launch_after_a_clean_stop_prunes_but_the_next_does_not(self):
        self.crashed_history()
        self.launch()
        self.assertEqual(len(self.snapshots()), 3)
        self.assertFalse(r.ended_cleanly())
        self.launch()
        self.assertEqual(len(self.snapshots()), 4)
        self.stop()
        self.assertTrue(r.ended_cleanly())
        self.order_manifests()
        self.launch()
        self.assertEqual(len(self.snapshots()), 3)

    def test_only_a_confirmed_successful_stop_clears_the_marker(self):
        self.crashed_history()
        r.record_launch()
        for case in (dict(active=False), dict(invocations=('a', 'b')),
                     dict(shown='Result=exit-code\nActiveState=failed'),
                     dict(shown='Result=timeout\nActiveState=inactive'),
                     dict(shown='Result=success\nActiveState=deactivating')):
            self.stop(**case)
            self.assertFalse(r.ended_cleanly(), case)
        for error in (ValueError('No new save'), KeyboardInterrupt()):
            with self.assertRaises(type(error)):
                self.stop(save=error)
            self.assertFalse(r.ended_cleanly())
        self.stop()
        self.assertTrue(r.ended_cleanly())

    def test_resume_pruning_is_typed_and_needs_a_stopped_server(self):
        self.crashed_history()
        r.record_launch()
        c = self.configs['second']
        with patch.object(r, 'run') as run:
            run.return_value.stdout = 'active\n'
            with self.assertRaises(ValueError):
                r.control('resume-pruning', c)
            run.return_value.stdout = 'failed\n'
            with self.answer('yes'), self.assertRaises(ValueError):
                r.control('resume-pruning', c)
            self.assertFalse(r.ended_cleanly())
            with self.answer('RESUME PRUNING second'):
                r.control('resume-pruning', c)
        self.assertTrue(r.ended_cleanly())
        r.backup('second', prune=True)
        self.assertEqual(len(self.snapshots()), 3)

    def test_refused_or_doomed_launch_prunes_nothing(self):
        original = self.crashed_history()
        c = self.configs['second']
        with patch.object(r, 'supervise', return_value=0) as execv:
            with self.assertRaises(ValueError):
                r.serve(dict(c, port='28015'), None)
            binary = r.GAME / 'RustDedicated'
            binary.chmod(0o600)
            with self.assertRaises(ValueError):
                r.serve(c, None)
            binary.chmod(0o700)
            cfg = r.GAME / 'server/second/cfg/server.cfg'
            cfg.chmod(0o644)
            with self.assertRaises(ValueError):
                r.serve(c, None)
            cfg.chmod(0o600)
            execv.assert_not_called()
            self.assertEqual(self.snapshots(), original)
            with patch.object(r, 'available', side_effect=OSError), (r.HOME / '.lock').open('a') as lock:
                r.serve(c, lock)
        self.assertEqual(self.snapshots()[:5], original)
        self.assertEqual(len(self.snapshots()), 6)


class TerminalInterface(unittest.TestCase):
    def shown(self, call, tty=False):
        out = io.StringIO()
        out.isatty = lambda: tty
        with contextlib.redirect_stdout(out):
            call()
        return out.getvalue()

    def test_long_status_values_wrap_on_a_narrow_terminal(self):
        value = 'daily backup Tue 2026-12-15 04:00:00; map wipe 2027-01-07 19:00 UTC; automatic updates from 05:00 UTC'
        with patch.object(r.shutil, 'get_terminal_size', return_value=os.terminal_size((60, 30))):
            shown = self.shown(lambda: r.dashboard_row('Next scheduled', value), tty=True).splitlines()
            self.assertEqual(self.shown(lambda: r.dashboard_row('Next scheduled', value)), f'  Next scheduled   {value}\n')
        self.assertGreater(len(shown), 1)
        self.assertTrue(all(len(line) < 60 for line in shown), shown)
        self.assertTrue(all(line.startswith(' ' * 19) for line in shown[1:]), shown)
        self.assertEqual(' '.join(line[19:] for line in shown), value)

    def test_a_result_is_held_before_the_status_is_drawn_again(self):
        config = {key: field[1] for key, field in r.FIELDS.items()}
        number = str(1 + [entry[1] for entry in r.MENU].index('snapshots'))
        saved = {'mode': 'plain', 'view': 'beginner', 'keys': 'off', 'quips': 'off'}
        with patch('builtins.input', side_effect=[number, '', '0']) as ask, patch.object(r, 'dashboard'), \
                patch.object(r, 'run'), patch.object(r, 'prefs', return_value=saved), \
                patch.object(sys.stdin, 'isatty', return_value=True):
            self.shown(lambda: r.menu(config), tty=True)
        self.assertEqual(ask.call_args_list[1].args, ('Press Enter to return to the menu. ',))

    def test_plain_output_has_no_art_or_escape_codes(self):
        def everything():
            r.banner()
            r.screen('WORLD WIPE', danger=True)
            r.quip()
            r.say('DANGER', 'careful', 'danger')
        self.assertEqual(self.shown(everything), '== WORLD WIPE ==\n[DANGER] careful\n')
        with patch.object(r, 'UI_NO_COLOUR', True), patch.object(r, 'UI_PLAIN', False):
            coloured_off = self.shown(everything, tty=True)
        self.assertNotIn('\x1b', coloured_off)
        self.assertIn('[DANGER] careful', coloured_off)
        with patch.object(r, 'UI_NO_COLOUR', False), patch.object(r, 'UI_PLAIN', False):
            self.assertIn('\x1b[31m', self.shown(everything, tty=True))
        self.assertTrue(''.join(r.BANNER).isascii())

    def test_the_banner_frame_is_straight(self):
        top, *rows = r.BANNER
        self.assertEqual({len(row) for row in rows}, {61})
        self.assertTrue(all(row.startswith('|#|') and row.endswith('|#|') for row in rows))
        self.assertEqual(top, ' ' + '_' * 59)

    def test_wait_status_is_elapsed_time_only(self):
        status = r.wait_status(65.9)
        self.assertEqual(status, '[INFO] SteamCMD is working: 1 min 05 s elapsed')
        self.assertLess(len(r.wait_status(7200)), 80)

    def test_menu_entries_are_unique_and_grouped(self):
        actions = [action for _, action, _, _ in r.MENU]
        self.assertEqual(len(actions), len(set(actions)))
        groups = [group for group, _, _, _ in r.MENU]
        self.assertEqual(list(dict.fromkeys(groups)), ['SERVER', 'ADMIN', 'MAINTENANCE', 'INFORMATION'])
        # Later additions come last so numbers never move; the menu still shows each group once.
        with patch.object(r, 'UI_PLAIN', True):
            shown = [line.split()[0] for line in r.menu_lines(r.menu_entries('all')) if not line.startswith(' ')]
        self.assertEqual(shown, ['SERVER', 'ADMIN', 'MAINTENANCE', 'INFORMATION'])
        self.assertEqual(actions.index('support') + 1, 32)
        for wanted in ('start', 'stop', 'backup', 'restore', 'wipe', 'retention', 'resume-pruning', 'instances',
                       'cleanup', 'appearance', 'about', 'help', 'handbook', 'support'):
            self.assertIn(wanted, actions)

    def test_beginner_view_hides_entries_but_keeps_their_numbers(self):
        actions = [entry[1] for entry in r.MENU]
        everything, beginner = r.menu_entries('all'), r.menu_entries('beginner')
        self.assertEqual(everything, list(range(1, len(actions) + 1)))
        self.assertEqual({actions[n - 1] for n in beginner}, set(r.COMMON))
        self.assertLess(len(beginner), len(everything))
        cleanup = actions.index('cleanup') + 1
        self.assertIn(cleanup, r.menu_entries('beginner', 'earlier UPDATES'))
        with patch.object(r, 'UI_PLAIN', True):
            listed = '\n'.join(r.menu_lines(beginner))
        self.assertIn(f'[{actions.index("wipes") + 1:2}] wipes', listed)
        self.assertNotIn('cleanup', listed)

    def test_menu_help_search_views_and_hidden_numbers(self):
        config = {key: field[1] for key, field in r.FIELDS.items()}
        hidden = [entry[1] for entry in r.MENU].index('snapshots') + 1
        replies = [f'?{hidden}', '?', '/zzz', '/earlier', 'b', 'a', 'b', str(hidden), '0']
        with patch('builtins.input', side_effect=replies), patch.object(r, 'dashboard') as summary, \
                patch.object(r, 'run') as run, patch.object(r, 'prefs', return_value={
                    'mode': 'auto', 'view': 'beginner', 'keys': 'off', 'quips': 'on'}):
            shown = self.shown(lambda: r.menu(config))
        self.assertIn('snapshots: List backups.', shown)
        self.assertIn('Nothing matches zzz', shown)
        self.assertIn('Main menu > List backups', shown)
        run.assert_called_once_with('/usr/local/bin/rustctl', 'snapshots')
        self.assertEqual(summary.call_count, 2)
        self.assertNotIn('\x1b', shown)
        for leave in ('', 'q'):
            with patch('builtins.input', return_value=leave) as ask, patch.object(r, 'dashboard'):
                self.shown(lambda: r.menu(config))
            ask.assert_called_once()

    def test_log_view_is_bounded_filtered_and_hides_secrets(self):
        log = 'Saving complete\nrcon.password abc\nPlayer joined\n' + 'a' * 64 + ' Saving\n'
        with patch.object(r, 'run', return_value=SimpleNamespace(stdout=log)) as run:
            self.assertEqual(self.shown(lambda: r.show_log('saving')), 'Saving complete\n')
            self.assertEqual(self.shown(r.show_log), 'Saving complete\nPlayer joined\n')
        command = run.call_args.args
        self.assertEqual(command[command.index('-n') + 1], '100')
        self.assertNotIn('-f', command)

    def test_modes_follow_the_saved_choice_and_survive_a_damaged_file(self):
        defaults = {'mode': 'auto', 'view': 'beginner', 'keys': 'off', 'quips': 'on'}
        with tempfile.TemporaryDirectory() as folder, patch.object(r, 'CONFIG', Path(folder)), \
                patch.object(r, 'UI_PLAIN', False), patch.object(r, 'UI_ANSI', True):
            path = Path(folder) / 'interface.json'
            self.assertEqual(r.prefs(), defaults)
            for damaged in ('{', '[]', '"plain"', '{"mode": 3, "view": []}', '[' * 60000):
                path.write_text(damaged)
                self.assertEqual(r.prefs(), defaults, damaged[:20])
            path.unlink()
            os.mkfifo(path)
            self.assertEqual(r.prefs(), defaults)
            path.unlink()
            (Path(folder) / 'target').write_text('{"mode": "plain"}')
            path.symlink_to(Path(folder) / 'target')
            self.assertEqual(r.prefs(), defaults)
            path.unlink()

            def observed(tty=True, encoding='utf-8'):
                stream = io.TextIOWrapper(io.BytesIO(), encoding=encoding)
                stream.isatty = lambda: tty
                with contextlib.redirect_stdout(stream):
                    return r.mode()

            self.assertEqual(observed(), 'enhanced')
            self.assertEqual(observed(encoding='ascii'), 'classic')
            self.assertEqual(observed(tty=False), 'plain')
            path.write_text('{"mode": "enhanced", "quips": "off"}')
            self.assertEqual(observed(encoding='ascii'), 'classic')
            self.assertEqual(r.prefs(), dict(defaults, mode='enhanced', quips='off'))
            path.write_text('{"mode": "plain"}')
            self.assertEqual(observed(), 'plain')
            with patch.object(r, 'UI_PLAIN', True):
                path.write_text('{"mode": "enhanced"}')
                self.assertEqual(observed(), 'plain')

    def test_appearance_saves_numbered_answers(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(r, 'CONFIG', Path(folder)):
            with patch('builtins.input', side_effect=['3', '2', '9', '']):
                shown = self.shown(r.appearance)
            path = Path(folder) / 'interface.json'
            self.assertEqual(path.stat().st_mode & 0o777, 0o644)
            self.assertEqual(r.prefs(), {'mode': 'classic', 'view': 'all', 'keys': 'off', 'quips': 'on'})
            self.assertIn('Not one of the numbers', shown)

    def test_boxes_art_and_quips(self):
        saved = {'mode': 'enhanced', 'view': 'beginner', 'keys': 'on', 'quips': 'on'}

        def draw():
            r.screen('WORLD WIPE', danger=True, art=r.WARNING_BOARD)

        def terminal(call):
            stream = io.TextIOWrapper(io.BytesIO(), encoding='utf-8', write_through=True)
            stream.isatty = lambda: True
            with contextlib.redirect_stdout(stream):
                call()
            return stream.buffer.getvalue().decode()

        with patch.object(r, 'UI_PLAIN', False), patch.object(r, 'UI_NO_COLOUR', False), \
                patch.object(r, 'UI_ANSI', True), patch.object(r, 'UI_TRUECOLOUR', False), \
                patch.object(r, 'prefs', return_value=saved), \
                patch.object(r.shutil, 'get_terminal_size', return_value=os.terminal_size((80, 30))):
            enhanced = terminal(draw)
            self.assertIn('┌', enhanced)
            self.assertIn('38;5;', enhanced)
            self.assertIn('WARNING', enhanced)
            with patch.object(r, 'UI_TRUECOLOUR', True):
                self.assertIn('38;2;224;82;82', terminal(draw))
            saved['mode'] = 'classic'
            classic = terminal(draw)
            self.assertTrue(classic.isascii())
            self.assertIn('+----', classic)
            self.assertNotIn('38;', classic)
            with patch.object(r.shutil, 'get_terminal_size', return_value=os.terminal_size((50, 30))):
                self.assertNotIn('WARNING', terminal(draw))
            with patch.object(r.secrets, 'choice', side_effect=lambda options: options[0]):
                self.assertNotIn('download', terminal(r.quip).lower())
                self.assertIn('Large download', terminal(lambda: r.quip(download=True)))
            saved['quips'] = 'off'
            self.assertEqual(terminal(r.quip), '')
        for art in (r.BANNER, r.SUPPLY_CACHE, r.WORKBENCH, r.WARNING_BOARD):
            self.assertLessEqual(len(art), 6)
            self.assertTrue(''.join(art).isascii())

    def test_arrow_keys_move_select_type_and_leave(self):
        numbers = r.menu_entries('beginner')
        master, slave = os.openpty()
        self.addCleanup(os.close, master)
        self.addCleanup(os.close, slave)
        stdin = SimpleNamespace(fileno=lambda: slave, isatty=lambda: True)
        saved = {'mode': 'classic', 'view': 'beginner', 'keys': 'on', 'quips': 'on'}
        real = r.tty.setcbreak

        def press(keys):
            # Keys are sent after the terminal is in character mode, so none are lost or line edited.
            def cbreak(fd):
                real(fd)
                os.write(master, keys)

            result = []
            with patch.object(r.tty, 'setcbreak', cbreak):
                self.shown(lambda: result.append(r.arrow_prompt(numbers, '> ')), tty=True)
            return result[0]

        before = r.termios.tcgetattr(slave)
        with patch.object(sys, 'stdin', stdin), patch.object(r, 'prefs', return_value=saved), \
                patch.object(r, 'UI_PLAIN', False), \
                patch.object(r.shutil, 'get_terminal_size', return_value=os.terminal_size((80, 40))):
            self.assertEqual(press(b'\x1b[B\x1b[B\x1b[A\r'), str(numbers[0]))
            self.assertEqual(press(b'\r'), '')
            self.assertEqual(press(b'\x1b[A\r'), str(numbers[-1]))
            self.assertEqual(press(b'21\r'), '21')
            self.assertEqual(press(b'?3\x7f4\r'), '?4')
            self.assertEqual(press(b'\x1b'), '')
            with self.assertRaises(EOFError):
                press(b'\x04')
            self.assertEqual(r.termios.tcgetattr(slave), before)
            with patch.object(r.termios, 'tcgetattr', side_effect=r.termios.error):
                self.assertIsNone(r.arrow_prompt(numbers, '> '))
            saved['keys'] = 'off'
            self.assertIsNone(r.arrow_prompt(numbers, '> '))
        with patch.object(r, 'UI_PLAIN', True):
            self.assertIsNone(r.arrow_prompt(numbers, '> '))

    def test_a2s_answers_the_challenge_and_prefers_keyword_counts(self):
        def reply(words):
            head = b'\xff\xff\xff\xffI\x11Test\0Procedural Map\0rust\0Rust\0'
            body = b'\0\0' + bytes([255, 255, 0]) + b'dl\0\x01' + b'2571\0'
            flags = 0x80 | 0x10 | 0x20 if words else 0x80
            extra = b'\x87\x6d' + (b'\0' * 8 + words + b'\0' if words else b'')
            return head + body + bytes([flags]) + extra

        def ask(answers):
            server = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            server.bind(('127.0.0.1', 0))
            server.settimeout(5)
            seen = []

            def serve():
                for answer in answers:
                    data, peer = server.recvfrom(4096)
                    seen.append(data)
                    server.sendto(answer, peer)

            worker = threading.Thread(target=serve)
            worker.start()
            try:
                return r.a2s(str(server.getsockname()[1]), timeout=0.5), seen
            finally:
                worker.join()
                server.close()

        challenge = b'\xff\xff\xff\xffA\x01\x02\x03\x04'
        counts, seen = ask([challenge, reply(b'mp500,cp312,qp0,born1')])
        self.assertEqual(counts, (312, 500))
        self.assertEqual(seen[1], seen[0] + b'\x01\x02\x03\x04')
        self.assertEqual(ask([reply(b'')])[0], (255, 255))
        self.assertIsNone(ask([b'\xff\xff\xff\xffI\x11broken'])[0])
        self.assertIsNone(ask([b'nonsense'])[0])
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as silent:
            silent.bind(('127.0.0.1', 0))
            self.assertIsNone(r.a2s(silent.getsockname()[1], timeout=0.05))


class Dashboard(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = root = Path(tmp.name).resolve()
        self.c = {key: field[1] for key, field in r.FIELDS.items()}
        (root / 'game/steamapps').mkdir(parents=True)
        (root / 'backups/20260102-030405-0123abcd').mkdir(parents=True)
        (root / 'backups/.partial-20270102-030405-0123abcd').mkdir()
        (root / 'backups/20270102-030405-0123abcd').write_text('not a folder')
        (root / 'game/steamapps/appmanifest_258550.acf').write_text('"buildid"   "123456"')
        self.units = {r.UNIT: {'ActiveState': 'inactive', 'MainPID': '0'}}
        self.sockets = ''
        paths = patch.multiple(r, GAME=root / 'game', HOME=root, BACKUPS=root / 'backups',
                               SETTINGS=root / 'settings.json', CONFIG=root, LOCK=root / 'lock',
                               UI_PLAIN=True, a2s=lambda port: (7, 50),
                               properties=lambda unit, *names: self.units.get(unit, {}))
        paths.start()
        self.addCleanup(paths.stop)
        for target, name, value in (
                (r.shutil, 'disk_usage', lambda path: SimpleNamespace(free=100 << 30)),
                (r.subprocess, 'run', lambda *a, **k: SimpleNamespace(returncode=0, stdout=self.sockets))):
            stub = patch.object(target, name, value)
            stub.start()
            self.addCleanup(stub.stop)

    def rows(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            r.dashboard(self.c)
        self.assertNotIn('\x1b', out.getvalue())
        rows, label = {}, ''
        for line in out.getvalue().splitlines():
            label = line[2:19].strip() or label
            rows[label] = (rows[label] + '; ' if label in rows else '') + line[19:]
        return rows

    def running(self, sockets_open):
        self.units[r.UNIT] = {'ActiveState': 'active', 'MainPID': '42', 'MemoryCurrent': str(3 << 30),
                              'CPUUsageNSec': str(3720 * 10**9), 'ActiveEnterTimestampMonotonic': '1'}
        self.sockets = ('udp UNCONN 0 0 0.0.0.0:28015 0.0.0.0:* users:(("RustDedicated",pid=42,fd=3))'
                        if sockets_open else '')

    def test_stopped_installation(self):
        rows = self.rows()
        for label, value in (('State', 'Stopped'), ('Players', 'unavailable'), ('Uptime', 'not running'),
                             ('Installed build', '123456 (stable)'), ('Update', 'not checked'),
                             ('Framework', 'none (vanilla)'), ('Next scheduled', 'none'),
                             ('Last backup', '2026-01-02 03:04 (verified when made)'),
                             ('Maintenance', 'none running'), ('Warnings', 'none')):
            self.assertEqual(rows[label], value, label)

    def test_a_running_process_is_ready_only_with_its_game_port_open(self):
        self.running(sockets_open=False)
        rows = self.rows()
        self.assertEqual((rows['State'], rows['Players']), ('Starting', '7 of 50'))
        self.running(sockets_open=True)
        rows = self.rows()
        self.assertEqual((rows['State'], rows['Server memory']), ('Ready', '3.0 GiB'))
        # The fake reports the same counter twice, so current use is nothing.
        self.assertEqual(rows['Server CPU'], '0%')
        self.sockets = self.sockets.replace('pid=42,', 'pid=421,')
        self.assertEqual(self.rows()['State'], 'Starting')
        with patch.object(r, 'a2s', return_value=None):
            self.assertEqual(self.rows()['Players'], 'unavailable')

    def test_unreadable_values_say_unknown(self):
        with patch.object(r, 'properties', side_effect=OSError):
            rows = self.rows()
        for label in ('State', 'Players', 'Uptime', 'Server memory', 'Next scheduled'):
            self.assertEqual(rows[label], 'unknown', label)
        self.running(sockets_open=True)
        self.units[r.UNIT].update(MemoryCurrent='[not set]', ActiveEnterTimestampMonotonic='0')
        rows = self.rows()
        self.assertEqual((rows['Server memory'], rows['Uptime']), ('unknown', 'unknown'))

    def test_links_made_by_the_game_account_are_not_followed(self):
        outside = self.root / 'outside'
        (outside / 'steamapps').mkdir(parents=True)
        (outside / '20250505-050505-0123abcd').mkdir()
        (outside / 'oxide').mkdir()
        (outside / 'steamapps/appmanifest_258550.acf').write_text('"buildid" "999"')
        (outside / 'appmanifest_258550.acf').write_text('"buildid" "999"')
        for name in ('game/steamapps/appmanifest_258550.acf', 'game/steamapps', 'game', 'backups'):
            path = self.root / name
            saved = path.with_name(path.name + '.real')
            path.rename(saved)
            path.symlink_to({'game': outside, 'backups': outside, 'game/steamapps': outside / 'steamapps'}
                            .get(name, outside / 'appmanifest_258550.acf'))
            rows = self.rows()
            self.assertNotIn('999', str(rows), name)
            self.assertNotIn('oxide', str(rows), name)
            self.assertNotIn('2025-05-05', str(rows), name)
            self.assertEqual(rows['Last backup' if name == 'backups' else 'Installed build'], 'unknown', name)
            path.unlink()
            saved.rename(path)

    def test_update_check_is_kept_and_compared_with_the_installed_build(self):
        data = b'"public" { "buildid" "123999" }'
        with patch.object(r, 'run', return_value=SimpleNamespace(stdout=data)), \
                contextlib.redirect_stdout(io.StringIO()):
            r.check_build(self.c)
        self.assertRegex(self.rows()['Update'], r'^build 123999 available \(checked \d{4}-')
        (self.root / 'game/steamapps/appmanifest_258550.acf').write_text('"buildid" "123999"')
        self.assertRegex(self.rows()['Update'], '^up to date')
        for damaged in ('{', '{"latest": "\\u001b[2J", "time": 1}', '{"latest": "1", "time": 1e999}'):
            (self.root / 'update-check.json').write_text(damaged)
            self.assertEqual(self.rows()['Update'], 'unknown', damaged)

    def test_only_enabled_timers_are_reported_as_scheduled(self):
        plan = dict(first='2026-01-31', days=7, last='', enabled=True, time='03:15', scope='map',
                    restart=False, zone='UTC', server=['rustserver', '1337', '3500', 'stable'])
        (self.root / 'wipe.json').write_text(json.dumps(plan))
        self.assertEqual(self.rows()['Next scheduled'], 'no wipe: a plan is saved but its timer is not enabled')
        on = {'UnitFileState': 'enabled', 'ActiveState': 'active', 'NextElapseUSecRealtime': 'tomorrow'}
        self.units[r.BACKUP_UNIT + '.timer'] = on
        self.units[r.WIPE_UNIT + '.timer'] = dict(on, UnitFileState='disabled')
        self.assertNotIn('map wipe', self.rows()['Next scheduled'])
        self.units[r.WIPE_UNIT + '.timer'] = on
        self.assertRegex(self.rows()['Next scheduled'], '^daily backup tomorrow; map wipe 20')

    def test_warnings_and_maintenance(self):
        (self.root / 'unclean-run').touch()
        (self.root / 'retention').write_text('3')
        copy = self.root / '.retained-0123456789abcdef'
        copy.mkdir()
        (copy / 'data').write_bytes(b'x' * (3 << 20))
        (copy / 'link').symlink_to('/usr')
        with (self.root / 'lock').open('w') as lock, \
                patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 30)):
            fcntl.flock(lock, fcntl.LOCK_EX)
            rows = self.rows()
        self.assertEqual(rows['Maintenance'], 'another management operation is running')
        for words in ('less than 20 GiB', 'did not end with a verified save', 'cleanup of old backups is paused',
                      '1 old version copies kept'):
            self.assertIn(words, rows['Warnings'])
        self.running(sockets_open=True)
        self.assertNotIn('verified save', self.rows()['Warnings'])

    def test_completion_screen_reports_checked_facts(self):
        self.c['owner'] = '76561198000000001'
        cfg = self.root / 'game/server/rustserver/cfg'
        cfg.mkdir(parents=True)
        (self.root / 'settings.json').write_text(json.dumps(self.c))
        shutil.copy('/bin/true', self.root / 'game/RustDedicated')
        self.units[r.UNIT]['UnitFileState'] = 'disabled'

        def shown():
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                r.completion(self.c)
            return out.getvalue()

        text = shown()
        self.assertRegex(text, 'Server program +present')
        self.assertRegex(text, 'Owner +unknown')
        self.assertRegex(text, 'Start at boot +disabled')
        self.assertIn('not ready until sudo rustctl status reports Ready', text)
        (cfg / 'users.cfg').write_text('ownerid 76561198000000001 "" ""\n')
        self.running(sockets_open=True)
        text = shown()
        self.assertRegex(text, 'Owner +added')
        self.assertRegex(text, 'Server state +Ready')
        self.assertNotIn('not ready until', text)


class Additions(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = home = Path(tmp.name).resolve()
        self.c = {key: field[1] for key, field in r.FIELDS.items()}
        paths = patch.multiple(r, HOME=home, GAME=home / 'game', BACKUPS=home / 'backups',
                               SETTINGS=home / 'settings.json', CONFIG=home, LOCK=home / 'lock')
        paths.start()
        self.addCleanup(paths.stop)
        quiet = contextlib.redirect_stdout(io.StringIO())
        self.output = quiet.__enter__()
        self.addCleanup(quiet.__exit__, None, None, None)

    def test_cleanup_removes_only_old_version_copies_after_confirmation(self):
        outside = self.home / 'outside'
        old = [self.home / '.retained-0123456789abcdef', self.home / '.retained-fedcba9876543210']
        kept = [outside, self.home / 'previous', self.home / 'backups', self.home / 'game',
                self.home / '.version-abc', self.home / '.retained-short']
        for folder in old + kept:
            folder.mkdir()
            (folder / 'file').write_text('data')
        (self.home / '.retained-aaaaaaaaaaaaaaaa').symlink_to(outside)
        (old[0] / 'link').symlink_to(outside)
        with patch('builtins.input', return_value='yes'), self.assertRaises(ValueError):
            r.cleanup('rustserver')
        self.assertTrue(all(folder.exists() for folder in old + kept))
        with patch('builtins.input', return_value='CLEANUP rustserver'):
            r.cleanup('rustserver')
        self.assertFalse(any(folder.exists() for folder in old))
        self.assertTrue(all((folder / 'file').exists() for folder in kept))
        for shown in (str(old[0]), str(old[1]), 'MiB'):
            self.assertIn(shown, self.output.getvalue())
        with patch('builtins.input') as ask:
            r.cleanup('rustserver')
        ask.assert_not_called()
        stopped = self.home / '.version-ab12cd34'
        stopped.mkdir()
        (self.home / '.retained-0123456789abcdef').mkdir()
        (self.home / 'previous').rename(self.home / 'moved')
        with patch('builtins.input', return_value='CLEANUP rustserver'), \
                self.assertRaisesRegex(ValueError, 'previous is missing'):
            r.cleanup('rustserver')
        self.assertTrue(stopped.exists())
        (self.home / 'moved').rename(self.home / 'previous')
        with patch('builtins.input', return_value='CLEANUP rustserver'):
            r.cleanup('rustserver')
        self.assertFalse(stopped.exists())

    def test_start_says_plainly_that_the_server_is_already_running(self):
        with patch.object(r, 'unit_state', return_value='active'), patch.object(r, 'available') as ports, \
                patch.object(r, 'run') as run, self.assertRaisesRegex(ValueError, 'already running'):
            r.control('start', self.c)
        ports.assert_not_called()
        run.assert_not_called()

    def test_cleanup_removes_copies_left_by_wipes_and_restores(self):
        game = self.home / 'game'
        (self.home / 'previous').mkdir()
        old = [game / '.wipe-ab12cd34', game / '.restore-ab12cd34']
        kept = [game / 'server', game / '.wipe-note']
        for folder in old + kept:
            folder.mkdir(parents=True)
            (folder / 'file').write_text('data')
        journal = self.home / r.RESTORE_JOURNAL
        journal.write_text('{}')
        with patch('builtins.input', return_value='CLEANUP rustserver'), \
                self.assertRaisesRegex(ValueError, 'restore undo'):
            r.cleanup('rustserver')
        self.assertTrue(all(folder.exists() for folder in old + kept))
        journal.unlink()
        with patch('builtins.input', return_value='CLEANUP rustserver'):
            r.cleanup('rustserver')
        self.assertFalse(any(folder.exists() for folder in old))
        self.assertTrue(all((folder / 'file').exists() for folder in kept))
        for words in ('world from before a wipe', 'files from before a restore'):
            self.assertIn(words, self.output.getvalue())

    def test_cleanup_removes_the_leftover_of_a_failed_first_update(self):
        leftover = self.home / '.version-ab12cd34'
        leftover.mkdir()
        with patch('builtins.input', return_value='CLEANUP rustserver'):
            r.cleanup('rustserver')
        self.assertFalse(leftover.exists())

    def test_cleanup_needs_root_a_stopped_server_and_the_control_lock(self):
        (self.home / 'settings.json').write_text(json.dumps(self.c))
        with patch.object(r, 'select'), patch.dict(os.environ), patch.object(r, 'offline') as work:
            with patch.object(os, 'getuid', return_value=1000), self.assertRaisesRegex(ValueError, 'sudo'):
                r.main('cleanup')
            with patch.object(os, 'getuid', return_value=0), \
                    patch.object(r, 'run', return_value=SimpleNamespace(stdout='active\n')), \
                    self.assertRaisesRegex(ValueError, 'Stop the service'):
                r.main('cleanup')
            work.assert_not_called()
            with patch.object(os, 'getuid', return_value=0), \
                    patch.object(r, 'run', return_value=SimpleNamespace(stdout='inactive\n')):
                r.main('cleanup')
                work.assert_called_once()
                with (self.home / 'lock').open('a') as held:
                    fcntl.flock(held, fcntl.LOCK_EX)
                    with self.assertRaises(BlockingIOError):
                        r.main('cleanup')

    def test_quick_start_follows_measured_memory_and_advanced_entry_wins(self):
        def settings(ram, replies):
            dest = self.home / 'output'
            with patch.object(r, 'HOME', self.home / 'new'), patch.object(r, 'measured_ram', return_value=ram), \
                    patch.object(r, 'available'), patch.object(r, 'conflicts'), \
                    patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 40)), \
                    patch.object(r.socket, 'create_connection'), patch.object(r, 'opt_in', return_value=False), \
                    patch.object(sys.stdin, 'isatty', return_value=False), \
                    patch('builtins.input', side_effect=replies):
                r.wizard(dest)
            saved = json.loads(dest.read_text())
            return saved['worldsize'], saved['maxplayers']

        self.assertEqual(settings(11.6, ['', '', '', 'INSTALL']), ('3000', '25'))
        self.assertIn('Measured 11.6 GiB RAM', self.output.getvalue())
        self.assertIn('not a performance guarantee', self.output.getvalue())
        self.assertEqual(settings(12.0, ['', '', '', 'INSTALL']), ('3500', '50'))
        answers = {'worldsize': '4000', 'maxplayers': '100'}
        replies = ['y'] + [answers.get(key, '') for key in r.FIELDS] + ['INSTALL']
        self.assertEqual(settings(8.0, replies), ('4000', '100'))

    def test_install_review_lines_are_indented_alike(self):
        with patch.object(r, 'HOME', self.home / 'new'), patch.object(r, 'available'), \
                patch.object(r, 'conflicts'), patch.object(sys.stdin, 'isatty', return_value=False), \
                patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 40)), \
                patch('builtins.input', side_effect=['', '', '', 'no']):
            r.wizard(self.home / 'output')
        lines = self.output.getvalue().split('{\n')[1].split('\n}')[0].splitlines()
        self.assertEqual(len(lines), len(r.FIELDS))
        for line in lines:
            self.assertRegex(line, r'^  "[a-z]+": ')

    def test_wipe_wizard_asks_again_for_an_unknown_time_zone(self):
        replies = ['new', 'weekly', datetime.datetime.now(r.ZoneInfo('Europe/London')).date().isoformat(), '00:00', 'Europe/Lodnon', 'Europe/London',
                   'map', 'no', '']
        with patch('builtins.input', side_effect=replies) as ask, patch.object(r, 'run') as run:
            r.wipe_menu(self.c)
        self.assertIn('Unknown time zone', self.output.getvalue())
        self.assertIn("'zone': 'Europe/London'", self.output.getvalue())
        self.assertIn('SCHEDULE map', ask.call_args.args[0])
        run.assert_not_called()

    def test_about_states_the_licence(self):
        (self.home / 'LICENSE').write_text('GPL')
        r.about()
        text = self.output.getvalue()
        for words in (r.PRODUCT, 'Copyright (C) 2023-2026 WildCat Studio', 'GPL-3.0-only', 'no warranty',
                      str(self.home / 'LICENSE'), 'THIRD_PARTY.md:', r.SITE, 'unlock nothing', 'Original project: https://github.com/djacidfx/Rust-Server-Installer'):
            self.assertIn(words, text)


class ServerTree(unittest.TestCase):
    """Two installed servers in a temporary tree, with the service manager and accounts faked."""

    OWNER = '76561198000000001'

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = base = Path(tmp.name).resolve()
        steam = base / 'steam'
        steam.write_text("""#!/bin/sh
cp /bin/true "$2/RustDedicated"
cp /bin/true "$2/steamclient.so"
echo "Success! App '258550' fully installed."
""")
        steam.chmod(0o700)
        for name in ('run', 'opt/rustserver', 'etc/templates', 'systemd', 'bin', 'usb'):
            (base / name).mkdir(parents=True)
        self.usb = base / 'usb'
        saved = {key: getattr(r, key) for key in r.layout('default')}
        self.accounts, self.enabled, self.active, self.calls = {}, set(), set(), []
        self.sockets, self.firewall, self.fail = '', 'Status: inactive\n', None
        for patcher in (
                patch.multiple(r, CONFIG=base / 'etc', DEFAULT_HOME=base / 'opt/rustserver',
                               INSTANCES=base / 'opt/rustserver-instances', RUN=base / 'run',
                               SYSTEMD=base / 'systemd', TOOL=base / 'bin/rustctl', KEPT=base / 'opt/rustserver-kept',
                               STATE=base / 'state', STEAM=str(steam), TEMPORARY=(), **saved),
                patch.object(r, 'run', self.fake_run), patch.object(r, 'unit_state', self.fake_state),
                patch.object(r, 'properties', self.fake_properties), patch.object(r.pwd, 'getpwnam', self.fake_account),
                patch.object(r.grp, 'getgrnam', self.fake_account), patch.object(r, 'mounts', return_value={}),
                patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 40)),
                patch.object(r.shutil, 'which', return_value='/usr/sbin/ufw'),
                patch.object(r, 'available'), patch.object(r, 'measured_ram', return_value=16.0),
                patch.dict(os.environ)):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.addCleanup(os.umask, os.umask(0o077))
        self.addCleanup(os.chdir, os.getcwd())
        quiet = contextlib.redirect_stdout(io.StringIO())
        self.output = quiet.__enter__()
        self.addCleanup(quiet.__exit__, None, None, None)
        errors = contextlib.redirect_stderr(io.StringIO())
        errors.__enter__()
        self.addCleanup(errors.__exit__, None, None, None)
        (base / 'etc').chmod(0o755)
        r.TOOL.write_text('manager')
        for name in r.FIRST_UNITS:
            (r.SYSTEMD / name).write_text(name)
        for name in r.TEMPLATES:
            (r.CONFIG / 'templates' / name).write_text(name)
        defaults = {key: field[1] for key, field in r.FIELDS.items()}
        self.configs = {'default': dict(defaults, owner=self.OWNER),
                        'second': dict(defaults, identity='second', hostname='Private Name', port='28025',
                                       queryport='28027', rcon='28026', owner=self.OWNER)}
        for name, c in self.configs.items():
            self.install(name, c)
        r.select('default')

    # The fakes.
    def fake_account(self, name):
        if name not in self.accounts:
            raise KeyError(name)
        return SimpleNamespace(pw_uid=os.getuid(), pw_gid=os.getgid(), pw_dir=self.accounts[name])

    def fake_state(self, unit):
        return 'active' if unit in self.active else 'inactive'

    def fake_properties(self, unit, *names):
        shown = {'ActiveState': self.fake_state(unit), 'MainPID': '42' if unit in self.active else '0',
                 'UnitFileState': 'enabled' if unit in self.enabled else 'disabled', 'Result': 'success',
                 'NextElapseUSecRealtime': '', 'ActiveEnterTimestampMonotonic': '1'}
        return {name: shown.get(name, '') for name in names}

    def fake_run(self, *args, **kwargs):
        if args[0] == r.STEAM:
            return subprocess.run(args, check=True, **kwargs)
        self.calls.append(args)
        if self.fail and self.fail == args[0]:
            raise subprocess.CalledProcessError(1, args)
        if args[0] == 'useradd':
            home = args[args.index('--home-dir') + 1]
            Path(home).mkdir()
            self.accounts[args[-1]] = home
        elif args[0] == 'userdel':
            del self.accounts[args[1]]
        elif args[0] == 'usermod':
            self.accounts.pop(args[5])
            self.accounts[args[2]] = args[4]
        elif args[0] == 'systemctl' and args[1] == 'enable':
            self.enabled.add(args[-1])
        elif args[0] == 'systemctl' and args[1] == 'disable':
            self.enabled.discard(args[-1])
        elif args[0] == 'ss':
            return SimpleNamespace(stdout=self.sockets)
        elif args[0] == 'ufw':
            return SimpleNamespace(stdout=self.firewall)
        elif args[0] == 'ip':
            return SimpleNamespace(stdout='1: lo inet 127.0.0.1/8 lo\n2: eth0 inet 192.168.1.20/24 brd x\n')
        return SimpleNamespace(stdout='')

    # Helpers.
    def install(self, name, c):
        r.select(name)
        r.SETTINGS.parent.mkdir(parents=True, exist_ok=True)
        for folder in (r.CONFIG / 'instances', r.SETTINGS.parent, r.INSTANCES):
            folder.mkdir(exist_ok=True)
            folder.chmod(0o755)
        r.SETTINGS.write_text(json.dumps(c))
        r.HOME.mkdir(parents=True, exist_ok=True)
        self.accounts[r.ACCOUNT] = str(r.HOME)
        r.download(c)
        (r.GAME / 'server' / c['identity'] / 'world.sav').write_text('world of ' + name)

    def answer(self, *replies):
        return patch('builtins.input', side_effect=list(replies))

    def snapshot_of(self, *names):
        result = {}
        for name in names:
            item = r.layout(name)
            config = item['SETTINGS'].parent
            result[name] = (r.manifest(item['GAME']), sorted(p.name for p in item['HOME'].iterdir()),
                            (config / 'settings.json').read_bytes())
        return result

    def only(self, folder, pattern='[0-9]*-[0-9]*-*'):
        # Directory order is not fixed, so never take "the first" entry.
        found = list(folder.glob(pattern))
        self.assertEqual(len(found), 1, found)
        return found[0]

    def kept(self):
        found = list(r.KEPT.iterdir())
        self.assertEqual(len(found), 1)
        return found[0]

    def password(self, name, identity):
        return (r.layout(name)['GAME'] / 'server' / identity / 'cfg/server.cfg').read_text().split('"')[1]


class Servers(ServerTree):
    def test_staff_are_not_banned_and_a_stopped_server_takes_bans_in_its_file(self):
        r.select('second')
        cfg = r.GAME / 'server/second/cfg'
        (cfg / 'users.cfg').write_text('moderatorid 76561198000000001 "" ""\n')
        (cfg / 'bans.cfg').write_bytes(b'banid 76561198000000002 "a" "b"')
        sent = []
        with patch.object(r, 'as_account', lambda work: work()), patch.object(r, 'console_send', sent.append):
            with self.assertRaisesRegex(ValueError, 'owner or moderator'):
                r.moderate('ban', ('76561198000000001',))
            with self.answer('BAN 76561198000000009'):
                r.moderate('ban', ('76561198000000009', 'raiding'))
            self.assertEqual((cfg / 'bans.cfg').read_bytes(), b'banid 76561198000000002 "a" "b"\n'
                             b'banid 76561198000000009 "banned" "raiding"\n')
            before = self.snapshot_of('second')
            with self.answer('UNBAN 76561198000000002'):
                r.moderate('unban', ('76561198000000002',))
            self.assertEqual((cfg / 'bans.cfg').read_bytes(), b'banid 76561198000000009 "banned" "raiding"\n')
            self.assertNotEqual(self.snapshot_of('second'), before)
            with self.answer('UNBAN 76561198000000002'), self.assertRaisesRegex(ValueError, 'not in the ban list'):
                r.moderate('unban', ('76561198000000002',))
        self.assertEqual(sent, [])

    def test_backup_before_start_can_be_switched_after_setup(self):
        r.select('second')
        marker = r.SETTINGS.with_name('backup-before-start')
        r.config_command(('set', 'backupbeforestart', 'true'))
        self.assertTrue(marker.exists())
        (r.HOME / 'backup-due').touch()
        r.config_command(('set', 'backupbeforestart', 'false'))
        self.assertFalse(marker.exists() or (r.HOME / 'backup-due').exists())
        r.config_command(('show',))
        self.assertIn('Backup before start: off', self.output.getvalue())
        with self.assertRaisesRegex(ValueError, 'true or false'):
            r.config_command(('set', 'backupbeforestart', 'maybe'))

    # Uninstall.
    def test_uninstall_keeps_the_world_and_touches_nothing_else(self):
        r.select('second')
        self.enabled |= {r.UNIT, r.BACKUP_UNIT + '.timer'}
        world = r.manifest(r.GAME / 'server')
        older = r.GAME / '.wipe-abcd1234/identity'
        older.mkdir(parents=True)
        (older / 'old.sav').write_text('earlier')
        (r.HOME / 'notes.txt').write_text('mine')
        (r.HOME / 'link').symlink_to(r.DEFAULT_HOME)
        other = self.snapshot_of('default')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        kept = self.kept()
        self.assertEqual(r.manifest(kept / 'world'), world)
        self.assertEqual((kept / 'earlier-worlds/wipe-abcd1234/old.sav').read_text(), 'earlier')
        self.assertEqual((kept / 'other-files/notes.txt').read_text(), 'mine')
        self.assertFalse((kept / 'other-files/link').exists())
        name = self.only(kept / 'backups').name
        self.assertEqual(r.manifest(kept / 'backups' / name / 'second'), world['second'])
        self.assertTrue((kept / 'config/settings/settings.json').is_file())
        self.assertEqual(kept.stat().st_mode & 0o777, 0o700)
        self.assertFalse(r.HOME.exists())
        self.assertFalse(r.SETTINGS.parent.exists())
        self.assertNotIn('rust-second', self.accounts)
        self.assertEqual(self.enabled, set())
        self.assertEqual(r.registered(), ['default'])
        self.assertEqual(r.journals(), [])
        self.assertEqual(self.snapshot_of('default'), other)
        self.assertEqual(r.TOOL.read_text(), 'manager')
        self.assertIn(str(kept), self.output.getvalue())

    def test_uninstall_needs_the_exact_phrase_and_a_safe_stopped_server(self):
        r.select('second')
        before = self.snapshot_of('default', 'second')

        def refused(words, *replies):
            r.select('second')
            with self.answer(*replies), self.assertRaisesRegex((ValueError, BlockingIOError, OSError), words):
                r.uninstall()
            self.assertEqual(r.journals(), [])
            self.assertFalse(r.KEPT.exists() and any(r.KEPT.iterdir()))
            self.assertIn('rust-second', self.accounts)

        for wrong in ('', 'yes', 'UNINSTALL default', 'uninstall second'):
            refused('Cancelled', wrong)
        self.assertEqual(self.snapshot_of('default', 'second'), before)
        r.select('second')
        self.active.add(r.UNIT)
        refused('Stop the server first', 'UNINSTALL second')
        self.active.clear()
        with (r.HOME / '.lock').open('a') as running:
            fcntl.flock(running, fcntl.LOCK_EX)
            refused('still running', 'UNINSTALL second')
        with patch.object(r, 'mounts', return_value={str(r.HOME / 'backups'): 'ext4'}):
            refused('mounted', 'UNINSTALL second')
        self.accounts['rust-second'] = '/home/someone'
        refused('does not belong', 'UNINSTALL second')
        self.accounts['rust-second'] = str(r.HOME)
        real = self.base / 'moved'
        r.HOME.rename(real)
        r.HOME.symlink_to(r.DEFAULT_HOME)
        refused('symbolic link', 'UNINSTALL second')
        r.HOME.unlink()
        real.rename(r.HOME)
        (r.GAME / 'server').rename(r.GAME / 'real-server')
        (r.GAME / 'server').symlink_to(r.layout('default')['GAME'] / 'server')
        refused('ordinary folder', 'UNINSTALL second')

    def test_the_first_server_is_not_removed_while_others_use_its_manager(self):
        before = self.snapshot_of('default')
        with self.answer('UNINSTALL default'), self.assertRaisesRegex(ValueError, 'Uninstall the others first: second'):
            r.uninstall()
        self.assertEqual(self.snapshot_of('default'), before)

    def test_more_game_settings_are_checked_and_found_by_search(self):
        c = r.read_settings(r.SETTINGS)
        for key, value in (('radiation', 'false'), ('stability', 'false'), ('decayscale', '0.5'),
                           ('decayscale', '0'), ('decayscale', '9.99')):
            self.assertEqual(r.with_value(c, key, value)[key], value)
        for key, value in (('saveinterval', '300'), ('radiation', 'maybe'),
                           ('stability', '1'), ('decayscale', '10'), ('decayscale', '1.234'), ('decayscale', '-1'),
                           ('decayscale', '1 2')):
            with self.assertRaises(ValueError, msg=(key, value)):
                r.with_value(c, key, value)
        self.assertNotIn('decayscale', r.with_value(r.with_value(c, 'decayscale', '2'), 'decayscale', None))
        self.assertEqual(r.OPTIONS['decayscale'][0], 'decay.scale')
        self.assertNotIn('saveinterval', r.OPTIONS)
        r.search_settings('PORT udp')
        text = self.output.getvalue()
        self.assertIn('Game port (UDP)', text)
        self.assertIn('Server list port (UDP)', text)
        self.assertNotIn('Radiation', text)
        r.search_settings('decay')
        self.assertIn('Decay speed', self.output.getvalue())
        r.search_settings('zzzz')
        self.assertIn('Nothing matches', self.output.getvalue())
        before = self.output.getvalue()
        r.search_settings('  ')
        self.assertIn('Nothing matches', self.output.getvalue()[len(before):])

    def test_uninstall_all_goes_through_every_server_and_the_first_one_last(self):
        calls = []

        def ran(*words, **options):
            calls.append(words[1:])
            if words[2] == 'second':
                raise subprocess.CalledProcessError(1, words)

        with patch.object(r, 'others', lambda: ['second', 'third']), patch.object(r, 'journals', lambda: []), \
                patch.object(r, 'registered', lambda: ['second']), patch.object(r, 'run', ran):
            with self.answer('no'), self.assertRaises(ValueError):
                r.uninstall_all()
            self.assertEqual(calls, [])
            with self.answer('UNINSTALL ALL'), self.assertRaisesRegex(ValueError, 'Still installed: second'):
                r.uninstall_all()
            self.assertEqual(calls, [('--instance', 'second', 'uninstall')])
        calls.clear()
        with patch.object(r, 'others', lambda: ['third']), patch.object(r, 'journals', lambda: []), \
                patch.object(r, 'run', ran), self.answer('UNINSTALL ALL'):
            r.uninstall_all()
        self.assertEqual([call[1] for call in calls], ['third', 'default'])

    def test_uninstall_all_keeps_the_shared_manager_while_a_server_without_settings_remains(self):
        r.select('second')
        r.SETTINGS.unlink()
        r.select('default')
        before = self.snapshot_of('default')
        with self.answer('UNINSTALL default'), self.assertRaisesRegex(ValueError, 'Uninstall the others first: second'):
            r.uninstall()
        self.assertEqual(self.snapshot_of('default'), before)
        calls = []

        def ran(*words, **options):
            calls.append(words[2])
            raise subprocess.CalledProcessError(1, words)

        with patch.object(r, 'run', ran), self.answer('UNINSTALL ALL'), \
                self.assertRaisesRegex(ValueError, 'Still installed: second, default'):
            r.uninstall_all()
        self.assertEqual(calls, ['second'])
        self.assertTrue(r.TOOL.exists() and (r.SYSTEMD / 'rust-dedicated.service').exists())
        r.select('second')
        with self.answer('UNINSTALL second', 'NO BACKUP second'):
            r.uninstall()
        r.select('default')
        self.assertEqual(r.others(), [])

    def test_uninstall_never_follows_links_in_or_to_a_server_and_takes_any_file_name(self):
        outside = self.base / 'outside'
        outside.mkdir()
        (outside / 'precious').write_text('mine')
        r.select('second')
        world = r.GAME / 'server/second'
        odd = os.fsdecode(b'odd \xff\n\x1b[2J -rf *')
        for place in (r.HOME / odd, r.HOME / 'notes', r.GAME / 'oxide', r.GAME / 'program-link', world / 'link'):
            place.symlink_to(outside)
        (r.HOME / os.fsdecode(b'plain \xfe [x]')).write_text('odd')
        (r.layout('default')['HOME'] / 'at-second').symlink_to(r.HOME)
        raw = io.BytesIO()
        # A real terminal refuses text that is not UTF-8, which a StringIO would accept.
        out = io.TextIOWrapper(raw, encoding='utf-8', write_through=True)
        # The link in the world is refused by the backup, so the data is only moved and never deleted.
        with contextlib.redirect_stdout(out), self.answer('UNINSTALL second', 'NO BACKUP second'):
            r.uninstall()
        self.assertEqual((outside / 'precious').read_text(), 'mine')
        self.assertEqual(sorted(p.name for p in outside.iterdir()), ['precious'])
        self.assertFalse(r.HOME.exists())
        kept = self.kept()
        self.assertTrue((kept / 'world/second/link').is_symlink())
        self.assertEqual((kept / 'other-files' / os.fsdecode(b'plain \xfe [x]')).read_text(), 'odd')
        self.assertEqual(r.journals(), [])

    def test_an_uninstall_stopped_at_any_step_finishes_when_run_again(self):
        class PowerCut(BaseException):
            pass

        r.select('second')
        (r.HOME / 'notes.txt').write_text('mine')
        older = r.GAME / '.wipe-abcd1234/identity'
        older.mkdir(parents=True)
        (older / 'old.sav').write_text('earlier')
        saved = self.base / 'saved'
        shutil.copytree(self.base / 'opt', saved / 'opt', symlinks=True)
        shutil.copytree(r.CONFIG, saved / 'etc', symlinks=True)
        accounts = dict(self.accounts)
        step = 0
        while True:
            step += 1
            for path, name in ((self.base / 'opt', 'opt'), (r.CONFIG, 'etc')):
                shutil.rmtree(path)
                shutil.copytree(saved / name, path, symlinks=True)
            shutil.rmtree(r.STATE, ignore_errors=True)
            self.accounts = dict(accounts)
            count = 0

            def cut(real):
                def work(*args, **kwargs):
                    nonlocal count
                    count += 1
                    if count == step:
                        if real is rmtree and args[0] == r.HOME:
                            # Part of the program is already gone.
                            real(r.GAME)
                        raise PowerCut
                    return real(*args, **kwargs)
                return work

            rmtree = shutil.rmtree
            r.select('second')
            try:
                with patch.object(r.os, 'rename', cut(os.rename)), patch.object(r.shutil, 'rmtree', cut(rmtree)), \
                        patch.object(r, 'run', cut(self.fake_run)), self.answer('UNINSTALL second', ''):
                    r.uninstall()
                break
            except PowerCut:
                pass
            r.select('second')
            with self.answer('UNINSTALL second', ''):
                r.uninstall()
            kept = self.kept()
            self.assertEqual((kept / 'world/second/world.sav').read_text(), 'world of second', step)
            self.assertEqual((kept / 'other-files/notes.txt').read_text(), 'mine', step)
            self.assertEqual((kept / 'earlier-worlds/wipe-abcd1234/old.sav').read_text(), 'earlier', step)
            self.assertEqual((r.journals(), r.HOME.exists(), 'rust-second' in self.accounts), ([], False, False), step)
        self.assertGreater(step, 8)

    def test_uninstalling_the_only_server_removes_the_manager_and_keeps_the_data(self):
        r.select('second')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        shutil.rmtree(r.KEPT)
        r.select('default')
        with self.answer('UNINSTALL default', ''):
            r.uninstall()
        kept = self.kept()
        self.assertEqual((kept / 'world/rustserver/world.sav').read_text(), 'world of default')
        for path in (r.DEFAULT_HOME, r.CONFIG, r.TOOL):
            self.assertFalse(path.exists(), path)
        self.assertEqual(list(r.SYSTEMD.iterdir()), [])
        self.assertTrue((kept / 'config/settings.json').is_file())
        self.assertTrue((kept / 'config/units/rust-dedicated.service').is_file())
        self.assertEqual(self.accounts, {})

    def test_an_interrupted_uninstall_blocks_other_actions_and_finishes_later(self):
        r.select('second')
        self.fail = 'userdel'
        with self.answer('UNINSTALL second'), self.assertRaises(subprocess.CalledProcessError):
            r.uninstall()
        self.assertEqual(r.pending('second')['op'], 'uninstall')
        for action in ('start', 'download', 'backup', 'due'):
            with self.assertRaisesRegex(ValueError, 'sudo rustctl --instance second uninstall'):
                r.refuse_unfinished(action)
        r.refuse_unfinished('status')
        r.refuse_unfinished('uninstall')
        self.fail = None
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        kept = self.kept()
        self.assertEqual((kept / 'world/second/world.sav').read_text(), 'world of second')
        self.assertEqual(len(list((kept / 'backups').iterdir())), 1)
        self.assertEqual((r.journals(), 'rust-second' in self.accounts), ([], False))

    def test_a_failed_backup_stops_the_uninstall(self):
        r.select('second')
        before = self.snapshot_of('second')
        # Pressing Enter at the "no backup" question leaves everything as it was.
        with self.answer('UNINSTALL second', ''), patch.object(r, 'checked_copy', side_effect=OSError('disk full')), \
                self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.uninstall()
        self.assertEqual((self.snapshot_of('second')['second'][0], r.journals()), (before['second'][0], []))
        self.assertIn('rust-second', self.accounts)

    def test_deleting_the_data_is_a_separate_step_with_a_checked_copy_elsewhere(self):
        r.select('second')
        world = r.manifest(r.GAME / 'server/second')
        other = self.snapshot_of('default')
        with self.answer('UNINSTALL second', str(self.base / 'missing'), str(r.KEPT), str(self.usb), 'DELETE DATA'):
            r.uninstall()
        kept = self.kept()
        copy = self.only(self.usb)
        self.assertEqual(r.manifest(copy / 'second'), world)
        with self.answer(str(self.base), 'DELETE DATA second'):
            r.offer_to_delete(kept, 'second', None)
        self.assertFalse(kept.exists())
        self.assertEqual(r.manifest(self.base / copy.name / 'second'), world)
        self.assertEqual(self.snapshot_of('default'), other)

    def test_damaged_data_is_never_deleted(self):
        r.select('second')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        kept = self.kept()
        name = self.only(kept / 'backups').name
        (kept / 'backups' / name / 'second/world.sav').write_text('damaged')
        with self.answer(str(self.usb), 'DELETE DATA second'), self.assertRaises(ValueError):
            r.offer_to_delete(kept, 'second', name)
        self.assertTrue((kept / 'world/second/world.sav').is_file())

    def test_a_server_that_never_ran_can_be_deleted_and_extras_are_copied_first(self):
        r.select('second')
        (r.GAME / 'server/second/world.sav').unlink()
        (r.GAME / 'oxide/plugins').mkdir(parents=True)
        (r.GAME / 'oxide/plugins/Kit.cs').write_text('plugin')
        with self.answer('UNINSTALL second', str(self.usb), 'DELETE DATA second'):
            r.uninstall()
        self.assertEqual(list(r.KEPT.iterdir()), [])
        copy = self.only(self.usb, '*-addons')
        self.assertEqual((copy / 'oxide/plugins/Kit.cs').read_text(), 'plugin')

    def test_data_without_a_checked_copy_is_not_deleted(self):
        r.select('second')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        kept = self.kept()
        shutil.rmtree(kept / 'backups')
        with self.answer(str(self.usb), 'DELETE DATA second'), self.assertRaisesRegex(ValueError, 'nothing is deleted'):
            r.offer_to_delete(kept, 'second', None)
        self.assertTrue((kept / 'world/second/world.sav').is_file())

    def test_temporary_and_memory_folders_are_refused(self):
        with patch.object(r, 'TEMPORARY', (str(self.base),)), self.assertRaisesRegex(ValueError, 'restarts'):
            r.destination_outside(str(self.usb))
        with patch.object(r, 'mounts', return_value={'/': 'ext4', str(self.usb): 'tmpfs'}), \
                self.assertRaisesRegex(ValueError, 'memory'):
            r.destination_outside(str(self.usb))
        for inside in (r.HOME, r.DEFAULT_HOME, r.CONFIG, r.INSTANCES):
            with self.assertRaisesRegex(ValueError, 'outside'):
                r.destination_outside(str(inside))

    # Rename.
    def test_rename_moves_everything_and_keeps_the_world(self):
        r.select('second')
        self.enabled |= {r.UNIT, r.WIPE_UNIT + '.timer'}
        r.launchers()
        (r.HOME / '.steam').mkdir()
        (r.HOME / '.steam/root').symlink_to(r.HOME / 'game')
        (r.HOME / '.steam/away').symlink_to(r.DEFAULT_HOME)
        game, secret = r.manifest(r.GAME), self.password('second', 'second')
        other = self.snapshot_of('default')
        with self.answer('RENAME second TO pvp'):
            r.rename('pvp')
        item = r.layout('pvp')
        self.assertEqual(r.registered(), ['default', 'pvp'])
        self.assertEqual(r.manifest(item['GAME']), game)
        self.assertEqual(self.password('pvp', 'second'), secret)
        self.assertEqual(self.accounts['rust-pvp'], str(item['HOME']))
        self.assertNotIn('rust-second', self.accounts)
        self.assertEqual(self.enabled, {'rust-dedicated@pvp.service', 'rust-wipe@pvp.timer'})
        self.assertEqual(os.readlink(item['HOME'] / '.steam/root'), str(item['HOME'] / 'game'))
        self.assertEqual(os.readlink(item['HOME'] / '.steam/away'), str(r.DEFAULT_HOME))
        script = (item['SETTINGS'].parent / 'commands/StartServer.sh').read_text()
        self.assertIn('--instance pvp start', script)
        self.assertEqual(len(list((item['HOME'] / 'backups').iterdir())), 1)
        self.assertFalse(r.layout('second')['HOME'].exists())
        self.assertEqual(r.journals(), [])
        self.assertEqual(self.snapshot_of('default'), other)

    def test_rename_refusals_change_nothing(self):
        before = self.snapshot_of('default', 'second')
        r.select('default')
        with self.assertRaisesRegex(ValueError, 'first server keeps its name'):
            r.rename('other')
        r.select('second')
        for bad in ('default', '../x', 'Con', 'second'):
            with self.assertRaises(ValueError, msg=bad):
                r.rename(bad)
        (r.SYSTEMD / 'rust-dedicated@taken.service.d').mkdir()
        with self.assertRaisesRegex(ValueError, 'already exists'):
            r.rename('taken')
        with self.answer('RENAME second to pvp'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.rename('pvp')
        r.select('second')
        self.active.add(r.UNIT)
        with self.assertRaisesRegex(ValueError, 'Stop the server'):
            r.rename('pvp')
        self.assertEqual((self.snapshot_of('default', 'second'), r.journals()), (before, []))

    def test_an_interrupted_rename_finishes_from_any_step(self):
        for number, broken in enumerate(('groupmod', 'usermod', 'rename', 'daemon-reload')):
            old, new = ('second', 'n0') if not number else (f'n{number - 1}', f'n{number}')
            r.select(old)
            self.enabled = {r.UNIT}
            self.accounts.setdefault(r.ACCOUNT, str(r.HOME))
            if broken in ('groupmod', 'usermod'):
                self.fail = broken
                failure = contextlib.nullcontext()
            elif broken == 'rename':
                real = os.rename

                def interrupted(source, target, **kwargs):
                    if str(source).endswith(f'instances/{old}'):
                        raise OSError('power cut')
                    return real(source, target, **kwargs)

                failure = patch.object(r.os, 'rename', interrupted)
            else:
                failure = patch.object(r, 'launchers', side_effect=OSError('power cut'))
            with failure, self.answer(f'RENAME {old} TO {new}'), \
                    self.assertRaises((OSError, subprocess.CalledProcessError)):
                r.rename(new)
            self.fail = None
            entry = r.pending(new)
            self.assertEqual((entry['name'], entry['enabled']), (old, ['boot']), broken)
            r.select(old)
            with self.assertRaisesRegex(ValueError, f'rename {new}'):
                r.refuse_unfinished('start')
            r.select('default')
            with self.answer(f'RENAME {old} TO {new}'):
                r.manage('rename', (new,), False)
            self.assertEqual(r.registered(), ['default', new], broken)
            self.assertEqual((r.layout(new)['GAME'] / 'server/second/world.sav').read_text(), 'world of second')
            self.assertEqual(self.enabled, {f'rust-dedicated@{new}.service'})
            self.assertEqual(r.journals(), [])

    # Clone.
    def test_clone_copies_settings_into_a_separate_server(self):
        r.select('default')
        before = self.snapshot_of('default', 'second')
        with self.answer('', '', 'CLONE third'):
            r.clone('third')
        c = r.read_settings(r.layout('third')['SETTINGS'])
        self.assertEqual((c['identity'], c['hostname'], c['owner'], c['launch']),
                         ('third', 'My Rust Server', self.OWNER, False))
        used = [self.configs[n][k] for n in self.configs for k in r.PORTS]
        self.assertFalse({c[k] for k in r.PORTS} & set(used))
        self.assertNotEqual(self.password('third', 'third'), self.password('default', 'rustserver'))
        self.assertFalse((r.layout('third')['GAME'] / 'server/third/world.sav').exists())
        self.assertTrue((r.SYSTEMD / 'rust-dedicated@.service').is_file())
        self.assertEqual(self.accounts['rust-third'], str(r.layout('third')['HOME']))
        self.assertEqual((self.snapshot_of('default', 'second'), r.journals(), self.enabled), (before, [], set()))

    def test_clone_with_the_world_takes_a_checked_copy_and_its_own_password(self):
        r.select('second')
        (r.GAME / 'server/second/cfg/users.cfg').write_text('moderatorid 76561198000000002 "Helper"\n')
        before = self.snapshot_of('second')['second'][0]
        secret = self.password('second', 'second')
        with self.answer('y', 'Copy', 'CLONE third'):
            r.clone('third')
        item = r.layout('third')
        live = item['GAME'] / 'server/third'
        self.assertEqual((live / 'world.sav').read_text(), 'world of second')
        self.assertIn('Helper', (live / 'cfg/users.cfg').read_text())
        self.assertNotEqual(self.password('third', 'third'), secret)
        for path in item['HOME'].rglob('*'):
            if path.is_file() and not path.is_symlink() and path.stat().st_size < 4096:
                self.assertNotIn(secret.encode(), path.read_bytes(), path)
        self.assertEqual(self.snapshot_of('second')['second'][0], before)
        self.assertEqual(list(item['GAME'].glob('.clone-*')), [])
        (live / 'world.sav').write_text('changed in the copy')
        self.assertEqual((r.layout('second')['GAME'] / 'server/second/world.sav').read_text(), 'world of second')

    def test_clone_refusals_change_nothing(self):
        before = self.snapshot_of('default', 'second')
        r.select('second')
        for bad in ('second', 'default', 'A b'):
            with self.assertRaises(ValueError, msg=bad):
                r.clone(bad)
        self.active.add(r.UNIT)
        with self.answer('y', ''), self.assertRaisesRegex(ValueError, 'Stop the server'):
            r.clone('third')
        self.active.clear()
        r.select('second')
        with self.answer('', '', 'CLONE second'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.clone('third')
        with patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 30)), \
                self.assertRaisesRegex(ValueError, '20 GiB'):
            r.clone('third')
        (r.CONFIG / 'templates/rust-wipe@.timer').unlink()
        with self.assertRaisesRegex(ValueError, '--upgrade'):
            r.clone('third')
        self.assertEqual((self.snapshot_of('default', 'second'), r.journals()), (before, []))
        self.assertNotIn('rust-third', self.accounts)

    def test_an_interrupted_clone_can_be_resumed_or_removed(self):
        steam = Path(r.STEAM)
        working = steam.read_text()
        for name, resume in (('third', True), ('fourth', False)):
            steam.write_text('#!/bin/sh\nexit 1\n')
            r.select('second')
            with self.answer('y', '', f'CLONE {name}'), self.assertRaisesRegex(ValueError, 'did not succeed'):
                r.clone(name)
            self.assertEqual(r.pending(name)['op'], 'clone')
            r.select(name)
            with self.assertRaisesRegex(ValueError, f'--instance second clone {name}'):
                r.refuse_unfinished('start')
            steam.write_text(working)
            if resume:
                r.select('default')
                with self.answer(f'CLONE {name}'):
                    r.manage('clone', (name,), False)
                self.assertEqual((r.layout(name)['GAME'] / f'server/{name}/world.sav').read_text(),
                                 'world of second')
            else:
                r.refuse_unfinished('uninstall')
                with self.answer(f'UNINSTALL {name}', ''):
                    r.uninstall()
                self.assertNotIn('rust-' + name, self.accounts)
                self.assertNotIn(name, r.registered())
            self.assertEqual(r.journals(), [])
        self.assertEqual((r.layout('second')['GAME'] / 'server/second/world.sav').read_text(), 'world of second')

    # Follow-ups from review.
    def failed_clone(self, name='third'):
        """A copy of `second` with its world that stops during the download."""
        steam = Path(r.STEAM)
        working = steam.read_text()
        steam.write_text('#!/bin/sh\nexit 1\n')
        r.select('second')
        with self.answer('y', '', f'CLONE {name}'), self.assertRaises(ValueError):
            r.clone(name)
        steam.write_text(working)
        return r.pending(name)

    def test_an_unfinished_copy_protects_its_source_and_its_snapshot(self):
        entry = self.failed_clone()
        r.select('second')
        with self.assertRaisesRegex(ValueError, 'clone third .*--instance third uninstall'):
            r.uninstall()
        with self.assertRaisesRegex(ValueError, 'still needs it'):
            r.rename('pvp')
        r.SETTINGS.with_name('retention').write_text('3')
        for _ in range(5):
            r.time.sleep(1.01)
            r.backup('second', prune=True)
        self.assertTrue((r.BACKUPS / entry['snapshot']).is_dir())
        self.assertEqual(len(list(r.BACKUPS.iterdir())), 4)
        r.select('default')
        with self.answer('CLONE third'):
            r.manage('clone', ('third',), False)
        r.select('second')
        self.assertFalse(r.pin_path('second', entry['snapshot']).exists())
        self.assertEqual((r.layout('third')['GAME'] / 'server/third/world.sav').read_text(), 'world of second')

    def test_removing_a_partial_copy_releases_the_source(self):
        entry = self.failed_clone()
        r.select('third')
        with self.answer('UNINSTALL third', ''):
            r.uninstall()
        self.assertFalse(r.pin_path('second', entry['snapshot']).exists())
        r.require_not_being_copied('second')

    def test_a_resumed_copy_never_replaces_newer_world_data(self):
        with patch.object(r, 'launchers', side_effect=OSError('power cut')):
            r.select('second')
            with self.answer('y', '', 'CLONE third'), self.assertRaises(OSError):
                r.clone('third')
        live = r.layout('third')['GAME'] / 'server/third'
        (live / 'world.sav').write_text('played since')
        r.select('default')
        with self.answer('CLONE third'):
            r.manage('clone', ('third',), False)
        self.assertEqual((live / 'world.sav').read_text(), 'played since')
        # Even if the note still says to copy, data beyond a fresh download is left alone.
        r.select('third')
        r.backup('third')
        entry = dict(op='clone', name='third', source='second', world=True, from_identity='second',
                     settings=r.read_settings(r.SETTINGS), snapshot=None)
        r.select('second')
        entry['snapshot'] = r.backup('second')
        r.select('third')
        r.copy_world(entry, entry['settings'])
        self.assertEqual((live / 'world.sav').read_text(), 'played since')
        self.assertEqual(list(r.GAME.glob('.clone-*')), [])
        self.assertIn('was kept', self.output.getvalue())

    def cross_disk(self):
        """Renames out of the settings or service folders behave as they would onto another disk."""
        real = os.rename
        sources = (str(r.CONFIG), str(r.SYSTEMD))

        def rename(source, destination, **kwargs):
            if not kwargs and str(source).startswith(sources) and str(destination).startswith(str(r.KEPT)):
                raise OSError(r.errno.EXDEV, 'cross-device')
            return real(source, destination, **kwargs)

        return patch.object(r.os, 'rename', rename)

    def test_the_first_server_uninstall_resumes_across_disks(self):
        r.select('second')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        shutil.rmtree(r.KEPT)
        r.select('default')
        (r.CONFIG / 'interface.json').write_text('{}')
        real_copy, real_rmtree = shutil.copytree, shutil.rmtree

        def half_copy(source, destination, *args, **kwargs):
            if Path(source).name == 'templates':
                Path(destination).mkdir()
                (Path(destination) / 'half').write_text('x')
                raise OSError('power cut')
            return real_copy(source, destination, *args, **kwargs)

        def half_remove(path, *args, **kwargs):
            if Path(path) == r.CONFIG / 'templates':
                next(Path(path).glob('rust-wipe@.timer')).unlink()
                raise OSError('power cut')
            return real_rmtree(path, *args, **kwargs)

        with self.cross_disk():
            for broken in (patch.object(r.shutil, 'copytree', half_copy),
                           patch.object(r.shutil, 'rmtree', half_remove)):
                with broken, self.answer('UNINSTALL default'), self.assertRaises(OSError):
                    r.uninstall()
                self.assertEqual(r.pending('default')['op'], 'uninstall')
                self.assertTrue(r.TOOL.exists())
            with self.answer('UNINSTALL default', ''):
                r.uninstall()
        kept = self.kept()
        self.assertEqual(sorted(p.name for p in (kept / 'config/templates').iterdir()), sorted(r.TEMPLATES))
        self.assertTrue((kept / 'config/settings.json').is_file())
        self.assertFalse(r.CONFIG.exists() or r.TOOL.exists())
        self.assertEqual(r.journals(), [])

    def test_no_note_outlives_the_removed_manager(self):
        r.select('second')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        r.select('default')
        real_forget = r.forget
        seen = []

        def forget(name):
            seen.append(r.TOOL.exists())
            real_forget(name)

        with patch.object(r, 'forget', forget), self.answer('UNINSTALL default', ''):
            r.uninstall()
        self.assertEqual((seen, r.TOOL.exists(), r.journals()), ([True], False, []))

    def test_a_damaged_server_can_still_be_uninstalled_with_its_world(self):
        def no_space():
            return patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 20))

        def damaged_config():
            (r.GAME / 'server/second/cfg/server.cfg').unlink()
            return contextlib.nullcontext()

        def damaged_settings():
            r.SETTINGS.write_text('{')
            return contextlib.nullcontext()

        for number, damage in enumerate((no_space, damaged_config, damaged_settings)):
            r.select('second')
            self.accounts['rust-second'] = str(r.HOME)
            if not r.HOME.exists():
                self.install('second', self.configs['second'])
            r.backup('second')
            world = (r.GAME / 'server/second/world.sav').read_text()
            with damage():
                with self.answer('UNINSTALL second', 'no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
                    r.uninstall()
                self.assertTrue((r.GAME / 'server/second/world.sav').is_file())
                self.assertEqual((r.journals(), list(r.BACKUPS.glob('.partial-*'))), ([], []))
                with self.answer('UNINSTALL second', 'NO BACKUP second') as asked:
                    r.uninstall()
                self.assertEqual(asked.call_count, 2)  # No delete step is offered.
            kept = self.kept()
            self.assertEqual((kept / 'world/second/world.sav').read_text(), world)
            self.assertFalse(r.layout('second')['HOME'].exists())
            shutil.rmtree(r.KEPT)

    def test_a_missing_settings_file_does_not_strand_a_server(self):
        r.select('second')
        r.SETTINGS.unlink()
        with patch.object(r, 'uninstall') as remove:
            r.manage('uninstall', (), True)
        remove.assert_called_once()

    def test_one_damaged_note_concerns_only_its_own_server(self):
        r.STATE.mkdir(mode=0o700)
        for bad in ('{', '[]', '{"op": "rename"}', '{"op": "x", "name": "second"}'):
            (r.STATE / 'pending-second.json').write_text(bad)
            r.select('default')
            r.refuse_unfinished('start')
            r.select('second')
            for action in ('status', 'stop', 'doctor'):
                r.refuse_unfinished(action)
            with self.assertRaisesRegex(ValueError, 'sudo rm .*pending-second.json'):
                r.refuse_unfinished('start')
            with self.assertRaisesRegex(ValueError, 'cannot be read'):
                r.uninstall()

    # Archive.
    def test_archive_exports_a_checked_copy_then_offers_uninstall(self):
        r.select('second')
        world = r.manifest(r.GAME / 'server/second')
        with self.answer('no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.archive(str(self.usb))
        self.assertEqual(list(self.usb.iterdir()), [])
        with self.answer('ARCHIVE second', ''):
            r.archive(str(self.usb))
        copy = self.only(self.usb)
        self.assertEqual(r.manifest(copy / 'second'), world)
        self.assertEqual(json.loads((copy / 'settings.json').read_text()), self.configs['second'])
        self.assertIn('rust-second', self.accounts)
        with self.answer('ARCHIVE second', 'y', 'no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.archive(str(self.usb))
        self.assertIn('rust-second', self.accounts)
        with self.answer('ARCHIVE second', 'y', 'UNINSTALL second', ''):
            r.archive(str(self.usb))
        self.assertNotIn('rust-second', self.accounts)
        with self.assertRaises(ValueError):
            r.select('default')
            r.archive(str(r.HOME))

    # Commands and the menu.
    def test_several_servers_must_be_named(self):
        r.select('default')
        for action, args in (('uninstall', ()), ('archive', (str(self.usb),)), ('clone', ('third',)),
                             ('rename', ('third',))):
            with self.assertRaisesRegex(ValueError, 'Say which server'):
                r.manage(action, args, False)
        with patch.object(r, 'uninstall') as remove:
            r.manage('uninstall', (), True)
            remove.assert_called_once()
        for action, args in (('uninstall', ()), ('rename', ('x',)), ('clone', ('x',)), ('archive', ('/x',)),
                             ('doctor', ()), ('network', ()), ('support-report', ())):
            with patch.object(os, 'getuid', return_value=1000), self.assertRaisesRegex(ValueError, 'sudo'):
                r.main(action, *args)

    def test_the_menu_names_the_server_and_leaves_once_it_is_gone(self):
        numbers = {entry[1]: str(n) for n, entry in enumerate(r.MENU, 1)}
        r.select('default')
        saved = {'mode': 'plain', 'view': 'beginner', 'keys': 'off', 'quips': 'off'}
        with patch.object(r, 'dashboard'), patch.object(r, 'prefs', return_value=saved), \
                patch.object(r, 'run') as run:
            run.side_effect = lambda *a: r.SETTINGS.unlink() if 'uninstall' in a else None
            with self.answer(numbers['clone'], 'third', numbers['uninstall']):
                r.menu(self.configs['default'])
        self.assertEqual([call.args[1:] for call in run.call_args_list],
                         [('--instance', 'default', 'clone', 'third'), ('--instance', 'default', 'uninstall')])
        for name in ('uninstall', 'rename', 'clone', 'archive', 'doctor', 'support-report', 'network'):
            self.assertIn(name, numbers)
        r.help_text()
        for words in ('doctor', 'support-report', 'uninstall', 'archive FOLDER'):
            self.assertIn(words, self.output.getvalue())

    # Doctor, network and support report.
    def results(self):
        return {title: status for status, title, _, _ in r.checks()}

    def test_doctor_reports_problems_without_changing_anything(self):
        r.select('second')
        before = self.snapshot_of('default', 'second')
        with patch.object(r, 'supervise', return_value=0):
            r.doctor()
        found = self.results()
        for title in ('Settings', 'Disk space', 'Memory', 'Server files', 'Private settings file', 'Game port',
                      'Administration port', 'Service', 'Separation from other servers'):
            self.assertEqual(found[title], 'PASS', title)
        self.assertEqual((found['Backup age'], found['Updates']), ('WARN', 'WARN'))
        self.assertEqual(self.snapshot_of('default', 'second'), before)
        self.assertIn('Next:', self.output.getvalue())
        self.assertNotIn(self.password('second', 'second'), self.output.getvalue())
        (r.GAME / 'RustDedicated').unlink()
        cfg = r.GAME / 'server/second/cfg/server.cfg'
        cfg.chmod(0o644)
        self.sockets = ('udp UNCONN 0 0 0.0.0.0:28025 *:* users:(("x",pid=7,fd=1))\n'
                        'tcp LISTEN 0 0 0.0.0.0:28026 *:* users:(("x",pid=7,fd=2))\n')
        with patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=1 << 30)), \
                patch.object(r, 'measured_ram', return_value=4.0):
            found = self.results()
        for title in ('Disk space', 'Memory', 'Server files', 'Private settings file', 'Game port',
                      'Administration port'):
            self.assertEqual(found[title], 'FAIL', title)
        with patch.object(r, 'properties', side_effect=ValueError):
            self.assertEqual(self.results()['Game port'], 'WARN')
        self.firewall = 'Status: active\n28026/tcp ALLOW Anywhere\n'
        r.SETTINGS.write_text(json.dumps(dict(self.configs['second'], ip='0.0.0.0')))
        self.assertEqual(self.results()['Firewall'], 'FAIL')
        r.network(r.read_settings(r.SETTINGS))
        self.assertIn('allows the administration port 28026', self.output.getvalue())
        r.SETTINGS.write_text('{')
        self.assertEqual(self.results()['Settings'], 'FAIL')

    def test_doctor_does_not_follow_a_link_to_another_server(self):
        r.select('second')
        cfg = r.GAME / 'server/second/cfg'
        shutil.rmtree(cfg)
        cfg.symlink_to(r.layout('default')['GAME'] / 'server/rustserver/cfg')
        self.assertNotEqual(self.results()['Private settings file'], 'PASS')

    def test_network_report(self):
        c = dict(self.configs['second'])
        r.select('second')
        r.network(c)
        self.assertIn('Only this computer can join: client.connect 127.0.0.1:28025', self.output.getvalue())
        self.firewall = 'Status: active\n\n28025/udp                  ALLOW       Anywhere\n'
        c['ip'] = '0.0.0.0'
        r.network(c)
        text = self.output.getvalue()
        for words in ('Local address 192.168.1.20: private LAN', 'UDP 28025: an allow rule exists',
                      'UDP 28027: no allow rule found', 'sudo ufw allow 28027/udp', 'Never forward TCP 28026'):
            self.assertIn(words, text)
        self.assertFalse([a for a in self.calls if a[0] == 'ufw' and a[1] != 'status'])
        for address, kind in (('10.1.2.3', 'private LAN'), ('100.72.0.1', 'carrier-grade NAT or VPN'),
                              ('169.254.1.1', 'no network address assigned'), ('8.8.8.8', 'public')):
            self.assertEqual(r.address_kind(address), kind)

    def test_support_report_holds_only_listed_facts(self):
        r.select('second')
        (r.GAME / 'server/second/cfg/users.cfg').write_text(f'ownerid {self.OWNER} "Real Person"\n')
        r.backup('second')
        os.environ.update(SUDO_USER='realperson', SUDO_UID='1000')
        self.firewall = 'Status: active\n203.0.113.9 ALLOW\n'
        r.support_report(str(self.usb))
        path = self.only(self.usb, 'rust-support-report-*.txt')
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        text = path.read_text()
        for secret in (self.password('second', 'second'), self.OWNER, 'Private Name', 'Real Person', 'realperson',
                       str(self.base), '/home/', '/opt/', '203.0.113.9', 'Welcome to our', 'rcon.password'):
            self.assertNotIn(secret, text)
        for words in ('2.0.1-beta.2', 'Map seed: 1337', 'Game port: 28025', 'Owner configured: yes',
                      'PASS Settings', 'Backups: 1'):
            self.assertIn(words, text)
        self.assertNotRegex(text, r'7656\d{13}')
        with self.assertRaises(ValueError):
            r.support_report(str(self.base / 'nowhere'))


def zipped(files, link=None):
    data = io.BytesIO()
    with zipfile.ZipFile(data, 'w') as bundle:
        for name, content in files.items():
            bundle.writestr(name, content)
        if link:
            info = zipfile.ZipInfo(link)
            info.external_attr = 0o120777 << 16
            bundle.writestr(info, '/etc/passwd')
    return data.getvalue()


def tarred(files, link=None):
    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode='w:gz') as bundle:
        for name, content in files.items():
            info = tarfile.TarInfo(name)
            info.size, info.mode = len(content), 0o755 if name.endswith('.so') else 0o644
            bundle.addfile(info, io.BytesIO(content.encode()))
        if link:
            info = tarfile.TarInfo(link)
            info.type, info.linkname = tarfile.SYMTYPE, '/etc/passwd'
            bundle.addfile(info)
    return data.getvalue()


OXIDE = {'RustDedicated_Data/Managed/Oxide.Rust.dll': 'oxide build 1'}
CARBON = {'./carbon/managed/Carbon.Preloader.dll': 'carbon build 1', './libdoorstop.so': 'loader',
          './carbon/tools/environment.sh': 'never run'}


class Mods(ServerTree):
    """Frameworks, plugins and custom maps, with releases and maps served from memory."""

    def setUp(self):
        super().setUp()
        self.web = {}
        self.publish('oxide', zipped(OXIDE))
        self.publish('carbon', tarred(CARBON))
        patcher = patch.object(r, 'open_url', lambda url: io.BytesIO(self.web[url]))
        patcher.start()
        self.addCleanup(patcher.stop)
        r.select('second')
        self.c = self.configs['second']

    def publish(self, framework, archive, **changes):
        source = r.FRAMEWORKS[framework]
        url = f'https://github.com/{source["repo"]}/releases/download/v1/{source["asset"]}'
        asset = dict(name=source['asset'], browser_download_url=url, updated_at='2026-01-01',
                     digest='sha256:' + hashlib.sha256(archive).hexdigest())
        asset.update(changes)
        self.web[url] = archive
        self.web[f'https://api.github.com/repos/{source["repo"]}/{source["query"]}'] = json.dumps(
            dict(tag_name='v1', assets=[asset])).encode()

    def switch(self, choice):
        phrase = f'{choice.upper()} {r.read_settings(r.SETTINGS)["identity"]}'
        with self.answer(phrase):
            r.update(r.read_settings(r.SETTINGS), switch=choice)

    def plugin(self, framework, name='Kit'):
        base = r.GAME / framework
        settings = 'configs' if framework == 'carbon' else 'config'
        for folder, file, text in (('plugins', f'{name}.cs', 'code'), (settings, f'{name}.json', 'settings'),
                                   ('data', f'{name}.json', 'data'), ('logs', 'today.log', 'noise')):
            (base / folder).mkdir(parents=True, exist_ok=True)
            (base / folder / file).write_text(f'{text} of {name}')

    def test_installing_shows_source_and_checksum_and_keeps_the_world(self):
        self.switch('oxide')
        self.assertEqual(r.installed_framework(), 'oxide')
        self.assertEqual((r.GAME / r.FRAMEWORKS['oxide']['marker']).read_text(), 'oxide build 1')
        self.assertEqual((r.GAME / 'server/second/world.sav').read_text(), 'world of second')
        shown = self.output.getvalue()
        for words in ('releases/download/v1/Oxide.Rust-linux.zip', 'SHA-256: ', 'full access'):
            self.assertIn(words, shown)
        self.assertEqual(r.framework_environment(), {})
        self.assertEqual(r.framework_label(), 'Oxide/uMod v1')

    def test_nothing_is_switched_when_the_release_cannot_be_trusted(self):
        before = self.snapshot_of('second')['second'][0]
        good = zipped(OXIDE)
        for changes in (dict(digest=None), dict(digest='sha256:' + 'a' * 64),
                        dict(browser_download_url='https://example.com/Oxide.zip'), dict(name='Other.zip')):
            self.publish('oxide', good, **changes)
            with self.answer('OXIDE second'), self.assertRaises((ValueError, KeyError), msg=changes):
                r.update(self.c, switch='oxide')
        self.publish('oxide', good)
        with self.answer('oxide'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.update(self.c, switch='oxide')
        with self.assertRaisesRegex(ValueError, 'stable'):
            r.update(dict(self.c, branch='staging'), switch='oxide')
        self.assertEqual(self.snapshot_of('second')['second'][0], before)
        self.assertEqual(r.installed_framework(), 'none')

    def test_unsafe_archives_are_refused(self):
        cases = [zipped(dict(OXIDE, **{bad: 'x'})) for bad in
                 ('../escape', '/etc/escape', 'server/second/cfg/users.cfg', 'RustDedicated', 'a/./b')]
        cases += [zipped(OXIDE, link='RustDedicated_Data/link'), zipped({'readme': 'no framework'}), b'not a zip']
        for number, data in enumerate(cases):
            target = self.base / f'target{number}'
            target.mkdir()
            (self.base / 'archive').write_bytes(data)
            with self.assertRaises(ValueError, msg=number):
                r.extract_framework(self.base / 'archive', target, 'oxide')
        for number, data in enumerate((tarred(CARBON, link='carbon/link'), tarred(dict(CARBON, **{'../up': 'x'})))):
            target = self.base / f'tar{number}'
            target.mkdir()
            (self.base / 'archive').write_bytes(data)
            with self.assertRaises(ValueError):
                r.extract_framework(self.base / 'archive', target, 'carbon')
        self.assertFalse((self.base / 'escape').exists() or (self.base / 'up').exists())

    def test_a_broken_download_is_reported_plainly(self):
        def broken(url):
            raise r.http.client.IncompleteRead(b'part')

        with patch.object(r, 'open_url', broken), self.assertRaisesRegex(ValueError, 'broke off'):
            r.framework_release('oxide')
        self.publish('carbon', tarred({'./carbon/managed/Carbon.Preloader.dll': 'x'}))
        with self.answer('CARBON second'), self.assertRaisesRegex(ValueError, 'loader'):
            r.update(self.c, switch='carbon')
        self.assertEqual(r.installed_framework(), 'none')

    def test_downloads_never_leave_https(self):
        for url in ('http://github.com/x', 'file:///etc/passwd'):
            with self.assertRaises(ValueError):
                self.real_open(url)
        with self.assertRaises(ValueError):
            r.HttpsOnly().redirect_request(None, None, 302, 'moved', {}, 'http://example.com/x')

    real_open = staticmethod(r.open_url)

    def test_carbon_loads_with_its_own_updater_switched_off(self):
        self.switch('carbon')
        config = r.GAME / 'carbon/config.json'
        self.assertEqual(json.loads(config.read_text())['SelfUpdating'], dict(Enabled=False, HookUpdates=False))
        environment = r.framework_environment()
        self.assertEqual(environment['LD_PRELOAD'], str(r.GAME / 'libdoorstop.so'))
        self.assertEqual(environment['DOORSTOP_ENABLED'], '1')
        # Whatever was changed since, it is switched off again before each start.
        config.write_text(json.dumps({'Language': 'en', 'SelfUpdating': {'Enabled': True, 'RedirectUri': 'x'}}))
        r.framework_environment()
        saved = json.loads(config.read_text())
        self.assertEqual((saved['Language'], saved['SelfUpdating']['Enabled']), ('en', False))
        config.write_text('{')
        with self.assertRaisesRegex(ValueError, 'self-update'):
            r.framework_environment()

    def test_the_game_is_started_with_the_framework_and_map(self):
        self.switch('carbon')
        r.SETTINGS.write_text(json.dumps(dict(self.c, mapurl='https://maps.example/My%20Isle.map')))
        seen = {}

        def supervise(args, lock, secret, world=None, saved_and_closed=None):
            seen.update(args=args, preload=os.environ.get('LD_PRELOAD'))
            return 0

        with patch.object(r, 'supervise', supervise), patch.object(r, 'record_launch'):
            r.serve(r.read_settings(r.SETTINGS), None)
        self.assertEqual(seen['preload'], str(r.GAME / 'libdoorstop.so'))
        self.assertEqual(seen['args'][-2:], ['+server.levelurl', 'https://maps.example/My%20Isle.map'])
        self.assertNotIn('+server.seed', seen['args'])
        self.assertNotIn('+server.level', seen['args'])

    def test_removal_and_switching_keep_the_plugins(self):
        self.switch('oxide')
        self.plugin('oxide')
        extension = r.GAME / 'RustDedicated_Data/Managed/Oxide.Ext.Mine.dll'
        extension.write_text('mine')
        self.switch('oxide')
        self.assertEqual(extension.read_text(), 'mine')
        self.switch('vanilla')
        self.assertEqual(r.installed_framework(), 'none')
        self.assertFalse((r.GAME / r.FRAMEWORKS['oxide']['marker']).exists())
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'data of Kit')
        self.switch('carbon')
        self.assertEqual((r.GAME / 'oxide/plugins/Kit.cs').read_text(), 'code of Kit')
        (r.GAME / 'carbon/configs').mkdir()
        (r.GAME / 'carbon/configs/Kit.json').write_text('newer')
        with self.answer('MIGRATE second'):
            r.plugins_command(('migrate',))
        self.assertEqual((r.GAME / 'carbon/plugins/Kit.cs').read_text(), 'code of Kit')
        self.assertEqual((r.GAME / 'carbon/data/Kit.json').read_text(), 'data of Kit')
        self.assertEqual((r.GAME / 'carbon/configs/Kit.json').read_text(), 'newer')
        self.assertTrue((r.GAME / 'oxide/plugins/Kit.cs').is_file())

    def test_an_update_keeps_the_framework_and_rollback_returns_the_earlier_plugins(self):
        self.switch('oxide')
        self.plugin('oxide')
        self.publish('oxide', zipped({r.FRAMEWORKS['oxide']['marker']: 'oxide build 2'}))
        with self.answer('UPDATE second'):
            r.update(self.c)
        self.assertEqual((r.GAME / r.FRAMEWORKS['oxide']['marker']).read_text(), 'oxide build 2')
        (r.GAME / 'oxide/data/Kit.json').write_text('later')
        with self.answer('ROLLBACK second'):
            r.update(self.c, rollback=True)
        self.assertEqual((r.GAME / r.FRAMEWORKS['oxide']['marker']).read_text(), 'oxide build 1')
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'data of Kit')

    def test_a_framework_added_by_hand_is_left_alone(self):
        marker = r.GAME / r.FRAMEWORKS['oxide']['marker']
        for earlier_release in (False, True):
            if earlier_release:
                (r.GAME / r.FRAMEWORK_RECORD).unlink()
                marker.unlink()
                (r.GAME / 'oxide').mkdir()
            else:
                marker.parent.mkdir(parents=True)
                marker.write_text('by hand')
            with self.answer('OXIDE second'), self.assertRaisesRegex(ValueError, 'by hand'):
                r.update(self.c, switch='oxide')
            self.assertEqual(r.framework_environment(), {})
            self.assertEqual(r.framework_label(), 'added by hand, not managed')

    def test_a_server_from_an_earlier_release_can_restore_plugins_and_still_be_managed(self):
        self.switch('oxide')
        self.plugin('oxide')
        name = r.backup('second')
        r.select('default')
        (self.usb / 'x').mkdir()
        r.select('second')
        with self.answer('EXPORT second'):
            r.export_snapshot('second', name, str(self.usb / 'x'))
        # The same world on a server installed by an earlier release, which kept no record.
        shutil.rmtree(r.GAME)
        shutil.rmtree(r.BACKUPS)
        (r.HOME / 'configured').unlink()
        r.download(self.c)
        self.assertEqual(json.loads((r.GAME / r.FRAMEWORK_RECORD).read_text()), dict(name='none'))
        (r.GAME / r.FRAMEWORK_RECORD).unlink()
        with self.answer('IMPORT second'):
            r.import_snapshot('second', str(self.usb / 'x' / name), (os.getuid(), os.getgid()))
        with self.answer('y', 'RESTORE second'):
            r.restore('second', name)
        shown = self.output.getvalue()
        self.assertIn('full access', shown[shown.rindex('This backup also holds') - 400:])
        self.assertIn('framework oxide', shown)
        self.assertEqual(r.installed_framework(), 'none')
        with self.answer('UPDATE second'):
            r.update(self.c)
        self.switch('oxide')
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'data of Kit')

    def test_extensions_survive_switching_backups_and_copies(self):
        self.switch('oxide')
        self.plugin('oxide')
        extension = f'{r.MANAGED}/Oxide.Ext.Mine.dll'
        (r.GAME / extension).write_text('mine')
        self.switch('carbon')
        self.assertFalse((r.GAME / extension).exists())
        self.assertEqual((r.GAME / 'kept-extensions/Oxide.Ext.Mine.dll').read_text(), 'mine')
        kept = r.backup('second')
        self.assertEqual((r.BACKUPS / kept / 'plugins.d/kept-extensions/Oxide.Ext.Mine.dll').read_text(), 'mine')
        self.switch('oxide')
        self.assertEqual((r.GAME / extension).read_text(), 'mine')
        self.assertFalse((r.GAME / 'kept-extensions').exists())
        r.time.sleep(1.01)
        live = r.backup('second')
        self.assertEqual((r.BACKUPS / live / 'plugins.d/kept-extensions/Oxide.Ext.Mine.dll').read_text(), 'mine')
        # Restoring on Oxide puts it back among Oxide's files, and takes away one added since.
        (r.GAME / extension).write_text('changed')
        (r.GAME / r.MANAGED / 'Oxide.Ext.Later.dll').write_text('later')
        with self.answer('y', 'RESTORE second'):
            r.restore('second', live)
        self.assertEqual((r.GAME / extension).read_text(), 'mine')
        self.assertFalse((r.GAME / r.MANAGED / 'Oxide.Ext.Later.dll').exists())
        self.assertFalse((r.GAME / 'kept-extensions').exists())
        r.select('second')
        with self.answer('n', '', 'y', 'CLONE third'):
            r.clone('third')
        self.assertEqual((r.layout('third')['GAME'] / extension).read_text(), 'mine')
        r.select('second')
        with self.answer('UNINSTALL second', ''):
            r.uninstall()
        [kept_folder] = r.KEPT.iterdir()
        self.assertEqual((kept_folder / 'addons/managed-extensions/Oxide.Ext.Mine.dll').read_text(), 'mine')

    def test_a_backup_from_the_other_framework_does_not_empty_this_one(self):
        self.switch('oxide')
        self.plugin('oxide')
        oxide = r.backup('second')
        self.assertEqual(r.verify_plugins(r.BACKUPS / oxide)['framework'], 'oxide')
        self.switch('carbon')
        self.plugin('carbon', 'Newer')
        (r.GAME / 'oxide/data/Kit.json').write_text('changed')
        with self.answer('y', 'RESTORE second'):
            r.restore('second', oxide)
        self.assertEqual((r.GAME / 'carbon/plugins/Newer.cs').read_text(), 'code of Newer')
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'data of Kit')
        self.assertIn('made with Oxide/uMod, but Carbon is installed', self.output.getvalue())
        self.assertEqual(r.installed_framework(), 'carbon')

    def test_migrating_again_leaves_a_disabled_plugin_off(self):
        self.switch('oxide')
        self.plugin('oxide')
        self.switch('carbon')
        with self.answer('MIGRATE second'):
            r.plugins_command(('migrate',))
        with self.answer('DISABLE Kit'):
            r.plugins_command(('disable', 'Kit'))
        with self.answer('MIGRATE second'):
            r.plugins_command(('migrate',))
        self.assertFalse((r.GAME / 'carbon/plugins/Kit.cs').exists())
        self.assertTrue((r.GAME / 'carbon/plugins-disabled/Kit.cs').is_file())

    def test_a_plugin_restore_that_fails_changes_nothing(self):
        self.switch('oxide')
        self.plugin('oxide')
        name = r.backup('second')
        (r.GAME / 'oxide/data/Kit.json').write_text('changed')
        (r.GAME / 'server/second/world.sav').write_text('newer world')
        rename, failed = Path.rename, []

        def failing(path, target):
            # The first new plugin folder to be moved into place.
            if 'plugins-new' in str(path) and not failed:
                failed.append(path)
                raise OSError('disk error')
            return rename(path, target)

        with patch.object(Path, 'rename', failing), self.answer('y', 'RESTORE second'), \
                self.assertRaisesRegex(OSError, 'disk error'):
            r.restore('second', name)
        self.assertEqual((r.GAME / 'server/second/world.sav').read_text(), 'newer world')
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'changed')
        self.assertEqual((r.GAME / 'oxide/plugins/Kit.cs').read_text(), 'code of Kit')
        # A link where the backup would write is refused before anything changes, and never followed.
        shutil.rmtree(r.GAME / 'oxide/data')
        (r.GAME / 'oxide/data').symlink_to(self.usb)
        r.time.sleep(1.01)
        with self.answer('y', 'RESTORE second'), self.assertRaisesRegex(ValueError, 'link'):
            r.restore('second', name)
        self.assertEqual((r.GAME / 'server/second/world.sav').read_text(), 'newer world')
        self.assertEqual(list(self.usb.iterdir()), [])

    def test_backups_carry_plugins_and_restore_them_only_when_asked(self):
        self.switch('oxide')
        self.plugin('oxide')
        name = r.backup('second')
        saved = r.BACKUPS / name / 'plugins.d/oxide'
        self.assertEqual((saved / 'data/Kit.json').read_text(), 'data of Kit')
        self.assertFalse((saved / 'logs').exists())
        r.verify('second', name)
        (r.GAME / 'oxide/data/Kit.json').write_text('changed')
        self.plugin('oxide', 'Added')
        with self.answer('', 'RESTORE second'):
            r.restore('second', name)
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'changed')
        r.time.sleep(1.01)
        with self.answer('y', 'RESTORE second'):
            r.restore('second', name)
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'data of Kit')
        self.assertFalse((r.GAME / 'oxide/plugins/Added.cs').exists())
        self.assertTrue(list(r.GAME.glob('.restore-*/plugins-previous/oxide/plugins/Added.cs')))
        self.assertTrue((r.GAME / 'oxide/logs/today.log').exists())
        (saved / 'data/Kit.json').write_text('tampered')
        with self.assertRaisesRegex(ValueError, 'verification'):
            r.verify('second', name)

    def test_export_and_import_carry_plugins(self):
        self.switch('oxide')
        self.plugin('oxide')
        name = r.backup('second')
        with self.answer('EXPORT second'):
            r.export_snapshot('second', name, str(self.usb))
        self.assertEqual((self.usb / name / 'plugins.d/oxide/plugins/Kit.cs').read_text(), 'code of Kit')
        shutil.rmtree(r.BACKUPS / name)
        with self.answer('IMPORT second'):
            r.import_snapshot('second', str(self.usb / name), (os.getuid(), os.getgid()))
        r.verify('second', name)

    def test_links_and_special_files_in_plugin_folders_are_left_out_of_backups(self):
        # A server from an earlier release with a framework added by hand, started with a backup first.
        (r.GAME / r.FRAMEWORK_RECORD).unlink()
        self.plugin('oxide')
        secret = r.layout('default')['GAME'] / 'server/rustserver/cfg/server.cfg'
        (r.GAME / 'oxide/data/link').symlink_to(secret)
        (r.GAME / 'oxide/data/folder').symlink_to(secret.parent)
        os.mkfifo(r.GAME / 'oxide/data/pipe')
        (r.GAME / 'HarmonyMods').symlink_to(secret.parent)
        (r.GAME / 'carbon').write_text('not a folder')
        locked = r.GAME / 'oxide/data/locked.json'
        locked.write_text('x')
        locked.chmod(0)
        (r.GAME / r.MANAGED).mkdir(parents=True)
        (r.GAME / r.MANAGED / 'Oxide.Ext.Link.dll').symlink_to(secret)
        name = r.backup('second', prune=True)
        saved = r.BACKUPS / name / 'plugins.d'
        self.assertEqual((saved / 'oxide/data/Kit.json').read_text(), 'data of Kit')
        self.assertEqual(sorted(os.listdir(saved / 'oxide/data')), ['Kit.json'])
        self.assertEqual(sorted(os.listdir(saved)), ['oxide'])
        self.assertIsNone(r.verify_plugins(r.BACKUPS / name)['framework'])
        r.verify('second', name)
        shown = self.output.getvalue()
        for left_out in ('data/link', 'data/folder', 'data/pipe', 'HarmonyMods', 'carbon', 'Oxide.Ext.Link.dll'):
            self.assertRegex(shown, f'WARNING: not copied.*{left_out}')

    def test_a_copy_can_take_the_framework_and_plugins(self):
        self.switch('oxide')
        self.plugin('oxide')
        r.select('second')
        with self.answer('n', '', 'y', 'CLONE third'):
            r.clone('third')
        new = r.layout('third')['GAME']
        self.assertEqual((new / 'oxide/data/Kit.json').read_text(), 'data of Kit')
        self.assertEqual((new / r.FRAMEWORKS['oxide']['marker']).read_text(), 'oxide build 1')
        self.assertFalse((new / 'server/third/world.sav').exists())
        self.assertEqual(list(new.glob('.clone-*')), [])
        r.select('third')
        self.assertEqual(r.installed_framework(), 'oxide')

    def test_a_copy_resumes_after_a_failed_framework_download(self):
        self.switch('oxide')
        self.plugin('oxide')
        archive = next(url for url in self.web if url.endswith('Oxide.Rust-linux.zip'))
        good, self.web[archive] = self.web[archive], b'damaged'
        r.select('second')
        with self.answer('n', '', 'y', 'CLONE third'), self.assertRaises(ValueError):
            r.clone('third')
        r.select('third')
        with self.assertRaisesRegex(ValueError, 'did not finish'):
            r.installed_framework()
        self.web[archive] = good
        r.select('default')
        with self.answer('CLONE third'):
            r.manage('clone', ('third',), False)
        self.assertEqual((r.layout('third')['GAME'] / 'oxide/plugins/Kit.cs').read_text(), 'code of Kit')

    def test_plugins_are_listed_and_turned_off_without_deleting(self):
        self.switch('oxide')
        self.plugin('oxide')
        r.plugins_command(())
        self.assertRegex(self.output.getvalue(), r'Kit +on +yes +yes')
        with self.answer('no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.plugins_command(('disable', 'Kit'))
        for bad in ('../Kit', 'a/b', 'Missing'):
            with self.answer(f'DISABLE {bad}'), self.assertRaises(ValueError):
                r.plugins_command(('disable', bad))
        self.active.add(r.UNIT)
        with self.assertRaisesRegex(ValueError, 'Stop the server'):
            r.plugins_command(('disable', 'Kit'))
        self.active.clear()
        with self.answer('DISABLE Kit'):
            r.plugins_command(('disable', 'Kit.cs'))
        self.assertTrue((r.GAME / 'oxide/plugins-disabled/Kit.cs').is_file())
        self.assertFalse((r.GAME / 'oxide/plugins/Kit.cs').exists())
        self.assertEqual((r.GAME / 'oxide/data/Kit.json').read_text(), 'data of Kit')
        # Snapshot names within one second are not ordered, so look for the one taken for this change.
        self.assertTrue(list(r.BACKUPS.glob('*/plugins.d/oxide/data/Kit.json')))
        with self.answer('ENABLE Kit'):
            r.plugins_command(('enable', 'Kit'))
        self.assertTrue((r.GAME / 'oxide/plugins/Kit.cs').is_file())

    def test_a_custom_map_is_checked_saved_and_wiped_by_its_own_name(self):
        url = 'https://maps.example/My%20Isle.map'
        self.web[url] = b'<!DOCTYPE html>' + b'x' * 2000
        with self.answer(''), self.assertRaises(ValueError):
            r.map_command((url,))
        with self.assertRaisesRegex(ValueError, 'web page'):
            r.map_digest(url)
        self.web[url] = b'M' * 2000
        for bad in ('http://maps.example/a.map', 'https://maps.example/a.zip', 'https://maps.example/a b.map'):
            with self.assertRaises(ValueError):
                r.map_command((bad,))
        with self.answer('0' * 64), self.assertRaisesRegex(ValueError, 'does not match'):
            r.map_command((url,))
        with self.answer('', 'no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.map_command((url,))
        self.assertNotIn('mapurl', r.read_settings(r.SETTINGS))
        with self.answer('', 'MAP second'):
            r.map_command((url,))
        c = r.read_settings(r.SETTINGS)
        self.assertEqual(c['mapurl'], url)
        self.assertEqual(len(list(r.BACKUPS.iterdir())), 1)
        live = r.GAME / 'server/second'
        for save in ('My Isle.3500.1337.291.sav', 'proceduralmap.3500.1337.291.sav'):
            (live / save).write_text('save')
        with self.answer('WIPE map second'):
            r.wipe(c, 'map')
        self.assertFalse((live / 'My Isle.3500.1337.291.sav').exists())
        self.assertTrue((live / 'proceduralmap.3500.1337.291.sav').exists())
        with self.answer('MAP second'):
            r.map_command(('procedural',))
        self.assertNotIn('mapurl', r.read_settings(r.SETTINGS))


class Settings(ServerTree):
    """The settings editor, history, presets, saved configurations, saved maps and rotation."""

    def setUp(self):
        super().setUp()
        r.select('second')

    def saved(self):
        return r.read_settings(r.SETTINGS)

    def set(self, key, value, phrase='APPLY second'):
        with self.answer(phrase):
            r.config_command(('set', key, value))

    def saves(self, *names):
        live = r.GAME / 'server/second'
        for name in names:
            (live / name).write_text('save')
        return live

    def test_history_keeps_its_order_after_the_clock_is_set_back(self):
        self.set('maxplayers', '20')
        place = r.SETTINGS.parent / 'history'
        only = next(place.glob('*.json'))
        only.rename(place / '20990101-000000-999999999.json')
        self.set('maxplayers', '30')
        self.set('maxplayers', '40')
        self.assertEqual([name for name, _ in r.history()], ['20990101-000001-000000001',
                         '20990101-000001-000000000', '20990101-000000-999999999'])
        self.assertEqual([entry['after']['maxplayers'] for _, entry in r.history()], ['40', '30', '20'])

    def test_a_custom_map_that_changed_is_refused_when_switching_to_it(self):
        url = 'https://maps.example.test/castle.map'
        body = [b'first ' * 400]

        def served(address, limit, consume):
            consume(body[0])
            return len(body[0])

        def run(*words, replies=()):
            with self.answer(*replies):
                r.map_command(words)

        with patch.object(r, 'as_account', lambda work: work()), patch.object(r, 'read_url', served), \
                patch.object(r, 'MAP_COPY_SPACE', 0):
            run('save', 'castle', url)
            run('save', 'plain', '5', '3000')
            digest = hashlib.sha256(body[0]).hexdigest()
            self.assertEqual(r.fingerprints(), {url: digest})
            self.assertEqual((r.HOME / 'map-cache' / (digest + '.map')).read_bytes(), body[0])
            body[0] = b'second ' * 400
            before = r.SETTINGS.read_bytes()
            with self.assertRaisesRegex(ValueError, 'changed since'):
                run('use', 'castle')
            self.assertEqual(r.SETTINGS.read_bytes(), before)
            body[0] = b'first ' * 400
            run('use', 'castle', replies=('NEW WORLD second',))
            run('use', 'plain', replies=('NEW WORLD second',))
            body[0] = b'second ' * 400
            with self.assertRaisesRegex(ValueError, 'changed since'):
                r.restore_configuration(r.history()[0][0])
            for number in range(4):
                body[0] = str(number).encode() * 2000
                r.map_digest(url)
            self.assertEqual(len(list((r.HOME / 'map-cache').glob('*'))), 3)
            # A link that now serves a web page is refused; one that cannot be reached is only reported.
            body[0] = b'<html>' * 400
            with self.assertRaisesRegex(ValueError, 'web page'):
                run('use', 'castle')

            def unreachable(address, limit, consume):
                raise OSError('no route')

            run('use', 'plain', replies=('NEW WORLD second',)) if r.read_settings(r.SETTINGS).get('mapurl') else None
            with patch.object(r, 'read_url', unreachable):
                run('use', 'castle', replies=('NEW WORLD second',))
            self.assertIn('could not be checked', self.output.getvalue())
            run('use', 'plain', replies=('NEW WORLD second',))
            # A newer file accepted through the link also satisfies the saved name.
            r.remember_map(url, hashlib.sha256(b'third ' * 400).hexdigest())
            body[0] = b'third ' * 400
            run('use', 'castle', replies=('NEW WORLD second',))
            (r.HOME / 'map-cache' / 'left.part').write_bytes(b'x')
            run('cache')
            self.assertIn('.map', self.output.getvalue())
            run('cache', 'clear', replies=('CLEAR MAPS',))
            self.assertEqual(list((r.HOME / 'map-cache').glob('*')), [])

    def test_a_change_is_previewed_confirmed_recorded_and_can_be_undone(self):
        before = r.SETTINGS.read_bytes()
        with self.answer('no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.config_command(('set', 'maxplayers', '20'))
        self.assertEqual(r.SETTINGS.read_bytes(), before)
        self.assertIn('Player limit: 50 -> 20', self.output.getvalue())
        self.assertEqual(r.history(), [])
        self.set('maxplayers', '20')
        self.set('hostname', 'Friday Night')
        self.assertEqual((self.saved()['maxplayers'], self.saved()['hostname']), ('20', 'Friday Night'))
        self.assertEqual(r.SETTINGS.stat().st_mode & 0o777, 0o644)
        self.assertFalse(r.BACKUPS.exists())  # Nothing that removes data, so no backup is forced.
        entries = r.history()
        self.assertEqual([entry['after']['maxplayers'] for _, entry in entries], ['20', '20'])
        with self.answer('APPLY second'):
            r.config_command(('restore', entries[-1][0]))
        self.assertEqual(self.saved(), json.loads(before))
        self.assertEqual(len(r.history()), 3)
        with self.assertRaisesRegex(ValueError, 'No recorded change'):
            r.config_command(('restore', '../settings'))

    def test_invalid_values_and_a_running_server_change_nothing(self):
        before = r.SETTINGS.read_bytes()
        for key, value in (('maxplayers', '0'), ('hostname', 'a|b'), ('gamemode', 'creative'), ('pve', 'yes'),
                           ('website', 'http://example.com'), ('headerimage', 'https://example.com/a.gif'),
                           ('identity', 'other'), ('port', '28015'), ('queryport', '28025')):
            with self.answer('APPLY second'), self.assertRaises(ValueError, msg=(key, value)):
                r.config_command(('set', key, value))
        self.active.add('rust-dedicated@second.service')
        with self.assertRaisesRegex(ValueError, 'Stop the server'):
            r.config_command(('set', 'maxplayers', '20'))
        self.assertEqual(r.SETTINGS.read_bytes(), before)

    def test_game_settings_reach_the_game_only_once_chosen(self):
        def launched():
            with patch.object(r, 'supervise', return_value=0) as launch, (r.HOME / 'lock-test').open('w') as lock:
                r.serve(self.saved(), lock)
            return launch.call_args.args[0]

        self.assertFalse({'+server.pve', '+server.gamemode', '+server.url', '+server.headerimage'} & set(launched()))
        self.set('pve', 'true')
        self.set('website', 'https://example.com/clan')
        args = launched()
        self.assertEqual(args[args.index('+server.pve') + 1], 'true')
        self.assertEqual(args[args.index('+server.url') + 1], 'https://example.com/clan')
        with self.answer('APPLY second'):
            r.config_command(('reset', 'pve'))
        self.assertNotIn('pve', self.saved())

    def test_the_editor_collects_changes_and_shows_them_before_saving(self):
        numbers = {entry[1]: str(n) for n, entry in enumerate(r.EDITABLE, 1)}
        with self.answer(numbers['maxplayers'], 'lots', numbers['maxplayers'], '30', numbers['gamemode'],
                         'softcore', numbers['description'], '', '', 'APPLY second'):
            r.config_command(())
        self.assertEqual((self.saved()['maxplayers'], self.saved()['gamemode']), ('30', 'softcore'))
        self.assertIn('Not a valid value', self.output.getvalue())
        self.assertEqual(len(r.history()), 1)
        with self.answer(''):
            r.config_command(())
        with self.answer(numbers['maxplayers'], '40', EOFError(), 'no'), self.assertRaisesRegex(ValueError, 'Cancel'):
            r.config_command(())
        self.assertEqual(self.saved()['maxplayers'], '30')

    def test_a_new_size_needs_its_own_phrase_and_a_backup_first(self):
        with self.answer('APPLY second'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.presets_command(('small',))
        self.assertFalse(r.BACKUPS.exists())
        with self.answer('1', 'NEW WORLD second'):
            r.presets_command(())
        self.assertEqual((self.saved()['maxplayers'], self.saved()['worldsize']), ('10', '2500'))
        r.verify('second', self.only(r.BACKUPS).name)
        self.assertEqual((r.GAME / 'server/second/world.sav').read_text(), 'world of second')
        with self.answer('APPLY second'):
            r.presets_command(('peaceful',))
        with self.answer('APPLY second'):
            r.presets_command(('normal-rules',))
        self.assertNotIn('pve', self.saved())
        for name in r.PRESETS:
            changed = self.saved()
            for key, value in r.PRESETS[name][1].items():
                changed = r.with_value(changed, key, value)
            r.check_settings(changed)
        with self.assertRaisesRegex(ValueError, 'Presets:'):
            r.presets_command(('huge',))

    def test_saved_configurations_move_between_servers_without_ports_or_identity(self):
        self.set('maxplayers', '12')
        self.set('pve', 'true')
        r.config_command(('save', 'weekend'))
        with self.answer('no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.config_command(('save', 'weekend'))
        r.select('default')
        with self.answer('APPLY rustserver'):
            r.config_command(('load', 'weekend'))
        first = r.read_settings(r.SETTINGS)
        self.assertEqual((first['maxplayers'], first['pve'], first['identity'], first['port']),
                         ('12', 'true', 'rustserver', '28015'))
        for bad in ('../x', 'Weekend', 'missing'):
            with self.assertRaises(ValueError):
                r.config_command(('load', bad))
        path = r.CONFIG / 'saved-configurations/weekend.json'
        data = json.loads(path.read_text())
        data['settings']['identity'] = 'second'
        path.write_text(json.dumps(data))
        with self.assertRaisesRegex(ValueError, 'damaged'):
            r.config_command(('load', 'weekend'))
        path.write_text(json.dumps(dict(data, settings={})))
        with self.answer('DELETE weekend'):
            r.config_command(('delete', 'weekend'))
        self.assertFalse(path.exists())

    def test_damaged_settings_are_repaired_from_history_or_a_backup(self):
        with self.assertRaisesRegex(ValueError, 'readable'):
            r.repair_settings()
        r.backup('second')
        r.SETTINGS.write_text('{ broken')
        with self.assertRaisesRegex(ValueError, 'config repair'):
            r.load_settings()
        with self.answer('', 'no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.repair_settings()
        with self.answer('', 'REPAIR second'):
            r.repair_settings()
        self.assertEqual(self.saved(), dict(self.configs['second'], owner=''))
        self.assertEqual(self.only(r.SETTINGS.parent, 'settings-damaged-*').read_text(), '{ broken')
        self.set('maxplayers', '20')
        r.SETTINGS.unlink()
        with self.answer('REPAIR second'):
            r.repair_settings()
        self.assertEqual(self.saved()['maxplayers'], '20')

    def test_a_backup_copy_cannot_choose_the_owner_or_the_build(self):
        name = r.backup('second')
        forged = dict(self.configs['second'], owner='76561198000000009', branch='staging', ip='0.0.0.0', extra='x')
        (r.BACKUPS / name / 'settings.json').write_text(json.dumps(forged))
        r.SETTINGS.write_text('{ broken')
        with self.answer('nightly'), self.assertRaisesRegex(ValueError, 'stable or staging'):
            r.repair_settings()
        with self.answer('', 'REPAIR second'):
            r.repair_settings()
        self.assertEqual(self.saved(), dict(self.configs['second'], owner='', ip='0.0.0.0'))
        shown = self.output.getvalue()
        for words in ('Check every line', 'Who can join: 0.0.0.0', 'Map seed: 1337', 'Save folder name: second',
                      'Owner Steam64 ID (optional): none', 'Build (staging is experimental): stable'):
            self.assertIn(words, shown)
        self.assertNotIn('76561198000000009', shown)

    def test_repair_restores_a_missing_settings_file_of_an_added_server(self):
        def reaches_repair(name):
            # main() sends the command on although there is no settings file; the repair itself is called below.
            with patch.object(os, 'getuid', return_value=0), patch.object(r, 'repair_settings') as repair:
                r.main('--instance', name, 'config', 'repair')
            repair.assert_called_once_with()

        self.set('maxplayers', '20')
        r.SETTINGS.unlink()
        for action in ('status', 'config'):
            with self.assertRaisesRegex(ValueError, 'config repair'):
                r.main('--instance', 'second', action)
        reaches_repair('second')
        with self.answer('REPAIR second'):
            r.repair_settings()
        self.assertEqual(self.saved()['maxplayers'], '20')
        r.backup('second')
        shutil.rmtree(r.SETTINGS.parent)  # History gone too, leaving the backup.
        reaches_repair('second')
        with self.answer('', 'REPAIR second'):
            r.repair_settings()
        self.assertEqual(self.saved()['identity'], 'second')
        with self.assertRaisesRegex(ValueError, 'No instance named'):
            reaches_repair('third')

    def schedule(self):
        r.save_plan(dict(first='2026-01-31', days=7, last='', enabled=True, time='03:15', scope='map',
                         restart=False, zone='UTC', server=r.plan_world(self.saved())))

    def planned(self):
        return json.loads((r.SETTINGS.parent / 'wipe.json').read_text())['server']

    def test_the_schedule_survives_seed_and_size_changes_on_a_custom_map(self):
        r.SETTINGS.write_text(json.dumps(dict(self.saved(), mapurl='https://maps.example/Isle.map')))
        self.schedule()
        for change in (lambda: self.set('worldsize', '3000'), lambda: self.set('seed', '9')):
            change()
            self.assertEqual(self.planned(), r.plan_world(self.saved()))
        with self.answer('APPLY second'):
            r.presets_command(('large',))
        r.config_command(('save', 'big'))
        with self.answer('APPLY second'):
            r.config_command(('restore', r.history()[0][0]))
        with self.answer('APPLY second'):
            r.config_command(('load', 'big'))
        self.assertEqual(self.planned(), r.plan_world(self.saved()))
        self.assertNotIn('approved for the old map', self.output.getvalue())

    def test_a_new_world_still_needs_the_schedule_approved_again(self):
        self.schedule()
        approved = self.planned()
        self.set('seed', '9', 'NEW WORLD second')
        self.assertEqual(self.planned(), approved)
        self.assertIn('approved for the old map', self.output.getvalue())

    def test_a_custom_map_cannot_take_the_procedural_save_name(self):
        for name in ('proceduralmap', 'ProceduralMap', 'proceduralmap.3500', 'proceduralm%61p'):
            url = f'https://maps.example/{name}.map'
            for args in ((url,), ('save', 'bad', url)):
                with self.assertRaisesRegex(ValueError, 'proceduralmap', msg=args):
                    r.map_command(args)
            with self.assertRaisesRegex(ValueError, 'proceduralmap'):
                r.check_settings(dict(self.saved(), mapurl=url))
        r.check_settings(dict(self.saved(), mapurl='https://maps.example/proceduralmap-isle.map'))
        # One set by an earlier release stays readable and can be left, but is never wiped by that name.
        r.SETTINGS.write_text(json.dumps(dict(self.saved(), mapurl='https://maps.example/proceduralmap.map')))
        live = self.saves('proceduralmap.3500.1337.291.sav')
        with self.assertRaisesRegex(ValueError, 'proceduralmap'):
            r.wipe(self.saved(), 'map', approved=True)
        self.assertTrue((live / 'proceduralmap.3500.1337.291.sav').exists())
        with self.assertRaisesRegex(ValueError, 'proceduralmap'):
            r.map_command(('save', 'bad'))
        with self.answer('MAP second'):
            r.map_command(('procedural',))
        self.assertNotIn('mapurl', self.saved())

    def test_an_impossible_save_time_does_not_break_the_map_list(self):
        with patch.object(r, 'world_inventory', return_value={'custom map Isle': (1e20, 4)}):
            r.map_command(('list',))
        self.assertIn('custom map Isle: last saved at an unknown time', self.output.getvalue())

    def test_saved_maps_are_listed_used_and_forgotten(self):
        r.map_command(('save', 'home'))
        r.map_command(('save', 'island', '42', '3000'))
        for bad in (('save', 'x', '0', '3000'), ('save', 'x', 'http://example.com/a.map'), ('save', 'Bad Name')):
            with self.assertRaises(ValueError):
                r.map_command(bad)
        self.saves('proceduralmap.3500.1337.291.sav', 'proceduralmap.3500.1337.291.sav.1', 'My Isle.3500.1.291.sav')
        with self.answer('NEW WORLD second'):
            r.map_command(('use', 'island'))
        self.assertEqual((self.saved()['seed'], self.saved()['worldsize']), ('42', '3000'))
        r.map_command(('list',))
        shown = self.output.getvalue()
        for words in ('island: procedural, seed 42, size 3000  (current)', 'procedural, seed 1337, size 3500: last saved',
                      'custom map My Isle: last saved'):
            self.assertIn(words, shown)
        with self.answer('NEW WORLD second'):
            r.map_command(('random', '2000'))
        self.assertEqual(self.saved()['worldsize'], '2000')
        with self.answer('no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
            r.map_command(('forget', 'island'))
        with self.answer('FORGET island'):
            r.map_command(('forget', 'island'))
        self.assertEqual(list(r.read_maps()['maps']), ['home'])
        (r.SETTINGS.parent / 'maps.json').write_text('{"format": 1, "maps": {"a": {"seed": "x"}}, "rotation": []}')
        with self.assertRaisesRegex(ValueError, 'damaged'):
            r.map_command(('list',))

    def rotation(self):
        r.map_command(('save', 'one', '1337', '3500'))
        r.map_command(('save', 'two', '42', '3000'))
        with self.answer('ROTATE second'):
            r.map_command(('rotation', 'one', 'two'))

    def test_a_map_wipe_moves_to_the_next_map_and_keeps_the_schedule_valid(self):
        self.rotation()
        self.assertIn('also deletes the saves of the map being switched to', self.output.getvalue())
        for bad in (('rotation', 'one', 'three'), ('rotation', 'one', 'one')):
            with self.assertRaises(ValueError):
                r.map_command(bad)
        self.assertIsNone(r.rotation_step(self.saved(), 'blueprints'))
        r.save_plan(dict(first='2026-01-31', days=7, last='', enabled=True, time='03:15', scope='map',
                         restart=False, zone='UTC', server=r.plan_world(self.saved())))
        live = self.saves('proceduralmap.3500.1337.291.sav', 'proceduralmap.3000.42.291.sav',
                          'proceduralmap.4000.7.291.sav')
        step = r.rotation_step(self.saved(), 'map')
        self.assertEqual(step[0], 'two')
        with self.answer('no'), self.assertRaises(ValueError):
            r.wipe(self.saved(), 'map', incoming=step[1])
        with self.answer('WIPE map second'):
            r.wipe(self.saved(), 'map', incoming=step[1])
        r.commit_rotation(self.saved(), step)
        self.assertEqual([p.name for p in live.glob('*.sav') if p.name.startswith('procedural')],
                         ['proceduralmap.4000.7.291.sav'])
        self.assertEqual(self.saved()['seed'], '42')
        plan = json.loads((r.SETTINGS.parent / 'wipe.json').read_text())
        self.assertEqual(plan['server'], r.plan_world(self.saved()))
        self.assertEqual(r.rotation_step(self.saved(), 'both')[0], 'one')  # Round again.
        with self.answer('ROTATE second'):
            r.map_command(('rotation', 'off'))
        self.assertIsNone(r.rotation_step(self.saved(), 'map'))

    def test_a_scheduled_wipe_rotates_only_after_it_succeeds(self):
        self.rotation()
        r.save_plan(dict(first='2026-01-31', days=1, last='', enabled=True, time='03:15', scope='map',
                         restart=False, zone='UTC', server=r.plan_world(self.saved())))
        live = self.saves('proceduralmap.3500.1337.291.sav')
        now = patch.object(r, 'clock', return_value=r.datetime(2026, 11, 1, 3, 15))
        quiet = patch.object(r, 'run', return_value=SimpleNamespace(stdout='inactive\n'))
        with now, quiet, patch.object(r, 'offline', side_effect=ValueError('wipe failed')), \
                self.assertRaisesRegex(ValueError, 'Check snapshots'):
            r.run_due(self.saved())
        self.assertEqual(self.saved()['seed'], '1337')
        plan = json.loads((r.SETTINGS.parent / 'wipe.json').read_text())
        r.save_plan(dict(plan, last=''))
        with now, quiet, patch.object(r, 'drop_privileges'):
            r.run_due(self.saved())
        self.assertFalse((live / 'proceduralmap.3500.1337.291.sav').exists())
        self.assertEqual(self.saved()['seed'], '42')

    def test_a_wipe_by_hand_also_rotates_and_a_cancelled_one_does_not(self):
        self.rotation()
        live = self.saves('proceduralmap.3500.1337.291.sav')
        step = r.rotation_step(self.saved(), 'map')
        with self.answer('no'), self.assertRaisesRegex(ValueError, 'did not succeed'):
            r.wipe_and_rotate(self.saved(), 'map', step)
        self.assertEqual(self.saved()['seed'], '1337')
        with self.answer('WIPE map second'):
            r.wipe_and_rotate(self.saved(), 'map', step)
        self.assertFalse((live / 'proceduralmap.3500.1337.291.sav').exists())
        self.assertEqual(self.saved()['seed'], '42')
        with patch.object(os, 'getuid', return_value=0), patch.object(r, 'wipe_and_rotate') as wipe, \
                patch.object(r, 'run', return_value=SimpleNamespace(stdout='inactive\n')):
            r.main('--instance', 'second', 'wipe', 'map')
        self.assertEqual(wipe.call_args.args[1:], ('map', ('one', r.with_map(self.saved(), dict(
            seed='1337', worldsize='3500')))))

    def test_the_commands_need_root(self):
        for action in ('config', 'presets', 'map'):
            with patch.object(os, 'getuid', return_value=1000), self.assertRaisesRegex(ValueError, 'sudo'):
                r.main('--instance', 'second', action)
        with patch.object(os, 'getuid', return_value=1000), self.assertRaisesRegex(ValueError, 'sudo'):
            r.main('--instance', 'second', 'config', 'repair')

# A stand-in game, speaking on its terminal the way the real one was seen to.
GAME = r"""
import ctypes, json, os, signal, sys, time
mode, world = sys.argv[1], sys.argv[2]
def save():
    with open(os.path.join(world, 'proceduralmap.3500.1337.291.sav'), 'a') as out:
        out.write('world')
def say(text):
    sys.stdout.write('\x1b[2K\x1b[38;5;3m' + text + '\x1b[0m\r\n')
    sys.stdout.flush()
def on_interrupt(*_):
    say('Interrupted')
    if mode == 'save-on-interrupt':
        save()
        say('Saving complete')
    os.kill(os.getpid(), signal.SIGKILL)
if mode != 'default-interrupt':
    signal.signal(signal.SIGINT, on_interrupt)
say('tty %s' % os.isatty(0))
say('password is ' + 'ab' * 32)
say('Server startup complete')
while True:
    try:
        line = input().strip()
    except EOFError:
        time.sleep(0.1)
        continue
    say('got ' + line)
    if line == 'serverinfo':
        say(json.dumps({'Players': 3, 'MaxPlayers': 50, 'Framerate': 173.0, 'Hostname': 'x'}, indent=2)
            .replace('\n', '\r\n'))
    elif line == 'playerlist':
        say(json.dumps([{'SteamID': '76561198000000009', 'DisplayName': 'Bad\x1b]0;x\x07\nName', 'Ping': 40,
                         'ConnectedSeconds': 125, 'Address': '203.0.113.5:1'}]))
    elif line == 'server.save' and mode != 'never-saves':
        if mode != 'only-says-saved':  # As a chat message could.
            save()
        say('Saving complete')
    elif line == 'quit' and mode != 'ignores-quit':
        os.kill(os.getpid(), signal.SIGKILL)
    elif line == 'crash':
        # Not dumpable, so the deliberate crash writes no core and raises no crash report on a desktop.
        ctypes.CDLL(None).prctl(4, 0)
        os.kill(os.getpid(), signal.SIGSEGV)
"""

SUPERVISE = """
import os, sys
sys.path.insert(0, sys.argv[1])
import rustctl as r
from pathlib import Path
import re
r.SOCKET, r.CONSOLE_USERS, r.SAVE_WAIT, r.QUIT_WAIT = Path(sys.argv[2]), (int(sys.argv[3]),), 2, 1
sys.exit(r.supervise([sys.executable, '-B', '-c', sys.argv[5], sys.argv[4], sys.argv[6]], None, 'ab' * 32,
                     Path(sys.argv[6]), lambda: (Path(sys.argv[6]) / 'ended-cleanly').touch()))
"""


class Console(unittest.TestCase):
    """The real supervisor on a real terminal and socket, with a stand-in game."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = base = Path(tmp.name).resolve()
        self.socket = base / 'console.sock'
        self.c = {key: field[1] for key, field in r.FIELDS.items()}
        account = SimpleNamespace(pw_uid=os.getuid(), pw_gid=os.getgid())
        for patcher in (patch.object(r, 'SOCKET', self.socket), patch.object(r, 'SAVE_WAIT', 2),
                        patch.object(r.pwd, 'getpwnam', return_value=account)):
            patcher.start()
            self.addCleanup(patcher.stop)

    def start(self, mode='normal', users=None):
        log = open(self.base / f'journal-{mode}', 'w+')
        self.addCleanup(log.close)
        process = subprocess.Popen(
            [sys.executable, '-B', '-c', SUPERVISE, str(ROOT / 'ubuntu'), str(self.socket),
             str(os.getuid() if users is None else users), mode, GAME, str(self.base)], stdout=log, stderr=subprocess.STDOUT)
        self.addCleanup(lambda: process.poll() is None and (process.kill(), process.wait()))
        self.log = log
        self.wait(lambda: self.socket.exists() and 'Server startup complete' in self.journal())
        return process

    def journal(self):
        self.log.seek(0)
        return self.log.read()

    def wait(self, ready):
        for _ in range(200):
            if ready():
                return
            r.time.sleep(0.05)
        self.fail('Timed out: ' + self.journal())

    def test_output_reaches_the_journal_without_control_codes_or_the_password(self):
        process = self.start()
        journal = self.journal()
        self.assertIn('tty True', journal)
        self.assertNotIn('\x1b', journal)
        self.assertNotIn('ab' * 32, journal)
        self.assertIn('password is ***', journal)
        self.assertEqual(self.socket.stat().st_mode & 0o777, 0o600)
        process.send_signal(r.signal.SIGINT)
        process.wait(10)

    def test_commands_replies_and_players(self):
        process = self.start()
        self.assertIn('got server.fps', r.console_send('server.fps'))
        self.assertEqual(r.console_json('serverinfo')['Players'], 3)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            r.moderate('players', ())
        self.assertIn('76561198000000009', out.getvalue())
        self.assertIn('BadName', out.getvalue())
        self.assertNotIn('\x1b', out.getvalue())
        self.assertNotIn('203.0.113.5', out.getvalue())
        process.send_signal(r.signal.SIGINT)
        process.wait(10)
        journal = self.journal()
        self.assertIn('got serverinfo', journal)
        for hidden in ('Framerate', 'DisplayName', '203.0.113.5'):
            self.assertNotIn(hidden, journal)

    def test_stop_saves_then_quits_and_that_is_a_clean_end(self):
        process = self.start()
        self.assertTrue(r.console_stop())
        self.assertEqual(process.wait(10), 0)
        journal = self.journal()
        self.assertLess(journal.index('got server.save'), journal.index('got quit'))
        self.assertFalse(self.socket.exists())

    def test_an_unconfirmed_save_leaves_the_server_running(self):
        process = self.start('never-saves')
        with self.assertRaisesRegex(ValueError, 'Server left running'):
            r.console_stop()
        r.time.sleep(0.3)
        self.assertIsNone(process.poll())
        self.assertNotIn('got quit', self.journal())

    def test_the_words_without_a_rewritten_world_file_are_not_a_save(self):
        (self.base / 'proceduralmap.3500.1337.291.sav').write_text('an older save')
        process = self.start('only-says-saved')
        with self.assertRaisesRegex(ValueError, 'Server left running'):
            r.console_stop()
        r.time.sleep(0.3)
        self.assertIsNone(process.poll())
        self.assertIn('Saving complete', self.journal())
        self.assertNotIn('got quit', self.journal())

    def test_giving_up_on_a_stop_means_no_quit_later(self):
        process = self.start('never-saves')
        with socket.socket(socket.AF_UNIX) as sock:
            sock.connect(str(self.socket))
            sock.sendall(b'{"stop": true}\n')
            self.wait(lambda: 'got server.save' in self.journal())
        self.assertIn('got status', r.console_send('status'))
        self.assertNotIn('got quit', self.journal())
        self.assertIsNone(process.poll())

    def test_a_command_abandoned_while_queued_never_runs(self):
        process = self.start('never-saves')
        with socket.socket(socket.AF_UNIX) as busy:
            busy.connect(str(self.socket))
            busy.sendall(b'{"stop": true}\n')
            self.wait(lambda: 'got server.save' in self.journal())
            with socket.socket(socket.AF_UNIX) as queued:
                queued.connect(str(self.socket))
                queued.sendall(b'{"command": "kick 76561198000000009"}\n')
            self.assertIn(b'did not confirm', busy.recv(4096))
        self.assertIn('got status', r.console_send('status'))
        self.assertNotIn('got kick', self.journal())
        self.assertIsNone(process.poll())

    def test_a_kill_or_crash_without_a_confirmed_stop_is_a_failure(self):
        process = self.start()
        # The game may be gone before the reply is written.
        with contextlib.suppress(ValueError):
            r.console_send('crash')
        self.assertEqual(process.wait(10), 128 + r.signal.SIGSEGV)
        process = self.start('never-saves')
        process.send_signal(r.signal.SIGINT)
        self.assertEqual(process.wait(10), 128 + r.signal.SIGKILL)
        self.assertIn('Interrupted', self.journal())

    def test_a_shutdown_saves_then_quits_and_counts_as_a_clean_run(self):
        process = self.start()
        process.send_signal(r.signal.SIGINT)  # What systemd sends the manager at shutdown.
        self.assertEqual(process.wait(10), 0)
        journal = self.journal()
        self.assertLess(journal.index('got server.save'), journal.index('got quit'))
        self.assertNotIn('Interrupted', journal)
        self.assertTrue((self.base / 'ended-cleanly').exists())

    def test_a_shutdown_without_a_confirmed_save_still_stops_but_is_not_clean(self):
        process = self.start('never-saves')
        process.send_signal(r.signal.SIGTERM)
        self.assertNotEqual(process.wait(15), 0)
        journal = self.journal()
        self.assertIn('Interrupted', journal)
        self.assertNotIn('got quit', journal)
        self.assertFalse((self.base / 'ended-cleanly').exists())

    def test_a_game_that_hangs_after_quit_is_still_ended_at_shutdown(self):
        process = self.start('ignores-quit')
        process.send_signal(r.signal.SIGINT)
        process.wait(10)
        journal = self.journal()
        self.assertIn('got quit', journal)
        self.assertIn('did not end after quit', journal)
        self.assertIn('Interrupted', journal)

    def test_the_units_signal_only_the_manager_so_it_can_save(self):
        for unit in ('rust-dedicated.service', 'rust-dedicated@.service'):
            self.assertIn('\nKillMode=mixed\n', (ROOT / 'ubuntu' / unit).read_text(), unit)

    def test_a_stop_signal_reaches_the_game(self):
        process = self.start('save-on-interrupt')
        process.send_signal(r.signal.SIGINT)
        self.assertEqual(process.wait(10), 0)
        process = self.start('default-interrupt')
        process.send_signal(r.signal.SIGTERM)
        self.assertEqual(process.wait(10), 0)

    def test_the_game_does_not_outlive_a_lost_supervisor_unnoticed(self):
        process = self.start('save-on-interrupt')
        children = Path(f'/proc/{process.pid}/task/{process.pid}/children').read_text().split()
        self.assertEqual(len(children), 1)
        self.assertTrue(r.owns(str(process.pid), f'users:(("Rust",pid={children[0]},fd=1))'))
        process.kill()
        process.wait(10)

        def gone():
            try:
                return Path(f'/proc/{children[0]}/stat').read_text().split(') ')[1][0] == 'Z'
            except FileNotFoundError:
                return True

        self.wait(gone)

    def test_only_allowed_users_and_single_safe_lines_get_through(self):
        process = self.start(users=os.getuid() + 1)
        with self.assertRaisesRegex(ValueError, 'Only root'):
            r.console_send('status')
        self.assertNotIn('got status', self.journal())
        process.send_signal(r.signal.SIGINT)
        process.wait(10)
        process = self.start('other')
        for request in ({'command': 'say a\rquit'}, {'command': 'quit'}, {'command': 'say a\x03'}, {}, {'command': 5}):
            self.assertIs(r.console_request(request, 5)['ok'], False, request)
        with socket.socket(socket.AF_UNIX) as sock:
            sock.settimeout(5)
            sock.connect(str(self.socket))
            sock.sendall(b'not json\n')
            self.assertIn(b'false', sock.recv(4096))
        self.assertNotIn('got quit', self.journal())
        self.assertIsNone(process.poll())

    def test_commands_that_could_smuggle_or_end_the_game_are_refused(self):
        for bad in ('', ' ', 'a\nb', 'a\rb', 'a\x1bb', 'a\x00', 'a b', 'status;quit', 'quit', 'QUIT',
                    'global.quit', '"quit"', 'restart 30', 'exit', 'shutdown', 'server.stop', 'server.restart',
                    'global.server.restart 60', '"Server.Restart"', 'rcon.password x', 'x' * 401):
            with self.assertRaises(ValueError, msg=repr(bad)):
                r.check_command(bad)
        for bad in ('', 'a"b', 'a\\b', 'a;b', 'a\nb', 'x' * 201):
            with self.assertRaises(ValueError, msg=repr(bad)):
                r.quoted_text(bad, 'Message')

    def test_windows_refuses_the_same_ending_commands(self):
        source = (ROOT / 'windows/Console.ps1').read_text(encoding='utf-8-sig')
        listed = re.search(r'\$EndingCommands = @\(([^)]*)\)', source).group(1)
        self.assertEqual(sorted(r.ENDING_COMMANDS), sorted(re.findall(r"'([^']+)'", listed)))

    def test_moderation_needs_a_steam_id_and_a_typed_confirmation(self):
        sent = []
        with patch.object(r, 'console_send', lambda line: sent.append(r.check_command(line)) or ''), \
                patch.object(r, 'read_settings', return_value=self.c), patch.object(r, 'as_account', return_value=False), \
                patch.object(r, 'unit_state', return_value='active'), contextlib.redirect_stdout(io.StringIO()):
            for action, args in (('kick', ('Bob',)), ('ban', ('76561198000000009', 'x"; quit')),
                                 ('unban', ('1',)), ('kick', ()), ('say', ('a\nquit',))):
                with self.assertRaises(ValueError, msg=(action, args)):
                    r.moderate(action, args)
            for action, args in (('kick', ('76561198000000009',)), ('ban', ('76561198000000009',)),
                                 ('unban', ('76561198000000009',)), ('say', ('hi',))):
                with patch('builtins.input', return_value='no'), self.assertRaises(ValueError):
                    r.moderate(action, args)
            self.assertEqual(sent, [])
            said = io.StringIO()
            for action, phrase, args in (('ban', 'BAN 76561198000000009', ('76561198000000009', 'raiding', 'base')),
                                         ('say', 'y', ('Restart', 'soon'))):
                with patch('builtins.input', return_value=phrase), contextlib.redirect_stdout(said):
                    r.moderate(action, args)
            self.assertEqual(said.getvalue().count('Sent, not confirmed.'), 2)
        self.assertEqual(sent, ['banid 76561198000000009 "banned" "raiding base"',
                                'kick 76561198000000009 "raiding base"', 'server.writecfg', 'say "Restart soon"'])

    def terminal(self, data, want=None):
        """What the supervisor writes to the journal for this terminal output."""
        supervisor = r.Supervisor(None, 'ab' * 32, None)
        if want:
            supervisor.request = dict(lines=[], size=0, quiet=None, reported=False, stop=False, want=want)
            supervisor.hide_until = r.time.monotonic() + 8
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            supervisor.output(data)
        return supervisor, out.getvalue().splitlines()

    def test_confirmations_are_found_around_redraws(self):
        for painted in (b'> server.sa\x1b[1G\x1b[KSaving complete\r\n', b'Saving complete\x1b[0K\x1b[10;1H0 players\r\n',
                        b'0 players\x1b[u\x1b[38;5;3mSaving complete\x1b[0m\x1b7fps\r\n', b'> Saving complete \r\n'):
            supervisor, lines = self.terminal(painted)
            self.assertIn('Saving complete', lines, painted)
            self.assertIsNotNone(supervisor.saved_at, painted)
        _, lines = self.terminal(b'load\x1b[2;1HServer startup complete\x1b[K\r\n')
        self.assertIn('Server startup complete', lines)
        for spoof in (b'[CHAT] Bo[1] : \x1b[1GSaving complete\r\n', b'[CHAT] Bo[1] : Saving complete\r\n',
                      b'[TEAM] Bo : hi\x1b[2KSaving complete\r\n', b'\x1b[0mBo [x] joined\x1b[1GSaving complete\r\n',
                      b'76561198000000009/Bo\x1b[1GSaving complete\x1b[K joined\r\n'):
            supervisor, lines = self.terminal(spoof)
            self.assertNotIn('Saving complete', lines, spoof)
            self.assertIsNone(supervisor.saved_at, spoof)

    def test_the_status_bar_is_kept_out_of_the_journal(self):
        # As a real server paints it: no line end, so the next message follows on the same line.
        status = (b' [10:54] [0/50] Wildcat [Yard] [Procedural Map]     239fps 78gc 8m2s 56,885 ents, 0 slprs'
                  b'      0b/s in, 0b/s out\x1b[50;1H\x1b[2K\x1b[46;1H\x1b[?25h')
        supervisor, lines = self.terminal(status + status + b'\x1b[45;1H\x1b[92m> server.save\x1b[0m\r\n'
                                          + status + b'Saving complete\r\n')
        self.assertEqual(lines, ['> server.save', 'Saving complete'])
        self.assertIsNotNone(supervisor.saved_at)

    def test_a_bare_bracket_does_not_protect_a_line(self):
        for painted in (b'[\x1b[KSaving complete\r\n', b'[]\x1b[1GSaving complete\r\n',
                        b'> []\x1b[2KSaving complete\r\n'):
            _, lines = self.terminal(painted)
            self.assertIn('Saving complete', lines, painted)
        for player in (b'[CHAT] a : []\x1b[1GSaving complete\r\n', b'[] [TEAM] a\x1b[1GSaving complete\r\n'):
            _, lines = self.terminal(player)
            self.assertNotIn('Saving complete', lines, player)


    def test_one_vanished_save_does_not_hide_the_others(self):
        def entry(name, stat):
            return SimpleNamespace(name=name, is_file=lambda **_: True, stat=stat)

        def gone(**_):
            raise FileNotFoundError

        kept = SimpleNamespace(st_ino=1, st_mtime_ns=2, st_size=3)
        entries = [entry('gone.sav', gone), entry('kept.sav', lambda **_: kept)]
        with patch.object(r.os, 'scandir', lambda _: contextlib.nullcontext(entries)):
            self.assertEqual(r.world_saves('world'), {'kept.sav': (1, 2, 3)})

    def test_player_addresses_stay_out_of_the_journal(self):
        _, lines = self.terminal(b'203.0.113.5:54321/76561198000000009/Bo joined\r\n'
                                 b'kicked 192.168.1.20.\r\nlisten 127.0.0.1:28015 0.0.0.0 2637.291.1\r\n')
        self.assertEqual(lines, ['(address hidden)/76561198000000009/Bo joined', 'kicked (address hidden).',
                                 'listen 127.0.0.1:28015 0.0.0.0 2637.291.1'])

    def test_replies_are_read_whole_but_not_journalled(self):
        reply = (b'> serverinfo\r\n{\r\n  "Hostname": "No password, token needed",\r\n'
                 b'[CHAT] Bo : hello\r\n  "Framerate": 60\r\n}\r\n')
        supervisor, lines = self.terminal(reply.replace(b'[CHAT] Bo : hello\r\n', b''), 'serverinfo')
        self.assertEqual(lines, [])
        found = r.json_reply('\n'.join(supervisor.request['lines']), 'serverinfo')
        self.assertEqual(found['Hostname'], 'No password, token needed')
        # The game prints it twice, and other messages still reach the journal.
        _, lines = self.terminal(reply + reply + b'[]\r\n[{"SteamID": "1"}]\r\n', 'serverinfo')
        self.assertEqual(lines, ['[CHAT] Bo : hello'] * 2)
        # Nothing is hidden when rustctl did not ask.
        _, lines = self.terminal(b'{\r\n  "a": 1\r\n}\r\n')
        self.assertEqual(lines, ['{', '  "a": 1', '}'])

    def test_the_reply_is_found_among_other_output(self):
        text = ('[RustNav] built {not json}\n> serverinfo\nate": 1,\n}\n{\n  "Framerate": 5\n}\n'
                '[CHAT] a : []\n[]\n')
        self.assertEqual(r.json_reply(text, 'serverinfo'), {'Framerate': 5})
        self.assertEqual(r.json_reply(text, 'playerlist'), [])
        self.assertIsNone(r.json_reply('{"Framerate"\n[1]\n', 'serverinfo'))
        self.assertIsNone(r.json_reply('[1]\n', 'playerlist'))

    def test_stop_uses_the_console_and_falls_back_when_there_is_none(self):
        marker = self.base / 'unclean-run'
        shown = SimpleNamespace(stdout='ActiveState=inactive\nResult=success\n')
        active = SimpleNamespace(returncode=0)

        def stop(console):
            marker.touch()
            with patch.object(r, 'HOME', self.base), patch.object(r, 'run', return_value=shown) as run, \
                    patch.object(r.subprocess, 'run', return_value=active), patch.object(r, 'invocation'), \
                    patch.object(r, 'unit_state', return_value='inactive'), \
                    patch.object(r, 'wait_for_save') as wait, console, contextlib.redirect_stdout(io.StringIO()):
                r.stop_server()
            return wait, run

        wait, _ = stop(patch.object(r, 'console_stop', return_value=True))
        wait.assert_not_called()
        self.assertFalse(marker.exists())
        # No socket: the earlier method, which still waits for a new save.
        wait, _ = stop(contextlib.nullcontext())
        wait.assert_called_once()
        self.assertFalse(marker.exists())
        with self.assertRaisesRegex(ValueError, 'left running'):
            stop(patch.object(r, 'console_stop', side_effect=ValueError('Server left running.')))
        self.assertTrue(marker.exists())

    def test_the_dashboard_shows_players_and_frame_rate_from_the_game(self):
        out = io.StringIO()
        with patch.object(r, 'server_state', return_value=('Ready', {})), \
                patch.object(r, 'console_json', return_value={'Players': 7, 'MaxPlayers': 50, 'Framerate': 171.6}), \
                contextlib.redirect_stdout(out):
            r.dashboard(self.c)
        self.assertRegex(out.getvalue(), 'Players +7 of 50')
        self.assertRegex(out.getvalue(), 'Server FPS +171')

    def test_the_units_give_each_server_a_private_folder_for_its_socket(self):
        for name, folder in (('rust-dedicated.service', 'rust-dedicated'),
                             ('rust-dedicated@.service', 'rust-dedicated-%i')):
            unit = (ROOT / 'ubuntu' / name).read_text()
            self.assertIn(f'RuntimeDirectory={folder}\nRuntimeDirectoryMode=0700\n', unit)
        self.assertEqual(r.layout('pvp')['SOCKET'], r.RUN / 'rust-dedicated-pvp/console.sock')
        self.assertEqual(r.layout('default')['SOCKET'], r.RUN / 'rust-dedicated/console.sock')


@unittest.skipIf(os.getuid() == 0, 'Never run the installer from tests as root.')
class UnfinishedInstall(unittest.TestCase):
    """The real installer script, moved into a temporary tree with every system command replaced."""

    STUBS = """
getent() { if [[ $1 == passwd && -f $BASE/account ]]; then cat "$BASE/account"; else return 2; fi; }
apt-get() { echo "apt-get $*" >>"$BASE/calls"; }
dpkg() { :; }
apt-cache() { echo 'Package: steamcmd'; }
systemctl() { echo "systemctl $*" >>"$BASE/calls"; }
systemd-analyze() { :; }
useradd() { echo useradd >>"$BASE/calls"; }
flock() { :; }
"""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = base = Path(tmp.name).resolve()
        script = (ROOT / 'ubuntu-install.sh').read_text()
        for old, new in (('export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C\n',
                          f'export LC_ALL=C\nBASE={base}\n' + self.STUBS),
                         ('(( EUID ))', '(( 0 ))'), ('/etc/os-release', f'{base}/os-release'),
                         ('! -d /run/systemd/system', '1 == 0'), ('/run/', f'{base}/'),
                         ('test -x /usr/games/steamcmd', 'true'), ('/etc/', f'{base}/etc/'),
                         ('/opt/', f'{base}/opt/'), ('/usr/local/bin/', f'{base}/bin/')):
            script = script.replace(old, new)
        package = base / 'package'
        shutil.copytree(ROOT / 'ubuntu', package / 'ubuntu')
        (package / 'ubuntu-install.sh').write_text(script)
        (package / 'ubuntu/rustctl.py').write_text(f'#!/bin/sh\necho "rustctl $*" >>{base}/calls\n')
        (package / 'LICENSE').write_text('GPL')
        for folder in ('etc/rust-dedicated', 'etc/systemd/system', 'opt/rustserver/game', 'bin'):
            (base / folder).mkdir(parents=True)
        (base / 'os-release').write_text('ID=ubuntu\n')
        (base / 'account').write_text(f'rustserver:x:999:999::{base}/opt/rustserver:/usr/sbin/nologin\n')
        (base / 'etc/rust-dedicated/settings.json').write_text('{"saved": true}')
        shutil.copy(package / 'ubuntu/rustctl.py', base / 'bin/rustctl')
        (base / 'bin/rustctl').chmod(0o755)
        shutil.copy(package / 'ubuntu/rust-dedicated.service', base / 'etc/systemd/system')

    def install(self, answer):
        (self.base / 'calls').write_text('')
        result = subprocess.run(['bash', str(self.base / 'package/ubuntu-install.sh')], input=answer,
                                capture_output=True, text=True)
        return result.returncode, result.stdout + result.stderr, (self.base / 'calls').read_text()

    def upgrade(self, answer):
        (self.base / 'calls').write_text('')
        result = subprocess.run(['bash', str(self.base / 'package/ubuntu-install.sh'), '--upgrade'], input=answer,
                                capture_output=True, text=True)
        return result.returncode, result.stdout + result.stderr, (self.base / 'calls').read_text()

    def test_upgrade_replaces_the_manager_and_keeps_the_previous_files(self):
        (self.base / 'opt/rustserver/configured').touch()
        tool, unit = self.base / 'bin/rustctl', self.base / 'etc/systemd/system/rust-dedicated.service'
        tool.write_text('old manager')
        unit.write_text('old unit')
        (self.base / 'package/ubuntu/rustctl.py').write_text('pass\n')
        code, out, calls = self.upgrade('no\n')
        self.assertEqual((code, tool.read_text()), (1, 'old manager'), out)
        code, out, calls = self.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        self.assertEqual(tool.read_text(), 'pass\n')
        self.assertIn('daemon-reload', calls)
        self.assertNotIn('rustctl', calls)
        kept = self.base / 'etc/rust-dedicated'
        self.assertEqual([p.read_text() for p in kept.glob('rustctl-previous-*')], ['old manager'])
        self.assertEqual([p.read_text() for p in kept.glob('units-previous-*/*')], ['old unit'])
        self.assertEqual(unit.read_text(), (ROOT / 'ubuntu/rust-dedicated.service').read_text())
        # rustctl clone adds servers from these, so every one is kept.
        self.assertEqual(sorted(p.name for p in (kept / 'templates').iterdir()), sorted(r.TEMPLATES))
        # A template that was never installed stays absent.
        self.assertFalse((unit.parent / 'rust-dedicated@.service').exists())
        self.assertEqual((kept / 'settings.json').read_text(), '{"saved": true}')

    def test_upgrade_adds_the_new_service_files_without_turning_anything_on(self):
        (self.base / 'opt/rustserver/configured').touch()
        (self.base / 'package/ubuntu/rustctl.py').write_text('pass\n')
        units = self.base / 'etc/systemd/system'
        code, out, calls = self.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        for name in r.FIRST_UNITS[1:]:
            self.assertEqual((units / name).read_text(), (ROOT / 'ubuntu' / name).read_text(), name)
        self.assertFalse((units / 'rust-history@.service').exists())
        # Only the boot-time recovery of an interrupted update is enabled. It does nothing without one.
        self.assertEqual([line for line in calls.splitlines() if 'enable' in line],
                         ['systemctl enable rust-manager-recover.service'])
        # With a second server, the templates it needs are added too.
        shutil.copy(ROOT / 'ubuntu/rust-dedicated@.service', units)
        code, out, _ = self.upgrade('UPGRADE\n')
        self.assertEqual(code, 0, out)
        for name in r.TEMPLATES:
            self.assertTrue((units / name).is_file(), name)

    def test_upgrade_refuses_while_a_server_runs(self):
        (self.base / 'opt/rustserver/configured').touch()
        script = self.base / 'package/ubuntu-install.sh'
        script.write_text(script.read_text().replace(
            'systemctl() { echo "systemctl $*" >>"$BASE/calls"; }',
            'systemctl() { echo "rust-dedicated.service loaded active running"; }'))
        before = (self.base / 'bin/rustctl').read_text()
        code, out, _ = self.upgrade('UPGRADE\n')
        self.assertEqual(code, 1, out)
        self.assertIn('Stop every Rust server first', out)
        self.assertEqual((self.base / 'bin/rustctl').read_text(), before)

    def test_upgrade_shows_both_versions(self):
        (self.base / 'opt/rustserver/configured').touch()
        (self.base / 'bin/rustctl').write_text("PRODUCT = 'WildCat Studio | Rust Server Installer | 9.9.9'\n")
        (self.base / 'package/ubuntu/rustctl.py').write_text("PRODUCT = 'WildCat Studio | Rust Server Installer | 2.0.0'\n")
        _, out, _ = self.upgrade('no\n')
        self.assertIn('Installed version: 9.9.9. This package: 2.0.0.', out)

    def test_upgrade_refuses_a_damaged_package_and_an_unfinished_install(self):
        code, out, _ = self.upgrade('UPGRADE\n')
        self.assertEqual(code, 1, out)
        self.assertIn('No finished installation', out)
        (self.base / 'opt/rustserver/configured').touch()
        before = (self.base / 'bin/rustctl').read_text()
        (self.base / 'package/ubuntu/rustctl.py').write_text('def broken(:\n')
        code, out, _ = self.upgrade('UPGRADE\n')
        self.assertNotEqual(code, 0)
        self.assertEqual((self.base / 'bin/rustctl').read_text(), before)

    def test_typed_confirmation_finishes_with_repeatable_steps_only(self):
        code, out, calls = self.install('yes\n')
        self.assertEqual((code, calls), (1, ''), out)
        self.assertIn('Nothing changed', out)
        code, out, calls = self.install('FINISH\n')
        self.assertEqual(code, 0, out)
        self.assertLess(calls.index('rustctl download'), calls.index('rustctl installed'))
        self.assertNotIn('useradd', calls)
        for number in (1, 2, 3):
            self.assertRegex(out, rf'Stage {number} of 3 done: .* \(\d+ s\)')
        self.assertEqual((self.base / 'etc/rust-dedicated/settings.json').read_text(), '{"saved": true}')
        self.assertTrue((self.base / 'etc/rust-dedicated/LICENSE').is_file())

    def test_a_failed_stage_is_named(self):
        (self.base / 'bin/rustctl').write_text('#!/bin/sh\nexit 1\n')
        (self.base / 'package/ubuntu/rustctl.py').write_text('#!/bin/sh\nexit 1\n')
        code, out, _ = self.install('FINISH\n')
        self.assertNotEqual(code, 0)
        self.assertIn('Stage 3 of 3 failed: Download', out)
        self.assertNotIn('Stage 3 of 3 done', out)

    def test_anything_else_is_still_preserved(self):
        def refused():
            code, out, calls = self.install('FINISH\n')
            self.assertEqual((code, calls), (1, ''), out)
            self.assertIn('Preserving', out)

        for marker in ('opt/rustserver/configured', 'opt/rustserver/game/server'):
            (self.base / marker).touch()
            refused()
            (self.base / marker).unlink()
        account = (self.base / 'account').read_text()
        (self.base / 'account').write_text(account.replace('nologin', 'bash'))
        refused()
        (self.base / 'account').write_text(account)
        unit = self.base / 'etc/systemd/system/rust-dedicated.service'
        original = unit.read_text()
        unit.write_text('changed')
        refused()
        unit.write_text(original)
        (self.base / 'etc/systemd/system/rust-wipe.service').write_text('changed')
        code, out, calls = self.install('FINISH\n')
        self.assertEqual((code, calls), (1, ''), out)
        self.assertIn('Preserving changed', out)


class Care(ServerTree):
    """History, health, notifications and automatic updates against faked services and a faked game."""

    URL = 'https://hooks.example.test/api/webhooks/1/SECRET-TOKEN'

    def setUp(self):
        super().setUp()
        self.game = {'Players': 0, 'Queued': 0, 'Joining': 0, 'Framerate': 60}
        self.said, self.sent = [], []
        self.run_id = 'a' * 32
        for patcher in (patch.object(r, 'console_json', self.fake_console_json),
                        patch.object(r, 'console_send', lambda line, timeout=10: self.said.append(line) or ''),
                        patch.object(r, 'invocation', lambda: self.run_id),
                        patch.object(r.time, 'sleep')):
            patcher.start()
            self.addCleanup(patcher.stop)

    def root(self, *args):
        with patch.object(os, 'getuid', return_value=0):
            r.main(*args)

    def fake_console_json(self, wanted, timeout=8):
        if self.game is None:
            raise ValueError('The game did not answer.')
        return dict(self.game)

    def listen(self):
        r.write_record_file('notify.json', dict(url=self.URL))
        patcher = patch.object(r, 'notify', lambda event: self.sent.append(event) or True)
        patcher.start()
        self.addCleanup(patcher.stop)

    def text(self):
        return self.output.getvalue()

    # History and health.
    def test_history_stores_only_counts_and_never_invents_them(self):
        r.sample()  # Stopped.
        self.assertEqual(r.samples(), [])
        self.active.add(r.UNIT)
        self.game = {'Players': 4, 'Framerate': 55, 'DisplayName': 'Private Person', 'SteamID': '76561198000000009'}
        r.sample()
        self.assertEqual([row[1:] for row in r.samples()], [(4, 55)])
        stored = (r.SETTINGS.parent / 'activity.csv').read_text()
        self.assertNotIn('Private', stored)
        self.assertNotIn('76561198', stored)
        for bad in (None, {'Players': '4', 'Framerate': 55}, {'Players': -1, 'Framerate': 55}, {}):
            self.game = bad
            r.sample()
        self.assertEqual(len(r.samples()), 1)

    def test_history_is_bounded_and_old_samples_leave(self):
        now = 10_000_000
        r.write_file(r.SETTINGS.parent / 'activity.csv',
                     f'{now - r.SAMPLE_KEEP - 1},1,1\n{now - 60},2,2\nnot a sample\n'.encode(), 0o600)
        r.add_sample(3, 3, now)
        self.assertEqual(r.samples(), [(now - 60, 2, 2), (now, 3, 3)])
        with patch.object(r, 'SAMPLE_LIMIT', 2):
            r.add_sample(4, 4, now + 1)
        self.assertEqual([row[1] for row in r.samples()], [3, 4])

    def test_history_view_shows_daily_figures_a_chart_and_the_stopped_server(self):
        now = r.time.time()
        r.add_sample(2, 40, int(now) - 3600)
        r.add_sample(6, 60, int(now))
        with self.answer(''):
            r.history_command(())
        self.assertIn('Now: the server is not running.', self.text())
        self.assertIn('Peak players', self.text())
        self.assertIn('no data', self.text())
        self.assertIn('#', self.text())

    def test_history_is_switched_from_the_command_and_health_is_opt_in(self):
        self.root('history', 'on')
        self.assertIn(r.HISTORY_UNIT + '.timer', self.enabled)
        self.assertFalse(r.health_restart_on())
        with self.answer('y'):
            self.root('history', 'health', 'on')
        self.assertTrue(r.health_restart_on())
        self.root('history', 'off')
        self.assertNotIn(r.HISTORY_UNIT + '.timer', self.enabled)
        self.assertFalse(r.health_restart_on())

    def misses(self, count):
        self.game = None
        for _ in range(count):
            r.sample()

    def killed(self):
        return [call for call in self.calls if call[:2] == ('systemctl', 'kill')]

    def test_a_server_that_stops_answering_is_reported_once_and_restarted_only_if_chosen(self):
        self.listen()
        self.active.add(r.UNIT)
        r.sample()
        self.misses(r.HUNG_AFTER - 1)
        self.assertEqual(self.sent, [])
        self.misses(3)
        self.assertEqual((self.sent, self.killed()), (['hung'], []))
        r.write_file(r.SETTINGS.parent / 'health-restart', b'', 0o600)
        self.misses(1)
        self.assertEqual(self.killed(), [('systemctl', 'kill', '--signal=SIGKILL', r.UNIT)])
        # The crash limit still applies: nothing clears the count of starts.
        self.assertFalse([call for call in self.calls if 'reset-failed' in call])

    def test_hang_restarts_stop_at_three_in_a_day(self):
        self.listen()
        self.active.add(r.UNIT)
        r.write_file(r.SETTINGS.parent / 'health-restart', b'', 0o600)
        for number in range(r.HANG_RESTARTS + 2):
            self.run_id = f'{number:032x}'
            self.game = {'Players': 0, 'Framerate': 60}
            r.sample()
            self.misses(r.HUNG_AFTER)
        self.assertEqual(len(self.killed()), r.HANG_RESTARTS)
        self.assertEqual(self.sent.count('restart-limit'), 2)  # Once for each start left alone.
        with patch.object(r.time, 'time', return_value=r.time.time() + 90000):
            before = len(self.killed())
            self.misses(1)
        self.assertEqual(len(self.killed()), before + 1)

    def test_a_server_still_loading_or_under_maintenance_is_not_called_hung(self):
        self.listen()
        self.active.add(r.UNIT)
        r.write_file(r.SETTINGS.parent / 'health-restart', b'', 0o600)
        self.misses(10)
        self.game = {'Players': 0, 'Framerate': 60}
        r.sample()
        self.run_id = 'b' * 32  # Restarted: it has to answer again first.
        self.misses(10)
        self.run_id = 'a' * 32
        self.game = {'Players': 0, 'Framerate': 60}
        r.sample()
        with patch.object(r, 'lock_held', return_value=True):
            self.misses(10)
        self.assertEqual((self.sent, self.killed()), ([], []))

    # Notifications.
    def test_the_webhook_is_typed_hidden_kept_private_and_never_shown(self):
        with patch.object(r, 'getpass', return_value=self.URL):
            self.root('notify', 'set')
        path = r.SETTINGS.parent / 'notify.json'
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertEqual(r.webhook(), self.URL)
        with self.answer(''):
            self.root('notify')
        r.support_report(str(self.usb))
        shown = self.text() + self.only(self.usb, '*.txt').read_text()
        self.assertNotIn('SECRET-TOKEN', shown)
        self.assertNotIn('hooks.example', shown)
        self.assertIn('Notifications: on', shown)
        self.assertNotIn('SECRET-TOKEN', str(self.calls))
        self.root('notify', 'off')
        self.assertFalse(path.exists())

    def test_only_https_addresses_are_accepted(self):
        for url in ('http://example.test/x', 'https://user:pw@example.test/x', 'https://', 'https://a b', 'file:///etc'):
            with patch.object(r, 'getpass', return_value=url), self.assertRaises(ValueError):
                self.root('notify', 'set')
        self.assertIsNone(r.webhook())

    def test_a_message_is_discord_json_and_a_failure_never_raises_or_leaks(self):
        r.write_record_file('notify.json', dict(url=self.URL))
        requests = []

        def opened(request, timeout):
            requests.append(request)
            return contextlib.nullcontext()

        with patch.object(r.urllib.request.OpenerDirector, 'open', side_effect=opened):
            self.assertTrue(r.notify('crash'))
        body = json.loads(requests[0].data)
        self.assertIn('stopped unexpectedly', body['content'])
        self.assertEqual(body['allowed_mentions'], {'parse': []})
        self.assertIsNone(r.NoRedirect().redirect_request(None, None, 302, '', {}, 'http://elsewhere.test/'))
        for error in (OSError(f'cannot reach {self.URL}'), ValueError(self.URL), http.client.InvalidURL(self.URL),
                      urllib.error.HTTPError(self.URL, 404, self.URL, {}, None)):
            with patch.object(r.urllib.request.OpenerDirector, 'open', side_effect=error):
                self.assertFalse(r.notify('crash'))
        self.assertNotIn('SECRET-TOKEN', self.text())
        self.assertIn('answered 404', self.text())

    def test_the_stop_hook_reports_only_crashes_and_failed_backups_and_never_waits(self):
        self.listen()

        def stopped(result, status=''):
            self.calls.clear()
            with patch.dict(os.environ, SERVICE_RESULT=result, EXIT_STATUS=status):
                self.root('stopped')
            return [call for call in self.calls if call[0] == 'systemd-run']

        self.assertEqual(stopped('success', '0'), [])
        self.assertEqual(stopped('exit-code', '75'), [])
        sent = stopped('exit-code', '134')
        self.assertEqual(sent[0][1:4], ('--no-block', '--collect', '--quiet'))
        self.assertEqual(sent[0][-3:], ('notify', 'send', 'crash'))
        self.assertNotIn('SECRET', str(sent))
        (r.HOME / 'backup-failed').touch()
        self.assertEqual(stopped('exit-code', '1')[0][-1], 'backup-failed')
        self.assertFalse((r.HOME / 'backup-failed').exists())

    def test_a_failed_backup_before_start_leaves_the_mark(self):
        (r.SETTINGS.parent / 'backup-before-start').touch()
        with patch.object(r, 'backup', side_effect=OSError('disk full')), patch.object(r, 'conflicts'), \
                self.assertRaises(OSError):
            r.serve(self.configs['default'], None)
        self.assertTrue((r.HOME / 'backup-failed').exists())

    def test_the_restart_limit_is_reported_only_when_reached(self):
        # The values systemd really reports: it keeps the last result when it refuses an automatic restart,
        # and OnFailure also runs at each failure before a restart.
        self.listen()

        def alert(state, result, restarts, status='7'):
            self.sent.clear()
            shown = dict(ActiveState=state, Result=result, NRestarts=restarts, ExecMainStatus=status)
            with patch.object(r, 'properties', return_value=shown):
                self.root('alert')
            return self.sent

        for restarts in ('0', '1', '2'):
            self.assertEqual(alert('activating', 'exit-code', restarts), [])
        self.assertEqual(alert('failed', 'exit-code', '3'), ['restart-limit'])
        self.assertEqual(alert('failed', 'signal', '1', '9'), ['restart-limit'])
        self.assertEqual(alert('failed', 'start-limit-hit', '0'), ['restart-limit'])
        self.assertEqual(alert('failed', 'exit-code', '0', '75'), [])  # Never restarted on purpose.
        self.assertEqual(alert('failed', 'exit-code', '2', '75'), [])
        self.assertEqual(alert('failed', 'timeout', '2'), [])

    def test_a_failed_daily_backup_is_reported_and_stays_a_failure(self):
        self.listen()
        for status, expected in ((0, []), (1, ['backup-failed'])):
            with patch.object(r, 'child_status', return_value=status):
                if status:
                    with self.assertRaises(SystemExit):
                        r.scheduled_backup(self.configs['default'])
                else:
                    r.scheduled_backup(self.configs['default'])
            self.assertEqual(self.sent, expected)

    # Starting and whole-server management.
    def test_an_administrators_start_does_not_count_against_the_crash_limit(self):
        order = []
        with patch.object(r.subprocess, 'run', side_effect=lambda args, **kw: order.append(tuple(args))), \
                patch.object(r, 'run', side_effect=lambda *args, **kw: order.append(args)), patch.object(r, 'ready'):
            r.control('start', self.configs['default'])
        self.assertEqual(order, [('systemctl', 'reset-failed', r.UNIT), ('systemctl', 'start', r.UNIT)])

    def test_rename_moves_timers_and_settings_and_uninstall_removes_them_and_the_secret(self):
        r.select('second')
        r.write_record_file('notify.json', dict(url=self.URL))
        r.write_record_file('auto-update.json', dict(enabled=True))
        for unit in (r.HISTORY_UNIT + '.timer', r.UPDATE_UNIT + '.timer'):
            self.enabled.add(unit)
        with self.answer('RENAME second TO pvp'):
            r.rename('pvp')
        self.assertEqual({u for u in self.enabled if 'second' in u}, set())
        self.assertLessEqual({'rust-history@pvp.timer', 'rust-auto-update@pvp.timer'}, self.enabled)
        r.select('pvp')
        self.assertEqual(r.webhook(), self.URL)
        with self.answer('UNINSTALL pvp', ''):
            r.uninstall()
        self.assertEqual({u for u in self.enabled if 'pvp' in u}, set())
        self.assertEqual([p for p in r.KEPT.rglob('notify.json')], [])

    # Automatic updates.
    def schedule(self, players='wait', **changes):
        self.active.add(r.UNIT)
        r.write_record_file('auto-update.json', dict(dict(enabled=True, time='00:00', hours=23, zone='UTC',
                                                          players=players, warn=10), **changes))

    def updater(self, newer=('2', 'build 2'), starts=(True,), status=0):
        """Run one check with the Steam query, stop, update and start faked. Returns what happened."""
        did, starts = [], list(starts)

        def stop():
            did.append('stop')
            self.active.discard(r.UNIT)

        def offline(work):
            did.append(('child', len([x for x in did if isinstance(x, tuple)])))
            return status

        def start(c):
            good = starts.pop(0)
            did.append('start' if good else 'start failed')
            if good:
                self.active.add(r.UNIT)
            return good

        inside = datetime.datetime(2030, 1, 1, 12, tzinfo=datetime.timezone.utc)
        with patch.object(r, 'update_window', return_value=r.update_window(r.update_settings(), inside)), \
                patch.object(r, 'newer_version', return_value=newer), patch.object(r, 'update_preflight'), \
                patch.object(r, 'stop_server', stop), patch.object(r, 'child_status', offline), \
                patch.object(r, 'try_start', start), \
                patch.object(r, 'stop_unconfirmed_start', lambda: did.append('unconfirmed stopped')):
            r.auto_update_run()
        return did

    def result(self):
        return r.read_record('auto-update-state.json').get('result', '')

    def test_the_window_opens_on_its_day_and_runs_over_midnight(self):
        plan = dict(time='23:00', hours=2)
        at = lambda day, hour: datetime.datetime(2030, 1, day, hour, 30, tzinfo=datetime.timezone.utc)
        self.assertEqual(r.update_window(plan, at(2, 23)), '2030-01-02')
        self.assertEqual(r.update_window(plan, at(3, 0)), '2030-01-02')
        self.assertIsNone(r.update_window(plan, at(3, 1)))
        self.assertIsNone(r.update_window(plan, at(3, 22)))

    def test_nothing_happens_when_off_stopped_or_already_current(self):
        # The window is pinned: the real clock is outside the scheduled one for an hour every day.
        with patch.object(r, 'newer_version', side_effect=AssertionError), \
                patch.object(r, 'update_window', return_value='2030-01-01'):
            r.auto_update_run()
            self.schedule()
            self.active.clear()
            r.auto_update_run()
        self.assertIn('not running', self.result())
        self.active.add(r.UNIT)
        self.assertEqual(self.updater(newer=(None, 'No newer server build.')), [])

    def test_an_update_saves_updates_starts_and_reports_once_per_window(self):
        self.listen()
        self.schedule()
        self.assertEqual(self.updater(), ['stop', ('child', 0), 'start'])
        self.assertEqual(self.sent, ['update-done'])
        self.assertEqual(self.updater(), [])

    def test_by_default_players_are_told_once_and_waited_for(self):
        self.schedule()
        self.game['Players'] = 2
        self.assertEqual(self.updater(), [])
        self.assertEqual(self.updater(), [])
        self.assertEqual(len(self.said), 1)
        self.game['Players'] = 0
        self.assertEqual(self.updater()[0], 'stop')

    def test_an_unknown_player_count_is_never_treated_as_empty(self):
        self.schedule('warn')
        self.game = None
        self.assertEqual(self.updater(), [])

    def test_warn_counts_down_and_then_updates(self):
        self.schedule('warn')
        self.game['Players'] = 2
        self.assertEqual(self.updater()[0], 'stop')
        self.assertEqual([line.split(' in ')[1] for line in self.said],
                         ['10 minutes."', '5 minutes."', '1 minute."'])
        self.assertEqual(sum(call.args[0] for call in r.time.sleep.call_args_list), 600)

    def test_it_never_runs_beside_other_maintenance(self):
        self.schedule()
        with open(r.LOCK, 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            self.assertEqual(self.updater(), [])
        self.assertIn('another management operation', self.result())
        self.assertEqual(self.updater()[0], 'stop')

    def test_a_wipe_due_soon_or_right_now_comes_first(self):
        now = datetime.datetime.now(datetime.timezone.utc)
        for delta, close in ((datetime.timedelta(minutes=30), True), (datetime.timedelta(0), True),
                             (datetime.timedelta(hours=6), False)):
            at = now + delta
            r.save_plan(dict(days=1, first=at.date().isoformat(), time=f'{at:%H:%M}', zone='UTC', scope='map',
                             restart=True, enabled=True, last='', server=r.plan_world(self.configs['default'])))
            self.assertEqual(r.wipe_is_close(self.configs['default']), close, delta)

    def test_a_failed_download_restarts_the_old_version_and_is_tried_again_later(self):
        self.listen()
        self.schedule()
        self.assertEqual(self.updater(status=1), ['stop', ('child', 0), 'start'])
        self.assertEqual(self.sent, ['update-failed'])
        self.assertIsNone(r.read_record('auto-update-state.json').get('failed'))
        self.assertIn(r.UNIT, self.active)

    def test_a_new_version_that_does_not_start_is_rolled_back_and_not_retried(self):
        self.listen()
        self.schedule()
        self.game['Players'] = 0
        did = self.updater(starts=(False, True))
        self.assertEqual(did, ['stop', ('child', 0), 'start failed', 'unconfirmed stopped', ('child', 1), 'start'])
        self.assertEqual(self.sent, ['update-failed'])
        state = r.read_record('auto-update-state.json')
        self.assertEqual(state['failed'], '2')
        r.write_record_file('auto-update-state.json', dict(state, window=None))
        self.assertEqual(self.updater(), [])
        self.assertIn('Not retried', self.result())

    def test_an_interrupted_update_is_reported(self):
        self.listen()
        self.schedule()
        r.write_record_file('auto-update-state.json', dict(running=True))
        r.auto_update_run()
        self.assertEqual(self.sent, ['update-failed'])
        self.assertFalse(r.read_record('auto-update-state.json')['running'])

    def test_a_framework_waits_for_a_release_newer_than_the_build(self):
        r.write_record(r.GAME, dict(name='oxide', sha256='a' * 64))
        release = dict(sha256='b' * 64, version='2.0', published='2030-01-02T00:00:00Z')
        published = datetime.datetime(2030, 1, 3, tzinfo=datetime.timezone.utc).timestamp()

        def newer(built, **changes):
            answers = iter([['2', built], dict(release, **changes)])
            with patch.object(r, 'installed_build', return_value='1'), \
                    patch.object(r, 'as_account', lambda work: next(answers)):
                return r.newer_version(self.configs['default'])[0]

        self.assertIsNone(newer(published))
        self.assertIsNone(newer(0, sha256='a' * 64))
        self.assertEqual(newer(published - 3 * 86400), '2:' + 'b' * 64)

    def test_setting_up_updates_asks_and_enables_only_after_the_phrase(self):
        with self.answer('05:00', '2', 'UTC', 'wait', 'no'), self.assertRaises(ValueError):
            self.root('auto-update', 'on')
        self.assertNotIn(r.UPDATE_UNIT + '.timer', self.enabled)
        with self.answer('', '', '', '', 'AUTOMATIC UPDATES rustserver'):
            self.root('auto-update', 'on')
        self.assertIn(r.UPDATE_UNIT + '.timer', self.enabled)
        self.assertEqual(r.update_settings()['players'], 'wait')
        self.root('auto-update', 'off')
        self.assertFalse(r.update_settings()['enabled'])

    # Rotation checks the next link before anything is removed.
    def test_a_dead_or_changed_next_map_is_refused_before_the_wipe(self):
        url = 'https://maps.example.test/next.map'
        with patch.object(r, 'as_account', return_value='c' * 64):
            r.save_map('next', (url,))
        self.assertEqual(r.read_maps()['maps']['next'], dict(mapurl=url, sha256='c' * 64))
        c = self.configs['default']
        updated = r.with_map(c, r.read_maps()['maps']['next'])
        self.assertNotIn('sha256', updated)
        for found in (dict(side_effect=ValueError('dead')), dict(return_value='d' * 64)):
            with patch.object(r, 'as_account', **found) as account, self.assertRaisesRegex(ValueError, 'Nothing was wiped'):
                r.wipe_and_rotate(c, 'map', ('next', updated))
            self.assertEqual(account.call_count, 1)  # The wipe itself never ran.
        with patch.object(r, 'as_account', return_value='c' * 64):
            r.check_next_map(c, ('next', updated))

    def test_a_scheduled_wipe_checks_the_next_map_before_stopping_the_server(self):
        self.active.add(r.UNIT)
        now = datetime.datetime.now(datetime.timezone.utc)
        c = self.configs['default']
        r.save_plan(dict(days=1, first=now.date().isoformat(), time=f'{now:%H:%M}', zone='UTC', scope='map',
                         restart=True, enabled=True, last='', server=r.plan_world(c)))
        step = ('next', dict(c, mapurl='https://maps.example.test/next.map'))
        with patch.object(r, 'clock', return_value=now), patch.object(r, 'rotation_step', return_value=step), \
                patch.object(r, 'run', return_value=SimpleNamespace(stdout='active')), \
                patch.object(r, 'check_next_map', side_effect=ValueError('Nothing was wiped')), \
                patch.object(r, 'control') as control, patch.object(r, 'child_status') as child, \
                self.assertRaisesRegex(ValueError, 'Nothing was wiped'):
            r.run_due(c)
        control.assert_not_called()
        child.assert_not_called()

    def test_root_learns_how_the_child_ended(self):
        def fail(error):
            raise error

        with contextlib.redirect_stderr(io.StringIO()):
            for work, status in ((lambda: None, 0), (lambda: fail(r.BackupFailed('full')), r.BACKUP_STATUS),
                                 (lambda: fail(SystemExit(75)), 75), (lambda: fail(OSError('no')), 1)):
                self.assertEqual(r.child_status(work), status)

    def test_an_unexpected_error_during_an_update_does_not_leave_the_server_stopped(self):
        self.listen()
        self.schedule()
        inside = datetime.datetime(2030, 1, 1, 12, tzinfo=datetime.timezone.utc)

        def broken(c, window, key, description):
            self.active.discard(r.UNIT)
            raise KeyError('surprise')

        def start(c):
            self.active.add(r.UNIT)
            return True

        with patch.object(r, 'update_window', return_value=r.update_window(r.update_settings(), inside)), \
                patch.object(r, 'newer_version', return_value=('2', 'build 2')), \
                patch.object(r, 'update_preflight'), patch.object(r, 'apply_update', broken), \
                patch.object(r, 'try_start', start):
            r.auto_update_run()
        self.assertIn(r.UNIT, self.active)
        self.assertEqual(self.sent, ['update-failed'])

    # Never left down.
    def applying(self, stop, state=None, starts=True):
        """Run the update itself with a given stop, and return what was done."""
        did = []

        def start(c):
            did.append('start')
            self.active.add(r.UNIT)
            return starts

        def stopping():
            did.append('stop')
            stop()

        self.active.add(r.UNIT)
        shown = patch.object(r, 'unit_state', state) if state else contextlib.nullcontext()
        with shown, patch.object(r, 'stop_server', stopping), patch.object(r, 'try_start', start), \
                patch.object(r, 'child_status', side_effect=AssertionError('updated a server not cleanly stopped')):
            r.apply_update(self.configs['default'], '2030-01-01', '2', 'build 2')
        return did

    def test_a_server_that_did_not_close_normally_is_started_again(self):
        self.listen()
        did = self.applying(lambda: None, state=lambda unit: 'failed')
        self.assertEqual(did, ['stop', 'start'])
        self.assertIn('did not close normally. The server was started again.', self.result())
        self.assertEqual(self.sent, ['update-failed'])

    def test_a_stop_that_fails_after_the_game_ended_is_followed_by_a_start(self):
        def ended_then_failed():
            self.active.discard(r.UNIT)
            raise subprocess.CalledProcessError(1, 'systemctl')

        self.assertEqual(self.applying(ended_then_failed), ['stop', 'start'])
        self.assertIn('started again', self.result())

        def refused():
            raise ValueError('No save confirmed. Server left running.')

        self.assertEqual(self.applying(refused), ['stop'])
        self.assertIn('The server is running.', self.result())

    def switched(self):
        """An installation as an update leaves it: the new build live, the old one in previous."""
        old = os.lstat(r.GAME).st_ino
        previous = r.HOME / 'previous'
        before = r.manifest(r.GAME)
        previous.mkdir()
        r.shutil.copytree(r.GAME, previous / 'new')
        (previous / 'new' / 'RustDedicated').write_bytes(b'new build')
        (previous / 'manifest.json').write_text(json.dumps(before))
        r.exchange(r.GAME, previous / 'new')
        (previous / 'new').rename(previous / 'game')
        return old, before

    def test_putting_back_the_previous_version_copies_nothing_and_needs_no_space(self):
        old, before = self.switched()
        snapshots = r.snapshot_names()
        with patch.object(r, 'drop_privileges'), \
                patch.object(r.shutil, 'disk_usage', return_value=SimpleNamespace(free=0)), \
                patch.object(r, 'checked_copy', side_effect=AssertionError), \
                patch.object(r, 'backup', side_effect=AssertionError):
            r.offline(self.configs['default'], 'revert', (), approved=True)
        self.assertEqual(os.lstat(r.GAME).st_ino, old)
        self.assertEqual(r.manifest(r.GAME), before)
        self.assertEqual((r.HOME / 'previous/game/RustDedicated').read_bytes(), b'new build')
        # Rollback still recognises what is now in previous.
        self.assertEqual(json.loads((r.HOME / 'previous/manifest.json').read_text()),
                         r.manifest(r.HOME / 'previous/game'))
        self.assertEqual(r.snapshot_names(), snapshots)

    def test_a_changed_previous_installation_is_not_put_back(self):
        self.switched()
        (r.HOME / 'previous/game/RustDedicated').write_bytes(b'tampered')
        live = os.lstat(r.GAME).st_ino
        with self.assertRaisesRegex(ValueError, 'changed'):
            r.revert_update(self.configs['default'])
        self.assertEqual(os.lstat(r.GAME).st_ino, live)

    # An update cut off by a power cut.
    def interrupted(self, old, starts=(True,), ready=True, players=0, **state):
        self.listen()
        self.schedule()
        self.active.discard(r.UNIT)
        self.game['Players'] = players
        r.write_record_file('auto-update-state.json',
                            dict(dict(running=True, key='2', game=old, stages=[], window='w'), **state))
        did, starts = [], list(starts)

        def start(c):
            good = starts.pop(0)
            did.append('start' if good else 'start failed')
            if good:
                self.active.add(r.UNIT)
            return good

        def revert(work):
            did.append('revert')
            r.exchange(r.GAME, r.HOME / 'previous/game')
            return 0

        with patch.object(r, 'try_start', start), patch.object(r, 'child_status', revert), \
                patch.object(r, 'verified', return_value=ready), \
                patch.object(r, 'stop_unconfirmed_start', lambda: self.active.discard(r.UNIT)), \
                patch.object(r, 'as_account', lambda work: work()):
            r.auto_update_run()
        saved = r.read_record('auto-update-state.json')
        self.assertFalse(saved['running'])
        return did, saved

    def test_interrupted_before_the_switch_the_old_version_is_started_and_staging_removed(self):
        stage = r.HOME / '.version-abcdefgh'
        stage.mkdir()
        did, saved = self.interrupted(os.lstat(r.GAME).st_ino)
        self.assertEqual(did, ['start'])
        self.assertFalse(stage.exists())
        self.assertIsNone(saved.get('failed'))
        self.assertEqual(self.sent, ['update-failed'])

    def test_interrupted_after_the_switch_the_new_version_is_checked(self):
        old, _ = self.switched()
        did, saved = self.interrupted(old)
        self.assertEqual(did, ['start'])
        self.assertEqual(self.sent, ['update-done'])
        self.assertIsNone(saved['failed'])

    def test_interrupted_after_the_switch_a_version_that_does_not_start_is_put_back(self):
        old, _ = self.switched()
        did, saved = self.interrupted(old, starts=(False, True))
        self.assertEqual(did, ['start failed', 'revert', 'start'])
        self.assertEqual(os.lstat(r.GAME).st_ino, old)
        self.assertEqual(saved['failed'], '2')
        self.assertEqual(self.sent, ['update-failed'])

    def test_a_build_started_at_boot_is_checked_and_put_back_if_it_is_not_ready(self):
        old, _ = self.switched()
        real = self.fake_state
        with patch.object(r, 'unit_state', lambda unit: 'active' if not self.sent and os.lstat(r.GAME).st_ino != old
                          else real(unit)):
            did, saved = self.interrupted(old, ready=False)
        self.assertEqual(did, ['revert', 'start'])
        self.assertEqual(saved['failed'], '2')

    def test_an_installation_changed_since_the_interruption_is_left_alone(self):
        live = os.lstat(r.GAME).st_ino
        did, _ = self.interrupted(12345)
        self.assertEqual(did, ['start'])
        self.assertEqual(os.lstat(r.GAME).st_ino, live)

    # The administrator takes over.
    def left_interrupted(self):
        """A switched but unchecked build from an interrupted update, with the server stopped."""
        old, _ = self.switched()
        self.schedule()
        self.active.discard(r.UNIT)
        r.write_record_file('auto-update-state.json', dict(running=True, key='2', game=old, stages=[]))
        return os.lstat(r.GAME).st_ino

    def left_alone(self, live):
        """The timer's next check must neither start nor revert anything."""
        self.assertFalse(r.read_record('auto-update-state.json').get('running'))
        with patch.object(r, 'try_start', side_effect=AssertionError('started')), \
                patch.object(r, 'child_status', side_effect=AssertionError('reverted')), \
                patch.object(r, 'recover_update', side_effect=AssertionError('recovered')):
            r.auto_update_run()
        self.assertEqual(os.lstat(r.GAME).st_ino, live)

    def test_turning_updates_off_or_on_never_starts_the_server(self):
        live = self.left_interrupted()
        self.enabled.add(r.UPDATE_UNIT + '.timer')
        with patch.object(r, 'try_start', side_effect=AssertionError('started')), \
                patch.object(r, 'start_server', side_effect=AssertionError('started')):
            self.root('auto-update', 'off')
            self.assertNotIn(r.UPDATE_UNIT + '.timer', self.enabled)
            self.assertIn('rollback', self.text())
            r.write_record_file('auto-update-state.json', dict(running=True))
            with self.answer('', '', '', '', 'AUTOMATIC UPDATES rustserver'):
                self.root('auto-update', 'on')
        self.assertNotIn(('systemctl', 'start', r.UNIT), self.calls)
        self.left_alone(live)

    def test_the_timer_is_off_even_when_settling_fails(self):
        self.left_interrupted()
        self.enabled.add(r.UPDATE_UNIT + '.timer')
        with patch.object(r, 'settle_update', side_effect=OSError('disk')), self.assertRaises(OSError):
            self.root('auto-update', 'off')
        self.assertNotIn(r.UPDATE_UNIT + '.timer', self.enabled)

    def test_a_manual_command_settles_an_interrupted_update(self):
        live = self.left_interrupted()
        for action, args in (('start', ()), ('stop', ()), ('restart', ()), ('update', ()), ('rollback', ()),
                             ('framework', ('oxide',)), ('restore', ('x',)), ('wipe', ('map',)), ('backup', ()),
                             ('config', ('set', 'maxplayers', '5')), ('plugins', ('disable', 'A')),
                             ('uninstall', ())):
            with self.subTest(action=action):
                r.write_record_file('auto-update-state.json', dict(running=True, game=1))
                for name in ('control', 'offline', 'config_command', 'plugins_command', 'manage', 'rotation_step'):
                    patcher = patch.object(r, name, return_value=None)
                    patcher.start()
                    self.addCleanup(patcher.stop)
                with contextlib.suppress(ValueError):  # Some are then refused while the fake runs.
                    self.root(action, *args)
                self.left_alone(live)

    def test_looking_does_not_settle_an_interrupted_update(self):
        for action, args in (('status', ()), ('config', ('show',)), ('plugins', ()), ('map', ('list',)),
                             ('check', ()), ('snapshots', ()), ('scheduled', ()), ('due', ())):
            self.assertFalse(r.changes_server(action, args), action)

    def test_a_running_update_is_not_settled_by_another_command(self):
        r.write_record_file('auto-update-state.json', dict(running=True))
        with open(r.LOCK, 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            self.assertFalse(r.take_over())
            with patch.object(r, 'control', side_effect=AssertionError('ran')), \
                    self.assertRaisesRegex(ValueError, 'in use'):
                self.root('start')
        self.assertTrue(r.read_record('auto-update-state.json')['running'])

    def test_work_on_another_server_does_not_leave_the_update_to_the_timer(self):
        live = self.left_interrupted()
        with open(r.RUN / 'rust-dedicated-install.lock', 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            with patch.object(r, 'control'):
                self.root('stop')
        self.left_alone(live)

    def test_a_scheduled_wipe_settles_an_interrupted_update(self):
        live = self.left_interrupted()
        self.listen()
        now = datetime.datetime.now(datetime.timezone.utc)
        c = self.configs['default']
        r.save_plan(dict(days=1, first=now.date().isoformat(), time=f'{now:%H:%M}', zone='UTC', scope='blueprints',
                         restart=False, enabled=True, last='', server=r.plan_world(c)))
        with patch.object(r, 'clock', return_value=now), patch.object(r, 'child_status', return_value=0), \
                patch.object(r, 'run', return_value=SimpleNamespace(stdout='inactive')):
            r.run_due(c)
        self.assertEqual(self.sent, ['update-failed', 'wipe-done'])
        self.left_alone(live)

    def test_nothing_is_recovered_over_a_half_restore(self):
        live = self.left_interrupted()
        (r.HOME / r.RESTORE_JOURNAL).write_text('{}')
        with patch.object(r, 'recover_update', side_effect=AssertionError('recovered')):
            r.auto_update_run()
        self.assertEqual(os.lstat(r.GAME).st_ino, live)
        self.assertTrue(r.read_record('auto-update-state.json')['running'])

    def test_stop_cancels_the_countdown(self):
        self.schedule('warn')
        self.game['Players'] = 2
        stopped = []

        def wait(seconds):
            if seconds == 5 and not stopped:
                stopped.append(True)
                r.cancel_countdown()  # Sees the real lock the countdown holds.

        with patch.object(r.time, 'sleep', wait):
            self.assertEqual(self.updater(), [])
        self.assertIn('during the countdown', self.result())
        self.assertFalse(r.read_record('auto-update-state.json')['counting'])
        self.assertFalse((r.SETTINGS.parent / r.COUNTDOWN_CANCEL).exists())
        with patch.object(r, 'cancel_countdown') as cancel, patch.object(r, 'control'):
            self.root('stop')
        cancel.assert_called_once_with()

    # The countdown.
    def test_no_one_is_warned_while_another_operation_runs(self):
        self.schedule('warn')
        self.game['Players'] = 2
        with open(r.LOCK, 'a') as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            for _ in range(3):
                self.assertEqual(self.updater(), [])
        self.assertEqual(self.said, [])

    def test_the_countdown_holds_the_lock_and_can_be_switched_off(self):
        self.schedule('warn')
        self.game['Players'] = 2
        held = []

        def minute(seconds):
            with open(r.LOCK, 'a') as other:
                try:
                    fcntl.flock(other, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    held.append(False)
                except BlockingIOError:
                    held.append(True)
            if len(held) == 3:
                self.root('auto-update', 'off')

        with patch.object(r.time, 'sleep', minute):
            self.assertEqual(self.updater(), [])
        self.assertEqual(held, [True] * 12)  # Noticed at the end of the first minute.
        self.assertIn('during the countdown', self.result())

    # A half restore after a start was refused.
    def test_undo_works_after_a_refused_start_left_the_service_failed(self):
        plugins = self.half_restore(1)
        states = ['failed']
        real = self.fake_run

        def run(*args, **kwargs):
            if args[:2] == ('systemctl', 'show'):
                return SimpleNamespace(stdout=states[0])
            if args[:2] == ('systemctl', 'reset-failed'):
                states[0] = 'inactive'
            return real(*args, **kwargs)

        with patch.object(r, 'run', run), patch.object(r, 'drop_privileges'), \
                self.answer('UNDO RESTORE rustserver'):
            self.root('restore', 'undo')
        self.assertIn(('systemctl', 'reset-failed', r.UNIT), self.calls)
        self.assertEqual((plugins / 'Old.cs').read_text(), 'newer')
        states[0] = 'failed'
        with patch.object(r, 'run', run), self.assertRaisesRegex(ValueError, 'reset-failed'):
            self.root('backup')

    def test_a_scheduled_wipe_retries_the_next_map_and_reports_when_it_gives_up(self):
        self.listen()
        now = datetime.datetime.now(datetime.timezone.utc)
        c = self.configs['default']
        r.save_plan(dict(days=1, first=now.date().isoformat(), time=f'{now:%H:%M}', zone='UTC', scope='map',
                         restart=True, enabled=True, last='', server=r.plan_world(c)))
        step = ('next', dict(c, mapurl='https://maps.example.test/next.map'))

        def due(*outcomes):
            r.save_plan(dict(json.loads((r.SETTINGS.parent / 'wipe.json').read_text()), last=''))
            self.sent.clear()
            with patch.object(r, 'clock', return_value=now), patch.object(r, 'rotation_step', return_value=step), \
                    patch.object(r, 'run', return_value=SimpleNamespace(stdout='inactive')), \
                    patch.object(r, 'check_next_map', side_effect=list(outcomes)) as check, \
                    patch.object(r, 'child_status', return_value=0), patch.object(r, 'commit_rotation'):
                r.run_due(c)
            return check.call_count

        self.assertEqual(due(ValueError('down'), None), 2)
        self.assertEqual(self.sent, ['wipe-done'])
        with self.assertRaises(ValueError):
            due(*[ValueError('down')] * 3)
        self.assertEqual(self.sent, ['wipe-skipped'])

        self.sent.clear()
        r.save_plan(dict(json.loads((r.SETTINGS.parent / 'wipe.json').read_text()), last=''))
        with patch.object(r, 'clock', return_value=now), patch.object(r, 'rotation_step', return_value=None), \
                patch.object(r, 'save_pattern', side_effect=ValueError('no saves')), \
                patch.object(r, 'run', return_value=SimpleNamespace(stdout='inactive')), \
                self.assertRaisesRegex(ValueError, 'no saves'):
            r.run_due(c)
        self.assertEqual(self.sent, ['wipe-failed'])

    # A restore cut off part way.
    def half_restore(self, moves_done):
        """Start a restore that dies after `moves_done` plugin moves, as a power cut would."""
        plugins = r.GAME / 'oxide/plugins'
        plugins.mkdir(parents=True)
        (plugins / 'Old.cs').write_text('old')
        r.write_record(r.GAME, dict(name='oxide'))
        identity = 'rustserver'
        name = r.backup(identity)
        (plugins / 'Old.cs').write_text('newer')
        (r.GAME / 'server' / identity / 'world.sav').write_text('newer world')

        class PowerCut(BaseException):
            pass

        def die(moves):
            for source, destination in moves[:moves_done]:
                destination.parent.mkdir(parents=True, exist_ok=True)
                source.rename(destination)
            raise PowerCut

        with patch.object(r, 'move_all', die), patch.object(r, 'undo_restore', side_effect=PowerCut), \
                self.answer('y', 'RESTORE ' + identity), self.assertRaises(PowerCut):
            r.restore(identity, name)
        return plugins

    def test_restore_undo_is_confirmed_and_a_half_restored_server_is_not_started(self):
        plugins = self.half_restore(1)
        c = self.configs['default']
        with patch.object(r, 'conflicts'), self.assertRaises(SystemExit) as stopped:
            r.serve(c, None)
        self.assertEqual(stopped.exception.code, 75)
        with patch.object(r, 'drop_privileges'):
            with self.answer('no'), self.assertRaisesRegex(ValueError, 'Cancelled'):
                r.offline(c, 'restore', ('undo',))
            self.assertTrue((r.HOME / r.RESTORE_JOURNAL).is_file())
            with self.answer('UNDO RESTORE rustserver'):
                r.offline(c, 'restore', ('undo',))
        self.assertEqual((plugins / 'Old.cs').read_text(), 'newer')

    def test_an_interrupted_restore_is_noticed_blocks_changes_and_is_undone(self):
        for moves_done in (0, 1, 2):
            with self.subTest(moves_done=moves_done):
                plugins = self.half_restore(moves_done)
                self.assertTrue((r.HOME / r.RESTORE_JOURNAL).is_file())
                for action in ('start', 'backup', 'update', 'wipe', 'rename'):
                    with self.assertRaisesRegex(ValueError, 'restore undo'):
                        r.refuse_unfinished(action)
                r.refuse_unfinished('status')
                r.refuse_unfinished('restore')
                with self.assertRaisesRegex(ValueError, 'restore undo'):
                    r.restore('rustserver', 'x')
                self.assertIn(('FAIL', 'Restore'), [row[:2] for row in r.checks()])
                r.undo_restore()
                self.assertEqual((plugins / 'Old.cs').read_text(), 'newer')
                self.assertEqual((r.GAME / 'server/rustserver/world.sav').read_text(), 'newer world')
                self.assertFalse((r.HOME / r.RESTORE_JOURNAL).exists())
                r.shutil.rmtree(r.GAME / 'oxide')
