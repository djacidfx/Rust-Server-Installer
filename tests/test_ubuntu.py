# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
import contextlib
import datetime
import fcntl
import io
import itertools
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
from types import SimpleNamespace
import unittest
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
        with patch.object(os, 'execv') as launch, (r.HOME / 'lock').open('w') as lock:
            r.serve(self.c, lock)
            launch.assert_called_once()
        name = next(r.BACKUPS.iterdir()).name
        r.verify('rustserver', name)
        with patch.object(os, 'execv') as launch, patch.object(r, 'backup', side_effect=OSError):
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
        with patch.object(os, 'execv') as launch, (r.HOME / 'lock').open('w') as lock:
            r.serve(self.c, lock)
            args = launch.call_args.args[1]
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
            with patch('builtins.input', side_effect=[str(support), '']):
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
        with patch.object(os, 'execv'), (r.HOME / 'lock-test').open('w') as lock:
            (r.SETTINGS.with_name('backup-before-start')).touch()
            r.serve(c, lock)
        with self.answer('', 'Renamed', '', '', 'APPLY'), patch.object(r, 'run') as run:
            run.return_value.stdout = 'inactive\n'
            r.edit_settings(c)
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
        with patch.object(os, 'execv') as launch, self.assertRaises(ValueError):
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

    def test_scheduled_and_manual_backups_apply_retention(self):
        r.select('second')
        self.keep('3')
        with self.as_account():
            for action in ('backup', 'scheduled', 'backup', 'scheduled'):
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
        for _ in range(5):
            r.backup('second')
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
                                                   names[-1], newest, future]))
        self.assertTrue((r.BACKUPS / '.partial-20250101-000000-00000000').is_dir())
        self.assertIn('damaged or unverifiable snapshot ' + damaged, self.output.getvalue())

    def test_newest_survives_a_clock_set_back(self):
        r.select('second')
        for name in ('20990101-000000-00000001', '20990101-000000-00000002', '20990101-000000-00000003'):
            shutil.copytree(r.BACKUPS / self.snapshots()[0], r.BACKUPS / name)
        self.keep('3')
        r.backup('second', prune=True)
        self.assertEqual(sum(n.startswith('2026') for n in self.snapshots()), 1)
        self.assertEqual(len(self.snapshots()), 3)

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
        self.keep('3')
        r.SETTINGS.with_name('backup-before-start').touch()
        return self.snapshots()

    def launch(self, c=None):
        with patch.object(os, 'execv') as execv, patch.object(r, 'available'), (r.HOME / '.lock').open('a') as lock:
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
        with patch.object(os, 'execv') as execv:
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

    def test_wait_status_is_elapsed_time_only(self):
        status = r.wait_status(65.9)
        self.assertEqual(status, '[INFO] SteamCMD is working: 1 min 05 s elapsed')
        self.assertLess(len(r.wait_status(7200)), 80)

    def test_menu_entries_are_unique_and_grouped(self):
        actions = [action for _, action, _, _ in r.MENU]
        self.assertEqual(len(actions), len(set(actions)))
        groups = [group for group, _, _, _ in r.MENU]
        self.assertEqual(list(dict.fromkeys(groups)), ['SERVER', 'ADMIN', 'MAINTENANCE', 'INFORMATION'])
        self.assertEqual(len(dict.fromkeys(groups)), sum(a != b for a, b in zip([None] + groups, groups)))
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
        for words in (r.PRODUCT, 'Copyright (C) 2026 WildCat Studio', 'GPL-3.0-only', 'no warranty',
                      str(self.home / 'LICENSE'), 'THIRD_PARTY.md:', r.SITE, 'unlock nothing'):
            self.assertIn(words, text)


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
        # A template that was never installed stays absent.
        self.assertFalse((unit.parent / 'rust-dedicated@.service').exists())
        self.assertEqual((kept / 'settings.json').read_text(), '{"saved": true}')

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
