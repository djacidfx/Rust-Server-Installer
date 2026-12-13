#!/usr/bin/python3 -I
"""Control vanilla instances, one per invocation. Only system operations run as root."""
import ctypes
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo, available_timezones
import contextlib
import fcntl
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import secrets
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time

CONFIG = Path('/etc/rust-dedicated')
DEFAULT_HOME = Path('/opt/rustserver')
INSTANCES = Path('/opt/rustserver-instances')
RUN = Path('/run')
# The selected instance. These values describe the original installation until select() runs.
NAME = 'default'
ACCOUNT = 'rustserver'
HOME = DEFAULT_HOME
GAME = HOME / 'game'
BACKUPS = HOME / 'backups'
UNIT = 'rust-dedicated.service'
BACKUP_UNIT = 'rust-offline-backup'
WIPE_UNIT = 'rust-wipe'
LOCK = RUN / 'rust-dedicated-control.lock'
SETTINGS = CONFIG / 'settings.json'
INSTANCE_NAME = r'[a-z](?:[a-z0-9-]{0,22}[a-z0-9])?'
RESERVED_NAMES = r'default|rustserver|con|prn|aux|nul|com[0-9]|lpt[0-9]'
SNAPSHOT = r'[0-9]{8}-[0-9]{6}-[a-f0-9]{8}'
SNAPSHOT_FILES = {'manifest.json', 'settings.json'}
KEEP_MINIMUM = 3
SECRET_WARNING = ('Snapshots contain private credentials, administrator roles and player data. '
                  'Keep every copy on storage only you control.')
STEAM = '/usr/games/steamcmd'
FIELDS = {
    'identity': ('Save folder name', 'rustserver', r'[a-zA-Z0-9][a-zA-Z0-9_-]{0,31}'),
    'hostname': ('Name players see', 'My Rust Server', r'[\w][\w .,!()-]{0,79}'),
    'description': ('Short description for players', 'Welcome to our Rust server', r'[\w][\w .,!()-]{0,119}'),
    'ip': ('127.0.0.1 for this PC or 0.0.0.0 to allow network play', '127.0.0.1', r'127\.0\.0\.1|0\.0\.0\.0'),
    'branch': ('Build (staging is experimental)', 'stable', 'stable|staging'),
    'seed': ('Map seed', '1337', (1, 2147483647)),
    'worldsize': ('Map size', '3500', (1000, 6000)),
    'maxplayers': ('Player limit', '50', (1, 500)),
    'port': ('Game UDP', '28015', (1024, 65535)),
    'queryport': ('Server list UDP', '28017', (1024, 65535)),
    'rcon': ('Local administration TCP', '28016', (1024, 65535)),
    'owner': ('Owner Steam64 ID (optional)', '', r'(?:[0-9]{17})?'),
}
PORTS = ('port', 'queryport', 'rcon')

# Terminal presentation. Nothing here decides what the manager does or claims a result it did not get.
# Read once at start, because maintenance later clears the environment.
UI_PLAIN = bool(os.environ.get('WILDCAT_PLAIN'))
UI_NO_COLOUR = bool(os.environ.get('NO_COLOR')) or os.environ.get('TERM') == 'dumb'
COLOURS = {'brand': '33', 'info': '36', 'good': '32', 'danger': '31', 'quiet': '90'}
BANNER = (' _____________________________________________________________',
          '|#|                                                       |#|',
          '|#|    /\\_/\\      W I L D C A T   S T U D I O            |#|',
          '|#|   ( x.o )     R U S T   S E R V E R   C R E W        |#|',
          '|#|    > ^ <      salvaged, bolted down, kept running    |#|',
          '|#|_______________________________________________________|#|')
QUIPS = ('Somewhere a naked survivor is already planning to raid this box.',
         'Large download ahead. Good time to argue about which monument is best.',
         'No helicopters were provoked in the making of this step.',
         'If this were a furnace you would have metal fragments by now.',
         'Your future players have not yet lost a single door. Enjoy it.',
         'Rocks first, sulfur later, patience always.')
# Group, action and one-line help. The menu numbers follow this order.
MENU = (
    ('SERVER', 'start', 'Start the server and wait until it is listening'),
    ('SERVER', 'stop', 'Wait for a new world save, then stop'),
    ('SERVER', 'restart', 'Stop with a confirmed save, then start again'),
    ('SERVER', 'status', 'Service state, ports, disk space and memory'),
    ('SERVER', 'logs', 'Follow the server log. Ctrl+C returns'),
    ('BACKUPS', 'backup', "Make a verified copy of this server's saves and settings"),
    ('BACKUPS', 'snapshots', 'List backups'),
    ('BACKUPS', 'verify', 'Check that a backup is complete and undamaged'),
    ('BACKUPS', 'restore', 'Replace the current world with a backup. Destructive'),
    ('BACKUPS', 'export', 'Copy a backup to another folder or drive'),
    ('BACKUPS', 'import', 'Bring an exported backup back into this server'),
    ('BACKUPS', 'retention', 'Choose how many backups to keep'),
    ('BACKUPS', 'resume-pruning', 'Allow old backups to be removed again after a bad stop'),
    ('UPDATES', 'check', 'Compare the installed build with Steam'),
    ('UPDATES', 'update', 'Download and switch to the current build. Saves are backed up first'),
    ('UPDATES', 'rollback', 'Return to the previous installation and its older saves. Destructive'),
    ('UPDATES', 'wipe', 'Reset the world, learned blueprints or both. Destructive'),
    ('UPDATES', 'wipes', 'Plan automatic wipes'),
    ('PLAYERS', 'admins', 'List owners and moderators'),
    ('PLAYERS', 'admin', 'Add an owner (full control) or moderator'),
    ('PLAYERS', 'remove', 'Remove an owner or moderator'),
    ('PLAYERS', 'edit', 'Change name, description, player limit or address'),
    ('PLAYERS', 'startup', 'Start the server when the computer starts'),
    ('PLAYERS', 'schedule', 'Back up daily while the server is stopped'),
    ('TOOLS', 'instances', 'Show every server on this computer'),
    ('TOOLS', 'launchers', 'Create the command shortcuts again'),
    ('HELP', 'Help', 'What to do first, and where to read more'),
    ('HELP', 'Open Administrator Handbook', 'Open the offline handbook'),
    ('HELP', 'Support WildCat Studio', 'Optional donation. Every feature stays free'),
)


def ui_plain():
    return UI_PLAIN or not sys.stdout.isatty()


def paint(text, colour):
    # Colour is extra: every message also carries a text tag.
    if ui_plain() or UI_NO_COLOUR or not colour:
        return text
    return f'\033[{COLOURS[colour]}m{text}\033[0m'


def say(tag, text, colour):
    print(paint(f'[{tag}] {text}', colour), flush=True)


def banner():
    if not ui_plain() and shutil.get_terminal_size().columns >= 64:
        print(paint('\n'.join(BANNER), 'brand'))


def screen(title, danger=False):
    if ui_plain():
        print(f'== {title} ==', flush=True)
        return
    rule = '=' * min(63, shutil.get_terminal_size().columns - 1)
    print(paint(f'{rule}\n  {title}\n{rule}', 'danger' if danger else 'brand'), flush=True)


def quip():
    # Flavour text for long waits. It never states progress or success.
    if not ui_plain():
        print(paint('  ' + secrets.choice(QUIPS), 'quiet'), flush=True)


def download_status(folder, seconds):
    """What is really on disk so far, or None when it cannot be read."""
    total = 0
    try:
        for parent, _, names in os.walk(folder, onerror=None):
            for name in names:
                with contextlib.suppress(OSError):
                    total += os.lstat(os.path.join(parent, name)).st_size
        if not os.path.isdir(folder):
            return None
    except OSError:
        return None
    return f'{total / 1024**3:.1f} GB on disk, {int(seconds) // 60} min {int(seconds) % 60:02} s elapsed'


@contextlib.contextmanager
def download_progress(folder):
    # Watches the folder SteamCMD is filling, so the download itself is unchanged.
    done = threading.Event()

    def watch():
        started, shown = time.monotonic(), False
        while not done.wait(3):
            status = download_status(folder, time.monotonic() - started)
            if status:
                shown = True
                print(f'\r[INFO] SteamCMD is working: {status}   ', end='', flush=True)
        if shown:
            print()

    worker = threading.Thread(target=watch, daemon=True) if not ui_plain() else None
    if worker:
        worker.start()
    try:
        yield
    finally:
        done.set()
        if worker:
            worker.join()


def small_text(path):
    # The dashboard runs as root and reads files the server account owns: no links, no special files.
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, 'rb') as stream:
        require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), 'Not a file.')
        return stream.read(65536).decode('utf-8', 'replace')


def dashboard(c):
    # Every value is read from this installation when shown. Anything unreadable says unknown.
    def build():
        found = re.search(r'"buildid"\s+"([0-9]+)"', small_text(GAME / 'steamapps/appmanifest_258550.acf'))
        return f'{found[1]} ({c["branch"]})' if found else None

    def last_backup():
        if not BACKUPS.exists():
            return 'none'
        names = sorted(item.name for item in BACKUPS.iterdir() if re.fullmatch(SNAPSHOT, item.name))
        if not names:
            return 'none'
        day, clock = names[-1].split('-')[:2]
        return f'{day[:4]}-{day[4:6]}-{day[6:]} {clock[:2]}:{clock[2:4]}'

    def auto_wipe():
        path = SETTINGS.parent / 'wipe.json'
        if not path.exists():
            return 'off'
        plan = json.loads(small_text(path))
        every = 'month' if plan['days'] == 0 else f'{plan["days"]} days'
        return f'{plan["scope"]} at {plan["time"]} {plan["zone"]}, every {every}' if plan['enabled'] else 'paused'

    rows = (('Server', lambda: f'{c["hostname"]} ({c["identity"]}), instance {NAME}'),
            ('State', lambda: unit_state(UNIT)),
            ('World', lambda: f'procedural, seed {c["seed"]}, size {c["worldsize"]}'),
            ('Build', build),
            ('Ports', lambda: f'game {c["port"]}/UDP, query {c["queryport"]}/UDP, address {c["ip"]}'),
            ('Last backup', last_backup),
            ('Free disk', lambda: f'{shutil.disk_usage(HOME).free >> 30} GiB'),
            ('Auto wipe', auto_wipe))
    for label, read in rows:
        try:
            value = read()
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
            value = None
        print(f'  {label:<12}{value or "unknown"}')


def show_menu():
    # A compact grid keeps the status summary on screen. ?number shows what an item does.
    short = {'Help': 'help', 'Open Administrator Handbook': 'handbook', 'Support WildCat Studio': 'support'}
    columns = max(1, (shutil.get_terminal_size().columns - 10) // 21)
    groups = {}
    for number, (group, action, _) in enumerate(MENU, 1):
        groups.setdefault(group, []).append(f'[{number:2}] {short.get(action, action):<16}')
    for group, cells in groups.items():
        for start in range(0, len(cells), columns):
            title = paint(f'{group:<10}', 'brand') if start == 0 else ' ' * 10
            print(title + ''.join(cells[start:start + columns]).rstrip())


def require(ok, message):
    if not ok:
        raise ValueError(message)


def valid(key, value):
    if not isinstance(value, str):
        return False
    rule = FIELDS[key][2]
    if isinstance(rule, tuple):
        return bool(re.fullmatch('[1-9][0-9]{0,9}', value)) and rule[0] <= int(value) <= rule[1]
    if key == 'owner' and value:
        return bool(re.fullmatch('[0-9]{17}', value)) and 76561197960265729 <= int(value) <= 76561202255233023
    return bool(re.fullmatch(rule, value))


def instance_name(name):
    return bool(re.fullmatch(INSTANCE_NAME, name)) and not re.fullmatch(RESERVED_NAMES, name)


def layout(name):
    require(name == 'default' or instance_name(name),
            'Invalid instance name. Use 1-24 lowercase letters, digits or inner hyphens, starting with a letter.')
    default = name == 'default'
    home = DEFAULT_HOME if default else INSTANCES / name
    config = CONFIG if default else CONFIG / 'instances' / name
    suffix = '' if default else '@' + name
    return dict(NAME=name, ACCOUNT='rustserver' if default else 'rust-' + name, HOME=home,
                GAME=home / 'game', BACKUPS=home / 'backups', SETTINGS=config / 'settings.json',
                UNIT=f'rust-dedicated{suffix}.service', BACKUP_UNIT='rust-offline-backup' + suffix,
                WIPE_UNIT='rust-wipe' + suffix,
                LOCK=RUN / ('rust-dedicated-control' + ('' if default else '-' + name) + '.lock'))


def select(name):
    globals().update(layout(name))


def prefix():
    return [] if NAME == 'default' else ['--instance', NAME]


def command():
    return ' '.join(['sudo rustctl', *prefix()])


def read_settings(path):
    c = json.loads(path.read_text())
    require(isinstance(c, dict) and isinstance(c.get('launch', True), bool), 'Invalid settings file.')
    for k in ('description', 'ip'):
        c.setdefault(k, FIELDS[k][1])
    require(all(valid(k, c[k]) for k in FIELDS) and len({c[k] for k in PORTS}) == 3,
            'Invalid installation settings.')
    return c


def registered():
    names = ['default'] if (CONFIG / 'settings.json').is_file() else []
    folder = CONFIG / 'instances'
    if os.path.lexists(folder):
        require(folder.is_dir() and not folder.is_symlink(), 'Unexpected instance registry.')
        for item in sorted(folder.iterdir()):
            require(instance_name(item.name) and item.is_dir() and not item.is_symlink(),
                    f'Unexpected entry in the instance registry: {item}')
            if os.path.lexists(item / 'settings.json'):
                names.append(item.name)
    return names


def conflicts(c):
    """Refuse identities, ports or folders shared with any other instance, running or not."""
    require(not HOME.is_symlink(), 'Linked installation path refused.')
    for name in registered():
        if name == NAME:
            continue
        other = layout(name)
        settings = read_settings(other['SETTINGS'])
        require(settings['identity'].lower() != c['identity'].lower(),
                f"Save folder name {c['identity']} already belongs to instance {name}.")
        shared = sorted({c[k] for k in PORTS} & {settings[k] for k in PORTS})
        require(not shared, f"Port {', '.join(shared)} already belongs to instance {name}.")
        mine, theirs = Path(os.path.realpath(HOME)), Path(os.path.realpath(other['HOME']))
        require(mine != theirs and mine not in theirs.parents and theirs not in mine.parents,
                f'Server folder overlaps instance {name}.')


def unit_state(unit):
    result = subprocess.run(['systemctl', 'show', '-p', 'ActiveState', '--value', unit],
                            capture_output=True, text=True)
    return result.stdout.strip() or 'unknown'


def show_instances():
    names = registered()
    for i, name in enumerate(names, 1):
        item = layout(name)
        identity = read_settings(item['SETTINGS'])['identity']
        print(f"[{i}] {name} | identity {identity} | path {item['HOME']} | {unit_state(item['UNIT'])}")
    return names


def choose():
    names = show_instances()
    choice = input('Select a server number or Enter to exit: ').strip()
    if choice not in map(str, range(1, len(names) + 1)):
        return None
    return names[int(choice) - 1]


def available(c):
    require(len({c[k] for k in PORTS}) == 3, 'Choose three different ports.')
    for key in PORTS:
        tcp = key == 'rcon'
        with socket.socket(type=socket.SOCK_STREAM if tcp else socket.SOCK_DGRAM) as sock:
            sock.bind(('127.0.0.1' if tcp else '', int(c[key])))


SITE = 'https://wildcatstudio.us/'
SUPPORT = SITE + 'support/'
PRODUCT = 'WildCat Studio | Rust Server Installer | Development preview 1'


HANDBOOK = 'Rust_Server_Administrator_Handbook.html'


def handbook():
    path = Path(__file__).resolve().parents[1] / HANDBOOK
    if not path.is_file():
        path = CONFIG / HANDBOOK
    if not path.is_file() or path.is_symlink():
        print('The offline handbook is in the complete installer package. Online guides:', SITE)
        return
    print('For a headless server, copy this HTML file to your computer and open it in a browser.')
    visit(str(path))


def launchers():
    folder = SETTINGS.parent / 'commands'
    require(not folder.is_symlink(), 'Linked command directory refused.')
    if not folder.exists():
        folder.mkdir()
        folder.chmod(0o755)
    require(folder.stat().st_uid == os.getuid() and not folder.stat().st_mode & 0o022,
            'Unexpected command directory permissions.')
    actions = dict(Start='start', Stop='stop', Restart='restart', Update='update', Backup='backup',
                   Restore='restore', Wipe='wipe', Configure='edit', Open='menu')
    for name, action in actions.items():
        path = folder / (name + ('ServerManager' if name == 'Open' else 'Server') + '.sh')
        words = ' '.join([*prefix(), action])
        script = f'#!/bin/sh\nexec /usr/bin/sudo /usr/local/bin/rustctl {words}\n'
        require(not path.is_symlink(), 'Linked command refused.')
        if path.exists():
            require(path.is_file() and path.read_text() == script and path.stat().st_mode & 0o777 == 0o755,
                    f'Preserving unexpected command {path}')
            continue
        with path.open('x') as out:
            out.write(script)
            os.fchmod(out.fileno(), 0o755)
    print('Management scripts:', folder)


def visit(url):
    require(url in (SITE, SUPPORT, str(CONFIG / HANDBOOK), str(Path(__file__).resolve().parents[1] / HANDBOOK)), 'Unexpected destination.')
    print(url)
    desktop = os.getenv('DISPLAY') or os.getenv('WAYLAND_DISPLAY')
    opener = shutil.which('xdg-open')
    if desktop and opener and not (os.getenv('SSH_CONNECTION') or os.getenv('SSH_TTY')):
        args = [opener, url]
        if os.getuid() == 0:
            uid = os.getenv('SUDO_UID', '')
            if uid.isdecimal() and int(uid) > 0:
                args = ['/usr/sbin/runuser', '-u', pwd.getpwuid(int(uid)).pw_name, '--', *args]
            else:
                args = []
        if args:
            try:
                run(*args, timeout=8, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return
            except (OSError, subprocess.SubprocessError):
                pass
    print('Open this link on another computer or your phone.')


def support_prompt(success):
    if not (success and sys.stdin.isatty() and sys.stdout.isatty()):
        return
    print('Thank you for installing Rust Server Installer by WildCat Studio.')
    print('All features are free. Voluntary donations support maintenance and compatibility.')
    print('[1] Support WildCat Studio  [2] Visit website  [3] Continue without donating')
    try:
        choice = input('Select [3] ').strip()
        if choice in ('1', '2'):
            visit(SUPPORT if choice == '1' else SITE)
    except (EOFError, KeyboardInterrupt, OSError, KeyError):
        print('Continuing.')


def welcome():
    banner()
    print(PRODUCT, 'Ubuntu x86-64', SITE)
    print('Free setup for a dedicated game server. Plan for a large download and extra disk space.')
    while True:
        choice = input('[1] Install  [2] Manage  [3] Help  [4] Exit  [5] Open Administrator Handbook [1] ').strip()
        if choice in ('', '1'):
            return True
        if choice == '2':
            if Path('/usr/local/bin/rustctl').is_file() and SETTINGS.is_file():
                run('/usr/local/bin/rustctl', 'menu')
            else:
                print('No managed installation found.')
            return False
        if choice == '5':
            handbook()
            continue
        if choice == '4':
            return False
        print('Use Quick Start for a local server. See ubuntu/README.md for networking and recovery.')


def menu(c):
    banner()
    while True:
        print(PRODUCT, '|', GAME)
        dashboard(c)
        show_menu()
        try:
            choice = input('Number, ?number for help, or Enter to exit: ').strip()
            if not choice:
                return
            if choice.lstrip('?') not in map(str, range(1, len(MENU) + 1)) or choice.startswith('??'):
                continue
            _, action, text = MENU[int(choice.lstrip('?')) - 1]
            if choice.startswith('?'):
                say('INFO', f'{action}: {text}.', 'info')
                continue
            args = []
            if action == 'Support WildCat Studio':
                visit(SUPPORT)
                continue
            if action == 'Open Administrator Handbook':
                handbook()
                continue
            if action == 'Help':
                say('INFO', 'First time: start, wait until it is listening, then join from Rust.', 'info')
                say('INFO', 'Stop before maintenance. Verify backups before restore. Type ?number for one item.', 'info')
                print('Guide: ubuntu/README.md in the installer folder, or', SITE)
                continue
            if action in ('restore', 'verify', 'export'):
                run('/usr/local/bin/rustctl', *prefix(), 'snapshots')
                args = [input('Snapshot ID: ').strip()]
                if action == 'export':
                    args.append(input('Existing destination directory (full path): ').strip())
            elif action == 'import':
                args = [input('Exported snapshot folder (full path): ').strip()]
            elif action == 'admin':
                args = [input('Full control (ownerid) or limited role (moderatorid): '), input('Steam64 ID: ')]
            elif action == 'remove':
                args = [input('Steam64 ID to remove: ')]
            elif action == 'wipe':
                args = [input('Reset map, blueprints or both: ')]
            run('/usr/local/bin/rustctl', *prefix(), action, *args)
            if action == 'edit':
                c = json.loads(SETTINGS.read_text())
        except (KeyboardInterrupt, subprocess.CalledProcessError, OSError):
            print('Returned to management.')
        except EOFError:
            return


def snapshot_list():
    if not BACKUPS.exists():
        print('No snapshots yet.')
        return
    require(not BACKUPS.is_symlink(), 'Unexpected backup path.')
    for item in sorted(BACKUPS.iterdir(), reverse=True):
        if re.fullmatch(SNAPSHOT, item.name) and not item.is_symlink():
            print(item.name, sum(p.stat().st_size for p in item.rglob('*')
                                 if not p.is_symlink() and p.is_file()), 'bytes. Verify before use.')


def roles(identity, remove=None):
    path = GAME / 'server' / identity / 'cfg' / 'users.cfg'
    require(path.is_file() and not path.is_symlink(), 'Expected a users.cfg file.')
    lines = path.read_bytes().splitlines(keepends=True)
    retained = []
    for line in lines:
        match = re.match(rb'^\s*(ownerid|moderatorid)\s+"?([0-9]{17})"?(?:\s|$)', line, re.I)
        if match:
            role, steam = (part.decode() for part in match.groups())
            print(role, steam)
            if steam == remove:
                continue
        retained.append(line)
    if remove is None:
        return
    require(len(retained) != len(lines), 'No matching role.')
    require(input(f'Type REMOVE {remove}: ') == f'REMOVE {remove}', 'Cancelled.')
    # restore refuses a copy that holds an edited server.cfg, so the safety copy would be useless.
    check_credentials(path.with_name('server.cfg'))
    backup(identity)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.writelines(retained)
    os.replace(out.name, path)


def wipe(c, scope, approved=False):
    require(scope in ('map', 'blueprints', 'both'), 'Choose map, blueprints or both.')
    identity = c['identity']
    live = GAME / 'server' / identity
    # restore refuses a copy that holds an edited server.cfg, so the safety copy would be useless.
    check_credentials(live / 'cfg/server.cfg')
    before = manifest(live)
    pattern = rf"proceduralmap\.{c['worldsize']}\.{c['seed']}\.[0-9]+\.sav(?:\.[0-9]+)?"
    bp = r'player\.blueprints\.[0-9]+\.db(?:-wal|-shm|-journal)?'
    targets = sorted(name for name, digest in before.items() if isinstance(digest, str)
                     and ((scope != 'blueprints' and re.fullmatch(pattern, name))
                          or (scope != 'map' and re.fullmatch(bp, name))))
    require(targets, 'No matching save files.')
    print('Reset world entities and/or learned blueprints. Terrain, other player data and roles stay.')
    for name in targets:
        print(live / name)
    phrase = f'WIPE {scope} {identity}'
    require(approved or input(f'Type {phrase}: ') == phrase, 'Cancelled.')
    backup(identity)
    stage = Path(tempfile.mkdtemp(dir=GAME, prefix='.wipe-')) / 'identity'
    checked_copy(live, stage, before)
    for name in targets:
        (stage / name).unlink()
    expected = {name: digest for name, digest in before.items() if name not in targets}
    require(manifest(stage) == expected and manifest(live) == before, 'Staging changed.')
    exchange(live, stage)
    if manifest(live) != expected:
        exchange(live, stage)
        raise ValueError('Verification failed. Original retained.')
    print('Reset verified. Previous identity retained in', stage)


def suggested():
    defaults = {key: field[1] for key, field in FIELDS.items()}
    if NAME == 'default':
        return defaults
    used = {read_settings(layout(n)['SETTINGS'])[k] for n in registered() for k in PORTS}
    defaults['identity'] = NAME
    for offset in range(10, 10000, 10):
        ports = {k: str(int(FIELDS[k][1]) + offset) for k in PORTS}
        if not used & set(ports.values()):
            return {**defaults, **ports}
    raise ValueError('No unused port block found.')


def wizard(dest):
    if NAME == 'default':
        if sys.stdin.isatty() and not welcome():
            return
    else:
        require(NAME not in registered() and not os.path.lexists(HOME),
                f'Instance {NAME} or its folder already exists. Nothing changed.')
        print(f'Additional instance {NAME} in {HOME}. Existing servers:')
        show_instances()
    defaults = suggested()
    free = shutil.disk_usage('/opt').free >> 30
    ram = os.sysconf('SC_PHYS_PAGES') * os.sysconf('SC_PAGE_SIZE') >> 30
    print(f'Vanilla procedural server. {free} GiB free, {ram} GiB RAM.')
    require(free >= 20, 'Free at least 20 GiB on /opt before installing.')
    if ram < 12:
        print('Low memory. Consider a smaller map and fewer players.')
    advanced = input('Advanced settings? Enter for Quick Start [y/N] ').lower() == 'y'
    c = {}
    for key, (label, _, rule) in FIELDS.items():
        value = default = defaults[key]
        if advanced or key in ('hostname', 'owner'):
            while True:
                value = input(f'{label} [{default}] ').strip() or default
                if valid(key, value):
                    break
                print('Invalid entry. Expected', rule)
        c[key] = value
    conflicts(c)
    available(c)
    print(json.dumps(c, indent=2, ensure_ascii=False))
    print('The game uses the selected IP. Steam query may listen on all interfaces.')
    print('Keep the firewall on. RCON is disabled. The reserved port is not opened.')
    print('A new world and application download need several GiB. The server runs under its own account.')
    if NAME == 'default':
        print('Adds i386, Ubuntu multiverse if needed, packages, rustserver account,')
        print('and systemd units. Downloads app 258550 to /opt/rustserver. Schedule disabled by default.')
    else:
        print(f'Adds account {ACCOUNT}, systemd unit {UNIT} and a separate download in {HOME}.')
        print('Updates the shared rustctl manager from this package. Schedules disabled by default.')
    print('SteamCMD package:', 'detected' if os.access(STEAM, os.X_OK) else 'installation required')
    if input('Type INSTALL to proceed: ') == 'INSTALL':
        try:
            with socket.create_connection(('archive.ubuntu.com', 443), timeout=8):
                pass
        except OSError as exc:
            raise ValueError('Cannot reach Ubuntu over HTTPS. Check internet and DNS before retrying.') from exc
        c['launch'] = not sys.stdin.isatty() or opt_in('Start the server after configuration?')
        dest.write_text(json.dumps(c))


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def download(c):
    require(not os.path.lexists(HOME / 'configured'), 'Already configured. No in-place updates.')
    require(not os.path.lexists(GAME / 'server'), 'Existing server data. Preserve it.')
    GAME.mkdir(exist_ok=True)
    require(not GAME.is_symlink(), 'Unexpected game directory link.')
    fetch(c, GAME)
    cfg = GAME / 'server' / c['identity'] / 'cfg'
    cfg.mkdir(parents=True)
    write_credentials(cfg / 'server.cfg')
    if c['owner']:
        add_admin(cfg, 'ownerid', c['owner'])
    (HOME / 'configured').touch(exist_ok=False)


def fetch(c, target):
    beta = ['-beta', 'staging'] if c['branch'] == 'staging' else []
    print('Downloading and validating Rust. This may take several minutes.', flush=True)
    quip()
    log = HOME / 'install.log'
    require(not log.is_symlink(), 'Unexpected installer log link.')
    with log.open('w') as out, download_progress(target):
        run(STEAM, '+force_install_dir', str(target), '+login', 'anonymous',
            '+app_update', '258550', *beta, 'validate', '+quit',
            stdout=out, stderr=subprocess.STDOUT, timeout=7200)
    require(re.search(r"Success! App '258550' (fully installed|already up to date)",
                      log.read_text(errors='replace')), 'Check install.log for Steam errors.')
    binary = target / 'RustDedicated'
    require(binary.is_file() and not binary.is_symlink() and os.access(binary, os.X_OK),
            'Missing executable RustDedicated.')
    with binary.open('rb') as stream:
        require(stream.read(5) == b'\x7fELF\x02', 'Expected a 64-bit ELF executable.')
    library = target / 'steamclient.so'
    require(library.is_file() and not library.is_symlink(), 'Missing bundled Steam runtime.')
    with library.open('rb') as stream:
        require(stream.read(5) == b'\x7fELF\x02', 'Invalid bundled Steam runtime.')
    require(not os.path.lexists(target / 'server'), 'Unexpected existing server data.')


def write_credentials(path):
    value = secrets.token_hex(32)
    with path.open('x') as out:
        print('rcon.password', json.dumps(value), file=out)


def check_credentials(path):
    require(path.is_file() and not path.is_symlink() and not path.stat().st_mode & 0o077,
            'Expected a private server.cfg.')
    key, _, value = path.read_text().partition(' ')
    require(key == 'rcon.password' and re.fullmatch(r'"[0-9a-f]{64}"\n', value),
            'Check protected server.cfg.')


def add_admin(cfg, role, steam):
    require(role in ('ownerid', 'moderatorid') and steam and valid('owner', steam),
            'Use ownerid or moderatorid and a Steam64 ID.')
    users = cfg / 'users.cfg'
    require(not users.is_symlink(), 'Unexpected users.cfg link.')
    previous = users.read_bytes() if users.exists() else b''
    for line in previous.decode('utf-8-sig').splitlines():
        parts = line.replace('"', '').split()
        if len(parts) >= 2 and parts[0].lower() in ('ownerid', 'moderatorid') and parts[1] == steam:
            require(parts[0].lower() == role, 'Already assigned another role.')
            return
    with tempfile.NamedTemporaryFile(dir=cfg, delete=False) as out:
        out.write(previous)
        if previous and not previous.endswith(b'\n'):
            out.write(b'\n')
        out.write(f'{role} {steam} "" ""\n'.encode())
    os.replace(out.name, users)


def serve(c, lock):
    require((HOME / 'configured').is_file(), 'Incomplete installation.')
    conflicts(c)
    cfg = GAME / 'server' / c['identity'] / 'cfg' / 'server.cfg'
    check_credentials(cfg)
    binary = GAME / 'RustDedicated'
    require(binary.is_file() and not binary.is_symlink() and os.access(binary, os.X_OK),
            'Missing executable RustDedicated.')
    clean = ended_cleanly()
    newest = backup(c['identity']) if SETTINGS.with_name('backup-before-start').exists() else None
    args = ['./RustDedicated', '-batchmode', '-nographics', '-logfile', '-',
            '+server.ip', c['ip'], '+app.port', '1-', '+server.saveinterval', '60',
            '+server.description', c['description'], '+server.level', 'Procedural Map', '+rcon.ip', '127.0.0.1',
            '+rcon.port', c['rcon'], '+rcon.web', '1']
    for key in ('identity', 'hostname', 'port', 'queryport', 'worldsize', 'maxplayers', 'seed'):
        args.extend(['+server.' + key, c[key]])
    os.environ['LD_LIBRARY_PATH'] = str(GAME)
    os.environ['SSL_CERT_FILE'] = '/etc/ssl/certs/ca-certificates.crt'
    os.set_inheritable(lock.fileno(), True)
    record_launch()
    # Pruning comes last, so a launch refused above never removes anything.
    if newest:
        try:
            available(c)
        except (OSError, ValueError):
            print('Retention skipped, nothing removed: a game port is already in use.')
        else:
            apply_retention(c['identity'], newest, clean)
    os.execv(args[0], args)


def manifest(root):
    require(root.is_dir() and not root.is_symlink(), 'Expected a real directory.')
    result = {}
    for path in root.iterdir():
        require(not path.is_symlink(), 'Backup refused a symbolic link.')
        if path.is_dir():
            result[path.name] = manifest(path)
        else:
            require(path.is_file(), 'Unsupported file in backup.')
            digest = hashlib.sha256()
            with path.open('rb') as stream:
                for block in iter(lambda: stream.read(1048576), b''):
                    digest.update(block)
            result[path.name] = digest.hexdigest()
    return result


def checked_copy(src, dest, expected):
    size = sum(p.stat().st_size for p in src.rglob('*') if p.is_file())
    require(shutil.disk_usage(dest.parent).free > size + 1024**3, 'Insufficient free space.')
    shutil.copytree(src, dest, symlinks=True)
    require(manifest(dest) == expected == manifest(src), 'Copy verification failed.')


def backup(identity, prune=False):
    src = GAME / 'server' / identity
    expected = manifest(src)
    require('server.cfg' in expected.get('cfg', {}), 'Missing server.cfg.')
    if prune:
        # A requested backup must be restorable. Safety copies are taken whatever state the settings are in,
        # so a good snapshot can still be restored over a damaged server.cfg.
        check_credentials(src / 'cfg/server.cfg')
    BACKUPS.mkdir(exist_ok=True)
    name = time.strftime('%Y%m%d-%H%M%S-') + secrets.token_hex(4)
    pending = BACKUPS / ('.partial-' + name)
    pending.mkdir()
    checked_copy(src, pending / identity, expected)
    (pending / 'manifest.json').write_text(json.dumps(expected))
    if SETTINGS.is_file() and not SETTINGS.is_symlink():
        # Kept beside the identity data, for rebuilding a lost host. It holds no passwords.
        (pending / 'settings.json').write_bytes(SETTINGS.read_bytes())
    pending.rename(BACKUPS / name)
    print('Verified local snapshot', name)
    if prune:
        apply_retention(identity, name)
    return name


def verify(identity, name):
    require(re.fullmatch(SNAPSHOT, name), 'Invalid snapshot ID.')
    folder = BACKUPS / name
    require(not folder.is_symlink() and not (folder / 'manifest.json').is_symlink(), 'Unexpected link.')
    expected = json.loads((folder / 'manifest.json').read_text())
    require(manifest(folder / identity) == expected and 'server.cfg' in expected.get('cfg', {}),
            'Snapshot failed verification.')
    return folder / identity, expected


def retention():
    path = SETTINGS.with_name('retention')
    if not os.path.lexists(path):
        return None
    require(path.is_file() and not path.is_symlink(), 'Unexpected retention setting.')
    value = path.read_text().strip()
    require(re.fullmatch('[1-9][0-9]{0,3}', value) and int(value) >= KEEP_MINIMUM, 'Invalid retention setting.')
    return int(value)


# Written at each launch and removed only by a stop with a confirmed save, or by the operator.
def unclean_marker():
    return HOME / 'unclean-run'


def ended_cleanly():
    return not os.path.lexists(unclean_marker())


def record_launch():
    fd = os.open(unclean_marker(), os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)
    directory = os.open(HOME, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


def pruning_paused():
    return ('the last run did not end with a confirmed save. Check the world, then complete a normal run '
            f'ended by {command()} stop, or run {command()} resume-pruning.')


def apply_retention(identity, newest, clean=None):
    """Run only after `newest` verified. Anything doubtful is kept.

    `clean` describes the run before this backup; by default the marker is read now.
    """
    try:
        keep = retention()
    except (OSError, ValueError) as error:
        print('Retention skipped, nothing removed:', error)
        return
    if keep is None:
        return
    if not (ended_cleanly() if clean is None else clean):
        print('Retention skipped, nothing removed:', pruning_paused())
        return
    kept = 1
    for item in sorted(BACKUPS.iterdir(), key=lambda p: p.name, reverse=True):
        if item.name == newest:
            continue
        if not re.fullmatch(SNAPSHOT, item.name):
            print('Retention kept unrecognized or incomplete entry', item)
            continue
        try:
            require(not item.is_symlink() and set(os.listdir(item)) <= SNAPSHOT_FILES | {identity},
                    'Unexpected contents.')
            check_credentials(verify(identity, item.name)[0] / 'cfg/server.cfg')
        except Exception:
            print('Retention kept damaged or unverifiable snapshot', item.name)
            continue
        if kept < keep:
            kept += 1
            continue
        try:
            doomed = BACKUPS / ('.pruning-' + item.name)
            item.rename(doomed)
            shutil.rmtree(doomed)
            print('Retention removed verified snapshot', item.name)
        except OSError as error:
            print('Retention could not remove', item.name, error)


def set_retention(c):
    path = SETTINGS.with_name('retention')
    try:
        current = retention() or 'keep everything'
    except ValueError:
        current = 'invalid, nothing is removed'
    print('Snapshot retention:', current)
    print('Applies after manual, daily and before-launch backups. Damaged or incomplete copies are never removed.')
    if not ended_cleanly():
        print('Pruning is paused:', pruning_paused())
    value = input(f'Newest verified snapshots to keep ({KEEP_MINIMUM} or more), off, or Enter to cancel: ').strip()
    if not value:
        return
    if value == 'off':
        require(input('Type KEEP ALL to confirm: ') == 'KEEP ALL', 'Cancelled.')
        path.unlink(missing_ok=True)
        return
    require(re.fullmatch('[1-9][0-9]{0,3}', value) and int(value) >= KEEP_MINIMUM,
            f'Choose {KEEP_MINIMUM} to 9999.')
    phrase = f"KEEP {value} {c['identity']}"
    print('Older verified snapshots, including earlier safety copies, will be permanently deleted.')
    require(input(f'Type {phrase} to confirm: ') == phrase, 'Cancelled.')
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.write((value + '\n').encode())
    os.chmod(out.name, 0o644)
    os.replace(out.name, path)


# Export and import run as root so they can reach an owner's disk. Every step below a
# starting folder goes through a directory descriptor, so no link is ever followed.
def open_dir(path, parent=None):
    return os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)


def own(fd, owner):
    if owner:
        os.fchown(fd, *owner)


def make_dir(parent, name, owner):
    os.mkdir(name, 0o700, dir_fd=parent)
    fd = open_dir(name, parent)
    own(fd, owner)
    return fd


def write_new(parent, name, chunks, owner):
    fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    with os.fdopen(fd, 'wb') as out:
        own(out.fileno(), owner)
        for block in chunks:
            out.write(block)
        out.flush()
        os.fsync(out.fileno())


def read_blocks(parent, name):
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
    with os.fdopen(fd, 'rb') as stream:
        require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), 'Unsupported file in snapshot.')
        yield from iter(lambda: stream.read(1048576), b'')


def tree(source, target=None, owner=None):
    """Return the manifest of an open directory, optionally copying it into another."""
    result = {}
    for name in os.listdir(source):
        mode = os.stat(name, dir_fd=source, follow_symlinks=False).st_mode
        if stat.S_ISDIR(mode):
            child = open_dir(name, source)
            copy = None
            try:
                copy = None if target is None else make_dir(target, name, owner)
                result[name] = tree(child, copy, owner)
            finally:
                os.close(child)
                if copy is not None:
                    os.close(copy)
        else:
            require(stat.S_ISREG(mode), 'Links and special files are refused.')
            digest = hashlib.sha256()

            def hashed():
                for block in read_blocks(source, name):
                    digest.update(block)
                    yield block

            if target is None:
                for _ in hashed():
                    pass
            else:
                write_new(target, name, hashed(), owner)
            result[name] = digest.hexdigest()
    return result


def small_file(parent, name):
    data = bytearray()
    for block in read_blocks(parent, name):
        data.extend(block)
        require(len(data) <= 16 * 1024**2, f'{name} is unexpectedly large.')
    return bytes(data)


def transfer(source, parent, name, identity, settings, owner):
    """Copy one verified snapshot folder to parent/name and verify the written files."""
    found = set(os.listdir(source))
    require({identity, 'manifest.json'} <= found <= SNAPSHOT_FILES | {identity},
            f'Expected only manifest.json, settings.json and the {identity} folder.')
    recorded = small_file(source, 'manifest.json')
    expected = json.loads(recorded)
    require(isinstance(expected, dict) and isinstance(expected.get('cfg'), dict)
            and 'server.cfg' in expected['cfg'], 'Snapshot failed verification.')
    if 'settings.json' in found:
        settings = small_file(source, 'settings.json')
    require(name not in os.listdir(parent), f'{name} already exists. Nothing overwritten.')
    data = open_dir(identity, source)
    try:
        size = sum(os.stat(f, dir_fd=fd, follow_symlinks=False).st_size
                   for _, _, files, fd in os.fwalk('.', dir_fd=data) for f in files)
        space = os.fstatvfs(parent)
        require(space.f_bavail * space.f_frsize > size + 1024**3, 'Insufficient free space.')
        pending = '.partial-' + name
        folder = make_dir(parent, pending, owner)
        try:
            copy = make_dir(folder, identity, owner)
            try:
                require(tree(data, copy, owner) == expected, 'Snapshot failed verification. Partial copy retained.')
            finally:
                os.close(copy)
            copy = open_dir(identity, folder)
            try:
                require(tree(copy) == expected, 'Copy verification failed. Partial copy retained.')
            finally:
                os.close(copy)
            write_new(folder, 'manifest.json', [recorded], owner)
            if settings is not None:
                write_new(folder, 'settings.json', [settings], owner)
            os.fsync(folder)
        finally:
            os.close(folder)
    finally:
        os.close(data)
    os.rename(pending, name, src_dir_fd=parent, dst_dir_fd=parent)
    os.fsync(parent)


def plain_directory(path):
    require(os.path.isabs(path) and os.path.realpath(path) == os.path.normpath(path) and os.path.isdir(path),
            'Give the full path of an existing directory, without symbolic links.')
    return Path(os.path.normpath(path))


def export_snapshot(identity, name, destination):
    require(re.fullmatch(SNAPSHOT, name), 'Invalid snapshot ID.')
    target = plain_directory(destination)
    for protected in (HOME, DEFAULT_HOME, INSTANCES, CONFIG):
        real = Path(os.path.realpath(protected))
        require(target != real and real not in target.parents,
                'Choose a destination outside the server and configuration folders.')
    print(SECRET_WARNING)
    print(f'Export {name} from instance {NAME} to {target / name}')
    require(input(f'Type EXPORT {identity}: ') == f'EXPORT {identity}', 'Cancelled.')
    fallback = SETTINGS.read_bytes() if SETTINGS.is_file() and not SETTINGS.is_symlink() else None
    handles = []
    try:
        handles.append(open_dir(BACKUPS))
        handles.append(open_dir(name, handles[0]))
        handles.append(open_dir(target))
        transfer(handles[1], handles[2], name, identity, fallback, None)
        if os.stat(name, dir_fd=handles[2]).st_mode & 0o077:
            print('Warning: this disk does not enforce private permissions. Protect the disk itself.')
    finally:
        for fd in handles:
            os.close(fd)
    print('Verified exported snapshot', target / name)


def import_snapshot(identity, folder, owner):
    source = plain_directory(folder)
    name = source.name
    require(re.fullmatch(SNAPSHOT, name), 'Select the exported folder named with its snapshot ID.')
    print(SECRET_WARNING)
    print(f'Import {name} into instance {NAME}. Live files change only if you later restore it.')
    require(input(f'Type IMPORT {identity}: ') == f'IMPORT {identity}', 'Cancelled.')
    handles = []
    try:
        handles.append(open_dir(source))
        handles.append(open_dir(BACKUPS.parent))
        if not os.path.lexists(BACKUPS):
            handles.append(make_dir(handles[1], BACKUPS.name, owner))
        else:
            handles.append(open_dir(BACKUPS.name, handles[1]))
        transfer(handles[0], handles[2], name, identity, None, owner)
    finally:
        for fd in handles:
            os.close(fd)
    print('Verified imported snapshot', name)
    print('Restore it before further backups: retention treats it by the date in its name.')


def transfer_action(c, action, args):
    """Offline export or import, holding this instance's locks."""
    require((HOME / 'configured').is_file(), 'Incomplete installation.')
    account = pwd.getpwnam(ACCOUNT)
    owner = (account.pw_uid, account.pw_gid)
    fd = os.open(HOME / '.lock', os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, 'a') as lock:
        require(os.fstat(lock.fileno()).st_nlink == 1, 'Unexpected lock link.')
        own(lock.fileno(), owner)
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if action == 'export':
            export_snapshot(c['identity'], *args)
        else:
            import_snapshot(c['identity'], *args, owner)


def exchange(a, b):
    # Linux RENAME_EXCHANGE swaps both directories in a single filesystem operation.
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.renameat2(-100, os.fsencode(a), -100, os.fsencode(b), 2):
        code = ctypes.get_errno()
        raise OSError(code, os.strerror(code))


def update(c, rollback=False):
    identity = c['identity']
    require(GAME.is_dir() and not GAME.is_symlink(), 'Unexpected game path.')
    require(not any(os.path.lexists(GAME / mod) for mod in ('oxide', 'carbon')),
            'Only managed vanilla installations support this operation.')
    data = GAME / 'server'
    require(not data.is_symlink() and list(data.iterdir()) == [data / identity],
            'Expected one managed vanilla identity.')
    check_credentials(data / identity / 'cfg' / 'server.cfg')
    previous = HOME / 'previous'
    if rollback:
        require(previous.is_dir() and not previous.is_symlink(), 'No previous installation.')
        expected = json.loads((previous / 'manifest.json').read_text())
        require(manifest(previous / 'game') == expected, 'Previous installation changed.')
        check_credentials(previous / 'game' / 'server' / identity / 'cfg' / 'server.cfg')
    else:
        require(shutil.disk_usage(HOME).free >= 20 * 1024**3, 'Free at least 20 GiB.')
    action = 'ROLLBACK' if rollback else 'UPDATE'
    print(f'{action} will replace {GAME} including all files for {identity}.')
    print('Rollback restores the earlier save state. A verified snapshot will be made first.')
    require(input(f'Type {action} {identity}: ') == f'{action} {identity}', 'Cancelled.')
    backup(identity)
    before = manifest(GAME)
    stage = Path(tempfile.mkdtemp(dir=HOME, prefix='.version-'))
    candidate = stage / 'game'
    if rollback:
        checked_copy(previous / 'game', candidate, expected)
    else:
        candidate.mkdir()
        fetch(c, candidate)
        checked_copy(data, candidate / 'server', before['server'])
    require(manifest(GAME) == before, 'Live installation changed during staging.')
    (stage / 'manifest.json').write_text(json.dumps(before))
    if os.path.lexists(previous):
        previous.rename(HOME / ('.retained-' + secrets.token_hex(8)))
    stage.rename(previous)
    exchange(GAME, previous / 'game')
    print(f'Switched versions. Run {command()} start and verify your world before inviting players.')


def restore(identity, name):
    src, expected = verify(identity, name)
    live = GAME / 'server' / identity
    check_credentials(src / 'cfg' / 'server.cfg')
    backup(identity)
    print(f'Replace all files in {live} with snapshot {name}, including credentials and admins.')
    require(input('Type RESTORE ' + identity + ' to continue: ') == 'RESTORE ' + identity, 'Cancelled.')
    work = Path(tempfile.mkdtemp(dir=GAME, prefix='.restore-'))
    checked_copy(src, work / 'new', expected)
    exchange(live, work / 'new')
    if manifest(live) != expected:
        exchange(live, work / 'new')
        raise ValueError('Verification failed. Original retained.')
    (work / 'new').rename(work / 'previous')
    print('Previous files retained at', work / 'previous')


def listening(c, pid, output):
    found = set()
    for row in output.splitlines():
        cols = row.split()
        if len(cols) < 6 or f'pid={pid},' not in row:
            continue
        endpoint = cols[4]
        if cols[0] == 'tcp' and endpoint.endswith(':' + c['rcon']):
            require(endpoint == '127.0.0.1:' + c['rcon'], 'Unexpected RCON binding.')
            found.add('rcon')
        for key in ('port', 'queryport'):
            if cols[0] == 'udp' and endpoint.endswith(':' + c[key]):
                found.add(key)
    return {'port', 'queryport'} <= found


def journal_match(pattern, since=None):
    invocation = run('systemctl', 'show', UNIT, '-p', 'InvocationID', '--value',
                     capture_output=True, text=True).stdout.strip()
    require(re.fullmatch('[0-9a-f]{32}', invocation), 'No active service invocation.')
    extra = ['--since', since] if since else []
    result = subprocess.run(['journalctl', '--quiet', '--no-pager', '-o', 'cat',
                             '_SYSTEMD_INVOCATION_ID=' + invocation, '-g', pattern, '-n', '1', *extra],
                            capture_output=True, text=True)
    return result.returncode == 0 and re.search(pattern, result.stdout.strip()) is not None


def wait_for_save():
    print('Waiting up to 150 seconds for the next automatic world save. Keep players offline.', flush=True)
    since = '@' + str(int(time.time()) + 1)
    for _ in range(150):
        if journal_match('^Saving complete$', since):
            return
        time.sleep(1)
    raise ValueError('No new save confirmed. Server left running. Check ' + command() + ' logs.')


def ready(c):
    for _ in range(180):
        run('systemctl', 'is-active', '--quiet', UNIT)
        pid = run('systemctl', 'show', '-p', 'MainPID', '--value', UNIT,
                  capture_output=True, text=True).stdout.strip()
        sockets = run('ss', '-Hlnutp', capture_output=True, text=True).stdout
        if pid != '0' and listening(c, pid, sockets) and journal_match('^Server startup complete$'):
            print('Game and query UDP bound. RCON authentication unavailable. Verify joining in Rust.')
            return
        time.sleep(5)
    raise ValueError(f'Startup timed out. See {command()} logs.')


def opt_in(prompt):
    try:
        return input(prompt + ' [y/N] ').strip().lower() == 'y'
    except EOFError:
        print('No response. Leaving this setting unchanged.')
        return False


def check_build(c):
    acf = GAME / 'steamapps/appmanifest_258550.acf'
    require(acf.is_file() and not acf.is_symlink(), 'Installed manifest unavailable.')
    installed = re.search(r'"buildid"\s+"([0-9]+)"', acf.read_text())
    require(installed, 'Missing installed build number.')
    data = run(STEAM, '+login', 'anonymous', '+app_info_update', '1', '+app_info_print', '258550',
               '+quit', capture_output=True, timeout=180).stdout.decode(errors='replace')
    key = 'public' if c['branch'] == 'stable' else 'staging'
    latest = re.search('"' + key + r'"\s*\{[^{}]*?"buildid"\s*"([0-9]+)"', data)
    require(latest, 'Published build unavailable. Retry later.')
    print('Installed', installed[1], 'Steam branch', latest[1])
    print('Build IDs match.' if installed[1] == latest[1] else 'Different builds. Review before updating.')


def edit_settings(c):
    updated = c.copy()
    for key in ('hostname', 'description', 'maxplayers', 'ip'):
        value = input(f'{FIELDS[key][0]} [{c[key]}] ').strip() or c[key]
        require(valid(key, value), f'Invalid {key}. Settings unchanged.')
        updated[key] = value
    if updated == c:
        return
    print(json.dumps(updated, indent=2))
    require(input('Type APPLY to save these settings: ') == 'APPLY', 'Cancelled.')
    state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                capture_output=True, text=True).stdout.strip()
    require(state == 'inactive', 'Stop the server before editing.')
    prior = SETTINGS.with_name('settings-' + secrets.token_hex(8) + '.json')
    previous = SETTINGS.read_bytes()
    with prior.open('xb') as out:
        out.write(previous)
    require(prior.read_bytes() == previous, 'Settings backup failed.')
    with tempfile.NamedTemporaryFile(dir=SETTINGS.parent, delete=False) as out:
        out.write(json.dumps(updated).encode())
    os.chmod(out.name, 0o644)
    os.replace(out.name, SETTINGS)
    print('Settings saved. Previous file:', prior)


def save_plan(plan):
    target = SETTINGS.parent / 'wipe.json'
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as out:
        out.write(json.dumps(plan).encode())
        out.flush()
        os.fsync(out.fileno())
    os.replace(out.name, target)
    directory = os.open(target.parent, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


def occurrence(plan, day):
    first = date.fromisoformat(plan['first'])
    if day < first or day.isoformat() <= plan['last']:
        return False
    if plan['days'] == 0:
        return day.day == first.day
    return (day - first).days % plan['days'] == 0


def clock(plan, c):
    require(plan['server'] == [c[k] for k in ('identity', 'seed', 'worldsize', 'branch')] and
            plan['scope'] in ('map', 'blueprints', 'both') and
            type(plan['days']) is int and 0 <= plan['days'] <= 365 and
            type(plan['restart']) is bool and type(plan['enabled']) is bool and
            re.fullmatch(r'([01]\d|2[0-3]):[0-5]\d', plan['time'], re.ASCII) and
            plan['zone'] in available_timezones(), 'Invalid schedule or different world.')
    if plan['last']:
        date.fromisoformat(plan['last'])
    return datetime.now(ZoneInfo(plan['zone']))


def next_wipe(plan, c):
    now = clock(plan, c)
    for offset in range(732):
        day = now.date() + timedelta(days=offset)
        if occurrence(plan, day):
            local = datetime.fromisoformat(f"{day}T{plan['time']}").replace(tzinfo=now.tzinfo)
            if local.timestamp() > now.timestamp() and datetime.fromtimestamp(local.timestamp(), now.tzinfo) == local:
                return local.isoformat()
    raise ValueError('No valid occurrence within two years.')


def wipe_menu(c):
    path = SETTINGS.parent / 'wipe.json'
    timer = WIPE_UNIT + '.timer'
    plan = json.loads(path.read_text()) if path.exists() else None
    if plan:
        print(plan, 'Next:', next_wipe(plan, c) if plan['enabled'] else 'paused')
        run('systemctl', 'show', timer, '-p', 'UnitFileState,ActiveState')
        print('Changes replace the current schedule.')
    print('Resets world entities (map), learned recipes (blueprints) or both. Game updates can independently force a reset.')
    print('Requires a verified backup. Missed times are skipped. Repeated times run once. Warn players yourself.')
    choice = input('new, pause, resume, disable, history or Enter to cancel: ').strip()
    if choice == 'history':
        return run('journalctl', '-u', WIPE_UNIT + '.service', '--no-pager', '-n', '60')
    if choice in ('pause', 'disable') and plan:
        if input('Type ' + choice.upper() + ' to confirm: ') != choice.upper():
            return
        plan['enabled'] = False
        save_plan(plan)
        run('systemctl', 'disable', '--now', timer)
        if choice == 'disable':
            path.unlink()
        return
    if choice == 'new':
        interval = input('weekly, biweekly, monthly or number of days (1-365): ')
        days = {'weekly': 7, 'biweekly': 14, 'monthly': 0}.get(interval)
        if days is None:
            require(re.fullmatch('[1-9][0-9]{0,2}', interval), 'Invalid interval.')
            days = int(interval)
        plan = dict(days=days, first=input('First date YYYY-MM-DD (sets weekday or monthly day, missing dates skipped): '),
                    time=input('Local time HH:MM (24 hour): '), zone=input('Time zone, e.g. America/New_York [UTC]: ') or 'UTC',
                    scope=input('map, blueprints or both: '), restart=opt_in('Restart if running before maintenance?'),
                    enabled=True, last='', server=[c[k] for k in ('identity', 'seed', 'worldsize', 'branch')])
        require(0 <= (date.fromisoformat(plan['first']) - clock(plan, c).date()).days <= 365,
                'Select a date from today through the next year.')
    elif choice != 'resume' or not plan:
        return
    now = clock(plan, c)
    if now.strftime('%H:%M') >= plan['time']:
        plan['last'] = max(plan['last'], now.date().isoformat())
    plan['enabled'] = True
    print(c['hostname'], GAME, plan, 'Next:', next_wipe(plan, c))
    phrase = f"SCHEDULE {plan['scope']} {c['identity']}"
    if input(f'Type {phrase} to approve recurring wipes: ') != phrase:
        return
    run('systemctl', 'enable', '--now', timer)
    save_plan(plan)


def run_due(c):
    plan = json.loads((SETTINGS.parent / 'wipe.json').read_text())
    now = clock(plan, c)
    if not (plan['enabled'] and not now.fold and now.strftime('%H:%M') == plan['time']
            and occurrence(plan, now.date())):
        return
    plan['last'] = now.date().isoformat()
    save_plan(plan)
    print('Scheduled wipe attempt', plan, flush=True)
    state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT, capture_output=True, text=True).stdout.strip()
    require(state in ('active', 'inactive'), 'Inspect the service before retrying manually.')
    # The wipe would be refused, so say so while the server is still running.
    check_credentials(GAME / 'server' / c['identity'] / 'cfg/server.cfg')
    if state == 'active':
        control('stop', c)
    run('systemctl', 'is-enabled', '--quiet', WIPE_UNIT + '.timer')
    require(run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                capture_output=True, text=True).stdout.strip() == 'inactive', 'Server still running.')
    sys.stdout.flush()
    pid = os.fork()
    if pid == 0:
        try:
            offline(c, 'wipe', (plan['scope'],), approved=True)
            sys.stdout.flush()
        except BaseException as exc:
            print('Maintenance stopped:', exc, file=sys.stderr, flush=True)
            os._exit(1)
        os._exit(0)
    require(os.waitpid(pid, 0)[1] == 0, 'Check snapshots and logs before restarting.')
    if state == 'active' and plan['restart']:
        control('start', c)
    print('Scheduled maintenance finished.')


def invocation():
    return run('systemctl', 'show', UNIT, '-p', 'InvocationID', '--value',
               capture_output=True, text=True).stdout.strip()


def stop_server():
    """Stop, and record a clean end only when one run saved and then exited successfully."""
    saved = None
    if subprocess.run(['systemctl', 'is-active', '--quiet', UNIT]).returncode == 0:
        saved = invocation()
        wait_for_save()
        if invocation() != saved:
            saved = None
    run('systemctl', 'stop', UNIT)
    if saved:
        result = run('systemctl', 'show', UNIT, '-p', 'ActiveState,Result',
                     capture_output=True, text=True).stdout.split()
        if sorted(result) == ['ActiveState=inactive', 'Result=success']:
            unclean_marker().unlink(missing_ok=True)


def resume_pruning(c):
    if ended_cleanly():
        print('Pruning is not paused.')
        return
    require(run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                capture_output=True, text=True).stdout.strip() in ('inactive', 'failed'),
            'Stop the server first.')
    print('The last run did not end with a confirmed save. Verify the world and your snapshots first.')
    print('With retention on, later backups will permanently delete older verified snapshots.')
    phrase = f"RESUME PRUNING {c['identity']}"
    require(input(f'Type {phrase} to confirm: ') == phrase, 'Cancelled.')
    unclean_marker().unlink(missing_ok=True)


def control(action, c):
    if action == 'wipes':
        wipe_menu(c)
    elif action == 'due':
        run_due(c)
    elif action == 'launchers':
        launchers()
    elif action == 'schedule':
        timer = BACKUP_UNIT + '.timer'
        print('Daily at 04:00 local time. Skips running servers. Removes old copies only if you set retention.')
        if opt_in('Enable offline daily backups?'):
            run('systemctl', 'enable', '--now', timer)
        elif opt_in('Disable daily backups?'):
            run('systemctl', 'disable', '--now', timer)
    elif action == 'edit':
        edit_settings(c)
    elif action == 'retention':
        set_retention(c)
    elif action == 'resume-pruning':
        resume_pruning(c)
    elif action == 'startup':
        if opt_in('Enable startup at boot?'):
            run('systemctl', 'enable', UNIT)
        elif opt_in('Disable startup at boot?'):
            run('systemctl', 'disable', UNIT)
    elif action == 'logs':
        with subprocess.Popen(['journalctl', '--no-pager', '-u', UNIT, '-n', '100', '-f'],
                              stdout=subprocess.PIPE, text=True, errors='replace') as logs:
            try:
                for line in logs.stdout:
                    if not re.search(r'password|token|[a-f0-9]{64}', line, re.I):
                        print(line.rstrip())
            finally:
                logs.terminate()
    elif action == 'status':
        print(c['hostname'], c['identity'], GAME, 'Free GiB', shutil.disk_usage(HOME).free >> 30)
        print('Game', c['ip'], c['port'], 'Query', c['queryport'], 'Branch', c['branch'])
        run('systemctl', 'show', UNIT, '-p', 'ActiveState,SubState,MainPID,MemoryCurrent,CPUUsageNSec,ActiveEnterTimestamp,NRestarts')
    elif action == 'finish':
        if c.get('launch', True):
            ready(c)
        if opt_in(f'Back up before each future launch? Copies accumulate unless you set {command()} retention'):
            SETTINGS.with_name('backup-before-start').touch()
        if sys.stdin.isatty() and opt_in('Enable daily 04:00 local backups? Requires a stopped server and free disk space'):
            run('systemctl', 'enable', '--now', BACKUP_UNIT + '.timer')
        if sys.stdin.isatty() and opt_in('Would you like to configure automatic server wipes?'):
            wipe_menu(c)
        print('Manual start is the default. Crash retries are limited to three starts per ten minutes.')
        if opt_in('Start automatically at boot?'):
            run('systemctl', 'enable', UNIT)
        if c['ip'] != '127.0.0.1' and shutil.which('ufw') and 'Status: active' in run(
                'ufw', 'status', capture_output=True, text=True).stdout:
            if opt_in('Allow inbound game and query UDP in UFW?'):
                for key in ('port', 'queryport'):
                    run('ufw', 'allow', c[key] + '/udp')
        host = '127.0.0.1' if c['ip'] == '127.0.0.1' else 'SERVER_LAN_IP'
        screen('INSTALLATION COMPLETE')
        control('status', c)
        for label, unit in [('Automatic boot', UNIT), ('Daily offline backup', BACKUP_UNIT + '.timer')]:
            print(label, subprocess.check_output(['systemctl', 'show', '-p', 'UnitFileState', '--value', unit], text=True).strip())
        print('Owner requested during setup:', bool(c['owner']), '| Review router and firewall before network play.')
        plan = SETTINGS.parent / 'wipe.json'
        print('Wipe plan:', plan.read_text() if plan.exists() else 'off')
        if sys.stdin.isatty() and not c.get('launch', True) and opt_in('Start now?'):
            control('start', c)
        print('Rust F1 console: client.connect ' + host + ':' + c['port'])
        print('Installation configured. RCON disabled. Run sudo rustctl for the management menu.')
        if NAME != 'default':
            print('Direct commands for this server start with:', command())
    else:
        if action in ('stop', 'restart'):
            stop_server()
        if action in ('start', 'restart'):
            conflicts(c)
            available(c)
            screen('SERVER START')
            quip()
            run('systemctl', 'start', UNIT)
            try:
                ready(c)
            except (Exception, KeyboardInterrupt):
                print('Startup unconfirmed. Inspect status before retrying. No forced shutdown.')
                raise


def main(*argv):
    os.umask(0o077)
    argv = list(argv)
    explicit = argv[:1] == ['--instance']
    if explicit:
        require(len(argv) > 1, 'Name the instance after --instance.')
        select(argv[1])
        del argv[:2]
    else:
        select('default')
    action, args = (argv[0], tuple(argv[1:])) if argv else ('', ())
    if action == 'wizard' and len(args) == 1:
        return wizard(Path(args[0]))
    os.environ.update(PATH='/usr/sbin:/usr/bin:/sbin:/bin', LC_ALL='C')
    if action == 'instances' and not args:
        return show_instances()
    if not args and action in ('', 'menu'):
        require(os.getuid() == 0, 'Run sudo rustctl')
        if not explicit and len(registered()) > 1:
            name = choose()
            if name is None:
                return
            select(name)
        return menu(read_settings(SETTINGS))
    require(NAME == 'default' or SETTINGS.is_file(), f'No instance named {NAME}. Run sudo rustctl instances.')
    c = read_settings(SETTINGS)
    if not args and action == 'support':
        return visit(SUPPORT)
    if action in ('start', 'stop', 'restart', 'status', 'logs', 'finish', 'startup', 'installed', 'edit', 'schedule', 'launchers', 'wipes', 'due', 'retention', 'resume-pruning') and not args:
        require(os.getuid() == 0, 'Run sudo rustctl ' + action)
        if action in ('logs', 'status'):
            return control(action, c)
        with open(LOCK, 'a') as guard:
            fcntl.flock(guard, fcntl.LOCK_EX | fcntl.LOCK_NB)
            if action == 'installed':
                require((HOME / 'configured').is_file(), 'Incomplete installation.')
                launchers()
                if c.get('launch', True):
                    control('start', c)
                control('finish', c)
                support_prompt(True)
                return
            return control(action, c)
    if not args and action in ('wipe', 'restore'):
        require(os.getuid() == 0, 'Run with sudo.')
        print('Instance', NAME, '|', c['hostname'], c['identity'], HOME, '|', unit_state(UNIT))
        if action == 'restore':
            run('/usr/local/bin/rustctl', *prefix(), 'snapshots')
            args = (input('Snapshot ID: ').strip(),)
        else:
            args = (input('Reset map, blueprints or both: ').strip(),)
    exporting = action == 'export' and len(args) == 2
    importing = action == 'import' and len(args) == 1
    if exporting or importing:
        require(os.getuid() == 0, 'Run with sudo.')
    if os.getuid() == 0:
        guard = open(LOCK, 'a')
        fcntl.flock(guard, fcntl.LOCK_EX | fcntl.LOCK_NB)
        state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                    capture_output=True, text=True).stdout.strip()
        if action == 'scheduled' and state != 'inactive':
            print('Skipped daily backup because server is not offline.')
            return
        require(state != 'failed', f'The service failed and may not have saved. Read {command()} logs and check the world. '
                f'Make sure nothing is left running (pgrep -u {ACCOUNT} RustDedicated shows nothing), '
                f'then run: sudo systemctl reset-failed {UNIT}')
        require(state == 'inactive', 'Stop the service cleanly first.')
    if exporting or importing:
        return transfer_action(c, action, args)
    offline(c, action, args)


def offline(c, action, args, approved=False):
    account = pwd.getpwnam(ACCOUNT)
    if os.getuid() == 0:
        os.setgroups([])
        os.setgid(account.pw_gid)
        os.setuid(account.pw_uid)
    require(os.getuid() == account.pw_uid, 'Run with sudo.')
    os.environ.clear()
    os.environ.update(HOME=str(HOME), USER=ACCOUNT, PATH='/usr/bin:/bin', LANG='C.UTF-8')
    os.chdir(HOME)
    identity = c['identity']
    for parent in (HOME, GAME, GAME / 'server', GAME / 'server' / identity,
                   GAME / 'server' / identity / 'cfg', BACKUPS):
        require(not parent.is_symlink(), 'Linked installation path refused.')
    require(not (HOME / '.lock').is_symlink(), 'Unexpected lock link.')
    with (HOME / '.lock').open('a') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print('The game or another management operation still holds this installation. Nothing was changed.', file=sys.stderr)
            sys.exit(75)
        if action in ('admins', 'wipe', 'remove', 'admin', 'backup', 'restore', 'verify', 'update', 'rollback'):
            require((HOME / 'configured').is_file(), 'Incomplete installation.')
        if action == 'serve' and not args:
            os.chdir(GAME)
            serve(c, lock)
        elif action == 'download' and not args:
            download(c)
        elif action in ('update', 'rollback') and not args:
            screen(action.upper(), danger=action == 'rollback')
            update(c, rollback=action == 'rollback')
        elif action == 'check' and not args:
            check_build(c)
        elif action in ('backup', 'scheduled') and not args:
            screen('BACKUP')
            backup(identity, prune=True)
        elif action == 'verify' and len(args) == 1:
            verify(identity, args[0])
            print('Snapshot verified.')
        elif action == 'restore' and len(args) == 1:
            screen('RESTORE A BACKUP', danger=True)
            say('DANGER', 'The current world, settings and admin list are replaced by the chosen backup.', 'danger')
            restore(identity, args[0])
        elif action == 'snapshots' and not args:
            snapshot_list()
        elif action == 'admins' and not args:
            roles(identity)
        elif action == 'remove' and len(args) == 1:
            roles(identity, args[0])
        elif action == 'wipe' and len(args) == 1:
            screen('WORLD WIPE', danger=True)
            say('DANGER', 'Players lose what this wipe resets. A verified backup is made before anything changes.', 'danger')
            wipe(c, args[0], approved)
        elif action == 'admin' and len(args) == 2:
            add_admin(GAME / 'server' / identity / 'cfg', *args)
        else:
            sys.exit('Usage: rustctl [--instance NAME] instances|start|stop|restart|status|logs|update|rollback|'
                     'backup|retention|resume-pruning|verify ID|restore ID|export ID DIRECTORY|import FOLDER|admin ROLE ID')


if __name__ == '__main__':
    try:
        main(*sys.argv[1:])
    except BlockingIOError:
        sys.exit('Another management operation is in progress. Retry after it finishes.')
    except (ValueError, OSError, subprocess.SubprocessError, EOFError, KeyError) as error:
        sys.exit(f'Stopped: {error} See ubuntu/README.md.')
