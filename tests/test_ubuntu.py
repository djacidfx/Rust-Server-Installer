import os
from pathlib import Path
import subprocess
import sys
import tempfile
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
                               BACKUPS=home / 'backups', SETTINGS=home / 'settings.json')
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
            with patch('builtins.input', side_effect=['17', '']):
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
