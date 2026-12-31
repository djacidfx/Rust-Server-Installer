#!/usr/bin/python3 -I
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
"""Control Rust server instances, one per invocation. Only system operations run as root."""
import ctypes
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo, available_timezones
import ast
import base64
import contextlib
import errno
import fcntl
from getpass import getpass
import grp
import hashlib
import hmac
import http.client
import ipaddress
import json
import os
from pathlib import Path
import pwd
import re
import secrets
import select as io_select
import shutil
import signal
import socket
import stat
import struct
import subprocess
import sys
import tarfile
import tempfile
import termios
import textwrap
import threading
import time
import tty
import urllib.error
import urllib.parse
import urllib.request
import zipfile
import zlib

CONFIG = Path('/etc/rust-dedicated')
DEFAULT_HOME = Path('/opt/rustserver')
INSTANCES = Path('/opt/rustserver-instances')
RUN = Path('/run')
SYSTEMD = Path('/etc/systemd/system')
TOOL = Path('/usr/local/bin/rustctl')
# What uninstall keeps, and notes about an uninstall, rename or copy that has not finished.
KEPT = Path('/opt/rustserver-kept')
STATE = Path('/var/lib/rust-dedicated')
# A copy saved here would not survive a restart.
TEMPORARY = ('/tmp', '/var/tmp', '/dev/shm')
TEMPLATES = ('rust-dedicated@.service', 'rust-offline-backup@.service', 'rust-offline-backup@.timer',
             'rust-wipe@.service', 'rust-wipe@.timer', 'rust-history@.service', 'rust-history@.timer',
             'rust-auto-update@.service', 'rust-auto-update@.timer', 'rust-alert@.service')
FIRST_UNITS = ('rust-dedicated.service', 'rust-offline-backup.service', 'rust-offline-backup.timer',
               'rust-wipe.service', 'rust-wipe.timer', 'rust-history.service', 'rust-history.timer',
               'rust-auto-update.service', 'rust-auto-update.timer', 'rust-alert.service',
               'rust-manager-update.service', 'rust-manager-update.timer', 'rust-manager-recover.service',
               'rust-manager-restart.service', 'rust-manager-restart.timer')
# Everything else found directly in a server folder is kept by uninstall, not deleted.
PROGRAM_ENTRIES = {'game', 'previous', 'configured', 'install.log', 'unclean-run', 'update-check.json', '.lock',
                   '.steam', '.local', '.cache', '.config', 'Steam', '.bashrc', '.profile', '.bash_logout', 'backup-failed',
                   'restart-backup', 'backup-due'}
ADDONS = ('oxide', 'carbon', 'HarmonyMods', 'HarmonyConfig', 'kept-extensions')
# These change which servers exist, so they name their target and may remove it.
MANAGE = ('uninstall', 'rename', 'clone', 'archive')
# The selected instance. These values describe the original installation until select() runs.
NAME = 'default'
ACCOUNT = 'rustserver'
HOME = DEFAULT_HOME
GAME = HOME / 'game'
BACKUPS = HOME / 'backups'
UNIT = 'rust-dedicated.service'
BACKUP_UNIT = 'rust-offline-backup'
WIPE_UNIT = 'rust-wipe'
HISTORY_UNIT = 'rust-history'
UPDATE_UNIT = 'rust-auto-update'
ALERT_UNIT = 'rust-alert'
LOCK = RUN / 'rust-dedicated-control.lock'
SOCKET = RUN / 'rust-dedicated' / 'console.sock'
# Who may use the console socket, and how long a stop waits for the save.
CONSOLE_USERS = (0,)
SAVE_WAIT = 150
QUIT_WAIT = 60  # How long a stopping game may take to end after quit before it is signalled.
# Actions that talk to the running game.
MODERATION = ('console', 'players', 'kick', 'ban', 'unban', 'say')
SETTINGS = CONFIG / 'settings.json'
INSTANCE_NAME = r'[a-z](?:[a-z0-9-]{0,22}[a-z0-9])?'
RESERVED_NAMES = r'default|rustserver|con|prn|aux|nul|com[0-9]|lpt[0-9]'
SNAPSHOT = r'[0-9]{8}-[0-9]{6}-[a-f0-9]{8}'
SNAPSHOT_FILES = {'manifest.json', 'settings.json', 'plugins.json', 'plugins.d'}
RESTART_BACKUP_SECONDS = 3600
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
UI_PLAIN = bool(os.environ.get('WILDCAT_PLAIN')) or os.environ.get('TERM') == 'dumb'
UI_NO_COLOUR = bool(os.environ.get('NO_COLOR'))
UI_ANSI = bool(os.environ.get('TERM'))
UI_TRUECOLOUR = os.environ.get('COLORTERM') in ('truecolor', '24bit')
# Role: 24-bit colour, 256-colour entry, basic console colour.
PALETTE = {'heading': ('229;185;75', 179, '33'), 'group': ('206;66;43', 166, '31'),
           'border': ('184;92;56', 131, '33'), 'good': ('101;184;106', 71, '32'),
           'danger': ('224;82;82', 167, '31'), 'info': ('216;213;205', 188, '37'),
           'quiet': ('116;123;70', 101, '90')}
# Saved choices. The first value of each is the default.
PREFERENCES = {'mode': ('Display mode', ('auto', 'enhanced', 'classic', 'plain')),
               'view': ('Menu view', ('beginner', 'all')),
               'keys': ('Arrow keys in the menu', ('off', 'on')),
               'quips': ('Light remarks during long operations', ('on', 'off'))}
BANNER = (' ___________________________________________________________',
          '|#|                                                       |#|',
          '|#|    /\\_/\\      W I L D C A T   S T U D I O             |#|',
          '|#|   ( x.o )     R U S T   S E R V E R   C R E W         |#|',
          '|#|    > ^ <      salvaged, bolted down, kept running     |#|',
          '|#|_______________________________________________________|#|')
SUPPLY_CACHE = ('      ______________',
                '     /_____________/|',
                '     |   SUPPLY    ||',
                '     |  [=]   [=]  ||',
                '     |_____________|/')
WORKBENCH = ('       _                __',
             '      | |====o    ()===|__)',
             '     ======================',
             '      ||  [_]  [_]  [_] ||',
             '      ||________________||')
SIGNAL_TOWER = ('        ((( o )))',
                '           /|\\         signal tower',
                '          /-|-\\',
                '         /--|--\\',
                '        /___|___\\')
WARNING_BOARD = ('      ______________',
                 '     |  !   !   !   |',
                 '     |   WARNING    |',
                 '     |______________|',
                 '           ||',
                 '       ____||____')
QUIPS = ('Somewhere a naked survivor is already planning to raid this box.',
         'No helicopters were provoked in the making of this step.',
         'If this were a furnace you would have metal fragments by now.',
         'Your future players have not yet lost a single door. Enjoy it.',
         'Rocks first, sulfur later, patience always.')
DOWNLOAD_QUIPS = ('Large download ahead. Good time to argue about which monument is best.',)
# Group, action, screen title and one-line help. The menu numbers follow this order.
MENU = (
    ('SERVER', 'start', 'Start the server', 'Start the server and wait until it is listening'),
    ('SERVER', 'stop', 'Stop the server', 'Wait for a new world save, then stop'),
    ('SERVER', 'restart', 'Restart the server', 'Stop with a confirmed save, then start again'),
    ('SERVER', 'status', 'Server status', 'State, players, ports, disk space, memory and warnings'),
    ('SERVER', 'logs', 'Server log', 'Show the last 100 log lines, with an optional filter'),
    ('ADMIN', 'admins', 'Owners and moderators', 'List owners and moderators'),
    ('ADMIN', 'admin', 'Add an owner or moderator', 'Add an owner (full control) or moderator'),
    ('ADMIN', 'remove', 'Remove a role', 'Remove an owner or moderator'),
    ('ADMIN', 'edit', 'Edit settings', 'Open the settings editor'),
    ('ADMIN', 'startup', 'Start at boot', 'Start the server when the computer starts'),
    ('ADMIN', 'schedule', 'Daily backup', 'Back up daily while the server is stopped'),
    ('ADMIN', 'launchers', 'Command shortcuts', 'Create the command shortcuts again'),
    ('ADMIN', 'instances', 'Servers on this computer', 'Show every server on this computer'),
    ('MAINTENANCE', 'backup', 'Back up', "Make a verified copy of this server's saves and settings"),
    ('MAINTENANCE', 'snapshots', 'List backups', 'List backups'),
    ('MAINTENANCE', 'verify', 'Verify a backup', 'Check that a backup is complete and undamaged'),
    ('MAINTENANCE', 'restore', 'Restore a backup', 'Replace the current world with a backup. Destructive'),
    ('MAINTENANCE', 'export', 'Export a backup', 'Copy a backup to another folder or drive'),
    ('MAINTENANCE', 'import', 'Import a backup', 'Bring an exported backup back into this server'),
    ('MAINTENANCE', 'retention', 'Backup retention', 'Choose how many backups to keep'),
    ('MAINTENANCE', 'resume-pruning', 'Resume backup removal',
     'Allow old backups to be removed again after a bad stop'),
    ('MAINTENANCE', 'check', 'Check for an update', 'Compare the installed build with Steam'),
    ('MAINTENANCE', 'update', 'Update', 'Download and switch to the current build. Saves are backed up first'),
    ('MAINTENANCE', 'rollback', 'Roll back',
     'Return to the previous installation and its older saves. Destructive'),
    ('MAINTENANCE', 'wipe', 'Wipe the world', 'Reset the world, learned blueprints or both. Destructive'),
    ('MAINTENANCE', 'wipes', 'Scheduled wipes', 'Plan automatic wipes'),
    ('MAINTENANCE', 'cleanup', 'Remove old version copies',
     'Delete copies from earlier updates, wipes and restores. Destructive'),
    ('INFORMATION', 'appearance', 'Appearance', 'Choose display mode, menu view, arrow keys and remarks'),
    ('INFORMATION', 'about', 'About', 'Version, licence and project website'),
    ('INFORMATION', 'help', 'Help', 'What to do first, and where to read more'),
    ('INFORMATION', 'handbook', 'Administrator Handbook', 'Open the offline handbook'),
    ('INFORMATION', 'support', 'Support WildCat Studio', 'Optional donation. Every feature stays free'),
    # Added later, so they come last here and earlier item numbers stay the same.
    ('SERVER', 'doctor', 'Server Doctor', 'Check this server for problems and say what to do next'),
    ('SERVER', 'network', 'Network report', 'Who can connect, and what to open on a firewall or router'),
    ('SERVER', 'support-report', 'Support report', 'Write a file with no private details, for asking for help'),
    ('ADMIN', 'rename', 'Rename a server', 'Give an added server a new name. World and backups stay'),
    ('ADMIN', 'clone', 'Copy to a new server', 'Make a new server from these settings, with its own ports'),
    ('MAINTENANCE', 'archive', 'Archive a server', 'Save a checked copy elsewhere, then optionally uninstall'),
    ('MAINTENANCE', 'uninstall', 'Uninstall a server',
     'Remove this server. World and backups are kept. Destructive'),
    ('ADMIN', 'players', 'Who is online', 'List connected players and their Steam64 IDs'),
    ('ADMIN', 'say', 'Announcement', 'Send a message to everyone on the server'),
    ('ADMIN', 'kick', 'Kick a player', 'Disconnect a player, who can join again'),
    ('ADMIN', 'ban', 'Ban a player', 'Block a player from joining'),
    ('ADMIN', 'unban', 'Unban a player', 'Let a banned player join again'),
    ('ADMIN', 'console', 'Server console', 'Type one command into the running game'),
    ('ADMIN', 'framework', 'Plugin framework', 'Install, update or remove Oxide/uMod or Carbon'),
    ('ADMIN', 'plugins', 'Plugins', 'List plugins, turn them off or on, or copy them to the other framework'),
    ('ADMIN', 'map', 'Maps and rotation', 'Saved maps, a new or custom map, and rotation at wipes'),
    ('ADMIN', 'config', 'Settings editor', 'Change settings with a preview, history and undo'),
    ('ADMIN', 'presets', 'Presets', 'Ready-made settings for group size and rules'),
    ('SERVER', 'history', 'Player and FPS history', 'Players and server speed over time, and hang checks'),
    ('MAINTENANCE', 'auto-update', 'Automatic updates', 'Update by itself inside a time window you choose'),
    ('ADMIN', 'notify', 'Notifications', 'Send a message to a webhook when something happens'),
    ('MAINTENANCE', 'update-center', 'Update Center', 'Update this management software. The game keeps running'),
)
COMMON = ('start', 'stop', 'restart', 'status', 'logs', 'backup', 'restore', 'update', 'admin', 'edit', 'wipe',
          'wipes', 'appearance', 'about', 'help', 'handbook', 'support', 'doctor', 'network', 'support-report',
          'players', 'say', 'config', 'presets', 'map', 'history', 'auto-update', 'notify', 'update-center')


def small_text(path, parent=None):
    # The dashboard runs as root and reads files the server account owns: no links, no special files.
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
    with os.fdopen(fd, 'rb') as stream:
        require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), 'Not a file.')
        return stream.read(65536).decode('utf-8', 'replace')


def prefs():
    # A missing or damaged file means defaults. It never stops an operation.
    try:
        saved = json.loads(small_text(CONFIG / 'interface.json'))
        saved = saved if isinstance(saved, dict) else {}
    except (OSError, ValueError, RecursionError):
        saved = {}
    return {key: saved[key] if saved.get(key) in values else values[0]
            for key, (_, values) in PREFERENCES.items()}


def mode():
    if UI_PLAIN or not sys.stdout.isatty():
        return 'plain'
    chosen = prefs()['mode']
    if chosen in ('classic', 'plain'):
        return chosen
    try:
        '┌─│'.encode(sys.stdout.encoding or 'ascii')
    except (UnicodeError, LookupError):
        return 'classic'
    return 'enhanced' if UI_ANSI or chosen == 'enhanced' else 'classic'


def ui_plain():
    return mode() == 'plain'


def paint(text, role):
    # Colour is extra: every message also carries a word that says the same.
    shown = mode()
    if shown == 'plain' or UI_NO_COLOUR or not role:
        return text
    full, indexed, basic = PALETTE[role]
    code = basic if shown == 'classic' else f'38;2;{full}' if UI_TRUECOLOUR else f'38;5;{indexed}'
    return f'\033[{code}m{text}\033[0m'


def say(tag, text, role):
    print(paint(f'[{tag}] {text}', role), flush=True)


def banner():
    if not ui_plain() and shutil.get_terminal_size().columns >= 64:
        print(paint('\n'.join(BANNER), 'border'))


def screen(title, danger=False, art=None):
    shown = mode()
    if shown == 'plain':
        print(f'== {title} ==', flush=True)
        return
    columns = shutil.get_terminal_size().columns
    if art and columns >= 64:
        print(paint('\n'.join(art), 'danger' if danger else 'border'))
    inner = max(len(title) + 2, min(61, columns - 3))
    top_left, top_right, bottom_left, bottom_right, flat, side = (
        '┌┐└┘─│' if shown == 'enhanced' else '++++-|')
    edge = 'danger' if danger else 'border'
    print(paint(top_left + flat * inner + top_right, edge))
    print(paint(side, edge) + paint(f' {title:<{inner - 1}}', 'danger' if danger else 'heading') + paint(side, edge))
    print(paint(bottom_left + flat * inner + bottom_right, edge), flush=True)


def quip(download=False):
    # Flavour text for long waits. It never states progress or success.
    if not ui_plain() and prefs()['quips'] == 'on':
        print(paint('  ' + secrets.choice(DOWNLOAD_QUIPS + QUIPS if download else QUIPS), 'quiet'), flush=True)


def wait_status(seconds):
    # Short enough to be rewritten in place on an 80-column terminal.
    return f'[INFO] SteamCMD is working: {int(seconds) // 60} min {int(seconds) % 60:02} s elapsed'


@contextlib.contextmanager
def download_progress():
    # SteamCMD reserves disk space up front, so only elapsed time is a truthful sign of life.
    done = threading.Event()
    live = not ui_plain()
    if live:
        print('SteamCMD gives no usable percentage until it finishes.', flush=True)

    def watch():
        started, shown = time.monotonic(), False
        while not done.wait(3):
            shown = True
            print('\r' + wait_status(time.monotonic() - started), end='', flush=True)
        if shown:
            print()

    worker = threading.Thread(target=watch, daemon=True) if live else None
    if worker:
        worker.start()
    try:
        yield
    finally:
        done.set()
        if worker:
            worker.join()


@contextlib.contextmanager
def folder(*parts):
    # Open a folder below HOME one step at a time, so the game account cannot redirect a root reader with a link.
    fd = open_dir(HOME)
    try:
        for part in parts:
            child = open_dir(part, fd)
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def tree_size(parent):
    total = 0
    with os.scandir(parent) as entries:
        for entry in entries:
            info = entry.stat(follow_symlinks=False)
            if stat.S_ISDIR(info.st_mode):
                child = open_dir(entry.name, parent)
                try:
                    total += tree_size(child)
                finally:
                    os.close(child)
            elif stat.S_ISREG(info.st_mode):
                total += info.st_size
    return total


def version_copies(home):
    # update() and rollback keep every earlier 'previous' under one of these names.
    with os.scandir(home) as entries:
        return sorted(entry.name for entry in entries
                      if re.fullmatch(r'\.retained-[0-9a-f]{16}', entry.name) and entry.is_dir(follow_symlinks=False))


def size_text(size):
    return f'{size / 2**30:.1f} GiB' if size >= 2**30 else f'{size / 2**20:.0f} MiB'


def duration(seconds):
    days, rest = divmod(int(seconds), 86400)
    return f'{days} d {rest // 3600} h {rest % 3600 // 60} min'


def a2s(port, host='127.0.0.1', timeout=1.0):
    """Ask the game for its player count (Steam A2S_INFO). Returns (players, limit) or None."""
    query = b'\xff\xff\xff\xffTSource Engine Query\0'
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.settimeout(timeout)
            sock.connect((host, int(port)))
            sock.send(query)
            data = sock.recv(4096)
            if data[:5] == b'\xff\xff\xff\xffA':
                sock.send(query + data[5:9])
                data = sock.recv(4096)
        if data[:5] != b'\xff\xff\xff\xffI':
            return None
        # Protocol byte, then name, map, folder and game.
        *_, rest = data[6:].split(b'\0', 4)
        players, limit = rest[2], rest[3]
        # Skip id, counts and flags (9 bytes), then the version and the optional fields.
        _, rest = rest[9:].split(b'\0', 1)
        flags, rest = rest[0], rest[1:]
        rest = rest[2 if flags & 0x80 else 0:]
        rest = rest[8 if flags & 0x10 else 0:]
        if flags & 0x40:
            _, rest = rest[2:].split(b'\0', 1)
        if flags & 0x20:
            # Rust reports the real counts here, since the single bytes stop at 255.
            words = rest.split(b'\0', 1)[0].decode('ascii', 'replace').split(',')
            counts = {word[:2]: int(word[2:]) for word in words if re.fullmatch('(cp|mp)[0-9]{1,5}', word)}
            players, limit = counts.get('cp', players), counts.get('mp', limit)
        return players, limit
    except (OSError, ValueError, IndexError):
        return None


def properties(unit, *names):
    result = subprocess.run(['systemctl', 'show', unit, '-p', ','.join(names)],
                            capture_output=True, text=True, timeout=10)
    require(result.returncode == 0, 'Service manager unavailable.')
    return dict(line.split('=', 1) for line in result.stdout.splitlines() if '=' in line)


def server_state(c):
    """State word and service details. A running process is Ready only once its game port is open."""
    info = properties(UNIT, 'ActiveState', 'MainPID', 'MemoryCurrent', 'CPUUsageNSec',
                      'ActiveEnterTimestampMonotonic')
    active, pid = info['ActiveState'], info.get('MainPID', '0')
    if active in ('inactive', 'failed'):
        return ('Stopped' if active == 'inactive' else 'Stopped (service failed)'), info
    if pid == '0':
        require(active == 'activating', 'No server process.')
        return 'Stopped (restart pending)', info
    if active == 'deactivating':
        return 'Stopping', info
    result = subprocess.run(['ss', '-Hlnutp'], capture_output=True, text=True, timeout=10)
    require(result.returncode == 0, 'Cannot list ports.')
    for row in result.stdout.splitlines():
        cols = row.split()
        if len(cols) > 5 and cols[0] == 'udp' and cols[4].endswith(':' + c['port']) and owns(pid, row):
            return 'Ready', info
    return 'Starting', info


def timer_on(unit):
    info = properties(unit, 'UnitFileState', 'ActiveState', 'NextElapseUSecRealtime')
    on = info.get('UnitFileState') == 'enabled' and info.get('ActiveState') == 'active'
    return on, info.get('NextElapseUSecRealtime') or 'time unknown'


def next_work(c):
    work = []
    on, when = timer_on(BACKUP_UNIT + '.timer')
    if on:
        work.append(f'daily backup {when}')
    path = SETTINGS.parent / 'wipe.json'
    if path.exists():
        plan = json.loads(small_text(path))
        if plan['enabled']:
            if timer_on(WIPE_UNIT + '.timer')[0]:
                work.append(f'{plan["scope"]} wipe {next_wipe(plan, c)}')
            else:
                work.append('no wipe: a plan is saved but its timer is not enabled')
    plan = update_settings()
    if plan and plan['enabled']:
        work.append(f'automatic updates from {plan["time"]} {plan["zone"]}')
    return '; '.join(work) or 'none'


def lock_held(path):
    # Read from the kernel's table, because trying the lock could make a real operation fail.
    try:
        info = os.stat(path)
    except FileNotFoundError:
        return False
    key = f'{os.major(info.st_dev):02x}:{os.minor(info.st_dev):02x}:{info.st_ino}'
    return any('FLOCK' in line and key in line.split() for line in Path('/proc/locks').read_text().splitlines())


UNREADABLE = (OSError, ValueError, KeyError, TypeError, OverflowError, RecursionError, subprocess.SubprocessError)


def known(read):
    try:
        return read()
    except UNREADABLE:
        return None


def installed_build():
    with folder(GAME.name, 'steamapps') as fd:
        return re.search(r'"buildid"\s+"([0-9]+)"', small_text('appmanifest_258550.acf', fd))[1]


def dashboard_row(label, value, role=None):
    """One status line. On a terminal a long value wraps under its own column, not under the label."""
    lines = [value]
    if sys.stdout.isatty():
        lines = textwrap.wrap(value, max(20, shutil.get_terminal_size().columns - 20),
                              break_on_hyphens=False) or ['']
    for number, line in enumerate(lines):
        print(f'  {"" if number else label:<17}{paint(line, role)}')


def dashboard(c):
    # Every value is read from this installation when shown. Anything unreadable says unknown.
    state, info = known(lambda: server_state(c)) or (None, {})
    running = state in ('Starting', 'Ready', 'Stopping')

    def number(key):
        value = info[key]
        require(value.isdecimal() and int(value) < 2**63, 'Not reported.')
        return int(value)

    def while_running(read):
        if state is None:
            return None
        return read() if running else 'not running'

    # What the game itself says, when its console answers. Asked once per screen.
    live = None
    if state == 'Ready':
        live = known(lambda: console_json('serverinfo', timeout=4))

    def whole(key):
        value = live[key]
        require(isinstance(value, (int, float)) and 0 <= value < 100000, 'Not reported.')
        return int(value)

    def players():
        if state is None:
            return None
        if live:
            counts = known(lambda: (whole('Players'), whole('MaxPlayers')))
            if counts:
                return f'{counts[0]} of {counts[1]}'
        counts = a2s(c['queryport']) if running else None
        return f'{counts[0]} of {counts[1]}' if counts else 'unavailable'

    def frame_rate():
        if state is None:
            return None
        if not running:
            return 'not running'
        return str(whole('Framerate')) if live else 'unavailable'

    def uptime():
        started = number('ActiveEnterTimestampMonotonic')
        require(started, 'Not reported.')
        return duration(time.monotonic() - started / 1e6)

    def build():
        return f'{installed_build()} ({c["branch"]})'

    def newer():
        try:
            with folder() as fd:
                seen = json.loads(small_text('update-check.json', fd))
        except FileNotFoundError:
            return 'not checked'
        latest, when = str(int(seen['latest'])), datetime.fromtimestamp(int(seen['time']))
        installed = installed_build()
        if latest == installed:
            verdict = 'up to date'
        elif int(latest) > int(installed):
            verdict = f'build {latest} available'
        else:
            verdict = 'changed since the last check (use check)'
        return f'{verdict} (checked {when:%Y-%m-%d %H:%M})'

    def cpu_use():
        before = number('CPUUsageNSec')
        time.sleep(0.5)
        after = int(properties(UNIT, 'CPUUsageNSec')['CPUUsageNSec'])
        return f'{max(after - before, 0) / 5e6 / (os.cpu_count() or 1):.0f}%'

    def last_backup():
        names = snapshot_names()
        if not names:
            return 'none'
        day, at = names[-1].split('-')[:2]
        return f'{day[:4]}-{day[4:6]}-{day[6:]} {at[:2]}:{at[2:4]} (verified when made)'

    def warnings():
        found = []

        def low_disk():
            if shutil.disk_usage(HOME).free < 20 * 1024**3:
                found.append('less than 20 GiB of disk space is free')

        def unsaved():
            if state and state.startswith('Stopped') and not ended_cleanly():
                found.append('the last run did not end with a verified save')
                if retention() is not None:
                    found.append('scheduled cleanup of old backups is paused')

        def copies():
            # Counted only: measuring several full game copies would slow every screen. cleanup shows sizes.
            with folder() as home:
                names = version_copies(home)
            if names:
                found.append(f'{len(names)} old version copies kept from earlier updates (see cleanup)')

        def half_restored():
            if os.path.lexists(HOME / RESTORE_JOURNAL):
                found.append(f'a restore did not finish. Run {command()} restore undo')

        for label, check in (('disk space', low_disk), ('last run', unsaved), ('old version copies', copies),
                             ('restore', half_restored)):
            try:
                check()
            except UNREADABLE:
                found.append(f'{label}: unknown')
        return found

    def maintenance():
        return 'another management operation is running' if lock_held(LOCK) else 'none running'

    rows = (('Instance', lambda: NAME),
            ('Server name', lambda: f'{c["hostname"]} ({c["identity"]})'),
            ('State', lambda: state),
            ('Players', players),
            ('Server FPS', frame_rate),
            ('Uptime', lambda: while_running(uptime)),
            ('Framework', framework_label),
            ('Installed build', build),
            ('Update', newer),
            ('World', lambda: f'custom map {printable(map_stem(c["mapurl"]))[:40]}' if c.get('mapurl')
             else f'procedural, seed {c["seed"]}, size {c["worldsize"]}'),
            ('Ports', lambda: f'game {c["port"]}/UDP, query {c["queryport"]}/UDP, address {c["ip"]}'),
            ('Server memory', lambda: while_running(lambda: size_text(number('MemoryCurrent')))),
            ('Server CPU', lambda: while_running(cpu_use)),
            ('Free disk', lambda: f'{shutil.disk_usage(HOME).free >> 30} GiB'),
            ('Last backup', last_backup),
            ('Next scheduled', lambda: next_work(c)),
            ('Maintenance', maintenance))
    for label, read in rows:
        value = str(known(read) or 'unknown')
        role = {'Ready': 'good', 'Starting': 'heading', 'Stopped (service failed)': 'danger'}.get(value)
        dashboard_row(label, value, role if label == 'State' else None)
    for index, warning in enumerate(warnings() or ['none']):
        dashboard_row('' if index else 'Warnings', warning, None if warning == 'none' else 'danger')


def menu_entries(view, word=''):
    if word:
        return [n for n, (_, action, _, text) in enumerate(MENU, 1) if word.lower() in f'{action} {text}'.lower()]
    return [n for n, (_, action, _, _) in enumerate(MENU, 1) if view == 'all' or action in COMMON]


def menu_lines(numbers, selected=None):
    columns = max(1, (shutil.get_terminal_size().columns - 13) // 21)
    groups, lines = {}, []
    for number in numbers:
        groups.setdefault(MENU[number - 1][0], []).append(number)
    for group, members in groups.items():
        for start in range(0, len(members), columns):
            cells = ''
            for number in members[start:start + columns]:
                cell = f'{">" if number == selected else " "}[{number:2}] {MENU[number - 1][1]:<15}'
                cells += paint(cell, 'heading') if number == selected else cell
            title = paint(f'{group:<13}', 'group') if start == 0 else ' ' * 13
            lines.append(title + cells.rstrip())
    return lines


def read_key(fd):
    data = os.read(fd, 1)
    if data in (b'', b'\x04'):
        raise EOFError
    if data == b'\x1b':
        sequence = b''
        while len(sequence) < 8 and io_select.select([fd], [], [], 0.05)[0]:
            sequence += os.read(fd, 1)
            if len(sequence) > 1 and 0x40 <= sequence[-1] <= 0x7e:
                break
        if not sequence:
            return 'esc'
        return {b'[A': 'up', b'OA': 'up', b'[B': 'down', b'OB': 'down'}.get(sequence, '')
    if data in (b'\r', b'\n'):
        return 'enter'
    if data in (b'\x7f', b'\x08'):
        return 'back'
    return data.decode() if 32 <= data[0] < 127 else ''


def arrow_prompt(numbers, prompt):
    """Arrow-key selection. Returns what was chosen, '' to leave, or None to use the numbered prompt."""
    try:
        if prefs()['keys'] != 'on' or ui_plain() or not numbers or not sys.stdin.isatty():
            return None
        size = shutil.get_terminal_size()
        if size.columns < 45 or len(menu_lines(numbers)) + 2 > size.lines:
            return None
        fd = sys.stdin.fileno()
        saved = termios.tcgetattr(fd)
    except (termios.error, OSError, ValueError):
        return None
    # Nothing is highlighted at first, so a habitual Enter leaves, as in the numbered menu.
    at, typed, height = -1, '', 0
    try:
        tty.setcbreak(fd)
        while True:
            lines = menu_lines(numbers, numbers[at] if at >= 0 else None)
            if height:
                print(f'\r\033[{height}A\033[J', end='')
            print('\n'.join(lines))
            print(prompt + typed, end='', flush=True)
            height = len(lines)
            key = read_key(fd)
            if key in ('up', 'down'):
                if at < 0 and key == 'up':
                    at = 0
                at, typed = (at + (1 if key == 'down' else -1)) % len(numbers), ''
            elif key in ('esc', 'enter'):
                print()
                if key == 'esc':
                    return ''
                return typed or (str(numbers[at]) if at >= 0 else '')
            elif key == 'back':
                typed = typed[:-1]
            elif len(key) == 1 and len(typed) < 12:
                typed += key
                if typed in map(str, numbers):
                    at = numbers.index(int(typed))
    except (termios.error, OSError):
        print()
        return None
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, saved)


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
                WIPE_UNIT='rust-wipe' + suffix, HISTORY_UNIT='rust-history' + suffix,
                UPDATE_UNIT='rust-auto-update' + suffix, ALERT_UNIT='rust-alert' + suffix,
                LOCK=RUN / ('rust-dedicated-control' + ('' if default else '-' + name) + '.lock'),
                SOCKET=RUN / ('rust-dedicated' + ('' if default else '-' + name)) / 'console.sock')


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
    require(all(valid(k, c[k]) for k in FIELDS) and len({c[k] for k in PORTS}) == 3 and valid_map(c)
            and all(valid_option(k, c[k]) for k in OPTIONS if k in c), 'Invalid installation settings.')
    return c


def load_settings():
    """The selected server's settings, saying what to do when the file is damaged."""
    try:
        return read_settings(SETTINGS)
    except (ValueError, KeyError, TypeError) as error:
        raise ValueError(f'The settings cannot be read ({error}). Run {command()} config repair.') from None


def valid_map(c):
    url = c.get('mapurl')
    return url is None or isinstance(url, str) and len(url) <= 500 and bool(re.fullmatch(MAP_URL, url))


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
PRODUCT = 'WildCat Studio | Rust Server Installer | 2.0.1-beta.2'
# The Update Center reads these from the file, without running it. The revision only ever grows. A release that
# changes what the settings files mean raises the schema and ships MIGRATIONS[new schema] = function(settings).
MANAGER_REVISION = 14
CONFIG_SCHEMA = 1
MIGRATIONS = {}


HANDBOOK = 'Rust_Server_Administrator_Handbook.html'


def about():
    screen('ABOUT')
    print(PRODUCT)
    print('Copyright (C) 2023-2026 WildCat Studio. Licensed GPL-3.0-only.')
    print('There is no warranty. You may share and change it under the terms of that licence.')
    for name in ('LICENSE', 'THIRD_PARTY.md'):
        places = (CONFIG / name, Path(__file__).resolve().parents[1] / name)
        found = next((path for path in places if path.is_file() and not path.is_symlink()), None)
        print(f'{name}: {found or "in the complete installer package"}')
    print('Original project: https://github.com/djacidfx/Rust-Server-Installer')
    print('Website:', SITE)
    print('Donations are optional and unlock nothing:', SUPPORT)


def help_text():
    screen('HELP')
    say('INFO', 'First time: start, wait until status reports Ready, then join from Rust.', 'info')
    say('INFO', 'Stop before maintenance. Verify backups before restore.', 'info')
    say('INFO', 'Something wrong? Run doctor. To ask for help, run support-report and share that file.', 'info')
    say('INFO', 'Change settings with config or presets. You never need to edit a file.', 'info')
    say('INFO', 'While the server runs: players, say, kick, ban, unban and console talk to the game.', 'info')
    say('INFO', 'rename, clone, archive and uninstall manage whole servers. Each asks you to type a phrase.', 'info')
    say('INFO', '?N explains one item, ? explains all, /word searches, a shows all, b goes back.', 'info')
    print('Commands: sudo rustctl [--instance NAME] doctor | network | support-report [FOLDER] |')
    print('          rename NEWNAME | clone NEWNAME | archive FOLDER | uninstall |')
    print('          players | say MESSAGE | kick ID [REASON] | ban ID [REASON] | unban ID | console COMMAND |')
    print('          framework [oxide|carbon|vanilla] | plugins | config | presets | map |')
    print('          history | auto-update | notify | restore undo | update-center')
    say('INFO', 'update updates the Rust game. update-center updates this management software.', 'info')
    print('Guide: ubuntu/README.md in the installer folder, or', SITE)


def appearance():
    screen('APPEARANCE')
    chosen = prefs()
    for key, (question, values) in PREFERENCES.items():
        print(question)
        for number, value in enumerate(values, 1):
            print(f'  [{number}] {value}{" (current)" if value == chosen[key] else ""}')
        answer = input('Number, or Enter to keep: ').strip()
        if answer in map(str, range(1, len(values) + 1)):
            chosen[key] = values[int(answer) - 1]
        elif answer:
            print('Not one of the numbers. Keeping', chosen[key])
    with tempfile.NamedTemporaryFile(dir=CONFIG, delete=False) as out:
        out.write(json.dumps(chosen).encode())
    os.chmod(out.name, 0o644)
    os.replace(out.name, CONFIG / 'interface.json')
    print('Appearance saved.')


def private_line(line):
    return re.search(r'password|token|[a-f0-9]{64}', line, re.I)


def show_log(word=''):
    lines = run('journalctl', '--no-pager', '-u', UNIT, '-n', '100',
                capture_output=True, text=True, errors='replace').stdout.splitlines()
    for line in lines:
        if word.lower() in line.lower() and not private_line(line):
            print(line)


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
    view, word, refresh, listing, ran = prefs()['view'], '', True, True, False
    while True:
        if refresh:
            # The status summary would push the result of the last action off the screen.
            if ran and sys.stdin.isatty() and sys.stdout.isatty():
                with contextlib.suppress(EOFError, KeyboardInterrupt):
                    input('Press Enter to return to the menu. ')
            ran = False
            print(PRODUCT, '|', GAME)
            print(paint('Main menu', 'heading'))
            dashboard(c)
            refresh, listing = False, True
        numbers = menu_entries(view, word)
        try:
            prompt = 'Number, ?N, /word, a, b or Enter: '
            choice = arrow_prompt(numbers, prompt)
            if choice is None:
                if listing:
                    print('\n'.join(menu_lines(numbers)))
                choice = input(prompt)
            choice, listing = choice.strip(), False
            if choice in ('', '0', 'q'):
                return
            if choice in ('a', 'b') or choice.startswith('/'):
                if choice == 'a':
                    view, word = 'all', ''
                elif choice == 'b':
                    view, word = view if word else 'beginner', ''
                else:
                    word = choice[1:].strip()
                    if not menu_entries(view, word):
                        print('Nothing matches', word)
                        word = ''
                listing = True
                continue
            number = choice.lstrip('?')
            if choice == '?':
                for index, (_, action, _, text) in enumerate(MENU, 1):
                    print(f'[{index:2}] {action}: {text}.')
                continue
            if number not in map(str, range(1, len(MENU) + 1)) or choice.startswith('??'):
                continue
            _, action, title, text = MENU[int(number) - 1]
            if choice.startswith('?'):
                say('INFO', f'{action}: {text}.', 'info')
                continue
            refresh, ran = True, True
            print(f'\nMain menu > {title}')
            args = []
            if action == 'support':
                visit(SUPPORT)
                continue
            if action == 'handbook':
                handbook()
                continue
            if action == 'about':
                about()
                continue
            if action == 'help':
                help_text()
                continue
            if action == 'appearance':
                appearance()
                view = prefs()['view']
                continue
            if action == 'logs':
                show_log(input('Show only lines containing (Enter for all): ').strip())
                input('Press Enter to return to the menu. ')
                ran = False
                continue
            if action == 'restore' and os.path.lexists(HOME / RESTORE_JOURNAL):
                args = ['undo']
            elif action in ('restore', 'verify', 'export'):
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
            elif action in ('rename', 'clone'):
                args = [input('New server name (lowercase letters, digits, hyphens): ').strip()]
            elif action == 'archive':
                args = [input('Existing folder for the archive (full path, for example a USB disk): ').strip()]
            elif action == 'plugins':
                args = input('Enter to list, or: disable NAME, enable NAME, migrate: ').split()
            elif action == 'console':
                args = [input('Command (for example status or server.fps): ').strip()]
            elif action == 'say':
                args = [input('Message to everyone: ').strip()]
            elif action in ('kick', 'ban'):
                args = [input('Steam64 ID (see players): ').strip(), input('Reason (optional): ').strip()]
                args = [value for value in args if value]
            elif action == 'unban':
                args = [input('Steam64 ID to unban: ').strip()]
            elif action == 'support-report':
                folder = input('Folder for the report (Enter for the current folder): ').strip()
                args = [folder] if folder else []
            # Name the server even when it is the first one, so no other can be meant.
            target = ['--instance', NAME] if action in MANAGE else prefix()
            run('/usr/local/bin/rustctl', *target, action, *args)
            if action in MANAGE and not SETTINGS.is_file():
                print('This server is no longer here under that name. Leaving its menu.')
                return
            if action in ('edit', 'config', 'presets', 'map', 'wipe'):
                c = read_settings(SETTINGS)
        except (KeyboardInterrupt, subprocess.CalledProcessError, ValueError, OSError):
            print('Returned to management.')
            refresh = True
        except EOFError:
            return


def snapshot_list():
    if not BACKUPS.exists():
        print('No snapshots yet.')
        return
    require(not BACKUPS.is_symlink(), 'Unexpected backup path.')
    for item in sorted(BACKUPS.iterdir(), key=lambda p: snapshot_order(p.name), reverse=True):
        if re.fullmatch(SNAPSHOT, item.name) and not item.is_symlink():
            print(item.name, sum(p.stat().st_size for p in item.rglob('*')
                                 if not p.is_symlink() and p.is_file()), 'bytes.',
                  'With plugins.' if (item / 'plugins.d').is_dir() else '', 'Verify before use.')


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


def wipe(c, scope, approved=False, incoming=None):
    require(scope in ('map', 'blueprints', 'both'), 'Choose map, blueprints or both.')
    identity = c['identity']
    live = GAME / 'server' / identity
    # restore refuses a copy that holds an edited server.cfg, so the safety copy would be useless.
    check_credentials(live / 'cfg/server.cfg')
    before = manifest(live)
    # Only saves of the current map, and of the next one in a rotation so that it starts fresh.
    # Saves of other worlds stay.
    pattern = None
    if scope != 'blueprints':
        pattern = save_pattern(c)
        if incoming:
            pattern = f'(?:{pattern}|{save_pattern(incoming)})'
    bp = r'player\.blueprints\.[0-9]+\.db(?:-wal|-shm|-journal)?'
    targets = sorted(name for name, digest in before.items() if isinstance(digest, str)
                     and ((scope != 'blueprints' and re.fullmatch(pattern, name))
                          or (scope != 'map' and re.fullmatch(bp, name))))
    require(targets or incoming, 'No matching save files.')
    print('Reset world entities and/or learned blueprints. Terrain, other player data and roles stay.')
    for name in targets:
        print(live / name)
    if incoming:
        print('Map rotation: after this wipe the server uses', describe_world(incoming))
    phrase = f'WIPE {scope} {identity}'
    require(approved or input(f'Type {phrase}: ') == phrase, 'Cancelled.')
    safety_backup(identity)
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


def measured_ram():
    return os.sysconf('SC_PHYS_PAGES') * os.sysconf('SC_PAGE_SIZE') / 2**30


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
    ram = measured_ram()
    print(f'Vanilla procedural server. {free} GiB free, {ram:.1f} GiB RAM.')
    require(free >= 20, 'Free at least 20 GiB on /opt before installing.')
    if ram < 12:
        defaults.update(worldsize='3000', maxplayers='25')
    print(f'Measured {ram:.1f} GiB RAM: suggesting world size {defaults["worldsize"]} and '
          f'{defaults["maxplayers"]} players. This is a starting point, not a performance guarantee.')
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
    write_record(GAME, dict(name='none'))
    cfg = GAME / 'server' / c['identity'] / 'cfg'
    cfg.mkdir(parents=True)
    write_credentials(cfg / 'server.cfg')
    if c['owner']:
        add_admin(cfg, 'ownerid', c['owner'])
    (HOME / 'configured').touch(exist_ok=False)


def fetch(c, target):
    beta = ['-beta', 'staging'] if c['branch'] == 'staging' else []
    print('Downloading and validating Rust. This may take several minutes.', flush=True)
    quip(download=True)
    log = HOME / 'install.log'
    require(not log.is_symlink(), 'Unexpected installer log link.')
    with log.open('w') as out, download_progress():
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


def automatic_restart():
    """Whether systemd is starting the server again by itself, rather than someone asking for a start."""
    try:
        return int(properties(UNIT, 'NRestarts').get('NRestarts') or 0) > 0
    except (OSError, ValueError, subprocess.SubprocessError):
        return False


def launch_backup(identity):
    """The backup before a start. None only when an automatic restart may do without one."""
    # Written before the attempt and removed only after it works, so that a retry after a failure cannot skip it.
    due = HOME / 'backup-due'
    if automatic_restart() and not due.exists() and restart_backup_skipped(identity):
        return None
    due.touch()
    name = backup(identity)
    due.unlink()
    with contextlib.suppress(OSError):
        (HOME / 'restart-backup').write_text(name + '\n')
    return name


def restart_backup_skipped(identity):
    """A server that keeps failing must not fill the disk with copies, so an automatic restart makes none
    while one from before a start in the last hour exists, or when less than 20 GiB would stay free."""
    record = HOME / 'restart-backup'
    with contextlib.suppress(OSError, ValueError):
        earlier = small_text(record).strip()
        if (re.fullmatch(SNAPSHOT, earlier) and (BACKUPS / earlier / 'manifest.json').is_file()
                and 0 <= time.time() - record.stat().st_mtime < RESTART_BACKUP_SECONDS):
            print('No new backup before this restart:', earlier, 'was made less than an hour ago.')
            return True
    live = GAME / 'server' / identity
    size = sum(path.stat().st_size for path in live.rglob('*') if path.is_file())
    if shutil.disk_usage(HOME).free < size + plugin_size(live_extensions(GAME), plugin_items(GAME)) + (20 << 30):
        print('No backup before this restart: less than 20 GiB would stay free.')
        return True
    return False


def serve(c, lock):
    # A start someone asked for, or a boot, owes a backup even if it is refused before reaching it.
    if SETTINGS.with_name('backup-before-start').exists() and not automatic_restart():
        (HOME / 'backup-due').touch()
    require((HOME / 'configured').is_file(), 'Incomplete installation.')
    conflicts(c)
    cfg = GAME / 'server' / c['identity'] / 'cfg' / 'server.cfg'
    check_credentials(cfg)
    binary = GAME / 'RustDedicated'
    require(binary.is_file() and not binary.is_symlink() and os.access(binary, os.X_OK),
            'Missing executable RustDedicated.')
    clean = ended_cleanly()
    if os.path.lexists(HOME / RESTORE_JOURNAL):
        print(f'A restore did not finish, so the server is not started. Run {command()} restore undo.')
        sys.exit(75)
    try:
        newest = None
        if SETTINGS.with_name('backup-before-start').exists():
            newest = launch_backup(c['identity'])
    except Exception:
        # Only root may send messages. The service's stop step reads this and does.
        with contextlib.suppress(OSError):
            (HOME / 'backup-failed').touch()
        raise
    extra = framework_environment()
    args = ['./RustDedicated', '-batchmode', '-nographics', '-logfile', '-',
            '+server.ip', c['ip'], '+app.port', '1-', '+server.saveinterval', '60',
            '+server.description', c['description'], '+rcon.ip', '127.0.0.1',
            '+rcon.port', c['rcon'], '+rcon.web', '1']
    world = [] if c.get('mapurl') else ['worldsize', 'seed']
    for key in ('identity', 'hostname', 'port', 'queryport', 'maxplayers', *world):
        args.extend(['+server.' + key, c[key]])
    args += ['+server.levelurl', c['mapurl']] if c.get('mapurl') else ['+server.level', 'Procedural Map']
    for key, (variable, _) in OPTIONS.items():
        if c.get(key):
            args += ['+' + variable, c[key]]
    os.environ['LD_LIBRARY_PATH'] = str(GAME)
    os.environ['SSL_CERT_FILE'] = '/etc/ssl/certs/ca-certificates.crt'
    os.environ['TERM'] = 'xterm'
    secret = cfg.read_text().split('"')[1]
    record_launch()
    # Pruning comes last, so a launch refused above never removes anything.
    if newest:
        try:
            available(c)
        except (OSError, ValueError):
            print('Retention skipped, nothing removed: a game port is already in use.')
        else:
            apply_retention(c['identity'], newest, clean)
    # Only the game, not this manager, loads a framework's library.
    os.environ.update(extra)
    # A shutdown that saved and ended cleanly counts as a clean run, as rustctl stop does.
    status = supervise(args, lock, secret, cfg.parent.parent,
                       lambda: unclean_marker().unlink(missing_ok=True))
    if status:
        sys.exit(status)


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


def snapshot_order(name, backups=None):
    """(date in the name, time the file list was written). `backups` is the folder, or an open handle on it."""
    path = f'{name}/manifest.json'
    try:
        if isinstance(backups, int):
            written = os.stat(path, dir_fd=backups, follow_symlinks=False).st_mtime_ns
        else:
            written = os.lstat((backups or BACKUPS) / path).st_mtime_ns
    except OSError:
        written = 0
    return name[:15], written


def surely_newer(one, other):
    """Both records must say so. Copying changes file times and a clock set back changes names."""
    return one[0] >= other[0] and one[1] > other[1]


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
    if save_plugins(pending):
        print('Plugins, their settings and data are included.')
    if SETTINGS.is_file() and not SETTINGS.is_symlink():
        # Kept beside the identity data, for rebuilding a lost host. It holds no passwords.
        (pending / 'settings.json').write_bytes(SETTINGS.read_bytes())
    pending.rename(BACKUPS / name)
    print('Verified local snapshot', name)
    if prune:
        apply_retention(identity, name)
    return name


class BackupFailed(ValueError):
    pass


def safety_backup(identity):
    """The backup maintenance makes first, telling its failure apart from other failures."""
    try:
        return backup(identity)
    except (OSError, ValueError, KeyError) as error:
        raise BackupFailed(f'The backup failed, so nothing was changed. {error}') from None


def verify(identity, name):
    require(re.fullmatch(SNAPSHOT, name), 'Invalid snapshot ID.')
    folder = BACKUPS / name
    require(not folder.is_symlink() and not (folder / 'manifest.json').is_symlink(), 'Unexpected link.')
    expected = json.loads((folder / 'manifest.json').read_text())
    require(manifest(folder / identity) == expected and 'server.cfg' in expected.get('cfg', {}),
            'Snapshot failed verification.')
    verify_plugins(folder)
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
    sound = {}
    latest = snapshot_order(newest)
    for item in sorted(BACKUPS.iterdir(), key=lambda p: p.name, reverse=True):
        if item.name == newest:
            continue
        if not re.fullmatch(SNAPSHOT, item.name):
            print('Retention kept unrecognized or incomplete entry', item)
            continue
        if os.path.lexists(SETTINGS.with_name('keep-' + item.name)):
            print('Retention kept a snapshot that an unfinished copy needs', item.name)
            continue
        made = snapshot_order(item.name)
        if made[0] > latest[0] or made[1] > latest[1]:
            # The clock was ahead, or it came from a host that is. It says nothing about what is older.
            print('Retention kept a snapshot dated after the one just made', item.name)
            continue
        try:
            require(not item.is_symlink() and set(os.listdir(item)) <= SNAPSHOT_FILES | {identity},
                    'Unexpected contents.')
            check_credentials(verify(identity, item.name)[0] / 'cfg/server.cfg')
        except Exception:
            print('Retention kept damaged or unverifiable snapshot', item.name)
            continue
        sound[item.name] = made
    for name, made in sound.items():
        # The backup just made counts as one of those kept, whatever the clock says.
        if 1 + sum(surely_newer(other, made) for other in sound.values()) < keep:
            continue
        try:
            doomed = BACKUPS / ('.pruning-' + name)
            (BACKUPS / name).rename(doomed)
            shutil.rmtree(doomed)
            print('Retention removed verified snapshot', name)
        except OSError as error:
            print('Retention could not remove', name, error)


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


def drop_privileges(account):
    if os.getuid() == 0:
        os.setgroups([])
        os.setgid(account.pw_gid)
        os.setuid(account.pw_uid)
    require(os.getuid() == account.pw_uid, 'Run with sudo.')
    os.environ.clear()
    os.environ.update(HOME=str(HOME), USER=ACCOUNT, PATH='/usr/bin:/bin', LANG='C.UTF-8')
    os.chdir(HOME)


def tree(source, target=None, owner=None, skip=()):
    """Return the manifest of an open directory, optionally copying it into another.

    `skip` is the path of one file, as names, that is neither read nor copied.
    """
    result = {}
    for name in os.listdir(source):
        if skip == (name,):
            continue
        mode = os.stat(name, dir_fd=source, follow_symlinks=False).st_mode
        if stat.S_ISDIR(mode):
            child = open_dir(name, source)
            copy = None
            try:
                copy = None if target is None else make_dir(target, name, owner)
                result[name] = tree(child, copy, owner, skip[1:] if skip[:1] == (name,) else ())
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
    plugins = {'plugins.json', 'plugins.d'}
    require({identity, 'manifest.json'} <= found <= SNAPSHOT_FILES | {identity} and len(plugins & found) != 1,
            f'Expected only manifest.json, settings.json, plugin files and the {identity} folder.')
    recorded_plugins = small_file(source, 'plugins.json') if 'plugins.json' in found else None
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
                   for part in (identity, 'plugins.d') if part in found
                   for _, _, files, fd in os.fwalk(part, dir_fd=source) for f in files)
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
            if recorded_plugins is not None:
                transfer_plugins(source, folder, json.loads(recorded_plugins)['files'], owner)
                write_new(folder, 'plugins.json', [recorded_plugins], owner)
            if settings is not None:
                write_new(folder, 'settings.json', [settings], owner)
            os.fsync(folder)
        finally:
            os.close(folder)
    finally:
        os.close(data)
    os.rename(pending, name, src_dir_fd=parent, dst_dir_fd=parent)
    os.fsync(parent)


def transfer_plugins(source, target, expected, owner):
    """Copy and recheck the plugins.d folder between two open backup folders."""
    data = open_dir('plugins.d', source)
    try:
        copy = make_dir(target, 'plugins.d', owner)
        try:
            require(tree(data, copy, owner) == expected, 'Snapshot failed verification. Partial copy retained.')
        finally:
            os.close(copy)
        copy = open_dir('plugins.d', target)
        try:
            require(tree(copy) == expected, 'Copy verification failed. Partial copy retained.')
        finally:
            os.close(copy)
    finally:
        os.close(data)


def plain_directory(path):
    require(os.path.isabs(path) and os.path.realpath(path) == os.path.normpath(path) and os.path.isdir(path),
            'Give the full path of an existing directory, without symbolic links.')
    return Path(os.path.normpath(path))


def export_snapshot(identity, name, destination):
    require(re.fullmatch(SNAPSHOT, name), 'Invalid snapshot ID.')
    target = plain_directory(destination)
    for protected in (HOME, DEFAULT_HOME, INSTANCES, CONFIG, KEPT, STATE):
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
        # Its file list is new, which would make an old backup look like the latest one.
        with contextlib.suppress(ValueError, OverflowError):
            named = time.mktime(time.strptime(name[:15], '%Y%m%d-%H%M%S'))
            os.utime(f'{name}/manifest.json', (named, named), dir_fd=handles[2], follow_symlinks=False)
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


def update(c, rollback=False, switch=None, approved=False):
    identity = c['identity']
    require(GAME.is_dir() and not GAME.is_symlink(), 'Unexpected game path.')
    # Also allowed after a framework installation that stopped part way: this replaces it.
    current = framework_record()['name']
    data = GAME / 'server'
    require(not data.is_symlink() and list(data.iterdir()) == [data / identity],
            'Expected one managed identity.')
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
    wanted, release = None, None
    if not rollback:
        wanted = {'vanilla': 'none'}.get(switch, switch) or current
        require(wanted in ('none', *FRAMEWORKS), 'Choose oxide, carbon or vanilla.')
        if switch:
            action = 'VANILLA' if wanted == 'none' else wanted.upper()
        if wanted != 'none':
            require(c['branch'] == 'stable', 'Frameworks are supported on the stable build only.')
            release = framework_release(wanted)
            show_release(release)
        elif current != 'none':
            print(f'{FRAMEWORKS[current]["title"]} is removed. Plugins, their settings and data are kept, unused.')
        print('This downloads the current Rust server again, then adds the framework.' if release
              else 'This downloads the current Rust server again.')
    print(f'{action} will replace {GAME} including all files for {identity}.')
    print('Rollback restores the earlier save state, plugins and plugin data. A verified snapshot will be made first.')
    require(approved or input(f'Type {action} {identity}: ') == f'{action} {identity}', 'Cancelled.')
    safety_backup(identity)
    before = manifest(GAME)
    stage = Path(tempfile.mkdtemp(dir=HOME, prefix='.version-'))
    candidate = stage / 'game'
    if rollback:
        checked_copy(previous / 'game', candidate, expected)
    else:
        candidate.mkdir()
        # First, so a failed framework download costs no game download.
        if release:
            fetch_framework(release, stage / 'framework.download')
        fetch(c, candidate)
        checked_copy(data, candidate / 'server', before['server'])
        if release:
            add_framework(candidate, release, stage / 'framework.download')
        else:
            write_record(candidate, dict(name='none'))
        # The owner's plugins, settings, data and extensions go along, whichever framework runs next.
        carry_plugins(candidate, wanted)
        if release and release['name'] == 'carbon':
            disable_carbon_updates(candidate)
    require(manifest(GAME) == before, 'Live installation changed during staging.')
    (stage / 'manifest.json').write_text(json.dumps(before))
    if os.path.lexists(previous):
        previous.rename(HOME / ('.retained-' + secrets.token_hex(8)))
    stage.rename(previous)
    exchange(GAME, previous / 'game')
    print(f'Switched versions. Run {command()} start and verify your world before inviting players.')


# Written before a restore changes anything and removed when it is complete or fully undone.
RESTORE_JOURNAL = 'restore-pending.json'


def undo_restore():
    """Put back whatever an unfinished restore moved. Safe to run again after any interruption."""
    journal = HOME / RESTORE_JOURNAL
    entry = json.loads(journal.read_text())
    identity, work, moves = entry['identity'], entry['work'], entry['moves']
    paths = [path for move in moves for path in move]
    require(valid('identity', identity) and re.fullmatch(r'\.restore-[a-z0-9_]{8}', work)
            and all(isinstance(path, str) and not os.path.isabs(path) and '..' not in Path(path).parts
                    for path in paths), 'The note about the unfinished restore cannot be read.')
    for source, destination in reversed(moves):
        source, destination = GAME / source, GAME / destination
        if not os.path.lexists(source) and os.path.lexists(destination):
            source.parent.mkdir(parents=True, exist_ok=True)
            destination.rename(source)
    live = GAME / 'server' / identity
    # The restored folder is in place only if the live one is the folder that was staged.
    if os.lstat(live).st_ino == entry['staged']:
        other = GAME / work / 'new'
        exchange(live, other if os.path.lexists(other) else GAME / work / 'previous')
    os.sync()
    journal.unlink()


def restore(identity, name):
    require(not os.path.lexists(HOME / RESTORE_JOURNAL),
            f'An earlier restore did not finish. Run {command()} restore undo first.')
    src, expected = verify(identity, name)
    live = GAME / 'server' / identity
    check_credentials(src / 'cfg' / 'server.cfg')
    backup(identity)
    saved = verify_plugins(BACKUPS / name)
    current = known(lambda: framework_record()['name'])
    print(f'Replace all files in {live} with snapshot {name}, including credentials and admins.')
    with_plugins, keep = False, None
    if saved:
        say('DANGER', PLUGIN_WARNING, 'danger')
        print('This backup also holds plugins, their settings and data:',
              ', '.join(recorded_items(saved['files'])) or 'none')
        made, files = saved['framework'], saved['files']
        # The other framework's backup says nothing about this one, so it must not empty it.
        if current in FRAMEWORKS and made != current and (made in FRAMEWORKS or current not in files):
            keep = current
            title = FRAMEWORKS[current]['title']
            was = FRAMEWORKS[made]['title'] if made in FRAMEWORKS else 'no managed framework'
            print(f'Note: this backup was made with {was}, but {title} is installed now.')
            print(f'The current {title} plugins, settings and data stay as they are. To use the ones in the backup, '
                  f'run {command()} framework or {command()} plugins migrate afterwards.')
        with_plugins = ask('Replace the current ones with these too? [y/N] ').lower() == 'y'
    require(input('Type RESTORE ' + identity + ' to continue: ') == 'RESTORE ' + identity, 'Cancelled.')
    # A server from an earlier release has no record. Without one, restored plugin folders would look
    # as if a framework had been added by hand, and it could no longer be installed or updated.
    if current == 'none' and not os.path.lexists(GAME / FRAMEWORK_RECORD):
        write_record(GAME, dict(name='none'))
    work = Path(tempfile.mkdtemp(dir=GAME, prefix='.restore-'))
    checked_copy(src, work / 'new', expected)
    # Copied and checked before anything live changes.
    moves = plugin_moves(BACKUPS / name, saved['files'], work, current, keep) if with_plugins else []
    write_file(HOME / RESTORE_JOURNAL, json.dumps(dict(
        snapshot=name, identity=identity, work=work.name, staged=os.lstat(work / 'new').st_ino,
        moves=[[str(path.relative_to(GAME)) for path in move] for move in moves])).encode(), 0o600)
    try:
        exchange(live, work / 'new')
        require(manifest(live) == expected, 'Verification failed. Original retained.')
        move_all(moves)
    except BaseException:
        undo_restore()
        raise
    (work / 'new').rename(work / 'previous')
    os.sync()
    (HOME / RESTORE_JOURNAL).unlink()
    if with_plugins:
        print('Plugins restored. The ones replaced are in', work / 'plugins-previous')
        made = saved['framework']
        if current == 'none' and made in FRAMEWORKS:
            print(f'No framework is installed. To use these plugins, run {command()} framework {made}.')
    print('Previous files retained at', work / 'previous')


# Frameworks, plugins and custom maps.
#
# Oxide/uMod and Carbon come from their official GitHub releases. The SHA-256 is the one GitHub records
# for the release file: it detects a damaged or substituted download, but it is not a publisher signature.
# Downloads and archives are only ever handled by the server's own account, never by root.

FRAMEWORKS = {
    'oxide': dict(title='Oxide/uMod', repo='OxideMod/Oxide.Rust', query='releases/latest',
                  asset='Oxide.Rust-linux.zip', marker='RustDedicated_Data/Managed/Oxide.Rust.dll'),
    'carbon': dict(title='Carbon', repo='CarbonCommunity/Carbon', query='releases/tags/production_build',
                   asset='Carbon.Linux.Release.tar.gz', marker='carbon/managed/Carbon.Preloader.dll'),
}
# Which installation this is. Kept in the game folder, so update and rollback move it with the files.
FRAMEWORK_RECORD = 'installer-framework.json'
# Extensions the owner added to Oxide sit among its own files. Backups, and a server running something
# else, keep them in a folder of their own.
EXTENSIONS = 'kept-extensions'
MANAGED = 'RustDedicated_Data/Managed'
PLUGIN_FOLDERS = ('oxide', 'carbon', 'HarmonyMods', 'HarmonyConfig', EXTENSIONS)
# Parts of those folders that are program or scratch files. Everything else belongs to the owner.
NOT_OWNED = {'oxide': {'logs'}, 'carbon': {'managed', 'native', 'tools', 'temp', 'logs', 'compiler'}}
MIGRATED_FOLDERS = {'oxide': ('plugins', 'config', 'data', 'lang'), 'carbon': ('plugins', 'configs', 'data', 'lang')}
ARCHIVE_PROTECTED = ('server', 'steamapps', 'RustDedicated', 'steamclient.so', 'backups', FRAMEWORK_RECORD)
PLUGIN_NAME = r'[A-Za-z0-9_]{1,64}'
PLUGIN_SUFFIXES = ('.cs', '.cszip')
PLUGIN_WARNING = ('Plugins are programs. They run with full access to everything this server account can reach: '
                  'the world, player data, the admin list and backups. Install only plugins you trust.')
MAP_URL = r'https://[A-Za-z0-9.-]+(:[0-9]{2,5})?/[A-Za-z0-9._~%/-]*\.map(\?[A-Za-z0-9=&_.-]*)?'


class AddedByHand(ValueError):
    pass


class HttpsOnly(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, msg, headers, newurl):
        require(newurl.startswith('https://'), 'The download was redirected away from https.')
        return super().redirect_request(request, fp, code, msg, headers, newurl)


def open_url(url, headers={}):
    require(url.startswith('https://'), 'Only https downloads are used.')
    request = urllib.request.Request(url, headers={'User-Agent': 'rust-server-installer', **headers})
    return urllib.request.build_opener(HttpsOnly()).open(request, timeout=60)


class BrokenDownload(ValueError):
    """The address could not be read to the end, as opposed to serving the wrong thing."""


def read_url(url, limit, consume):
    """Pass the body of an https address to `consume` in blocks, refusing more than `limit` bytes."""
    total = 0
    try:
        with open_url(url) as response:
            while block := response.read(1 << 20):
                total += len(block)
                require(total <= limit, 'The download is larger than expected.')
                consume(block)
    except http.client.HTTPException as error:
        raise BrokenDownload(f'The download broke off ({type(error).__name__}). Nothing was installed. '
                             'Try again.') from None
    return total


def framework_release(name):
    source = FRAMEWORKS[name]
    data = bytearray()
    read_url(f'https://api.github.com/repos/{source["repo"]}/{source["query"]}', 4 << 20, data.extend)
    release = json.loads(data)
    assets = [asset for asset in release.get('assets', []) if asset.get('name') == source['asset']]
    require(len(assets) == 1, f'The official release does not contain {source["asset"]}. Nothing was installed.')
    digest = str(assets[0].get('digest', ''))
    require(re.fullmatch('sha256:[a-f0-9]{64}', digest), 'The release has no SHA-256 digest. Nothing was installed.')
    url = str(assets[0].get('browser_download_url', ''))
    require(url.startswith(f'https://github.com/{source["repo"]}/releases/download/'), 'Unexpected download address.')
    return dict(name=name, version=printable(release.get('tag_name', ''))[:60],
                published=printable(assets[0].get('updated_at', ''))[:30], url=url, sha256=digest[7:])


def show_release(release):
    print(f'{FRAMEWORKS[release["name"]]["title"]} {release["version"]}, published {release["published"]}')
    print('Source:', release['url'])
    print('SHA-256:', release['sha256'])
    say('DANGER', PLUGIN_WARNING, 'danger')
    print('A framework release can lag behind a new Rust build. Compatibility is not guaranteed.')


def fetch_framework(release, archive):
    digest = hashlib.sha256()
    with archive.open('xb') as out:
        def write(block):
            digest.update(block)
            out.write(block)

        read_url(release['url'], 512 << 20, write)
    require(digest.hexdigest() == release['sha256'],
            'The framework download does not match its published SHA-256. Nothing was installed.')


@contextlib.contextmanager
def archive_members(archive, name):
    """(name, is a folder, is executable, open) for each entry. Links and special files are refused."""
    if name.endswith('.zip'):
        with zipfile.ZipFile(archive) as bundle:
            def entries():
                for info in bundle.infolist():
                    kind = stat.S_IFMT(info.external_attr >> 16)
                    require(kind in (0, stat.S_IFREG, stat.S_IFDIR), f'Unsafe entry in the archive: {info.filename!r}')
                    yield (info.filename, info.is_dir(), bool(info.external_attr >> 16 & 0o111),
                           lambda item=info: bundle.open(item))

            yield entries()
    else:
        with tarfile.open(archive, 'r:gz') as bundle:
            def entries():
                for info in bundle:
                    require(info.isfile() or info.isdir(), f'Unsafe entry in the archive: {info.name!r}')
                    yield (info.name, info.isdir(), bool(info.mode & 0o111),
                           lambda item=info: bundle.extractfile(item))

            yield entries()


def extract_framework(archive, target, name):
    """Write a verified framework archive into a game folder, never outside it or over saves."""
    source = FRAMEWORKS[name]
    root = os.path.realpath(target)
    found, total, count = False, 0, 0
    try:
        with archive_members(archive, source['asset']) as entries:
            for entry, is_folder, executable, open_entry in entries:
                entry = entry.removeprefix('./').rstrip('/')
                if entry in ('', '.'):
                    continue
                parts = entry.split('/')
                require(not set(parts) & {'', '.', '..'} and entry.isprintable() and '\\' not in entry,
                        f'Unsafe path in the archive: {entry!r}')
                require(parts[0] not in ARCHIVE_PROTECTED, f'The archive would replace protected data: {entry}')
                count += 1
                require(count <= 20000, 'The archive holds unexpectedly many files.')
                path = target.joinpath(*parts)
                folder_path = path if is_folder else path.parent
                folder_path.mkdir(parents=True, exist_ok=True)
                require(os.path.realpath(folder_path) == os.path.join(root, *parts[:len(parts) - (not is_folder)]),
                        f'The archive path goes through a link: {entry}')
                if is_folder:
                    continue
                found = found or entry == source['marker']
                path.unlink(missing_ok=True)
                with open_entry() as data, path.open('xb') as out:
                    while block := data.read(1 << 20):
                        total += len(block)
                        require(total <= 1 << 30, 'The archive is unexpectedly large.')
                        out.write(block)
                path.chmod(0o700 if executable or path.suffix in ('.so', '.sh') else 0o600)
    except (zipfile.BadZipFile, tarfile.TarError, EOFError) as error:
        raise ValueError(f'The framework archive is damaged: {error}') from None
    require(found, 'The archive does not look like this framework. Nothing was switched.')


def framework_record():
    """'none', 'oxide' or 'carbon' plus the saved release, for the selected server."""
    by_hand = 'A framework was added by hand. The manager cannot change or update it safely.'
    with folder(GAME.name) as fd:
        try:
            record = json.loads(small_text(FRAMEWORK_RECORD, fd))
        except FileNotFoundError:
            # A server from an earlier release. Framework folders there can only have been put in by hand.
            if {'oxide', 'carbon'} & set(os.listdir(fd)) or os.path.lexists(GAME / FRAMEWORKS['oxide']['marker']):
                raise AddedByHand(by_hand) from None
            return dict(name='none')
    require(isinstance(record, dict) and record.get('name') in ('none', *FRAMEWORKS), 'Unreadable framework record.')
    # Kept plugin folders are normal on a server recorded as vanilla. A framework's own program is not.
    if record['name'] == 'none' and any(os.path.lexists(GAME / item['marker']) for item in FRAMEWORKS.values()):
        raise AddedByHand(by_hand)
    return record


def installed_framework():
    record = framework_record()
    require(not record.get('installing'), f'A framework installation did not finish. Run {command()} framework.')
    return record['name']


def framework_label():
    try:
        record = framework_record()
    except FileNotFoundError:
        return 'none (vanilla)'
    except AddedByHand:
        return 'added by hand, not managed'
    if record['name'] == 'none':
        return 'none (vanilla)'
    return f'{FRAMEWORKS[record["name"]]["title"]} {printable(record.get("version", ""))[:40]}'.strip()


def write_record(game, record):
    write_file(game / FRAMEWORK_RECORD, json.dumps(record).encode(), 0o600)


def disable_carbon_updates(game):
    """Carbon otherwise replaces itself and its hooks from the internet at each start, unverified."""
    path = game / 'carbon/config.json'
    require(not path.parent.is_symlink() and not path.is_symlink(), 'Unexpected link in the Carbon folder.')
    path.parent.mkdir(exist_ok=True)
    try:
        config = json.loads(path.read_text(encoding='utf-8-sig')) if path.exists() else {}
        updates = dict(config.get('SelfUpdating') or {}, Enabled=False, HookUpdates=False)
        if config.get('SelfUpdating') != updates:
            write_file(path, json.dumps(dict(config, SelfUpdating=updates), indent=2).encode(), 0o600)
    except (AttributeError, TypeError, UnicodeError, ValueError):
        raise ValueError(f'{path} cannot be read, so Carbon\'s self-update cannot be switched off. '
                         'Correct or move that file.') from None


def framework_environment():
    """What the game process needs for the installed framework. Refuses to start a half-present one."""
    try:
        name = installed_framework()
    except AddedByHand:
        return {}  # Started as it was before the manager knew about frameworks.
    if name == 'none':
        return {}
    require((GAME / FRAMEWORKS[name]['marker']).is_file(),
            f'{FRAMEWORKS[name]["title"]} files are missing, perhaps after a repair by SteamCMD. '
            f'Run {command()} framework {name}.')
    if name == 'oxide':
        return {}
    loader = GAME / 'libdoorstop.so'
    require(loader.is_file() and not loader.is_symlink(), f'Carbon\'s loader is missing. Run {command()} framework carbon.')
    disable_carbon_updates(GAME)
    # The same settings as Carbon's own carbon/tools/environment.sh, which is not run.
    return dict(DOORSTOP_ENABLED='1', DOORSTOP_TARGET_ASSEMBLY=str(GAME / FRAMEWORKS['carbon']['marker']),
                LD_PRELOAD=str(loader), LD_LIBRARY_PATH=f'{GAME}:{GAME}/RustDedicated_Data/Plugins/x86_64')


def add_framework(game, release, archive):
    """Install a downloaded and verified framework into a game folder."""
    extract_framework(archive, game, release['name'])
    archive.unlink()
    if release['name'] == 'carbon':
        require((game / 'libdoorstop.so').is_file(), 'The archive does not hold Carbon\'s loader. Nothing was switched.')
        disable_carbon_updates(game)
    write_record(game, release)


def plugin_items(game):
    """Relative paths of the plugins, settings and data that belong to the owner."""
    items = []
    for top in PLUGIN_FOLDERS:
        path = game / top
        if not os.path.lexists(path):
            continue
        # A link or file in place of the folder is listed as it is and never looked into.
        if top in NOT_OWNED and path.is_dir() and not path.is_symlink():
            try:
                items += [f'{top}/{child}' for child in sorted(os.listdir(path)) if child not in NOT_OWNED[top]]
                continue
            except PermissionError:
                pass
        items.append(top)
    return items


def live_extensions(game):
    """Extensions the owner added beside Oxide's own files."""
    managed = game / MANAGED
    if managed.parent.is_symlink() or managed.is_symlink():
        return []
    return sorted(managed.glob('Oxide.Ext.*.dll'))


def recorded_items(expected):
    """The same list, from the manifest saved with a backup. Anything else is refused."""
    require(isinstance(expected, dict) and set(expected) <= set(PLUGIN_FOLDERS), 'Unexpected plugin backup.')
    items = []
    for top, content in expected.items():
        if top in NOT_OWNED:
            require(isinstance(content, dict) and not set(content) & (NOT_OWNED[top] | {'', '.', '..'})
                    and not any('/' in child for child in content), 'Unexpected plugin backup.')
            items += [f'{top}/{child}' for child in sorted(content)]
        else:
            items.append(top)
    return items


def plain_manifest(path, skipped):
    """Like manifest, but links, special and unreadable files are left out and listed in `skipped`."""
    try:
        mode = os.lstat(path).st_mode
        if stat.S_ISDIR(mode):
            found = {}
            for name in sorted(os.listdir(path)):
                content = plain_manifest(path / name, skipped)
                if content is not None:
                    found[name] = content
            return found
        if stat.S_ISREG(mode):
            with path.open('rb') as stream:
                return hashlib.file_digest(stream, 'sha256').hexdigest()
    except PermissionError:
        pass
    skipped.append(path)
    return None


def holds(found, expected):
    """Everything expected is there and unchanged. A framework may have added its own files beside it."""
    if isinstance(expected, dict):
        return isinstance(found, dict) and all(name in found and holds(found[name], item)
                                               for name, item in expected.items())
    return found == expected


def copy_plain(source, target, expected):
    """Write the files of a plain_manifest, never through a link at the destination."""
    if isinstance(expected, dict):
        require(not target.is_symlink() and (target.is_dir() or not os.path.lexists(target)),
                f'{target} should be an ordinary folder.')
        target.mkdir(parents=True, exist_ok=True)
        for name, content in expected.items():
            copy_plain(source / name, target / name, content)
    else:
        require(target.is_symlink() or not target.is_dir(), f'{target} is a folder where a file is expected.')
        target.parent.mkdir(parents=True, exist_ok=True)
        target.unlink(missing_ok=True)
        shutil.copy2(source, target, follow_symlinks=False)


def copy_items(source, target, items):
    """Verified copies of plugin items from one game or backup folder into another.

    A link or special file is reported and left out. It is never followed, and it never stops a backup.
    """
    for item in items:
        first, last = source / item, target / item
        require(not first.parent.is_symlink() and not last.parent.is_symlink(), 'Plugin files may not be links.')
        skipped = []
        expected = plain_manifest(first, skipped)
        if item in PLUGIN_FOLDERS and expected is not None and not isinstance(expected, dict):
            skipped.append(first)
            expected = None
        for path in skipped:
            print(f'WARNING: not copied, because it is a link, a special file or unreadable: {path}')
        if expected is None:
            continue
        copy_plain(first, last, expected)
        require(holds(plain_manifest(last, []), expected) and plain_manifest(first, []) == expected,
                'A plugin file copy failed its check.')


def carry_plugins(candidate, wanted):
    """Take the owner's plugin files and extensions into a new game folder."""
    kept = GAME / EXTENSIONS
    folder_is_plain = kept.is_dir() and not kept.is_symlink()
    copy_items(GAME, candidate, [item for item in plugin_items(GAME) if item != EXTENSIONS or not folder_is_plain])
    found = {name: kept for name in sorted(os.listdir(kept))} if folder_is_plain else {}
    found.update((path.name, path.parent) for path in live_extensions(GAME))
    target = candidate / (MANAGED if wanted == 'oxide' else EXTENSIONS)
    for name, parent in found.items():
        # The new release's own file wins.
        if wanted == 'oxide' and os.path.lexists(target / name):
            continue
        copy_items(parent, target, [name])
        if wanted == 'oxide' and os.path.lexists(target / name):
            print(f'Carried your extension {name}. Check that it supports the new build.')


def plugin_size(extensions, items):
    size = sum(path.stat().st_size for path in extensions if path.is_file() and not path.is_symlink())
    for item in items:
        path = GAME / item
        if path.is_symlink():
            continue
        if path.is_file():
            size += path.stat().st_size
        for root, _, names in os.walk(path):
            size += sum(info.st_size for info in (os.lstat(os.path.join(root, name)) for name in names)
                        if stat.S_ISREG(info.st_mode))
    return size


def save_plugins(snapshot):
    """Add the plugins, their settings and data to an unfinished backup. True if there are any."""
    items, extensions = plugin_items(GAME), live_extensions(GAME)
    if not items and not extensions:
        return False
    require(shutil.disk_usage(snapshot).free > plugin_size(extensions, items) + 1024**3, 'Insufficient free space.')
    data = snapshot / 'plugins.d'
    copy_items(GAME, data, items)
    copy_items(GAME / MANAGED, data / EXTENSIONS, [path.name for path in extensions])
    if not data.is_dir():
        return False
    (snapshot / 'plugins.json').write_text(json.dumps(
        dict(framework=known(lambda: framework_record()['name']), files=manifest(data))))
    return True


def verify_plugins(snapshot):
    """The plugin part of a backup: the framework it was made with and its manifest, or None."""
    data, record = snapshot / 'plugins.d', snapshot / 'plugins.json'
    if not os.path.lexists(data) and not os.path.lexists(record):
        return None
    require(not record.is_symlink(), 'Unexpected link.')
    saved = json.loads(record.read_text())
    require(isinstance(saved, dict) and saved.get('framework') in (None, 'none', *FRAMEWORKS),
            'Unexpected plugin backup.')
    recorded_items(saved.get('files'))
    require(manifest(data) == saved['files'], 'Snapshot failed verification.')
    return saved


def plugin_moves(snapshot, files, work, current, keep):
    """The renames that make the plugin files match a backup, staged and checked before any is done.

    The current files are moved into `work`, not deleted. Those of the framework `keep` stay.
    """
    stays = {keep, EXTENSIONS if keep == 'oxide' else None}
    items = [item for item in recorded_items(files) if item.split('/')[0] not in stays]
    staged = work / 'plugins-new'
    copy_items(snapshot / 'plugins.d', staged, items)
    incoming = []
    for item in items:
        if item == EXTENSIONS and current == 'oxide':
            incoming += [(staged / item / name, GAME / MANAGED / name) for name in sorted(os.listdir(staged / item))]
        else:
            incoming.append((staged / item, GAME / item))
    # Links stay where the owner put them.
    outgoing = [item for item in plugin_items(GAME)
                if item.split('/')[0] not in stays and not (GAME / item).is_symlink()]
    if EXTENSIONS not in stays:
        outgoing += [f'{MANAGED}/{path.name}' for path in live_extensions(GAME)]
    leaving = {GAME / item for item in outgoing}
    for _, destination in incoming:
        for parent in list(destination.relative_to(GAME).parents)[:-1]:
            path = GAME / parent
            require(not path.is_symlink() and (path.is_dir() or not os.path.lexists(path) or path in leaving),
                    f'{path} is a link or a file. Move it aside first. Nothing was changed.')
        require(destination in leaving or not os.path.lexists(destination),
                f'{destination} is a link or is in the way. Move it aside first. Nothing was changed.')
    return [(GAME / item, work / 'plugins-previous' / item) for item in outgoing] + incoming


def move_all(moves):
    """Do every rename, or put back the ones already done."""
    done = []
    try:
        for source, destination in moves:
            destination.parent.mkdir(parents=True, exist_ok=True)
            source.rename(destination)
            done.append((source, destination))
    except BaseException:
        for source, destination in reversed(done):
            destination.rename(source)
        raise


def choose_framework():
    current = framework_label()
    print('Installed:', current)
    print('oxide and carbon are plugin frameworks. vanilla removes them. Plugins and their data are kept.')
    return ask('Install oxide, carbon or vanilla (Enter to cancel): ').lower()


# Plugins of the installed framework. A disabled plugin is moved beside the plugin folder, never deleted.


def plugin_folder():
    name = installed_framework()
    require(name != 'none', f'No plugin framework is installed. Run {command()} framework.')
    base = GAME / name
    for path in (base, base / 'plugins', base / 'plugins-disabled'):
        require(not path.is_symlink() and (path.is_dir() or not os.path.lexists(path)), f'Unexpected {path}.')
    return name, base


def plugin_inventory():
    name, base = plugin_folder()
    settings = base / ('configs' if name == 'carbon' else 'config')

    def listed(path):
        try:
            return sorted(os.listdir(path))
        except FileNotFoundError:
            return []

    data = listed(base / 'data')
    rows = []
    for state, part in (('on', 'plugins'), ('off', 'plugins-disabled')):
        for file in listed(base / part):
            stem, suffix = os.path.splitext(file)
            if suffix in PLUGIN_SUFFIXES:
                rows.append([printable(stem), state, os.path.isfile(settings / (stem + '.json')),
                             any(entry == stem or os.path.splitext(entry)[0] == stem for entry in data)])
    return name, str(base), rows


def show_plugins(inventory):
    name, base, rows = inventory
    print(f'Framework: {FRAMEWORKS[name]["title"]}. Plugins are the files in {base}/plugins.')
    if not rows:
        print('No plugins found.')
        return
    print(f'{"Plugin":<34}{"State":<7}{"Settings":<10}Data')
    for stem, state, has_settings, has_data in rows:
        print(f'{stem[:33]:<34}{state:<7}{"yes" if has_settings else "no":<10}{"yes" if has_data else "no"}')


def move_plugin(identity, action, plugin):
    _, base = plugin_folder()
    source, target = (base / 'plugins', base / 'plugins-disabled')[::1 if action == 'disable' else -1]
    files = [plugin + suffix for suffix in PLUGIN_SUFFIXES if os.path.lexists(source / (plugin + suffix))]
    require(files, f'No plugin named {plugin} to {action}. Run {command()} plugins.')
    for file in files:
        require((source / file).is_file() and not (source / file).is_symlink(), 'Unexpected plugin file.')
        require(not os.path.lexists(target / file), f'{target / file} already exists. Nothing was changed.')
    backup(identity)
    target.mkdir(exist_ok=True)
    for file in files:
        os.rename(source / file, target / file)


def migration_files():
    """(file in the other framework, place in the installed one) for everything not already there."""
    name, base = plugin_folder()
    other = next(framework for framework in FRAMEWORKS if framework != name)
    old = GAME / other
    require(old.is_dir() and not old.is_symlink(), f'There is no {other} folder to copy from.')
    pairs = list(zip(MIGRATED_FOLDERS[other], MIGRATED_FOLDERS[name]))
    pairs.append(('plugins-disabled', 'plugins-disabled'))
    found, skipped, taken = [], 0, set()
    for state in ('plugins', 'plugins-disabled'):
        if (base / state).is_dir():
            taken |= {stem for stem, suffix in map(os.path.splitext, os.listdir(base / state))
                      if suffix in PLUGIN_SUFFIXES}
    for first, second in pairs:
        if not os.path.lexists(old / first):
            continue
        manifest(old / first)  # Refuses links and special files.
        for path in sorted((old / first).rglob('*')):
            if path.is_dir():
                continue
            destination = base / second / path.relative_to(old / first)
            # A plugin already there, on or off, stays as the owner left it.
            plugin = (second.startswith('plugins') and path.parent == old / first
                      and path.suffix in PLUGIN_SUFFIXES)
            if os.path.lexists(destination) or plugin and path.stem in taken:
                skipped += 1
            else:
                if plugin:
                    taken.add(path.stem)
                found.append((path, destination))
    return other, found, skipped


def migration_summary():
    other, found, skipped = migration_files()
    return other, installed_framework(), len(found), skipped


def migrate_plugins(identity):
    _, found, _ = migration_files()
    backup(identity)
    base = plugin_folder()[1]
    for source, destination in found:
        destination.parent.mkdir(parents=True, exist_ok=True)
        require(os.path.realpath(destination.parent).startswith(os.path.realpath(base) + os.sep),
                'The destination goes through a link.')
        with source.open('rb') as data, destination.open('xb') as out:
            shutil.copyfileobj(data, out)
    return len(found)


@contextlib.contextmanager
def stopped_server():
    """Hold every lock on the selected, stopped server."""
    require((HOME / 'configured').is_file(), 'Incomplete installation.')
    require_stopped()
    with exclusive(NAME):
        require_stopped()
        with game_lock():
            yield


def plugins_command(args):
    c = read_settings(SETTINGS)
    identity = c['identity']
    if not args:
        return show_plugins(as_account(plugin_inventory))
    action = args[0]
    require(action in ('disable', 'enable', 'migrate') and len(args) == (1 if action == 'migrate' else 2),
            'Usage: plugins | plugins disable NAME | plugins enable NAME | plugins migrate')
    with stopped_server():
        if action == 'migrate':
            other, name, count, skipped = as_account(migration_summary)
            print(f'Copies plugins, settings, data and language files from {other} to {name}.')
            print(f'{count} files to copy, {skipped} already there and left alone. The {other} folder is not changed.')
            print('Not every plugin or data file works with both. Permissions and data are not guaranteed to carry over.')
            if not count:
                return
            confirm(f'MIGRATE {identity}')
            print('Copied', as_account(lambda: migrate_plugins(identity)), 'files.')
            return
        plugin = args[1].removesuffix('.cs').removesuffix('.cszip')
        require(re.fullmatch(PLUGIN_NAME, plugin), 'Give the plugin name shown by plugins.')
        print(f'{action.title()} {plugin}. Its settings and data stay where they are.')
        if action == 'enable':
            say('DANGER', PLUGIN_WARNING, 'danger')
        confirm(f'{action.upper()} {plugin}')
        as_account(lambda: move_plugin(identity, action, plugin))
        print(f'{plugin} is now {"off" if action == "disable" else "on"}.')


def map_stem(url):
    return urllib.parse.unquote(os.path.splitext(os.path.basename(urllib.parse.urlsplit(url).path))[0])


def reserved_map(url):
    """A custom map saved under the procedural name would share, and lose, procedural worlds' saves on a wipe."""
    return bool(url) and bool(re.fullmatch(r'(?i)proceduralmap(\.[0-9]+)*', map_stem(url)))


def require_own_save_name(url):
    require(not reserved_map(url), 'A custom map file cannot be named proceduralmap, because its saves would be '
            f'mistaken for procedural worlds. Use a link with another file name, or {command()} map procedural.')


def map_digest(url):
    """Download the map once to show that the link serves a file. The game downloads it again itself."""
    digest, first = hashlib.sha256(), bytearray()
    with map_copy() as keep:
        def consume(block):
            if not first:
                first.extend(block[:1])
            digest.update(block)
            keep.write(block)

        size = read_url(url, 1 << 30, consume)
        require(size >= 1024, 'The map file is implausibly small.')
        require(first != b'<', 'The link returned a web page instead of a map. Use a direct download link.')
        keep.done(digest.hexdigest())
    return digest.hexdigest()


# A copy of each checked map is kept, so that it can be uploaded again if its link stops working.
MAP_COPIES = 3
MAP_COPY_SPACE = 5 << 30


class map_copy:
    """Collects a download into map-cache. Keeping it is a convenience: a failure never fails the check."""

    def __enter__(self):
        self.stream = None
        with contextlib.suppress(OSError):
            folder = HOME / 'map-cache'
            if shutil.disk_usage(HOME).free >= MAP_COPY_SPACE:
                folder.mkdir(mode=0o700, exist_ok=True)
                if not folder.is_symlink():
                    self.stream = tempfile.NamedTemporaryFile(dir=folder, suffix='.part', delete=False)
        return self

    def write(self, block):
        if self.stream:
            try:
                self.stream.write(block)
            except OSError:
                self.drop()

    def done(self, digest):
        if not self.stream:
            return
        with contextlib.suppress(OSError):
            folder = Path(self.stream.name).parent
            self.stream.close()
            os.replace(self.stream.name, folder / (digest + '.map'))
            self.stream = None
            for old in sorted(folder.glob('*.map'), key=lambda path: path.stat().st_mtime)[:-MAP_COPIES]:
                old.unlink()

    def drop(self):
        if self.stream:
            with contextlib.suppress(OSError):
                self.stream.close()
            with contextlib.suppress(OSError):
                os.unlink(self.stream.name)
            self.stream = None

    def __exit__(self, *error):
        self.drop()


def fingerprints():
    """Link to SHA-256, as last accepted on this server."""
    value = read_record('map-fingerprints.json')
    return {url: digest for url, digest in value.items()
            if isinstance(digest, str) and re.fullmatch('[a-f0-9]{64}', digest)}


def remember_map(url, digest):
    value = fingerprints()
    value[url] = digest
    write_record_file('map-fingerprints.json', value)


def check_switch(c, updated, expected=None):
    """Before settings move to another custom map: refuse a file that changed since it was last accepted."""
    url = updated.get('mapurl')
    if not url or url == c.get('mapurl'):
        return
    # The last accepted file counts, which may be newer than the one noted when the map was saved.
    expected = fingerprints().get(url) or expected
    print('Checking the map file.', flush=True)

    def fetch():
        try:
            return map_digest(url)
        except (OSError, BrokenDownload):
            return None

    # A link that serves something else than a map is refused by map_digest itself.
    digest = as_account(fetch)
    if digest is None:
        # The game may still hold the file, so an unreachable link is reported and the choice stays yours.
        say('INFO', 'The map link could not be checked. If it no longer works, the server may not start.', 'info')
        return
    require(not expected or expected == digest, 'The map at this link changed since it was last checked. Nothing '
            f'was changed. To accept the new file, set the link again: {command()} map LINK')
    if not expected:
        remember_map(url, digest)


def map_cache(args):
    place = HOME / 'map-cache'

    def kept():
        if not place.is_dir() or place.is_symlink():
            return []
        return [(path.name, path.stat().st_size) for path in sorted(place.glob('*.map'))]

    # The server account controls this folder, so it is only ever read and emptied as that account.
    copies = as_account(kept)
    if not args:
        if not copies:
            print('No kept map copies.')
            return
        links = {digest: url for url, digest in fingerprints().items()}
        links.update({item['sha256']: item['mapurl'] for item in read_maps()['maps'].values() if 'sha256' in item})
        for name, size in copies:
            link = links.get(name[:-len('.map')], 'link not recorded')
            print(f'{printable(place / name)}  {size_text(size)}  {printable(link)}')
        return
    require(args == ('clear',), 'Usage: map cache | map cache clear')
    with exclusive(NAME):
        confirm('CLEAR MAPS')

        def clear():
            if place.is_dir() and not place.is_symlink():
                for path in [*place.glob('*.map'), *place.glob('*.part')]:
                    path.unlink()

        as_account(clear)
    print('Deleted the kept map copies.')


# Settings editor, history, presets, saved configurations, saved maps and map rotation.
#
# Every change goes through apply_settings: it is checked, shown, confirmed by a typed phrase and recorded in
# the history, and a change of map or size makes a checked backup first. Nothing here needs a text editor.

# Game settings that are only passed to the game once chosen: (launch variable, allowed values).
OPTIONS = {
    'gamemode': ('server.gamemode', 'vanilla|softcore|hardcore'),
    'pve': ('server.pve', 'true|false'),
    'website': ('server.url', r'https://[A-Za-z0-9.-]+(:[0-9]{2,5})?(/[A-Za-z0-9._~%/-]*)?(\?[A-Za-z0-9=&_.-]*)?'),
    'headerimage': ('server.headerimage', r'https://[A-Za-z0-9.-]+(:[0-9]{2,5})?/[A-Za-z0-9._~%/-]*\.(png|jpg|jpeg)'
                                          r'(\?[A-Za-z0-9=&_.-]*)?'),
    'radiation': ('server.radiation', 'true|false'),
    'stability': ('server.stability', 'true|false'),
    'decayscale': ('decay.scale', r'[0-9](\.[0-9]{1,2})?'),
}
# (group, setting, label, explanation). The numbers in the editor follow this order.
EDITABLE = (
    ('What players see', 'hostname', 'Server name', 'Shown in the server list. Letters, digits, spaces and . , ! ( ) -'),
    ('What players see', 'description', 'Description', 'Shown when a player looks at your server.'),
    ('What players see', 'website', 'Website link', 'An https address shown with your server.'),
    ('What players see', 'headerimage', 'Header image link', 'An https link to a .png or .jpg picture.'),
    ('Players and rules', 'maxplayers', 'Player limit', 'From 1 to 500. More players need more memory.'),
    ('Players and rules', 'gamemode', 'Game mode', 'vanilla, softcore or hardcore.'),
    ('Players and rules', 'pve', 'PvE', 'true stops players from hurting each other. false is normal Rust.'),
    ('World', 'seed', 'Map seed', 'From 1 to 2147483647. A different number is a different map.'),
    ('World', 'worldsize', 'Map size', 'From 1000 to 6000. Bigger maps need more memory and disk space.'),
    ('Network', 'ip', 'Who can join', '127.0.0.1 is this computer only. 0.0.0.0 allows other computers.'),
    ('Network', 'port', 'Game port (UDP)', 'From 1024 to 65535. Firewall and router rules must match.'),
    ('Network', 'queryport', 'Server list port (UDP)', 'From 1024 to 65535. Firewall and router rules must match.'),
    ('Network', 'rcon', 'Reserved local port', 'Kept for local administration. It is not opened to anyone.'),
    ('Game rules', 'radiation', 'Radiation', 'false turns radiation off everywhere. true is normal Rust.'),
    ('Game rules', 'stability', 'Building stability', 'false lets buildings stand without support. true is normal Rust.'),
    ('Game rules', 'decayscale', 'Decay speed', '0 stops buildings decaying, 1 is normal Rust, up to 9.99.'),
)
LABELS = {key: label for _, key, label, _ in EDITABLE} | {'mapurl': 'Custom map'}
# What a saved configuration holds: nothing that ties it to one server or its network.
PORTABLE = ('hostname', 'description', 'maxplayers', 'seed', 'worldsize', 'mapurl', *OPTIONS)
RESTORABLE = (*PORTABLE, 'ip', *PORTS)
# name: (description, changes). None returns a game setting to the game's own default.
PRESETS = {
    'small': ('A few friends on a compact map', dict(maxplayers='10', worldsize='2500')),
    'medium': ('Up to 25 players', dict(maxplayers='25', worldsize='3000')),
    'standard': ('Up to 50 players, the usual starting point', dict(maxplayers='50', worldsize='3500')),
    'large': ('Up to 100 players on a big map. Needs much more memory', dict(maxplayers='100', worldsize='4250')),
    'normal-rules': ('Ordinary Rust rules', dict(gamemode=None, pve=None)),
    'peaceful': ('Players cannot hurt each other (PvE)', dict(pve='true')),
    'softcore': ('Softcore game mode, gentler on death', dict(gamemode='softcore')),
    'hardcore': ('Hardcore game mode, fewer helps', dict(gamemode='hardcore')),
}
HISTORY_ID = r'[0-9]{8}-[0-9]{6}-[0-9]{9}'


def valid_option(key, value):
    return isinstance(value, str) and len(value) <= 200 and bool(re.fullmatch(OPTIONS[key][1], value))


def check_settings(c):
    require(isinstance(c, dict) and all(valid(k, c.get(k)) for k in FIELDS), 'Invalid settings.')
    require(len({c[k] for k in PORTS}) == 3, 'Choose three different ports.')
    require(valid_map(c) and all(valid_option(k, c[k]) for k in OPTIONS if k in c), 'Invalid settings.')
    require_own_save_name(c.get('mapurl'))


def world_of(c):
    return ('link', c['mapurl']) if c.get('mapurl') else ('seed', c['seed'], c['worldsize'])


def describe_world(c):
    return (f'custom map {c["mapurl"]}' if c.get('mapurl')
            else f'procedural, seed {c["seed"]}, size {c["worldsize"]}')


def shown_value(key, value):
    if value is None:
        return 'none' if key == 'mapurl' else 'game default'
    return value


def differences(before, after):
    return [(key, before.get(key), after.get(key)) for key in RESTORABLE if before.get(key) != after.get(key)]


def change_lines(before, after):
    return [f'  {LABELS[key]}: {shown_value(key, old)} -> {shown_value(key, new)}'
            for key, old, new in differences(before, after)]


def record_change(before, after, reason):
    """Kept before the settings are written, so no applied change is ever missing from the history."""
    place = SETTINGS.parent / 'history'
    public_directory(place, 0o700)
    now = time.time_ns()
    name = time.strftime('%Y%m%d-%H%M%S-', time.localtime(now // 10**9)) + f'{now % 10**9:09d}'
    # Sorts in the order the changes were made, even after the clock has been set back.
    latest = max((path.stem for path in place.glob('*.json') if re.fullmatch(HISTORY_ID, path.stem)), default='')
    if name <= latest:
        digits = f'{int(latest.replace("-", "")) + 1:023d}'
        name = f'{digits[:8]}-{digits[8:14]}-{digits[14:]}'
    entry = dict(format=1, time=datetime.now().isoformat(timespec='seconds'), reason=reason, before=before,
                 after=after)
    write_file(place / (name + '.json'), json.dumps(entry).encode(), 0o600)
    return name


def history():
    """(ID, entry) newest first. Anything unreadable is left alone and not listed."""
    place = SETTINGS.parent / 'history'
    if not place.is_dir() or place.is_symlink():
        return []
    found = []
    for path in sorted(place.glob('*.json'), reverse=True):
        if not re.fullmatch(HISTORY_ID, path.stem):
            continue
        try:
            entry = json.loads(small_text(path))
            require(isinstance(entry['before'], dict) and isinstance(entry['after'], dict), 'Incomplete.')
        except (OSError, ValueError, KeyError, TypeError, RecursionError):
            continue
        found.append((path.stem, entry))
    return found


def show_history():
    entries = history()
    if not entries:
        print('No recorded changes yet.')
    for name, entry in entries[:30]:
        print(f'{name}  {printable(str(entry.get("time", "")))[:19].replace("T", " ")}  '
              f'{printable(str(entry.get("reason", "")))[:40]}')
        for line in known(lambda: change_lines(entry['before'], entry['after'])) or []:
            print(printable(line))
    if len(entries) > 30:
        print(f'{len(entries) - 30} older changes are kept in {SETTINGS.parent / "history"}.')
    return entries


def memory_warning(c):
    ram = known(measured_ram)
    if ram and ram < 12 and (int(c['worldsize']) > 3000 or int(c['maxplayers']) > 25):
        say('INFO', f'This computer has {ram:.1f} GiB of memory, which may be too little for this map size or '
            'player limit.', 'info')


def apply_settings(c, updated, reason):
    """Show what would change, then apply it after a typed confirmation. True when saved."""
    check_settings(updated)
    conflicts(updated)
    if not differences(c, updated):
        print('Nothing to change.')
        return False
    identity = c['identity']
    new_world = world_of(c) != world_of(updated)
    print('Changes:')
    print('\n'.join(change_lines(c, updated)))
    print('They take effect the next time the server starts.')
    memory_warning(updated)
    if any(c[key] != updated[key] for key in ('ip', *PORTS)):
        print(f'The network settings change. Check firewall and router rules with {command()} network.')
    if new_world:
        print('A different map or size starts a new world. The current saves are kept and a checked backup is made '
              'first.')
    with stopped_server():
        require(read_settings(SETTINGS) == c, 'The settings changed while you were deciding. Start again.')
        if any(c[key] != updated[key] for key in PORTS):
            available(updated)
        confirm(f'{"NEW WORLD" if new_world else "APPLY"} {identity}')
        require_stopped()
        if new_world:
            final_backup(identity)
        record_change(c, updated, reason)
        write_file(SETTINGS, json.dumps(updated).encode(), 0o644)
        # A custom map server can change its unused seed or size. The approval still covers the same world.
        if not new_world:
            follow_schedule(c, updated)
    if new_world and os.path.lexists(SETTINGS.parent / 'wipe.json'):
        print(f'The wipe schedule was approved for the old map. Set it up again with {command()} wipes.')
    print(f'Saved. To undo: {command()} config history, then {command()} config restore ID.')
    return True


def with_value(c, key, value):
    """`c` with one setting changed. A value of None returns it to its default."""
    require(key in {item[1] for item in EDITABLE},
            'Settings that can be changed: ' + ', '.join(item[1] for item in EDITABLE))
    updated = dict(c)
    if value is None and key in OPTIONS:
        updated.pop(key, None)
        return updated
    if value is None:
        require(key not in PORTS, 'A port has no single default. Type the number you want.')
        value = FIELDS[key][1]
    ok = valid_option(key, value) if key in OPTIONS else valid(key, value)
    require(ok, f'Not a valid value for {LABELS[key].lower()}: {next(e[3] for e in EDITABLE if e[1] == key)}')
    updated[key] = value
    return updated


def show_config(c, updated=None):
    updated, group = updated or c, None
    for number, (section, key, label, _) in enumerate(EDITABLE, 1):
        if section != group:
            group = section
            print(paint(section, 'group'))
        changed = '  (changed, not saved yet)' if c.get(key) != updated.get(key) else ''
        print(f'  [{number:2}] {label}: {shown_value(key, updated.get(key))}{changed}')
    print(f'Fixed after installation: save folder {c["identity"]}, build {c["branch"]}.')
    if updated.get('mapurl'):
        print(f'A custom map is in use, so seed and size have no effect. See {command()} map.')


def search_settings(term):
    """List the settings whose group, name, label or explanation hold every word typed."""
    words = printable(term).lower().split()
    found = [(number, entry) for number, entry in enumerate(EDITABLE, 1)
             if words and all(word in ' '.join(entry).lower() for word in words)]
    if not found:
        print('Nothing matches. Try one word, such as port, map, players or backup.')
    for number, (section, key, label, explanation) in found:
        print(f'  [{number:2}] {label} ({section}): {explanation}')


def edit_one(updated, number):
    _, key, label, explanation = EDITABLE[number - 1]
    print(f'\n{label}. {explanation}')
    print(f'Now: {shown_value(key, updated.get(key))}. Default: '
          f'{"game default" if key in OPTIONS else "no single default" if key in PORTS else FIELDS[key][1]}.')
    value = ask('New value, - for the default, or Enter to keep: ')
    if not value:
        return updated
    try:
        return with_value(updated, key, None if value == '-' else value)
    except ValueError as error:
        print(error)
        return updated


def config_editor():
    c = read_settings(SETTINGS)
    updated = dict(c)
    screen('SERVER SETTINGS')
    if unit_state(UNIT) != 'inactive':
        print(f'You can look and try values now. To save them, stop the server first: {command()} stop')
    listed = True
    while True:
        print()
        if listed:
            show_config(c, updated)
        listed = True
        choice = ask('Number to change, / word to search, h history, u undo to an earlier one, s save as a named '
                     'configuration, l load one, or Enter when done: ')
        if choice == '':
            break
        if choice.startswith('/'):
            search_settings(choice[1:])
            listed = False
            continue
        if choice in map(str, range(1, len(EDITABLE) + 1)):
            updated = edit_one(updated, int(choice))
            continue
        if choice == 'h':
            show_history()
            continue
        if choice == 's':
            name = ask('Name for the settings now saved (lowercase letters, digits, hyphens): ')
            if name:
                save_configuration(name)
            continue
        if choice in ('u', 'l'):
            if updated != c:
                print('Save or give up your changes first (Enter).')
            elif choice == 'u':
                return restore_configuration(None)
            else:
                show_saved_configurations()
                name = ask('Name to load, or Enter to cancel: ')
                return load_configuration(name) if name else None
    if updated != c:
        apply_settings(c, updated, 'settings editor')


def restore_configuration(name):
    if not name:
        if not show_history():
            return
        name = ask('ID of the change to undo (brings back the settings from before it), or Enter to cancel: ')
        if not name:
            return
    entry = dict(history()).get(name)
    require(entry, f'No recorded change with that ID. See {command()} config history.')
    c = read_settings(SETTINGS)
    updated = {key: value for key, value in c.items() if key not in ('mapurl', *OPTIONS)}
    updated.update({key: entry['before'][key] for key in RESTORABLE if key in entry['before']})
    print(f'Brings back the settings from before change {name}.')
    check_switch(c, updated)
    apply_settings(c, updated, 'restored an earlier configuration')


def earlier_settings():
    """(where from, settings) for every saved copy of this server's settings, newest first."""
    for name, entry in history():
        yield f'change {name}', entry['after']
    for name in reversed(known(snapshot_names) or []):
        def read():
            with folder(BACKUPS.name, name) as fd:
                return json.loads(small_text('settings.json', fd))

        yield f'backup {name}', known(read)


def repair_settings():
    """For a settings file that can no longer be read: put back the newest usable copy."""
    require(known(lambda: read_settings(SETTINGS)) is None, 'The settings are readable. Nothing to repair. To undo '
            f'a change, use {command()} config restore.')
    for source, found in earlier_settings():
        try:
            if source.startswith('backup '):
                # The server account can write this copy, so it decides neither who owns the server nor its build.
                found = {key: found[key] for key in (*FIELDS, 'mapurl', 'launch', *OPTIONS) if key in found}
                found.update(owner='', branch='stable')
            check_settings(found)
            require((GAME / 'server' / found['identity']).is_dir() and isinstance(found.get('launch', True), bool),
                    'Not for this server.')
            conflicts(found)
        except (ValueError, OSError, KeyError, TypeError):
            continue
        break
    else:
        raise ValueError('No usable earlier copy of the settings was found. Nothing was changed.')
    print(f'The settings cannot be read. The newest usable copy is from {source}.')
    if source.startswith('backup '):
        print('That copy could have been changed by anything running as the server account. Check every line.')
        print('The owner is not taken from it. Owners and moderators already in the game are not changed.')
        found['branch'] = ask('Which build does this server use, stable or staging? [stable] ') or 'stable'
        require(valid('branch', found['branch']), 'Type stable or staging. Nothing was changed.')
    for key in (*FIELDS, 'mapurl', *OPTIONS):
        if key in found:
            print(f'  {LABELS.get(key, FIELDS.get(key, (key,))[0])}: {found[key] or "none"}')
    print('  World:', describe_world(found))
    with stopped_server():
        confirm(f'REPAIR {found["identity"]}')
        if os.path.lexists(SETTINGS):
            write_file(SETTINGS.with_name('settings-damaged-' + secrets.token_hex(4)), SETTINGS.read_bytes(), 0o600)
        public_directory(SETTINGS.parent, 0o755)
        write_file(SETTINGS, json.dumps(found).encode(), 0o644)
        if os.path.lexists(SETTINGS.parent / 'wipe.json'):
            print(f'Check the wipe schedule with {command()} wipes.')
    print(f'Repaired. Check the settings with {command()} config show before starting.')


def configuration_path(name):
    require(instance_name(name), 'Use 1-24 lowercase letters, digits or inner hyphens, starting with a letter.')
    return CONFIG / 'saved-configurations' / (name + '.json')


def read_configuration(name):
    path = configuration_path(name)
    require(path.is_file() and not path.is_symlink(), f'No saved configuration named {name}.')
    data = json.loads(small_text(path))
    require(isinstance(data, dict) and data.get('format') == 1 and isinstance(data.get('settings'), dict)
            and set(data['settings']) <= set(PORTABLE), f'The saved configuration {name} is damaged.')
    return data['settings']


def show_saved_configurations():
    place = CONFIG / 'saved-configurations'
    names = sorted(path.stem for path in place.glob('*.json') if instance_name(path.stem)) if place.is_dir() else []
    if not names:
        print(f'No saved configurations. Make one with {command()} config save NAME.')
    for name in names:
        saved = known(lambda: read_configuration(name))
        print(f'{name}: ' + (f'{saved.get("hostname")}, {saved.get("maxplayers")} players, {describe_world(saved)}'
                             if saved and {'seed', 'worldsize'} <= set(saved) else 'damaged'))


def save_configuration(name):
    path = configuration_path(name)
    c = read_settings(SETTINGS)
    with exclusive(NAME):
        if os.path.lexists(path):
            print(f'A saved configuration named {name} already exists and would be replaced.')
            confirm(f'REPLACE {name}')
        public_directory(path.parent, 0o755)
        data = dict(format=1, name=name, saved=datetime.now().isoformat(timespec='seconds'),
                    settings={key: c[key] for key in PORTABLE if key in c})
        write_file(path, json.dumps(data).encode(), 0o644)
    print(f'Saved as {name}. It can be loaded on any server here: {command()} config load {name}')


def load_configuration(name):
    saved = read_configuration(name)
    c = read_settings(SETTINGS)
    updated = {key: value for key, value in c.items() if key not in ('mapurl', *OPTIONS)}
    updated.update(saved)
    check_switch(c, updated)
    apply_settings(c, updated, f'loaded configuration {name}')


def delete_configuration(name):
    path = configuration_path(name)
    read_configuration(name)
    with exclusive(NAME):
        confirm(f'DELETE {name}')
        path.unlink()
    print('Deleted the saved configuration', name)


def backup_before_start(value):
    """Whether every managed start makes a backup first. The first question of setup, changeable afterwards."""
    require(value in ('true', 'false'), 'Use true or false.')
    marker = SETTINGS.with_name('backup-before-start')
    with exclusive(NAME):
        if value == 'true':
            marker.touch()
        else:
            marker.unlink(missing_ok=True)
            (HOME / 'backup-due').unlink(missing_ok=True)
    print(f'Backup before start: {"on" if value == "true" else "off"}.'
          + (f' Copies accumulate unless you set {command()} retention.' if value == 'true' else ''))


def config_command(args):
    action, rest = (args[0], args[1:]) if args else ('', ())
    if not action:
        return config_editor()
    if action == 'show' and not rest:
        show_config(read_settings(SETTINGS))
        state = 'on' if SETTINGS.with_name('backup-before-start').exists() else 'off'
        print(f'Backup before start: {state}. Change: {command()} config set backupbeforestart true|false')
        return
    if action == 'history' and not rest:
        show_history()
        return
    if action == 'restore' and len(rest) <= 1:
        return restore_configuration(rest[0] if rest else None)
    if action == 'saved' and not rest:
        return show_saved_configurations()
    if action in ('save', 'load', 'delete') and len(rest) == 1:
        return {'save': save_configuration, 'load': load_configuration, 'delete': delete_configuration}[action](*rest)
    if action == 'set' and len(rest) == 2 and rest[0] == 'backupbeforestart' or \
            action == 'reset' and rest == ('backupbeforestart',):
        return backup_before_start(rest[1] if action == 'set' else 'false')
    if (action == 'set' and len(rest) >= 2) or (action == 'reset' and len(rest) == 1):
        c = read_settings(SETTINGS)
        value = ' '.join(rest[1:]) if action == 'set' else None
        apply_settings(c, with_value(c, rest[0], value), f'config {action} {rest[0]}')
        return
    raise ValueError('Usage: config | config show | config set NAME VALUE | config reset NAME | config history | '
                     'config restore [ID] | config repair | config save NAME | config load NAME | config saved | '
                     'config delete NAME')


def presets_command(args):
    require(len(args) <= 1, 'Usage: presets | presets NAME')
    name = args[0] if args else None
    if not name:
        screen('PRESETS')
        for number, (key, (text, _)) in enumerate(PRESETS.items(), 1):
            print(f'[{number}] {key}: {text}.')
        print('A preset changes only the settings it shows you, and asks before saving.')
        name = ask('Number or name, or Enter to cancel: ')
        if not name:
            return
        name = dict(zip(map(str, range(1, len(PRESETS) + 1)), PRESETS)).get(name, name)
    require(name in PRESETS, 'Presets: ' + ', '.join(PRESETS))
    c = updated = read_settings(SETTINGS)
    for key, value in PRESETS[name][1].items():
        updated = with_value(updated, key, value)
    apply_settings(c, updated, f'preset {name}')


# Saved maps and rotation, per server: {"format": 1, "maps": {name: map}, "rotation": [name, ...]}.
# A map is {"seed": .., "worldsize": ..} or {"mapurl": ..}.
def with_map(c, saved):
    updated = {key: value for key, value in c.items() if key != 'mapurl'}
    updated.update({key: value for key, value in saved.items() if key != 'sha256'})
    return updated


def read_maps():
    path = SETTINGS.parent / 'maps.json'
    if not os.path.lexists(path):
        return dict(format=1, maps={}, rotation=[])
    damaged = f'The saved map list is damaged: {path}'
    try:
        book = json.loads(small_text(path))
        require(book['format'] == 1 and isinstance(book['maps'], dict) and isinstance(book['rotation'], list)
                and all(name in book['maps'] for name in book['rotation']), damaged)
        for name, saved in book['maps'].items():
            require(instance_name(name) and (
                set(saved) - {'sha256'} == {'mapurl'} and isinstance(saved['mapurl'], str) and valid_map(saved)
                and re.fullmatch('[a-f0-9]{64}', str(saved.get('sha256', '0' * 64)))
                or set(saved) == {'seed', 'worldsize'} and all(valid(k, saved[k]) for k in saved)), damaged)
    except (KeyError, TypeError, AttributeError):
        raise ValueError(damaged) from None
    return book


def write_maps(book):
    write_file(SETTINGS.parent / 'maps.json', json.dumps(book).encode(), 0o644)


def rotation_step(c, scope):
    """(name, settings) of the map that follows this wipe, or None when the map does not change by rotation."""
    if scope not in ('map', 'both'):
        return None
    book = read_maps()
    names = book['rotation']
    if not names:
        return None
    at = next((i for i, name in enumerate(names) if world_of(with_map(c, book['maps'][name])) == world_of(c)), -1)
    name = names[(at + 1) % len(names)]
    updated = with_map(c, book['maps'][name])
    check_settings(updated)
    return name, updated


def check_next_map(c, step):
    """A dead or changed link would leave a wiped server that cannot start."""
    name, updated = step
    url = updated.get('mapurl')
    if not url or world_of(updated) == world_of(c):
        return
    expected = fingerprints().get(url) or read_maps()['maps'][name].get('sha256')
    print(f'Checking the next map in the rotation, {name}.', flush=True)
    try:
        digest = as_account(lambda: map_digest(url))
    except ValueError:
        raise ValueError(f'The next map in the rotation, {name}, could not be downloaded. Nothing was wiped. '
                         f'Review {command()} map.') from None
    require(not expected or expected == digest, f'The next map in the rotation, {name}, changed since it was saved. '
            f'Nothing was wiped. Review {command()} map.')


def follow_schedule(before, after):
    """Keep a wipe plan that was valid before this change valid after it."""
    path = SETTINGS.parent / 'wipe.json'
    if plan_world(before) == plan_world(after) or not os.path.lexists(path):
        return
    plan = json.loads(path.read_text())
    if plan.get('server') == plan_world(before):
        plan['server'] = plan_world(after)
        save_plan(plan)


def commit_rotation(c, step):
    """After a verified wipe: make the next map current, and keep an approved schedule valid for it."""
    name, updated = step
    if world_of(updated) == world_of(c):
        return
    record_change(c, updated, f'map rotation to {name}')
    write_file(SETTINGS, json.dumps(updated).encode(), 0o644)
    follow_schedule(c, updated)
    print(f'Map rotation: the next start uses {name} ({describe_world(updated)}).', flush=True)


def wipe_and_rotate(c, scope, step):
    check_next_map(c, step)
    # The wipe runs as the server account. Only root can then change the settings, and only if it succeeded.
    as_account(lambda: offline(c, 'wipe', (scope,), incoming=step[1]))
    commit_rotation(c, step)


def save_pattern(c):
    """Names of the world save files of the map these settings describe."""
    if c.get('mapurl'):
        require_own_save_name(c['mapurl'])
        return rf"(?i:{re.escape(map_stem(c['mapurl']))})(?:\.[0-9]+)+\.sav(?:\.[0-9]+)?"
    return rf"proceduralmap\.{c['worldsize']}\.{c['seed']}\.[0-9]+\.sav(?:\.[0-9]+)?"


def world_inventory(identity):
    """Worlds that have saves: {description: (newest change, bytes)}."""
    found = {}
    try:
        with folder(GAME.name, 'server', identity) as fd:
            for name in os.listdir(fd):
                match = re.fullmatch(r'(.+?)((?:\.[0-9]+)+)\.sav(?:\.[0-9]+)?', name)
                info = os.stat(name, dir_fd=fd, follow_symlinks=False)
                if not match or not stat.S_ISREG(info.st_mode):
                    continue
                numbers = match[2].split('.')[1:]
                world = (f'procedural, seed {numbers[1]}, size {numbers[0]}'
                         if match[1].lower() == 'proceduralmap' and len(numbers) >= 2
                         else f'custom map {printable(match[1])[:40]}')
                newest, size = found.get(world, (0, 0))
                found[world] = (max(newest, info.st_mtime), size + info.st_size)
    except FileNotFoundError:
        pass
    return found


def show_maps():
    c = read_settings(SETTINGS)
    book = read_maps()
    print('Current map:', describe_world(c))
    print('Saved maps:' if book['maps'] else 'Saved maps: none.')
    for name, saved in sorted(book['maps'].items()):
        current = '  (current)' if world_of(with_map(c, saved)) == world_of(c) else ''
        print(f'  {name}: {describe_world(saved)}{current}')
    if book['rotation']:
        print('Rotation at each map wipe:', ' -> '.join(book['rotation']), '-> and round again')
        print(f'Next map wipe switches to: {rotation_step(c, "map")[0]}')
    else:
        print('Rotation: off. A map wipe keeps the same map.')
    worlds = world_inventory(c['identity'])
    print('Worlds with saves in this server:' if worlds else 'No world saves yet.')
    for world, (newest, size) in sorted(worlds.items(), key=lambda item: -item[1][0]):
        # The server account sets these times, so one may be out of range.
        when = known(lambda: f'{datetime.fromtimestamp(newest):%Y-%m-%d %H:%M}') or 'at an unknown time'
        print(f'  {world}: last saved {when}, {size_text(size)}')


def save_map(name, source=()):
    require(instance_name(name), 'Use 1-24 lowercase letters, digits or inner hyphens, starting with a letter.')
    c = read_settings(SETTINGS)
    if not source:
        saved = {'mapurl': c['mapurl']} if c.get('mapurl') else {key: c[key] for key in ('seed', 'worldsize')}
    elif len(source) == 2:
        require(valid('seed', source[0]) and valid('worldsize', source[1]),
                'Give a seed from 1 to 2147483647 and then a size from 1000 to 6000.')
        saved = dict(seed=source[0], worldsize=source[1])
    else:
        url = source[0]
        require(len(source) == 1 and len(url) <= 500 and re.fullmatch(MAP_URL, url),
                'Give SEED SIZE, or a direct https link to a .map file.')
        require_own_save_name(url)
        print('Downloading the map once to check it.', flush=True)
        digest = as_account(lambda: map_digest(url))
        print('Map downloaded. SHA-256', digest)
        saved = dict(mapurl=url, sha256=digest)
    require_own_save_name(saved.get('mapurl'))
    with exclusive(NAME):
        book = read_maps()
        if name in book['maps'] and book['maps'][name] != saved:
            print(f'A saved map named {name} already exists and would be replaced.')
            confirm(f'REPLACE {name}')
        book['maps'][name] = saved
        worlds = [world_of(with_map(c, book['maps'][item])) for item in book['rotation']]
        require(len(set(worlds)) == len(worlds), 'That map is already in the rotation under another name.')
        write_maps(book)
        if 'sha256' in saved:
            remember_map(saved['mapurl'], saved['sha256'])
    print(f'Saved map {name}: {describe_world(saved)}.')


def forget_map(name):
    with exclusive(NAME):
        book = read_maps()
        require(name in book['maps'], f'No saved map named {name}.')
        if name in book['rotation']:
            print('It is also removed from the rotation.')
        print('World saves and backups are not touched.')
        confirm(f'FORGET {name}')
        del book['maps'][name]
        book['rotation'] = [item for item in book['rotation'] if item != name]
        write_maps(book)
    print('Forgotten:', name)


def use_map(name):
    book = read_maps()
    require(name in book['maps'], f'No saved map named {name}.')
    c = read_settings(SETTINGS)
    updated = with_map(c, book['maps'][name])
    check_switch(c, updated, book['maps'][name].get('sha256'))
    apply_settings(c, updated, f'saved map {name}')


def random_map(size=None):
    c = read_settings(SETTINGS)
    size = size or c['worldsize']
    require(valid('worldsize', size), 'Choose a size from 1000 to 6000.')
    seed = str(secrets.randbelow(2147483647) + 1)
    if apply_settings(c, with_map(c, dict(seed=seed, worldsize=size)), 'random map'):
        print(f'To keep this map for later: {command()} map save NAME')


def set_rotation(names):
    c = read_settings(SETTINGS)
    with exclusive(NAME):
        book = read_maps()
        if names == ('off',):
            names = ()
        else:
            missing = [name for name in names if name not in book['maps']]
            require(not missing, f'Save these maps first: {", ".join(missing)}')
            worlds = [world_of(with_map(c, book['maps'][name])) for name in names]
            require(len(set(worlds)) == len(worlds), 'Name each map only once.')
            for name in names:
                require_own_save_name(book['maps'][name].get('mapurl'))
        if names:
            print('Every map wipe, by hand or scheduled, then switches to the next map:', ' -> '.join(names))
            print('Each of those wipes also deletes the saves of the map being switched to, so that it starts fresh. '
                  'A checked backup is made first.')
            print('A blueprint-only wipe keeps the map. A scheduled wipe you already approved includes this.')
        else:
            print('A map wipe will keep the same map.')
        confirm(f'ROTATE {c["identity"]}')
        book['rotation'] = list(names)
        write_maps(book)
    print('Rotation saved.' if names else 'Rotation is off.')


def map_menu():
    screen('MAPS')
    show_maps()
    print('\n[1] Save the current map under a name\n[2] Switch to a saved map\n[3] Start a new random map\n'
          '[4] Use a custom map link\n[5] Return to a procedural map\n[6] Choose the rotation for map wipes\n'
          '[7] Forget a saved map')
    choice = ask('Number, or Enter to leave: ')
    if choice == '1':
        name = ask('Name (lowercase letters, digits, hyphens): ')
        return save_map(name) if name else None
    if choice in ('2', '7'):
        name = ask('Saved map name: ')
        return (use_map if choice == '2' else forget_map)(name) if name else None
    if choice == '3':
        return random_map(ask('Map size, or Enter to keep the current size: ') or None)
    if choice == '4':
        url = ask('Direct https link to a .map file, or Enter to cancel: ')
        return change_map(url) if url else None
    if choice == '5':
        return change_map('procedural')
    if choice == '6':
        names = ask('Saved map names in order, separated by spaces, or off: ').split()
        return set_rotation(tuple(names)) if names else None


def map_command(args):
    if not args:
        return map_menu()
    word, rest = args[0], args[1:]
    if word == 'list' and not rest:
        return show_maps()
    if word == 'cache':
        return map_cache(rest)
    if word == 'save' and 1 <= len(rest) <= 3:
        return save_map(rest[0], rest[1:])
    if word in ('use', 'forget') and len(rest) == 1:
        return (use_map if word == 'use' else forget_map)(*rest)
    if word == 'random' and len(rest) <= 1:
        return random_map(*rest)
    if word == 'rotation':
        return set_rotation(rest) if rest else show_maps()
    require(not rest, 'Usage: map | map list | map LINK | map procedural | map save NAME [SEED SIZE | LINK] | '
            'map use NAME | map random [SIZE] | map rotation [NAME ... | off] | map forget NAME | map cache [clear]')
    change_map(word)


def change_map(url):
    c = read_settings(SETTINGS)
    with stopped_server():
        current = c.get('mapurl')
        print('Current map:', describe_world(c))
        updated = dict(c)
        if url == 'procedural':
            require(current, 'The server already uses a procedural map.')
            del updated['mapurl']
        else:
            require(len(url) <= 500 and re.fullmatch(MAP_URL, url),
                    'Use a direct https link to a .map file, without spaces or quotes.')
            require_own_save_name(url)
            expected = ask('SHA-256 from the map author, or Enter to skip: ').lower()
            print('Downloading the map once to check it.', flush=True)
            digest = as_account(lambda: map_digest(url))
            require(not expected or expected == digest, 'The map does not match that SHA-256. Nothing was changed.')
            print('Map downloaded. SHA-256', digest)
            if fingerprints().get(url, digest) != digest:
                say('INFO', 'The file at this link differs from the one accepted before. Confirming accepts the new '
                    'one.', 'info')
            print('The server and every player download this link again, so keep it online and unchanged.')
            print('Maps built for the RustEdit extension need it, and this installer does not provide it.')
            updated['mapurl'] = url
        print('A different map starts a new world. The current saves are kept and a checked backup is made first.')
        confirm(f'MAP {c["identity"]}')
        final_backup(c['identity'])
        if os.path.lexists(SETTINGS.parent / 'wipe.json'):
            print(f'The wipe schedule was approved for the old map. Set it up again with {command()} wipes.')
        if url != 'procedural':
            remember_map(url, digest)
        record_change(c, updated, 'custom map' if url != 'procedural' else 'procedural map')
        write_file(SETTINGS, json.dumps(updated).encode(), 0o644)
    print(f'Saved. Run {command()} start and check the map before inviting players.')


def cleanup(identity):
    with folder() as home:
        names = version_copies(home)
        with os.scandir(home) as entries:
            unfinished = sorted(entry.name for entry in entries
                                if re.fullmatch(r'\.version-[a-z0-9_]{8}', entry.name) and entry.is_dir(follow_symlinks=False))
        # Without previous, one of these may be the only way back.
        # previous only goes missing after it was set aside as a .retained copy.
        require(not names or os.path.isdir(HOME / 'previous'),
                'The rollback copy named previous is missing. Nothing was deleted.')
        require(not os.path.lexists(HOME / RESTORE_JOURNAL),
                f'A restore did not finish. Run {command()} restore undo first.')
    names += unfinished
    if os.path.isdir(HOME / 'game'):
        with folder('game') as game, os.scandir(game) as entries:
            names += sorted(f'game/{entry.name}' for entry in entries
                            if re.fullmatch(r'\.(wipe|restore)-[a-z0-9_]{8}', entry.name)
                            and entry.is_dir(follow_symlinks=False))
    if not names:
        print('No old copies. Nothing to remove.')
        return
    total = 0
    for name in names:
        with folder(*name.split('/')) as fd:
            size, made = tree_size(fd), datetime.fromtimestamp(os.fstat(fd).st_mtime)
        total += size
        note = ('  unfinished update' if name.startswith('.version-') else
                '  world from before a wipe' if name.startswith('game/.wipe-') else
                '  files from before a restore' if name.startswith('game/.restore-') else '')
        mods = [mod for mod in ('oxide', 'carbon') if os.path.isdir(HOME / name / 'game' / mod)]
        if mods:
            note += f'  holds {" and ".join(mods)} plugin data'
        if os.path.isdir(HOME / name / 'plugins-previous'):
            note += '  holds replaced plugin files'
        print(f'{HOME / name}  {size_text(size)}  from {made:%Y-%m-%d %H:%M}{note}')
    print(f'{len(names)} copies, {size_text(total)}. Each holds an earlier installation or world, saves included.')
    print('The copy used by rollback, previous, and your backups are kept. Deletion cannot be undone.')
    phrase = f'CLEANUP {identity}'
    require(input(f'Type {phrase} to delete these copies: ') == phrase, 'Cancelled.')
    for name in names:
        shutil.rmtree(HOME / name)
        print('Removed', HOME / name)


def listening(c, pid, output):
    found = set()
    for row in output.splitlines():
        cols = row.split()
        if len(cols) < 6 or not owns(pid, row):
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


def ready(c, tries=180):
    for _ in range(tries):
        run('systemctl', 'is-active', '--quiet', UNIT)
        pid = run('systemctl', 'show', '-p', 'MainPID', '--value', UNIT,
                  capture_output=True, text=True).stdout.strip()
        sockets = run('ss', '-Hlnutp', capture_output=True, text=True).stdout
        if pid != '0' and listening(c, pid, sockets) and journal_match('^Server startup complete$'):
            print('Game and query UDP bound. Verify joining in Rust.')
            # This uses the local supervisor, never a remote RCON login. A slow
            # console should not turn a healthy game into a failed update.
            if known(lambda: console_json('serverinfo', timeout=4)) is not None:
                print('The local server console answered.')
            else:
                print(f'Local console response not confirmed yet. Retry with {command_name("players")}.')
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
    installed = local_build()
    latest, _ = published_build(c)
    print('Installed', installed, 'Steam branch', latest)
    print('Build IDs match.' if installed == latest else 'Different builds. Review before updating.')


def local_build():
    acf = GAME / 'steamapps/appmanifest_258550.acf'
    require(acf.is_file() and not acf.is_symlink(), 'Installed manifest unavailable.')
    installed = re.search(r'"buildid"\s+"([0-9]+)"', acf.read_text())
    require(installed, 'Missing installed build number.')
    return installed[1]


def published_build(c):
    """(build number, time it was published or 0) of the server's branch on Steam. Run as the server account."""
    installed = local_build()
    data = run(STEAM, '+login', 'anonymous', '+app_info_update', '1', '+app_info_print', '258550',
               '+quit', capture_output=True, timeout=180).stdout.decode(errors='replace')
    key = 'public' if c['branch'] == 'stable' else 'staging'
    latest = re.search('"' + key + r'"\s*\{[^{}]*?"buildid"\s*"([0-9]+)"', data)
    require(latest, 'Published build unavailable. Retry later.')
    # Kept for the dashboard. This runs as the game account, so it lives in that account's folder.
    with tempfile.NamedTemporaryFile(dir=HOME, delete=False) as out:
        out.write(json.dumps(dict(installed=installed, latest=latest[1], time=int(time.time()))).encode())
    os.replace(out.name, HOME / 'update-check.json')
    updated = re.search('"' + key + r'"\s*\{[^{}]*?"timeupdated"\s*"([0-9]+)"', data)
    return latest[1], int(updated[1]) if updated else 0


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


def plan_world(c):
    """What a wipe schedule was approved for."""
    return [c[k] for k in ('identity', 'seed', 'worldsize', 'branch')] + ([c['mapurl']] if c.get('mapurl') else [])


def clock(plan, c):
    require(plan['server'] == plan_world(c) and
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
    rotation = known(lambda: read_maps()['rotation'])
    if rotation:
        print(f'Map rotation is on: each map wipe moves to the next of {", ".join(rotation)}. See {command()} map.')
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
        first = input('First date YYYY-MM-DD (sets weekday or monthly day, missing dates skipped): ')
        at = input('Local time HH:MM (24 hour): ')
        while True:
            zone = input('Time zone, such as Europe/London or UTC [UTC]: ').strip() or 'UTC'
            if zone in available_timezones():
                break
            print(f'Unknown time zone {zone!r}. Type it exactly as area/city, such as Europe/London, or UTC.')
        plan = dict(days=days, first=first, time=at, zone=zone,
                    scope=input('map, blueprints or both: '), restart=opt_in('Restart if running before maintenance?'),
                    enabled=True, last='', server=plan_world(c))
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


def wipe_due_now(c):
    """(plan, time) when the schedule asks for a wipe this minute, else None."""
    plan = json.loads((SETTINGS.parent / 'wipe.json').read_text())
    now = clock(plan, c)
    if not (plan['enabled'] and not now.fold and now.strftime('%H:%M') == plan['time']
            and occurrence(plan, now.date())):
        return None
    return plan, now


def run_due(c):
    due = wipe_due_now(c)
    if not due:
        return
    plan, now = due
    plan['last'] = now.date().isoformat()
    save_plan(plan)
    print('Scheduled wipe attempt', plan, flush=True)
    told = []

    def report(event):
        told.append(event)
        notify(event)

    try:
        wipe_due(c, plan, report)
    except BaseException:
        # No one is watching a timer, so every failure is sent once.
        if not told:
            notify('wipe-failed')
        raise


def wipe_due(c, plan, report):
    # Undoing an interrupted update after this would undo the wipe too. No one is watching, so say it was left.
    settle_update('update-failed')
    state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT, capture_output=True, text=True).stdout.strip()
    require(state in ('active', 'inactive'), 'Inspect the service before retrying manually.')
    # The wipe would be refused, so say so while the server is still running.
    check_credentials(GAME / 'server' / c['identity'] / 'cfg/server.cfg')
    step = rotation_step(c, plan['scope'])
    if plan['scope'] != 'blueprints':
        save_pattern(c)  # Refused now, while the server is still running.
    if step:
        # The wipe has only this minute, so a passing download fault is retried here.
        for attempt in (1, 2, 3):
            try:
                check_next_map(c, step)
                break
            except ValueError:
                if attempt == 3:
                    report('wipe-skipped')
                    raise
                time.sleep(60)
    if state == 'active':
        control('stop', c)
    run('systemctl', 'is-enabled', '--quiet', WIPE_UNIT + '.timer')
    require(run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                capture_output=True, text=True).stdout.strip() == 'inactive', 'Server still running.')
    status = child_status(lambda: offline(c, 'wipe', (plan['scope'],), approved=True, incoming=step and step[1]))
    if status == BACKUP_STATUS:
        report('backup-failed')
    require(status == 0, 'Check snapshots and logs before restarting.')
    if step:
        commit_rotation(c, step)
        c = read_settings(SETTINGS)
    if state == 'active' and plan['restart']:
        control('start', c)
    print('Scheduled maintenance finished.')
    notify('wipe-done')


BACKUP_STATUS = 3


def child_status(work):
    """Run work that drops privileges in a child process, so that root can report and carry on afterwards."""
    sys.stdout.flush()
    pid = os.fork()
    if pid == 0:
        status = 1
        try:
            work()
            status = 0
        except BaseException as error:
            if isinstance(error, BackupFailed):
                status = BACKUP_STATUS
            elif isinstance(error, SystemExit) and isinstance(error.code, int):
                status = error.code
            print('Maintenance stopped:', error, file=sys.stderr)
        finally:
            sys.stdout.flush()
            sys.stderr.flush()
            os._exit(status)
    return os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])


def scheduled_backup(c):
    """The daily backup, watched by root so that a failure can be reported."""
    status = child_status(lambda: offline(c, 'scheduled', ()))
    if status == 75:
        sys.exit(75)
    if status:
        notify('backup-failed')
        sys.exit('Stopped: the daily backup failed. See the messages above.')


def invocation():
    return run('systemctl', 'show', UNIT, '-p', 'InvocationID', '--value',
               capture_output=True, text=True).stdout.strip()


def stop_server():
    """Stop, and record a clean end only when one run saved and then exited successfully."""
    saved = None
    if subprocess.run(['systemctl', 'is-active', '--quiet', UNIT]).returncode == 0:
        saved = invocation()
        print(f'Saving the world, then closing the server (up to {SAVE_WAIT} seconds).', flush=True)
        if console_stop():
            # The same process confirmed the save and sent quit, and exits successfully only then.
            wait_until_ended()
        else:
            wait_for_save()
            if invocation() != saved:
                saved = None
    run('systemctl', 'stop', UNIT)
    if saved:
        result = run('systemctl', 'show', UNIT, '-p', 'ActiveState,Result',
                     capture_output=True, text=True).stdout.split()
        if sorted(result) == ['ActiveState=inactive', 'Result=success']:
            unclean_marker().unlink(missing_ok=True)
        else:
            print(f'The world was saved, but the server did not close normally. Check {command()} logs.')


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


def owner_fact(c):
    if not c['owner']:
        return 'none added'
    with folder(GAME.name, 'server', c['identity'], 'cfg') as fd:
        users = small_text('users.cfg', fd)
    found = re.search(rf'(?im)^\s*ownerid\s+"?{c["owner"]}(?![0-9])', users)
    return 'added' if found else 'requested, but not found in users.cfg'


def completion(c):
    """Report only what was just checked."""
    def program():
        with folder(GAME.name) as fd:
            mode_bits = os.stat('RustDedicated', dir_fd=fd, follow_symlinks=False).st_mode
        return 'present' if stat.S_ISREG(mode_bits) and mode_bits & 0o111 else 'not usable'

    def written():
        read_settings(SETTINGS)
        return str(SETTINGS)

    def boot():
        return properties(UNIT, 'UnitFileState')['UnitFileState']

    def timer(unit):
        return 'enabled' if timer_on(unit)[0] else 'not enabled'

    screen('SETUP FINISHED')
    state = (known(lambda: server_state(c)) or ('unknown', {}))[0]
    for label, read in (('Server program', program), ('Settings written', written),
                        ('Owner', lambda: owner_fact(c)), ('Start at boot', boot),
                        ('Daily backup', lambda: timer(BACKUP_UNIT + '.timer')),
                        ('Scheduled wipe', lambda: timer(WIPE_UNIT + '.timer')),
                        ('Server state', lambda: state)):
        print(f'  {label:<18}{known(read) or "unknown"}')
    host = '127.0.0.1' if c['ip'] == '127.0.0.1' else 'SERVER_LAN_IP'
    print('Next:')
    if state != 'Ready':
        print(f'- The server is not ready until {command()} status reports Ready. To start it: {command()} start')
    print(f'- Join from the Rust F1 console: client.connect {host}:{c["port"]}')
    if host != '127.0.0.1':
        print('- Review router and firewall rules before network play.')
    print(f'- Manage this server with {command()}. Remote administration (RCON) is disabled.')


# Managing whole servers: uninstall, rename, clone and archive.
#
# Each of these has several steps. A note in STATE records what was being done before the first
# change, every step can safely be repeated, and running the same command again finishes the job.


def journals():
    if not os.path.isdir(STATE):
        return []
    needed = dict(uninstall=('identity', 'kept'), rename=('new', 'enabled'),
                  clone=('source', 'settings', 'from_identity', 'snapshot', 'world'))
    found = []
    for path in sorted(STATE.glob('pending-*.json')):
        name = path.name[len('pending-'):-len('.json')]
        if name != 'default' and not instance_name(name):
            continue
        try:
            entry = json.loads(small_text(path))
            require(entry['name'] == name and all(key in entry for key in needed[entry['op']]), 'Incomplete.')
            require(all(entry[key] == 'default' or instance_name(entry[key]) for key in ('new', 'source')
                        if key in entry), 'Unexpected name.')
        except (OSError, ValueError, KeyError, TypeError, RecursionError):
            entry = dict(op='unreadable', name=name)
        found.append(entry)
    return found


def pending(name):
    return next((entry for entry in journals() if name in (entry['name'], entry.get('new'))), None)


def resume_command(entry):
    if entry['op'] == 'uninstall':
        return f'sudo rustctl --instance {entry["name"]} uninstall'
    if entry['op'] == 'rename':
        return f'sudo rustctl --instance {entry["name"]} rename {entry["new"]}'
    if entry['op'] == 'clone':
        return f'sudo rustctl --instance {entry["source"]} clone {entry["name"]}'
    return (f'the note about it cannot be read. Check the server, then remove the note: '
            f'sudo rm {STATE}/pending-{entry["name"]}.json')


def unfinished(entry):
    what = 'operation' if entry['op'] == 'unreadable' else entry['op']
    return f'An earlier {what} of this server did not finish. Finish it first: {resume_command(entry)}'


def refuse_unfinished(action):
    # Looking and stopping are always allowed. Changing a half-moved server is not.
    if action in ('', 'menu', 'instances', 'status', 'logs', 'stop', 'doctor', 'network', 'support-report', 'about',
                  'help', 'handbook', 'appearance', 'support', 'history', 'notify', 'stopped', 'alert', 'update-center'):
        return
    if (action not in ('restore', 'uninstall', 'verify', 'snapshots', 'export', 'auto-update')
            and os.path.lexists(HOME / RESTORE_JOURNAL)):
        raise ValueError(f'A restore of this server did not finish. Run {command()} restore undo first.')
    if action in ('clone', 'rename'):
        return
    entry = pending(NAME)
    if entry and not (action == 'uninstall' and entry['op'] in ('uninstall', 'clone')):
        raise ValueError(unfinished(entry))


def require_not_being_copied(name):
    entry = next((e for e in journals() if e['op'] == 'clone' and e['source'] == name), None)
    require(not entry, entry and f'A copy of {name} to {entry["name"]} did not finish and still needs it. Finish it: '
            f'{resume_command(entry)}  Or remove it: sudo rustctl --instance {entry["name"]} uninstall')


def pin_path(source, snapshot):
    # In the settings folder, which the server account can read when it prunes old snapshots.
    return layout(source)['SETTINGS'].with_name('keep-' + snapshot)


def unpin(entry):
    if entry.get('op') == 'clone' and entry.get('snapshot') and re.fullmatch(SNAPSHOT, entry['snapshot']):
        pin_path(entry['source'], entry['snapshot']).unlink(missing_ok=True)


def sync_directory(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def public_directory(path, permissions):
    if not os.path.lexists(path):
        path.mkdir(parents=True)
        path.chmod(permissions)
    require(path.is_dir() and not path.is_symlink() and path.stat().st_uid == os.getuid(), f'Unexpected {path}.')


def write_file(path, data, permissions):
    """Replace one of the manager's own files in a single step."""
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.write(data)
        out.flush()
        os.fsync(out.fileno())
        os.fchmod(out.fileno(), permissions)
    os.replace(out.name, path)
    sync_directory(path.parent)


def note(entry):
    public_directory(STATE, 0o700)
    write_file(STATE / f'pending-{entry["name"]}.json', json.dumps(entry).encode(), 0o600)


def forget(name):
    (STATE / f'pending-{name}.json').unlink(missing_ok=True)


def ask(prompt):
    # End of input always means the safe answer: nothing typed.
    try:
        return input(prompt).strip()
    except EOFError:
        return ''


def confirm(phrase):
    require(ask(f'Type {phrase} to continue: ') == phrase, 'Cancelled. Nothing was changed.')


@contextlib.contextmanager
def exclusive(*names):
    """Keep the installer, timers and other management away from these servers."""
    handles = []
    try:
        for path in (RUN / 'rust-dedicated-install.lock', *(layout(name)['LOCK'] for name in names)):
            handles.append(open(path, 'a'))
            fcntl.flock(handles[-1], fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield
    finally:
        for handle in handles:
            handle.close()


@contextlib.contextmanager
def game_lock():
    """The running game holds this lock, so it also catches a server started outside systemd."""
    if not os.path.isdir(HOME):
        yield
        return
    flags = os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK
    fd = os.open(HOME / '.lock', flags, 0o600)
    try:
        info = os.fstat(fd)
        require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1, 'Unexpected lock file.')
        account = account_entry()
        if account and os.getuid() == 0:
            os.fchown(fd, account.pw_uid, account.pw_gid)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError('The game is still running, or another operation is using this server. '
                             'Nothing was changed.') from None
        yield
    finally:
        os.close(fd)


def account_entry():
    try:
        return pwd.getpwnam(ACCOUNT)
    except KeyError:
        return None


def group_exists(name):
    try:
        grp.getgrnam(name)
    except KeyError:
        return False
    return True


def as_account(work):
    """Run `work` in a child process as the selected server's own account and return its result."""
    account = pwd.getpwnam(ACCOUNT)
    receive, send = os.pipe()
    sys.stdout.flush()
    pid = os.fork()
    if pid == 0:
        status = 1
        try:
            os.close(receive)
            drop_privileges(account)
            os.write(send, json.dumps(work()).encode())
            status = 0
        except BaseException as error:
            print('Stopped:', error, file=sys.stderr)
        finally:
            sys.stdout.flush()
            sys.stderr.flush()
            os._exit(status)
    os.close(send)
    with os.fdopen(receive, 'rb') as stream:
        result = stream.read()
    require(os.waitpid(pid, 0)[1] == 0, 'That step did not succeed. See the message above.')
    return json.loads(result)


def require_stopped():
    state = unit_state(UNIT)
    require(state != 'failed', f'The server stopped with a failure and may not have saved. Read {command()} logs, check '
            f'the world, then run: sudo systemctl reset-failed {UNIT}')
    require(state == 'inactive', f'Stop the server first: {command()} stop')


def mounts():
    """Every mounted folder and its filesystem type."""
    found = {}
    for line in Path('/proc/self/mountinfo').read_text().splitlines():
        before, _, after = line.partition(' - ')
        where = re.sub(r'\\([0-7]{3})', lambda m: chr(int(m[1], 8)), before.split()[4])
        found[where] = after.split()[0]
    return found


def require_plain_server_folder():
    """Refuse links, mounted disks and foreign accounts before moving or removing a server folder."""
    require(os.path.realpath(HOME) == str(HOME), f'{HOME} is, or is inside, a symbolic link. Nothing was changed.')
    inside = sorted(path for path in mounts() if path == str(HOME) or path.startswith(f'{HOME}/'))
    require(not inside, f'A disk or folder is mounted at {", ".join(inside)}. Unmount it first. Nothing was changed.')
    for path in (HOME, GAME, GAME / 'server', BACKUPS, HOME / 'previous'):
        require(not os.path.lexists(path) or (path.is_dir() and not path.is_symlink()),
                f'{path} should be an ordinary folder. Nothing was changed.')
    account = account_entry()
    require(account is None or (account.pw_dir == str(HOME) and account.pw_uid),
            f'The account {ACCOUNT} does not belong to this server. Nothing was changed.')


def has_files(path):
    return any(files for _, _, files in os.walk(path))


def final_backup(identity):
    """A checked copy of the current world, or None when there is no world data to copy."""
    live = GAME / 'server' / identity
    if not os.path.isdir(live):
        return None

    def work():
        def unreadable(error):
            raise error

        # server.cfg alone holds only the generated password, which setup can make again.
        data = [name for _, _, files in os.walk(live, onerror=unreadable) for name in files if name != 'server.cfg']
        return backup(identity) if data or plugin_items(GAME) or live_extensions(GAME) else None

    return as_account(work)


def destination_outside(path, *also):
    """A full, existing folder that is not part of any server and will still be there after a restart."""
    target = plain_directory(path)
    for protected in (HOME, DEFAULT_HOME, INSTANCES, CONFIG, KEPT, STATE, *also):
        real = Path(os.path.realpath(protected))
        require(target != real and real not in target.parents, 'Choose a folder outside the server folders.')
    for root in TEMPORARY:
        require(target != Path(root) and Path(root) not in target.parents,
                f'{root} is emptied when the computer restarts. Choose a lasting folder or a USB disk.')
    table = mounts()
    kind = next((table[str(p)] for p in (target, *target.parents) if str(p) in table), '')
    require(kind not in ('tmpfs', 'ramfs'), 'That folder is held in memory and would be lost. Choose a disk.')
    return target


def copy_snapshot(backups, name, target, identity, settings=None):
    handles = []
    try:
        handles.append(open_dir(backups))
        handles.append(open_dir(name, handles[0]))
        handles.append(open_dir(target))
        transfer(handles[1], handles[2], name, identity, settings, None)
    finally:
        for fd in handles:
            os.close(fd)


def set_aside(parts, name, destination):
    """Move HOME/parts/name to `destination` without following any link. Missing means already moved."""
    try:
        with folder(*parts) as source:
            if stat.S_ISLNK(os.stat(name, dir_fd=source, follow_symlinks=False).st_mode):
                # A link holds no data of its own. Removing the folder removes the link, never its target.
                # Quoted: a name that is not text, or holds terminal codes, must not stop or disguise the uninstall.
                print('Not following the link', repr(str(HOME.joinpath(*parts, name))))
                return
            destination.parent.mkdir(parents=True, exist_ok=True)
            require(not os.path.lexists(destination), f'{destination} already exists.')
            target = open_dir(destination.parent)
            try:
                os.rename(name, destination.name, src_dir_fd=source, dst_dir_fd=target)
            finally:
                os.close(target)
    except FileNotFoundError:
        return


def data_to_keep():
    """(folders below HOME, name, place inside the kept folder) for everything that is not program."""
    def entries(*parts):
        try:
            with folder(*parts) as fd:
                return sorted(os.listdir(fd))
        except FileNotFoundError:
            return []

    items = [(('game',), 'server', 'world'), ((), 'backups', 'backups')]
    items += [(('game',), name, f'addons/{name}') for name in ADDONS]
    items += [(('game', *MANAGED.split('/')), path.name, f'addons/managed-extensions/{path.name}')
              for path in live_extensions(GAME)]
    # Older copies of the world that updates, rollbacks, restores and wipes left behind.
    items.append((('previous', 'game'), 'server', 'earlier-worlds/previous'))
    for name in entries():
        if re.fullmatch(r'\.(retained-[0-9a-f]{16}|version-[a-z0-9_]{8})', name):
            items.append(((name, 'game'), 'server', f'earlier-worlds/{name[1:]}'))
        elif name != 'backups' and name not in PROGRAM_ENTRIES:
            items.append(((), name, f'other-files/{name}'))
    for name in entries('game'):
        if re.fullmatch(r'\.wipe-[a-z0-9_]{8}', name):
            items.append((('game', name), 'identity', f'earlier-worlds/{name[1:]}'))
        elif re.fullmatch(r'\.restore-[a-z0-9_]{8}', name):
            items += [(('game', name), part, f'earlier-worlds/{name[1:]}-{part}')
                      for part in ('new', 'previous', 'plugins-previous')]
    return items


def give_to_root(root):
    # The account is removed next, and a later account could be given its old number.
    if os.getuid() != 0:
        return
    os.chown(root, 0, 0, follow_symlinks=False)
    for _, folders, files, fd in os.fwalk(root, follow_symlinks=False):
        for name in folders + files:
            os.chown(name, 0, 0, dir_fd=fd, follow_symlinks=False)


def server_units():
    return (WIPE_UNIT + '.timer', BACKUP_UNIT + '.timer', UNIT, HISTORY_UNIT + '.timer', UPDATE_UNIT + '.timer')


UNIT_KINDS = ('wipe', 'backup', 'boot', 'history', 'update')


def unit_names(item):
    """Every unit a server can have, in the same order for every server."""
    return (item['UNIT'], *(item[key] + tail for key in ('BACKUP_UNIT', 'WIPE_UNIT', 'HISTORY_UNIT', 'UPDATE_UNIT')
                            for tail in ('.service', '.timer')), item['ALERT_UNIT'] + '.service')


def disable_units():
    for unit in server_units():
        try:
            run('systemctl', 'disable', '--now', unit)
        except subprocess.CalledProcessError:
            pass  # A unit that was never installed. The check below is what counts.
        shown = properties(unit, 'UnitFileState', 'ActiveState')
        require(shown.get('UnitFileState') != 'enabled' and shown.get('ActiveState') not in ('active', 'activating'),
                f'Could not turn off {unit}. Nothing further was changed.')


def remove_path(path):
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    else:
        path.unlink(missing_ok=True)


def move_aside(source, destination):
    """Move a settings or service file, also to another disk. Safe to repeat after any interruption.

    `destination` only ever appears complete, so once it exists what is left at `source` is a remainder.
    """
    if not os.path.lexists(source):
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    if not os.path.lexists(destination):
        try:
            os.rename(source, destination)
            return
        except OSError as error:
            if error.errno != errno.EXDEV:
                raise
        partial = destination.with_name(destination.name + '.partial')
        remove_path(partial)
        if source.is_dir() and not source.is_symlink():
            shutil.copytree(source, partial, symlinks=True)
        else:
            shutil.copy2(source, partial, follow_symlinks=False)
        os.rename(partial, destination)
        os.sync()
    remove_path(source)


def others():
    """Servers that share the manager with this one, including unfinished ones."""
    names = set(registered()) | {e['name'] for e in journals() if e['op'] != 'rename'}
    names |= {e[key] for e in journals() if e['op'] == 'rename' for key in ('name', 'new')}
    # A setup that stopped part way, or a lost settings file, leaves a server folder that still needs the manager.
    if os.path.isdir(INSTANCES):
        names |= {name for name in os.listdir(INSTANCES) if instance_name(name) and os.path.isdir(INSTANCES / name)}
    return sorted(names - {NAME})


def require_removable():
    require(NAME != 'default' or not others(),
            'The first server holds the shared manager that the others use. Uninstall the others first: '
            + ', '.join(others()))


def partial_backups():
    try:
        with folder(BACKUPS.name) as fd:
            return {name for name in os.listdir(fd) if name.startswith('.partial-')}
    except OSError:
        return set()


def backup_or_explain(identity):
    """(snapshot name, False), or (None, True) after the owner accepts going on without one."""
    if identity:
        before = partial_backups()
        try:
            return final_backup(identity), False
        except (OSError, ValueError, KeyError) as error:
            print(f'\nA checked backup cannot be made: {error}')
            # The unfinished copy just made only takes up space.
            for name in partial_backups() - before:
                shutil.rmtree(BACKUPS / name, ignore_errors=True)
    elif not os.path.isdir(HOME):
        return None, False
    else:
        print('\nThe settings are damaged, so a checked backup cannot be made.')
    print('You can still uninstall. The world files are not copied, changed or deleted: they are moved, as they are,')
    print(f'to {KEPT}, and there will be no step to delete them.')
    confirm(f'NO BACKUP {NAME}')
    return None, True


def uninstall():
    entry = pending(NAME)
    require(not entry or entry['op'] in ('uninstall', 'clone'), entry and unfinished(entry))
    require_not_being_copied(NAME)
    resuming = bool(entry) and entry['op'] == 'uninstall'
    if resuming:
        kept, identity = Path(entry['kept']), entry['identity']
        require(kept.parent == KEPT and (not identity or valid('identity', identity)),
                'Unreadable unfinished-operation note.')
    else:
        # A copy that never finished has its settings in the note if they were not written yet.
        c = known(lambda: read_settings(SETTINGS)) or (entry and entry['settings'])
        identity = c['identity'] if c else ''
        require(not identity or valid('identity', identity), 'Invalid installation settings.')
        kept = KEPT / f'{NAME}-{time.strftime("%Y%m%d-%H%M%S")}-{secrets.token_hex(4)}'
    require_removable()
    require_stopped()
    require_plain_server_folder()
    screen('UNINSTALL A SERVER', danger=True, art=WARNING_BOARD)
    print(f'Server {NAME} (save folder {identity or "unknown, the settings are damaged"}).')
    print(f'Removed: its services and timers, its account {ACCOUNT}, and the game program in {HOME}.')
    if NAME == 'default':
        print(f'This is the only server, so the rustctl command and {CONFIG} are removed too.')
    print(f'Kept: the world, player data, admin list, backups and settings, moved to {kept}')
    print('A checked backup of the world is made first. No other server is touched.')
    if resuming:
        print('An earlier uninstall did not finish. This continues it.')
    with exclusive(NAME):
        confirm(f'UNINSTALL {NAME}')
        require_stopped()
        with game_lock():
            public_directory(KEPT, 0o700)
            if os.path.isdir(HOME):
                require(os.stat(HOME).st_dev == os.stat(KEPT).st_dev,
                        f'{HOME} and {KEPT} are on different disks, so the world cannot be moved safely. '
                        'Use archive to copy it elsewhere. Nothing was changed.')
            if not resuming:
                snapshot, unverified = backup_or_explain(identity)
                clone_note = entry
                entry = dict(op='uninstall', name=NAME, identity=identity, kept=str(kept), snapshot=snapshot,
                             unverified=unverified)
                note(entry)
                if clone_note:
                    unpin(clone_note)
            remove_server(kept, identity)
        forget(NAME)
        # Removed only after the note is gone, so no note can ever ask for a command that no longer exists.
        if NAME == 'default':
            TOOL.unlink(missing_ok=True)
    print(f'Server {NAME} is uninstalled.')
    print(f'Still on this computer: {kept}')
    print('Also left: SteamCMD, system packages, and any firewall rules you allowed '
          '(see them with: sudo ufw status numbered).')
    if entry.get('unverified'):
        print(f'No checked backup was made. Copy {kept} somewhere safe before doing anything else with it.')
        return
    offer_to_delete(kept, identity, entry['snapshot'])


def uninstall_all():
    """Uninstall every server, one at a time and each with its own questions. The first server goes last."""
    clones = {entry['name'] for entry in journals() if entry['op'] == 'clone'}
    # others() is everything that is not the selected server, here the first one.
    names = sorted(others(), key=lambda name: (name not in clones, name))
    if os.path.lexists(SETTINGS) or os.path.isdir(HOME) or pending(NAME):
        names.append(NAME)
    require(names, 'No server is installed.')
    screen('UNINSTALL EVERY SERVER', danger=True, art=WARNING_BOARD)
    print('Servers, in this order:', ', '.join(names))
    print('Each one asks for its own typed phrase and keeps its world and backups unless you choose to delete them.')
    print('Removing the last one also removes the rustctl command. SteamCMD and system packages stay.')
    confirm('UNINSTALL ALL')
    for done, name in enumerate(names):
        try:
            run(str(TOOL), '--instance', name, 'uninstall')
        except subprocess.CalledProcessError:
            # The uninstall can succeed and the optional deletion of its data fail afterwards.
            if name not in registered() and not pending(name) and not os.path.lexists(layout(name)['HOME']):
                print(f'{name} is uninstalled, but its data was not deleted. See the message above.')
                continue
            left = ', '.join(names[done:])
            raise ValueError(f'The server {name} was not uninstalled, so this stopped. Still installed: {left}. '
                             'Deal with the message above, then run sudo rustctl uninstall all again.') from None
    print('Every server is uninstalled.')


def remove_server(kept, identity):
    public_directory(kept, 0o700)
    disable_units()
    if NAME == 'default':
        for unit in (UC_UNIT + '.timer', UC_RESTART_UNIT + '.timer', UC_RECOVER_UNIT):
            if os.path.lexists(SYSTEMD / unit):
                run('systemctl', 'disable', '--now', unit)
            move_aside(SYSTEMD / (unit + '.d'), kept / 'config/units' / (unit + '.d'))
    # A webhook address is a credential, so it is deleted and not kept with the data.
    (SETTINGS.parent / 'notify.json').unlink(missing_ok=True)
    if os.path.isdir(HOME):
        require_plain_server_folder()
        for parts, name, place in data_to_keep():
            set_aside(parts, name, kept / place)
    give_to_root(kept)
    for unit in unit_names(layout(NAME)):
        move_aside(SYSTEMD / (unit + '.d'), kept / 'config/units' / (unit + '.d'))
    if NAME == 'default':
        for unit in FIRST_UNITS + TEMPLATES:
            move_aside(SYSTEMD / unit, kept / 'config/units' / unit)
    run('systemctl', 'daemon-reload')
    write_file(kept / 'READ-ME.txt', (
        f'Kept by uninstalling Rust server "{NAME}" (save folder name {identity or "unknown"}).\n\n'
        'world/          the world, player data, admin list and server.cfg. PRIVATE.\n'
        'backups/        checked backups. PRIVATE.\n'
        'earlier-worlds/ older copies left by updates, restores and wipes.\n'
        'addons/, other-files/  anything else that was in the server folder.\n'
        'config/         the old settings and service files.\n\n'
        f'To get the world back: install a server with the save folder name "{identity or "unknown"}" (Advanced settings),\n'
        'stop it, then run rustctl import on a folder inside backups/, followed by rustctl restore.\n').encode(), 0o600)
    if os.path.lexists(HOME):
        require_plain_server_folder()
        shutil.rmtree(HOME)
    if account_entry():
        run('userdel', ACCOUNT)
    if group_exists(ACCOUNT):
        run('groupdel', ACCOUNT)
    if NAME == 'default':
        if os.path.isdir(CONFIG):
            require(not CONFIG.is_symlink(), 'Unexpected configuration link.')
            for item in sorted(CONFIG.iterdir()):
                # 'units' is where the service files went.
                move_aside(item, kept / 'config' / ('units-from-settings' if item.name == 'units' else item.name))
            CONFIG.rmdir()
    else:
        move_aside(SETTINGS.parent, kept / 'config/settings')


def offer_to_delete(kept, identity, snapshot):
    """The separate step that removes the data too. Pressing Enter keeps everything."""
    print('\nYour world and backups are kept. Most people should press Enter now.')
    print('To delete them for good, first give a folder (for example on a USB disk) for one last checked copy.')
    while True:
        where = ask('Folder for the last copy, or Enter to keep everything: ')
        if not where:
            print('Kept:', kept)
            return
        try:
            target = destination_outside(where)
            break
        except ValueError as error:
            print(error)
    backups = kept / 'backups'
    latest = [snapshot] if snapshot else []
    if not latest and backups.is_dir():
        made = {n: snapshot_order(n, backups) for n in os.listdir(backups) if re.fullmatch(SNAPSHOT, n)}
        # Where names and file times disagree, every backup that could be the latest is copied. So is the latest
        # of those not dated in the future, in case a clock that was ahead made the others look newer.
        stamp, now = time.strftime('%Y%m%d-%H%M%S'), time.time_ns()
        past = {n: one for n, one in made.items() if one[0] <= stamp and one[1] <= now}
        latest = sorted({n for group in (made, past) for n, one in group.items()
                         if not any(surely_newer(other, one) for other in group.values())})
    if latest:
        print(SECRET_WARNING)
        for name in latest:
            copy_snapshot(backups, name, target, identity)
            print('Checked copy saved:', target / name)
        print('Only this latest copy of the world is saved. Older backups and earlier worlds will be gone.'
              if len(latest) == 1 else
              'It is not certain which of these is the latest, so all are saved. Other backups will be gone.')
    else:
        # server.cfg alone holds only a generated password.
        require(not any(name != 'server.cfg' for part in ('world', 'earlier-worlds')
                        for _, _, files in os.walk(kept / part) for name in files),
                f'No checked copy can be made of the data in {kept}, so nothing is deleted.')
        print('There is no world or backup to copy.')
    for part in ('addons', 'other-files'):
        if any(files for _, _, files in os.walk(kept / part)):
            copy_folder(kept / part, target, f'{kept.name}-{part}')
            print('Checked copy saved:', target / f'{kept.name}-{part}')
    print(f'Deleting {kept} cannot be undone.')
    phrase = f'DELETE DATA {NAME}'
    if ask(f'Type {phrase} to delete it: ') != phrase:
        print('Kept:', kept)
        return
    require(kept.parent == KEPT and not kept.is_symlink(), 'Unexpected kept folder.')
    shutil.rmtree(kept)
    print('Deleted:', kept)


def copy_folder(source, target, name):
    """A verified copy of a folder that is not part of a snapshot. Links and special files are refused."""
    handles = []
    try:
        handles.append(open_dir(source))
        handles.append(open_dir(target))
        handles.append(make_dir(handles[1], name, None))
        written = tree(handles[0], handles[2])
        require(tree(handles[2]) == written, 'Copy verification failed. Nothing is deleted.')
    finally:
        for fd in handles:
            os.close(fd)


def require_new_name(new):
    """The name must be unused by any server, folder, unit, account or group."""
    require(instance_name(new), 'Choose 1-24 lowercase letters, digits or inner hyphens, starting with a letter. '
            'Names such as default or con are reserved.')
    item = layout(new)
    require(new not in registered() and not pending(new), f'A server named {new} already exists.')
    units = unit_names(item)
    for path in (item['HOME'], item['SETTINGS'].parent,
                 *(SYSTEMD / (unit + tail) for unit in units for tail in ('', '.d'))):
        require(not os.path.lexists(path), f'{path} already exists. Choose another name. Nothing was changed.')
    try:
        pwd.getpwnam(item['ACCOUNT'])
    except KeyError:
        require(not group_exists(item['ACCOUNT']), f'The group {item["ACCOUNT"]} already exists.')
    else:
        raise ValueError(f'The account {item["ACCOUNT"]} already exists. Choose another name.')
    for path in (CONFIG / 'instances', INSTANCES):
        require(not os.path.lexists(path) or (path.is_dir() and not path.is_symlink()), f'Unexpected {path}.')


def retarget_links(old):
    """SteamCMD leaves absolute links into the server folder. Point them at its new name."""
    for _, folders, files, fd in os.fwalk(HOME, follow_symlinks=False):
        for name in folders + files:
            info = os.stat(name, dir_fd=fd, follow_symlinks=False)
            if not stat.S_ISLNK(info.st_mode):
                continue
            target = os.readlink(name, dir_fd=fd)
            if target == str(old) or target.startswith(f'{old}/'):
                os.unlink(name, dir_fd=fd)
                os.symlink(str(HOME) + target[len(str(old)):], name, dir_fd=fd)
                if os.getuid() == 0:
                    os.chown(name, info.st_uid, info.st_gid, dir_fd=fd, follow_symlinks=False)


def rename(new):
    entry = pending(NAME) or pending(new)
    require(not entry or (entry['op'] == 'rename' and entry['new'] == new), entry and unfinished(entry))
    old = entry['name'] if entry else NAME
    require_not_being_copied(old)
    require(old != 'default', 'The first server keeps its name, because the installer and the other servers rely '
            'on it. Only servers added with --instance can be renamed. To change what players see, use edit.')
    source, target = layout(old), layout(new)
    select(old)
    if not entry:
        require_new_name(new)
        c = read_settings(SETTINGS)
        require((HOME / 'configured').is_file() and account_entry(), 'Incomplete installation.')
        require_plain_server_folder()
    require_stopped()
    identity = read_settings(SETTINGS if SETTINGS.is_file() else target['SETTINGS'])['identity']
    screen('RENAME A SERVER')
    print(f'{old} becomes {new}. Folder {target["HOME"]}, account {target["ACCOUNT"]}, service {target["UNIT"]}.')
    print(f'The world, backups, ports and save folder name ({identity}) stay the same.')
    print('Command shortcuts are made again for the new name. A checked backup is made first.')
    with exclusive(old, new):
        confirm(f'RENAME {old} TO {new}')
        for name in (new, old):
            select(name)
            require_stopped()
        # An interrupted rename may already have moved the folder.
        select(old if os.path.isdir(source['HOME']) else new)
        with game_lock():
            select(old)
            if not entry:
                enabled = [kind for kind, unit in zip(UNIT_KINDS, server_units())
                           if properties(unit, 'UnitFileState').get('UnitFileState') == 'enabled']
                final_backup(c['identity'])
                entry = dict(op='rename', name=old, new=new, enabled=enabled)
                note(entry)
            move_server(source, target, entry['enabled'])
        forget(old)
    print(f'Renamed. Use: sudo rustctl --instance {new}')


def move_server(source, target, enabled):
    old, new = source['NAME'], target['NAME']
    select(old)
    disable_units()
    before, after = source['ACCOUNT'], target['ACCOUNT']
    if group_exists(before):
        run('groupmod', '-n', after, before)
    if account_entry():
        run('usermod', '-l', after, '-d', str(target['HOME']), before)
    for first, second in ((source['HOME'], target['HOME']), (source['SETTINGS'].parent, target['SETTINGS'].parent),
                          *((SYSTEMD / (a + '.d'), SYSTEMD / (b + '.d'))
                            for a, b in zip(unit_names(source), unit_names(target)))):
        if os.path.lexists(first):
            require(not os.path.lexists(second), f'Both {first} and {second} exist. Nothing further was changed.')
            os.rename(first, second)
    select(new)
    retarget_links(source['HOME'])
    commands = SETTINGS.parent / 'commands'
    scripts = commands.glob('*.sh') if commands.is_dir() and not commands.is_symlink() else []
    if any(f'--instance {old} ' in small_text(path) for path in scripts if not path.is_symlink()):
        # Kept, in case one was changed by hand.
        commands.rename(SETTINGS.parent / f'commands-before-rename-{secrets.token_hex(4)}')
    launchers()
    run('systemctl', 'daemon-reload')
    timers = dict(zip(UNIT_KINDS, server_units()))
    for kind in enabled:
        run('systemctl', 'enable', *([] if kind == 'boot' else ['--now']), timers[kind])


def template_sources():
    """The service templates for added servers: already installed, or kept by the installer."""
    found = {}
    for name in TEMPLATES:
        for path in (SYSTEMD / name, CONFIG / 'templates' / name):
            if path.is_file() and not path.is_symlink():
                found[name] = path
                break
        else:
            raise ValueError('Service templates are missing. From the installer package run: '
                             'sudo bash ubuntu-install.sh --upgrade')
    return found


def free_ports(identity):
    """A block of ports no registered server and no running program is using."""
    used = {read_settings(layout(n)['SETTINGS'])[k] for n in registered() for k in PORTS}
    for offset in range(10, 10000, 10):
        ports = {k: str(int(FIELDS[k][1]) + offset) for k in PORTS}
        if used & set(ports.values()):
            continue
        try:
            available(dict(ports, identity=identity))
        except OSError:
            continue
        return ports
    raise ValueError('No unused port block found.')


def clone(new):
    entry = pending(new)
    require(not entry or entry['op'] == 'clone', entry and unfinished(entry))
    source = entry['source'] if entry else NAME
    select(source)
    require(not pending(source), f'Finish the unfinished operation on {source} first.')
    templates = template_sources()
    space = next(path for path in (INSTANCES, *INSTANCES.parents) if path.exists())
    require(shutil.disk_usage(space).free >= 20 * 1024**3, 'Free at least 20 GiB before adding a server.')
    screen('COPY TO A NEW SERVER')
    if entry:
        print(f'An earlier copy to {new} did not finish. This continues it.')
        settings, with_world = entry['settings'], entry['world']
        framework, with_plugins = entry.get('framework'), entry.get('plugins', False)
        require(all(valid(k, settings[k]) for k in FIELDS) and valid_map(settings)
                and all(valid_option(k, settings[k]) for k in OPTIONS if k in settings)
                and framework in (None, *FRAMEWORKS), 'Unreadable unfinished-operation note.')
    else:
        require_new_name(new)
        original = read_settings(SETTINGS)
        require((HOME / 'configured').is_file(), 'Incomplete installation.')
        with_world = ask('Also copy the world: buildings, player progress and admin list? [y/N] ').lower() == 'y'
        hostname = ask(f'Name players see [{original["hostname"]}] ') or original['hostname']
        require(valid('hostname', hostname), 'Invalid server name. Nothing was changed.')
        settings = dict(original, identity=new, hostname=hostname, launch=False, **free_ports(new))
        framework = known(installed_framework)
        if framework is None:
            print(f'The framework of {source} is not managed or unfinished, so no plugins are copied.')
        framework = None if framework == 'none' else framework
        if framework and ask(f'Also install {FRAMEWORKS[framework]["title"]} and copy the plugins, their settings '
                             'and data? [y/N] ').lower() != 'y':
            framework = None
        with_plugins = bool(framework)
    if with_world or with_plugins:
        require_stopped()
    release = None
    if framework:
        release = as_account(lambda: framework_release(framework))
        show_release(release)
    select(new)
    conflicts(settings)
    print(f'New server {new}: save folder {new}, game port {settings["port"]}, query port {settings["queryport"]}.')
    print(f'Copied from {source}: settings and owner' + (', and a checked copy of the world.' if with_world else '.'))
    print('It gets its own account, download, password and backups. Nothing is shared and '
          f'{source} is not changed. Starting at boot and schedules stay off.')
    print('The download is several GiB.')
    with exclusive(source, new):
        confirm(f'CLONE {new}')
        if not entry:
            snapshot = None
            if with_world or with_plugins:
                select(source)
                require_stopped()
                with game_lock():
                    snapshot = final_backup(original['identity'])
                require(snapshot, f'{source} has nothing to copy yet. Run the command again and answer No.')
            entry = dict(op='clone', name=new, source=source, settings=settings, world=with_world,
                         snapshot=snapshot, from_identity=original['identity'], framework=framework,
                         plugins=with_plugins)
            if snapshot:
                # Retention on the source keeps this snapshot until the copy is finished or removed.
                write_file(pin_path(source, snapshot), b'', 0o644)
            note(entry)
        select(new)
        create_server(settings, templates)
        with game_lock():
            if not (HOME / 'configured').is_file():
                require(not os.path.lexists(GAME / 'server'),
                        f'The earlier download left data behind. Remove the partial server with: '
                        f'sudo rustctl --instance {new} uninstall')
                as_account(lambda: download(settings))
            if release and known(installed_framework) != framework:
                as_account(lambda: add_clone_framework(release))
            if entry['world']:
                copy_world(entry, settings)
                # A later resume has nothing left to copy.
                entry = dict(entry, world=False)
                note(entry)
            if entry.get('plugins'):
                copy_plugins(entry)
                entry = dict(entry, plugins=False)
                note(entry)
        launchers()
        unpin(entry)
        forget(new)
    print(f'Server {new} is ready. Start it with: sudo rustctl --instance {new} start')


def create_server(settings, templates):
    """Account, folders, settings and services for an added server. Each step may be repeated."""
    for path in (CONFIG / 'instances', SETTINGS.parent, INSTANCES):
        public_directory(path, 0o755)
    for name, path in templates.items():
        if not os.path.lexists(SYSTEMD / name):
            write_file(SYSTEMD / name, path.read_bytes(), 0o644)
    account = account_entry()
    if account is None:
        require(not group_exists(ACCOUNT) and not os.path.lexists(HOME), 'Existing folder or group. Not reused.')
        run('useradd', '--system', '--user-group', '--create-home', '--home-dir', str(HOME),
            '--shell', '/usr/sbin/nologin', ACCOUNT)
    else:
        require(account.pw_dir == str(HOME), f'The account {ACCOUNT} belongs to something else.')
    require(HOME.is_dir() and not HOME.is_symlink(), 'Unexpected server folder.')
    HOME.chmod(0o700)
    write_file(SETTINGS, json.dumps(settings).encode(), 0o644)
    run('systemctl', 'daemon-reload')


def add_clone_framework(release):
    # Recorded first, so an interrupted installation is redone and the server is not started half-modded.
    write_record(GAME, dict(release, installing=True))
    archive = HOME / 'framework.download'
    archive.unlink(missing_ok=True)
    fetch_framework(release, archive)
    add_framework(GAME, release, archive)


def copy_plugins(entry):
    """Copy the plugin files of the recorded backup into the new server."""
    snapshot = entry['snapshot']
    require(re.fullmatch(SNAPSHOT, snapshot), 'Unreadable unfinished-operation note.')
    account = pwd.getpwnam(ACCOUNT)
    owner = (account.pw_uid, account.pw_gid) if os.getuid() == 0 else None
    stage = '.clone-' + secrets.token_hex(4)
    handles = []
    try:
        handles.append(open_dir(layout(entry['source'])['HOME']))
        for part in ('backups', snapshot):
            handles.append(open_dir(part, handles[-1]))
        saved = handles[-1]
        if 'plugins.json' not in os.listdir(saved):
            return
        expected = json.loads(small_file(saved, 'plugins.json'))['files']
        recorded_items(expected)
        with folder(GAME.name) as game:
            handles.append(make_dir(game, stage, owner))
        transfer_plugins(saved, handles[-1], expected, owner)
    finally:
        for fd in handles:
            os.close(fd)

    def place():
        data, items = GAME / stage / 'plugins.d', recorded_items(expected)
        framework = installed_framework()
        if framework == 'oxide' and EXTENSIONS in items:
            items.remove(EXTENSIONS)
            copy_items(data / EXTENSIONS, GAME / MANAGED,
                       [name for name in sorted(os.listdir(data / EXTENSIONS))
                        if not os.path.lexists(GAME / MANAGED / name)])
        copy_items(data, GAME, items)
        shutil.rmtree(GAME / stage)
        if framework == 'carbon':
            disable_carbon_updates(GAME)

    as_account(place)
    print('Plugins, their settings and data copied and checked.')


def copy_world(entry, settings):
    """Copy the checked snapshot into the new server's save folder, keeping the new password."""
    snapshot, identity = entry['snapshot'], entry['from_identity']
    require(re.fullmatch(SNAPSHOT, snapshot) and valid('identity', identity), 'Unreadable unfinished-operation note.')
    account = pwd.getpwnam(ACCOUNT)
    owner = (account.pw_uid, account.pw_gid) if os.getuid() == 0 else None
    stage = '.clone-' + secrets.token_hex(4)
    password = ('cfg', 'server.cfg')
    handles = []
    try:
        handles.append(open_dir(layout(entry['source'])['HOME']))
        for part in ('backups', snapshot):
            handles.append(open_dir(part, handles[-1]))
        saved = handles[-1]
        expected = json.loads(small_file(saved, 'manifest.json'))
        require(expected.get('cfg', {}).pop('server.cfg', None), 'Snapshot failed verification.')
        handles.append(open_dir(identity, saved))
        source = handles[-1]
        with folder(GAME.name) as game:
            handles.append(make_dir(game, stage, owner))
        handles.append(make_dir(handles[-1], 'identity', owner))
        staged = handles[-1]
        # The source's password file is never copied.
        require(tree(source, staged, owner, password) == expected and tree(staged) == expected,
                'The world copy failed its check. Run the command again.')
    finally:
        for fd in handles:
            os.close(fd)
    name = settings['identity']

    def swap():
        live, copy = GAME / 'server' / name, GAME / stage / 'identity'
        # A fresh download holds only these. Anything else is newer than the copy and must not be replaced.
        if any(path.relative_to(live).as_posix() not in ('cfg/server.cfg', 'cfg/users.cfg')
               for path in live.rglob('*') if path.is_symlink() or not path.is_dir()):
            shutil.rmtree(GAME / stage)
            return False
        check_credentials(live / 'cfg/server.cfg')
        (copy / 'cfg').mkdir(exist_ok=True)
        shutil.copyfile(live / 'cfg/server.cfg', copy / 'cfg/server.cfg')
        check_credentials(copy / 'cfg/server.cfg')
        exchange(live, copy)
        shutil.rmtree(GAME / stage)
        return True

    if as_account(swap):
        print('World copied and checked. If the new server downloaded a newer game version, Rust may start a new map.')
    else:
        print('The new server already has world data of its own, so it was kept and nothing was copied over it.')


def archive(destination):
    require((HOME / 'configured').is_file(), 'Incomplete installation.')
    c = read_settings(SETTINGS)
    identity = c['identity']
    require_stopped()
    target = destination_outside(destination)
    screen('ARCHIVE A SERVER', art=SUPPLY_CACHE)
    print(f'Saves a checked copy of server {NAME} (world, players, admin list, settings) in {target}.')
    print('Game program files are not included, because they can be downloaded again.')
    print(SECRET_WARNING)
    with exclusive(NAME):
        confirm(f'ARCHIVE {NAME}')
        require_stopped()
        with game_lock():
            name = final_backup(identity)
            require(name, 'There is no world to archive yet.')
            copy_snapshot(BACKUPS, name, target, identity, SETTINGS.read_bytes())
    print('Checked archive:', target / name)
    if (target / name).stat().st_mode & 0o077:
        print('Warning: this disk does not enforce private permissions. Protect the disk itself.')
    if os.path.isdir(target / name / 'plugins.d'):
        print('Plugins, their settings and data are included. Framework program files are not.')
    if NAME == 'default' and others():
        print('This server stays installed: the others use its shared manager.')
    elif ask('Also uninstall this server now? [y/N] ').lower() == 'y':
        uninstall()


def manage(action, args, explicit):
    entry = action in ('rename', 'clone') and pending(args[0])
    # With several servers, never guess which one is meant.
    require(explicit or entry or len(registered()) < 2,
            f'Say which server: sudo rustctl --instance NAME {action}. Names: {", ".join(registered())}. '
            'The first server is named default.')
    require(entry or pending(NAME) or SETTINGS.is_file() or (action == 'uninstall' and os.path.isdir(HOME)),
            f'No instance named {NAME}. Run sudo rustctl instances.')
    if action == 'uninstall':
        return uninstall()
    return {'rename': rename, 'clone': clone, 'archive': archive}[action](*args)


# Read-only checks.


def tool_output(*args):
    try:
        return run(*args, capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.SubprocessError):
        return None


def port_report(c, state, pid):
    """(port name, status, words) for the two game ports and the closed administration port."""
    output = tool_output('ss', '-Hlnutp')
    if output is None:
        return [('Ports', 'WARN', 'could not be listed')]
    rows = [cols for cols in (line.split() for line in output.splitlines()) if len(cols) > 4]
    running = state in ('Starting', 'Ready', 'Stopping')
    report = []
    for key, label in (('port', 'Game'), ('queryport', 'Query')):
        owners = [cols for cols in rows if cols[0] == 'udp' and cols[4].endswith(':' + c[key])]
        if not owners:
            status, words = ('WARN', 'not open yet or the server is not listening') if running else ('PASS', 'free')
        elif state is None:
            status, words = 'WARN', 'in use, but the server state could not be read'
        elif running and all(owns(pid, ' '.join(cols)) for cols in owners):
            status, words = 'PASS', f'open on {owners[0][4].rsplit(":", 1)[0]}'
        else:
            status, words = 'FAIL', 'used by another program'
        report.append((f'{label} UDP {c[key]}', status, words))
    admin = [cols for cols in rows if cols[0] == 'tcp' and cols[4].endswith(':' + c['rcon'])]
    exposed = [cols for cols in admin if cols[4].rsplit(':', 1)[0] not in ('127.0.0.1', '[::1]')]
    if exposed:
        status, words = 'FAIL', f'reachable from the network on {exposed[0][4]}. Block it and stop the server'
    else:
        status, words = 'PASS', 'listening on this computer only' if admin else 'closed'
    report.append((f'Administration TCP {c["rcon"]}', status, words))
    return report


def firewall_report(c):
    """('off'|'unknown'|'active', ports that have an allow rule)."""
    if not shutil.which('ufw'):
        return 'off', []
    output = tool_output('ufw', 'status')
    if output is None:
        return 'unknown', []
    if 'Status: active' not in output:
        return 'off', []
    return 'active', [c[key] for key in ('port', 'queryport', 'rcon')
                      if re.search(rf'(?m)^{c[key]}(/(udp|tcp))?\s.*\bALLOW\b', output)]


def address_kind(address):
    ip = ipaddress.ip_address(address)
    if ip.is_loopback:
        return 'this computer'
    if ip in ipaddress.ip_network('100.64.0.0/10'):
        return 'carrier-grade NAT or VPN'
    if ip.is_link_local:
        return 'no network address assigned'
    if any(ip in ipaddress.ip_network(net) for net in ('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16')):
        return 'private LAN'
    return 'public'


def service_facts(c):
    """The state word and process number, or (None, '0') when the service manager cannot say."""
    state, info = known(lambda: server_state(c)) or (None, {})
    return state, info.get('MainPID', '0')


def network(c):
    screen('NETWORK REPORT', art=SIGNAL_TOWER)
    print('Nothing is changed and no outside service is contacted.')
    state, pid = service_facts(c)
    for label, status, words in port_report(c, state, pid):
        print(f'{label}: {"PROBLEM: " if status == "FAIL" else ""}{words}')
    if c['ip'] == '127.0.0.1':
        print(f'Only this computer can join: client.connect 127.0.0.1:{c["port"]}')
        print(f'For network or internet play, stop the server, use {command()} edit and set the address to 0.0.0.0.')
        return
    for address in re.findall(r'\binet ([0-9.]+)/', tool_output('ip', '-4', '-o', 'addr', 'show') or ''):
        if address_kind(address) != 'this computer':
            print(f'Local address {address}: {address_kind(address)}')
    firewall, allowed = firewall_report(c)
    if c['rcon'] in allowed:
        print(f'PROBLEM: a firewall rule allows the administration port {c["rcon"]}. '
              'See sudo ufw status numbered and remove that rule.')
    if firewall == 'active':
        for key in ('port', 'queryport'):
            print(f'Firewall (UFW) is on. UDP {c[key]}: ' +
                  ('an allow rule exists' if c[key] in allowed else 'no allow rule found'))
        print('If players cannot connect, allow only these two ports:')
        for key in ('port', 'queryport'):
            print(f'  sudo ufw allow {c[key]}/udp')
    elif firewall == 'off':
        print('No active UFW firewall was found. Another firewall may still apply.')
    else:
        print('Firewall rules could not be read.')
    print(f'Internet play also needs UDP {c["port"]} and {c["queryport"]} forwarded on your router. '
          f'Never forward TCP {c["rcon"]}.')
    print('If the router internet address is private or in 100.64.0.0 to 100.127.255.255, your provider uses '
          'shared NAT and forwarding alone will not work.')
    print('Test from a device outside your network. A local test cannot prove internet reachability.')


def snapshot_names():
    try:
        with folder(BACKUPS.name) as fd, os.scandir(fd) as entries:
            return sorted((entry.name for entry in entries
                           if re.fullmatch(SNAPSHOT, entry.name) and entry.is_dir(follow_symlinks=False)),
                          key=lambda name: snapshot_order(name, fd))
    except FileNotFoundError:
        return []


def checks():
    """(status, title, what it means, what to do). Titles are fixed words, safe to share."""
    found = []

    def add(title, check):
        try:
            status, meaning, action = check()
        except UNREADABLE:
            status, meaning, action = 'WARN', 'This could not be read.', 'Run the check again with sudo.'
        found.append((status, title, meaning, action))

    c = known(lambda: read_settings(SETTINGS))
    state, pid = service_facts(c) if c else (None, '0')
    running = state in ('Starting', 'Ready', 'Stopping')
    entry = known(lambda: pending(NAME))
    if entry:
        add('Unfinished operation', lambda: ('FAIL', unfinished(entry), 'Do that before changing this server.'))
    add('Settings', lambda: ('PASS', 'The saved settings are valid.', '') if c else
        ('FAIL', f'{SETTINGS} is missing or invalid.', f'Stop the server and run {command()} config repair.'))

    def disk():
        free = shutil.disk_usage(HOME).free >> 30
        if free < 5:
            return 'FAIL', f'Only {free} GiB free. Saves and backups can fail.', \
                f'Free disk space. {command()} cleanup removes old version copies.'
        if free < 20:
            return 'WARN', f'{free} GiB free. Updates need 20 GiB.', f'Free disk space, or use {command()} cleanup.'
        return 'PASS', f'{free} GiB free.', ''

    def memory():
        total = measured_ram()
        if total < 8:
            return 'FAIL', f'{total:.1f} GiB of memory is very little for Rust.', 'Use a computer with more memory.'
        if total < 12 and c and int(c['worldsize']) > 3000:
            return 'WARN', f'{total:.1f} GiB of memory may be too little for this map size.', \
                'Watch for crashes. A smaller map or player limit needs less.'
        return 'PASS', f'{total:.1f} GiB of memory.', ''

    add('Disk space', disk)
    add('Memory', memory)

    def files():
        repair = f'Stop the server, then run {command()} update to download the files again.'
        with folder() as fd:
            if not stat.S_ISREG(os.stat('configured', dir_fd=fd, follow_symlinks=False).st_mode):
                return 'FAIL', 'Setup did not finish.', 'Run sudo bash ubuntu-install.sh from the package again.'
        with folder(GAME.name) as fd:
            program = os.stat('RustDedicated', dir_fd=fd, follow_symlinks=False).st_mode
            os.stat('steamclient.so', dir_fd=fd, follow_symlinks=False)
        if not (stat.S_ISREG(program) and program & 0o111):
            return 'FAIL', 'The server program cannot be run.', repair
        return 'PASS', 'The server program is present.', ''

    def private_config():
        with folder(GAME.name, 'server', c['identity'], 'cfg') as fd:
            info = os.stat('server.cfg', dir_fd=fd, follow_symlinks=False)
            good = stat.S_ISREG(info.st_mode) and not info.st_mode & 0o077 and re.fullmatch(
                r'rcon\.password "[0-9a-f]{64}"\n', small_text('server.cfg', fd))
        if good:
            return 'PASS', 'server.cfg is private and unchanged.', ''
        return 'FAIL', 'server.cfg was edited or can be read by others. The server will not start.', \
            'Restore a backup, or keep only the generated rcon.password line with permissions 600.'

    def missing_is_failure(check):
        def wrapped():
            try:
                return check()
            except FileNotFoundError:
                return 'FAIL', 'A required file is missing.', 'Restore a backup, or finish or repair the installation.'
        return wrapped

    add('Server files', missing_is_failure(files))
    if c:
        add('Private settings file', missing_is_failure(private_config))

        def reserved():
            try:
                conflicts(c)
            except ValueError as error:
                return 'FAIL', str(error), 'Change the ports or save folder name of one of the two servers.'
            return 'PASS', 'No other server uses the same ports or save folder.', ''

        add('Separation from other servers', reserved)
        for label, status, words in known(lambda: port_report(c, state, pid)) or [('Ports', 'WARN', 'unknown')]:
            title = {'Game': 'Game port', 'Query': 'Query port', 'Administration': 'Administration port'}.get(
                label.split()[0], 'Ports')
            found.append((status, title, f'{label}: {words}.',
                          '' if status == 'PASS' else f'See {command()} network and {command()} status.'))

        def firewall():
            if c['ip'] == '127.0.0.1':
                return 'PASS', 'Only this computer can join, so no firewall opening is needed.', ''
            kind, allowed = firewall_report(c)
            if c['rcon'] in allowed:
                return 'FAIL', 'The firewall allows the administration port.', \
                    'Find the rule with: sudo ufw status numbered, then remove it with: sudo ufw delete NUMBER'
            if kind != 'active':
                return 'WARN', 'No active firewall was found.', 'Check that your router or host firewall protects it.'
            if not {c['port'], c['queryport']} <= set(allowed):
                return 'WARN', 'The firewall has no rule for a game port, so players may not get in.', \
                    f'See {command()} network.'
            return 'PASS', 'The firewall allows both game ports.', ''

        add('Firewall', firewall)

    def service():
        shown = unit_state(UNIT)
        if shown == 'failed':
            return 'FAIL', 'The server stopped with a failure.', \
                f'Read {command()} logs, check the world, then: sudo systemctl reset-failed {UNIT}'
        if shown not in ('active', 'inactive'):
            return 'WARN', f'The service is {shown}.', f'Wait a moment, then use {command()} status.'
        return 'PASS', 'The server is running.' if shown == 'active' else 'The server is stopped.', ''

    add('Service', service)

    def wipe_timer():
        plan = SETTINGS.parent / 'wipe.json'
        if os.path.lexists(plan) and json.loads(small_text(plan))['enabled'] and not timer_on(WIPE_UNIT + '.timer')[0]:
            return 'WARN', 'A wipe plan is saved but its timer is off.', f'Use {command()} wipes and choose resume.'
        return 'PASS', 'Scheduled tasks match the saved plan.', ''

    add('Scheduled tasks', wipe_timer)

    def backups():
        names = snapshot_names()
        if not names:
            return 'WARN', 'There is no backup yet.', f'Stop the server and run {command()} backup.'
        age = (datetime.now() - datetime.strptime(names[-1][:15], '%Y%m%d-%H%M%S')).days
        if age > 7:
            return 'WARN', f'The newest backup is {age} days old.', \
                f'Stop the server and run {command()} backup, or turn on {command()} schedule.'
        return 'PASS', f'The newest backup is {max(age, 0)} days old.', ''

    add('Backup age', backups)

    def last_stop():
        if running:
            return 'PASS', 'The server is running now.', ''
        if not ended_cleanly():
            return 'WARN', 'The last run did not end with a confirmed save.', \
                f'Check the world. Next time stop with {command()} stop.'
        return 'PASS', 'The last run ended with a confirmed save, or it has not run yet.', ''

    add('Last clean stop', last_stop)

    def update_state():
        installed = installed_build()
        try:
            with folder() as fd:
                latest = str(int(json.loads(small_text('update-check.json', fd))['latest']))
        except FileNotFoundError:
            return 'WARN', 'Updates have not been checked.', f'Stop the server and run {command()} check.'
        if int(latest) > int(installed):
            return 'WARN', f'A newer build ({latest}) was seen.', f'Stop the server and run {command()} update.'
        return 'PASS', 'No newer build was seen at the last check.', ''

    add('Updates', update_state)

    def framework():
        try:
            name = installed_framework()
        except ValueError:
            return 'WARN', 'A framework is present that the manager did not finish installing or did not install.', \
                f'Run {command()} framework to reinstall it, or remove files you added by hand.'
        if name == 'none':
            return 'PASS', 'No plugin framework. The server is vanilla.', ''
        if not (GAME / FRAMEWORKS[name]['marker']).is_file():
            return 'FAIL', 'Framework files are missing.', f'Stop the server and run {command()} framework {name}.'
        return 'PASS', 'The plugin framework files are present. Plugins are not checked.', ''

    add('Framework', framework)
    if os.path.lexists(HOME / RESTORE_JOURNAL):
        add('Restore', lambda: ('FAIL', 'A restore did not finish.', f'Run {command()} restore undo.'))

    def updates_timer():
        if not timer_on(UPDATE_UNIT + '.timer')[0]:
            return 'WARN', 'Automatic updates are set up but their timer is off.', f'Run {command()} auto-update on.'
        return 'PASS', 'Automatic updates are scheduled.', ''

    if (update_settings() or {}).get('enabled'):
        add('Automatic updates', updates_timer)
    return found


def doctor():
    screen(f'SERVER DOCTOR: {NAME}')
    print('Nothing is changed.')
    results = checks()
    for status, title, meaning, action in results:
        role = {'PASS': 'good', 'WARN': 'heading', 'FAIL': 'danger'}[status]
        print(paint(f'[{status}]', role) + f' {title}: {meaning}')
        if status != 'PASS' and action:
            print(f'       Next: {action}')
    counts = {status: sum(r[0] == status for r in results) for status in ('PASS', 'WARN', 'FAIL')}
    print(f'{counts["PASS"]} passed, {counts["WARN"]} to look at, {counts["FAIL"]} failed.')


def report_lines():
    """Facts from a fixed list. Nothing free-form from settings, logs or the computer's names goes in."""
    lines = ['WildCat Rust Server Installer support report', PRODUCT,
             f'Created: {datetime.now():%Y-%m-%d %H:%M}']

    def fact(label, read):
        value = known(read)
        lines.append(f'{label}: {"unknown" if value is None else value}')

    def release():
        return re.search(r'(?m)^VERSION_ID="?([0-9.]{1,10})"?$', Path('/etc/os-release').read_text())[1]

    fact('Ubuntu', release)
    fact('Processors', lambda: os.cpu_count())
    fact('Memory', lambda: f'{measured_ram():.1f} GiB')
    fact('Free disk', lambda: f'{shutil.disk_usage(HOME).free >> 30} GiB')
    fact('Servers on this computer', lambda: len(registered()))
    lines.append(f'This report is about: {"the first server" if NAME == "default" else "an added server"}')
    c = known(lambda: read_settings(SETTINGS))
    if c:
        for label, key in (('Branch', 'branch'), ('Map seed', 'seed'), ('Map size', 'worldsize'),
                           ('Player limit', 'maxplayers'), ('Game port', 'port'), ('Query port', 'queryport'),
                           ('Administration port', 'rcon'), ('Address setting', 'ip')):
            lines.append(f'{label}: {c[key]}')
        lines.append(f'Owner configured: {"yes" if c["owner"] else "no"}')
        fact('State', lambda: server_state(c)[0])
    else:
        lines.append('Settings: missing or invalid')

    def word(unit, name):
        value = properties(unit, name)[name]
        require(re.fullmatch('[a-z-]{1,32}', value), 'Unexpected value.')
        return value

    fact('Last service result', lambda: word(UNIT, 'Result'))
    fact('Start at boot', lambda: word(UNIT, 'UnitFileState'))
    fact('Daily backup timer', lambda: 'on' if timer_on(BACKUP_UNIT + '.timer')[0] else 'off')
    fact('Wipe timer', lambda: 'on' if timer_on(WIPE_UNIT + '.timer')[0] else 'off')
    fact('Installed build', installed_build)
    fact('History recording', lambda: 'on' if timer_on(HISTORY_UNIT + '.timer')[0] else 'off')
    fact('Automatic updates', lambda: 'on' if (update_settings() or {}).get('enabled') else 'off')
    fact('Notifications', lambda: 'on' if webhook() else 'off')
    fact('Framework', lambda: framework_record()['name'])
    if c:
        lines.append(f'Custom map: {"yes" if c.get("mapurl") else "no"}')

    def addons():
        with folder(GAME.name) as fd:
            return ', '.join(sorted(set(ADDONS) & set(os.listdir(fd)))) or 'none'

    fact('Mod folders', addons)
    fact('Backups', lambda: len(snapshot_names()))
    fact('Last run ended cleanly', lambda: 'yes' if ended_cleanly() else 'no')
    fact('Backups kept', lambda: retention() or 'all')
    lines.append('')
    lines.append('Server Doctor')
    lines += [f'{status} {title}' for status, title, _, _ in checks()]
    return lines


def support_report(destination=None):
    target = plain_directory(destination or os.getcwd())
    text = '\n'.join(report_lines()) + '\n'
    name = f'rust-support-report-{datetime.now():%Y%m%d-%H%M%S}-{secrets.token_hex(2)}.txt'
    directory = open_dir(target)
    try:
        user, group = os.environ.get('SUDO_UID', ''), os.environ.get('SUDO_GID', '')
        # Handed to the person who ran sudo, so they can open and attach it.
        owner = (int(user), int(group)) if os.getuid() == 0 and user.isdecimal() and group.isdecimal() else None
        write_new(directory, name, [text.encode()], owner)
    finally:
        os.close(directory)
    print(text)
    print('Saved:', target / name)
    print('Read it before you share it. It has no passwords, Steam IDs, names, addresses or logs.')
    print('Nothing was sent anywhere.')


# The local console. serve runs the game on a pseudo-terminal and takes one command at a time
# from root over a Unix socket. Nothing listens on the network and no password is involved.


ESCAPES = re.compile(r'\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)?|[()][A-Za-z0-9]|.)?')
# Codes that move the cursor or erase, used to repaint over a line. The text around them is separate.
REDRAWS = re.compile(r'\x1b(?:\[[0-?]*[ -/]*[ABDEFGHJKdfsu]|[78])')
# rustctl waits for exactly these lines.
CONFIRMATIONS = ('Saving complete', 'Server startup complete')
# Text a player controls must not be taken apart, or it could pose as one of those lines.
# A lone "[" or an empty "[]", as in a JSON reply, is not player text.
PLAYER_TEXT = re.compile(r'\[(?!\])(?=[^\S\n]*\S)|7656119[0-9]{10}')
# The status bar the game keeps repainting. It has no line end, so it would be glued to the next message.
STATUS = re.compile(r' ?\[\d{1,2}:\d{2}\] \[\d+/\d+\] .{0,200}?\d+fps \d+gc (?:\d+[dhms])+ +[\d,]+ ents, '
                    r'\d+ slprs +\S+/s in, \S+/s out *')
# Every IPv4 address except this computer's own, with any port.
ADDRESS = re.compile(r'(?<![0-9.])(?!127\.|0\.0\.0\.0)(?:(?:25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\.){3}'
                     r'(?:25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])(?!\.?[0-9])(?::[0-9]+)?')
# These end the game without the confirmed save that rustctl stop waits for.
ENDING_COMMANDS = ('quit', 'restart', 'exit', 'shutdown', 'server.stop', 'server.restart')


def printable(text):
    """Text that is safe to show in a terminal: no control codes, whatever a player calls themselves."""
    return ''.join(ch for ch in ESCAPES.sub('', str(text)).replace('\t', ' ') if ch.isprintable())


def check_command(command):
    """One console line. A terminal would act on control characters, so none may reach it."""
    require(isinstance(command, str) and command.strip() and len(command) <= 400 and command.isprintable(),
            'Type one command of up to 400 ordinary characters.')
    require(';' not in command, 'Send one command at a time, without semicolons.')
    word = command.split()[0].strip('\'"').lower()
    word = word.removeprefix('global.')
    require(word not in ENDING_COMMANDS,
            f'Use {command_name("stop")} or {command_name("restart")}. They save the world first.')
    require(not word.startswith('rcon.'), 'Remote administration (RCON) stays off.')
    return command


def command_name(action):
    return f'{command()} {action}'


def quoted_text(value, what, limit=200):
    require(value and len(value) <= limit and value.isprintable() and not set(value) & set('"\\;'),
            f'{what}: up to {limit} ordinary characters, without double quotes, backslashes or semicolons.')
    return f'"{value}"'


def json_reply(text, wanted):
    """The first complete JSON value of the wanted kind among the game's other output."""
    decoder = json.JSONDecoder()
    for found in re.finditer(r'(?m)^(?:> )?\s*([\[{])', text):
        try:
            value, _ = decoder.raw_decode(text, found.start(1))
        except (ValueError, RecursionError):
            continue
        if wanted == 'serverinfo' and isinstance(value, dict) and 'Framerate' in value:
            return value
        if wanted == 'playerlist' and isinstance(value, list) and all(
                isinstance(item, dict) and 'SteamID' in item for item in value):
            return value
    return None


def world_saves(world):
    """What identifies each world save on disk now, so a rewrite can be told from an old file."""
    found = {}
    try:
        with os.scandir(world) as entries:
            for entry in entries:
                try:
                    if entry.name.endswith('.sav') and entry.is_file(follow_symlinks=False):
                        info = entry.stat(follow_symlinks=False)
                        found[entry.name] = (info.st_ino, info.st_mtime_ns, info.st_size)
                except OSError:
                    pass  # One file that vanished, as an autosave renames it, hides no other.
    except OSError:
        pass  # Without the folder no save can be confirmed, and the server is left running.
    return found


class Supervisor:
    def __init__(self, master, secret, listener, world=None):
        self.master, self.secret, self.listener, self.world = master, secret, listener, world
        self.partial, self.open = b'', True
        self.client, self.request = None, None
        self.saved_at, self.quit_at, self.stop_signal = None, None, None
        self.child, self.started, self.closing, self.closed_cleanly = None, False, False, False
        self.interrupted = False
        self.hide_until, self.in_reply = 0, False

    def output(self, data):
        """Turn terminal output into plain lines for the journal."""
        pieces = re.split(rb'[\r\n]', self.partial + data)
        self.partial = pieces.pop()
        if len(self.partial) > 16384:
            pieces.append(self.partial)
            self.partial = b''
        for piece in pieces:
            text = piece.decode('utf-8', 'replace')
            parts = REDRAWS.split(text)
            if PLAYER_TEXT.search('\n'.join(printable(part) for part in parts)):
                parts = [text]
            for part in parts:
                line = STATUS.sub('', printable(part)).rstrip()
                if self.secret:
                    line = line.replace(self.secret, '***')
                bare = line.strip().removeprefix('> ').strip()
                if bare in CONFIRMATIONS:
                    line = bare
                if line:
                    self.line(line)

    def reply_to_us(self, line):
        """Whether this line belongs to a serverinfo or playerlist reply that rustctl itself asked for."""
        if time.monotonic() > self.hide_until:
            self.in_reply = False
            return False
        text = line.removeprefix('> ')
        if self.in_reply:
            if text in ('}', ']'):
                self.in_reply = False
                return True
            return line.startswith(' ')
        if text in ('{', '['):
            self.in_reply = True
            return True
        if text in ('serverinfo', 'playerlist', '[]'):
            return True
        if not text.startswith(('{"', '[{')):
            return False
        try:
            json.loads(text)
        except (ValueError, RecursionError):
            return False
        return True

    def journal(self, line):
        # Players' addresses stay out of the journal.
        line = ADDRESS.sub('(address hidden)', line)
        try:
            stream = getattr(sys.stdout, 'buffer', None)
            sys.stdout.flush()
            if stream:
                # Whatever the locale, a player's name must not make a line disappear.
                stream.write((line + '\n').encode('utf-8', 'replace'))
                stream.flush()
            else:
                sys.stdout.write(line + '\n')
        except (OSError, UnicodeError):
            pass  # A journal problem must never stop the game.

    def line(self, line):
        if not self.reply_to_us(line):
            self.journal(line)
        request = self.request
        if line == 'Server startup complete':
            self.started = True
        if line == 'Saving complete':
            self.saved_at = time.monotonic()
            if request and request['stop']:
                request['reported'] = True
        if request and request['size'] < 1 << 20:
            request['lines'].append(line)
            request['size'] += len(line)
            request['quiet'] = time.monotonic()

    def send(self, command):
        os.write(self.master, (command + '\r').encode())

    def stop_request(self):
        return dict(lines=[], size=0, quiet=None, start=time.monotonic(), want=None, stop=True, reported=False,
                    before=world_saves(self.world))

    def interrupt(self):
        """Pass a stop on to the game as a signal. It ends without saving."""
        if self.child:
            self.child.send_signal(signal.SIGINT)

    def close_down(self):
        """systemd wants the service stopped, for example at shutdown: save, then quit, as rustctl stop does."""
        self.closing = True
        if self.quit_at is not None:
            return
        if self.client:
            self.answer(self.client, ok=False, error='The server is being stopped.')
        if not self.started:
            print('The game has not finished starting, so it is ended without a save.', flush=True)
            self.interrupt()  # Nothing to save yet, and the game does not read commands.
            return
        try:
            self.request = self.stop_request()
            self.send('server.save')
        except OSError:
            self.request = None
            self.interrupt()

    def read_game(self):
        try:
            data = os.read(self.master, 65536)
        except BlockingIOError:
            return False
        except OSError:
            data = b''
        if not data:
            self.open = False
            return False
        self.output(data)
        return True

    def accept(self):
        client, _ = self.listener.accept()
        try:
            _, uid, _ = struct.unpack('3i', client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
            require(uid in CONSOLE_USERS, 'Only root may use the console.')
            client.settimeout(2)
            data = b''
            while not data.endswith(b'\n'):
                block = client.recv(4096)
                require(block and len(data) + len(block) <= 4096, 'Incomplete request.')
                data += block
            require(not self.closing, 'The server is being stopped.')
            asked = json.loads(data)
            # Someone who stopped waiting while this was queued was told it did not happen.
            if io_select.select([client], [], [], 0)[0] and not client.recv(1, socket.MSG_PEEK):
                client.close()
                return
            request = dict(lines=[], size=0, quiet=None, start=time.monotonic(), want=None, stop=False,
                           reported=False, before={})
            if asked.get('stop') is True:
                request = self.stop_request()
                self.client, self.request = client, request
                self.send('server.save')
            else:
                command = check_command(asked.get('command'))
                word = command.strip().lower().removeprefix('global.')
                if word in ('serverinfo', 'playerlist'):
                    request['want'] = word
                    self.hide_until = time.monotonic() + 8
                self.client, self.request = client, request
                self.send(command)
        except (OSError, ValueError, AttributeError, RecursionError) as error:
            self.answer(client, ok=False, error=str(error))

    def answer(self, client, **reply):
        try:
            client.settimeout(5)
            client.sendall(json.dumps(reply).encode())
        except OSError:
            pass
        client.close()
        if client is self.client:
            self.client, self.request = None, None

    def client_left(self):
        # Someone who gave up on a stop must not have the server quit under them later.
        try:
            data = self.client.recv(1)
        except OSError:
            data = b''
        if not data:
            self.client.close()
            self.client, self.request = None, None

    def progress(self):
        request, now = self.request, time.monotonic()
        # With KillMode=mixed only this manager can end a game that hangs after quit.
        if (self.stop_signal is not None and self.quit_at is not None and not self.interrupted
                and now - max(self.quit_at, self.stop_signal) > QUIT_WAIT):
            print('The game did not end after quit. Signalling it.', flush=True)
            self.interrupted = True
            self.interrupt()
        if not request:
            return
        if request['stop']:
            # The words alone could come from chat, so a world file must also have been rewritten
            # since server.save was sent.
            if request['reported'] and any(request['before'].get(name) != now_is
                                           for name, now_is in world_saves(self.world).items()):
                self.send('quit')
                self.quit_at = now
                if self.client:
                    self.answer(self.client, ok=True)
                else:
                    self.request, self.closed_cleanly = None, True
            elif now - request['start'] > SAVE_WAIT:
                if self.client:
                    self.answer(self.client, ok=False, error='The game did not confirm the save.')
                else:
                    print('The game did not confirm the save. Stopping it anyway.', flush=True)
                    self.request = None
                    self.interrupt()
            return
        text = '\n'.join(request['lines'])
        if request['want']:
            done = json_reply(text, request['want']) is not None
        else:
            done = request['quiet'] is not None and now - request['quiet'] > 1
        if done or now - request['start'] > 5:
            self.answer(self.client, ok=True, output=text)

    def exit_status(self, returncode):
        """What systemd should be told about how the game ended."""
        if returncode >= 0:
            return 1 if returncode == 75 else returncode  # 75 means "do not restart" to the unit.
        ended_by = -returncode
        if ended_by in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            return 0  # As systemd itself judged these when it ran the game directly.
        # After quit the game ends itself with SIGKILL. That is a clean stop only after a confirmed save.
        if ended_by == signal.SIGKILL:
            saved_for_stop = (self.stop_signal is not None and self.saved_at is not None
                              and self.saved_at >= self.stop_signal - 10)
            quitting = self.quit_at is not None and time.monotonic() - self.quit_at < 600
            if quitting or saved_for_stop:
                return 0
        return 128 + ended_by

    def run(self, child):
        self.child = child
        while True:
            returncode = child.poll()
            if returncode is not None:
                # Whatever is still in the terminal, including the last save message.
                while self.open and io_select.select([self.master], [], [], 0.2)[0] and self.read_game():
                    pass
                self.output(b'\n')
                if self.client:
                    self.answer(self.client, ok=False, error='The game ended.')
                return self.exit_status(returncode)
            if self.stop_signal is not None and not self.closing:
                self.close_down()
            watched = [self.master] if self.open else []
            if self.client:
                watched.append(self.client)
            elif self.listener and not self.request:
                watched.append(self.listener)
            ready_to_read = io_select.select(watched, [], [], 0.2)[0]
            try:
                if self.master in ready_to_read:
                    self.read_game()
                if self.client and self.client in ready_to_read:
                    self.client_left()
                elif self.listener in ready_to_read and not self.client and not self.request:
                    self.accept()
                self.progress()
            except OSError as error:
                print('Console request failed:', error, flush=True)
                if self.client:
                    self.client.close()
                    self.client, self.request = None, None


def console_listener():
    # systemd makes this folder for the service account and removes it again. Older service files do not.
    if not SOCKET.parent.is_dir():
        print('No console: update the service files with sudo bash ubuntu-install.sh --upgrade', flush=True)
        return None
    listener = socket.socket(socket.AF_UNIX)
    try:
        SOCKET.unlink(missing_ok=True)
        listener.bind(str(SOCKET))
        os.chmod(SOCKET, 0o600)
        listener.listen(4)
    except OSError as error:
        listener.close()
        print('No console:', error, flush=True)  # The game still runs.
        return None
    return listener


def supervise(args, lock, secret=None, world=None, saved_and_closed=None):
    """Run the game on a terminal of its own until it ends. Returns the exit status for systemd."""
    master, slave = os.openpty()
    fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 250, 0, 0))
    libc, parent = ctypes.CDLL(None), os.getpid()

    def in_game():
        fcntl.ioctl(0, termios.TIOCSCTTY, 0)
        # Losing the terminal must not end the game without a save.
        signal.signal(signal.SIGHUP, signal.SIG_IGN)
        # If this supervisor dies, the game is told to stop instead of running on unmanaged.
        libc.prctl(1, signal.SIGINT)  # PR_SET_PDEATHSIG
        if os.getppid() != parent:
            os._exit(1)

    supervisor = Supervisor(master, secret, console_listener(), world)
    child = None

    def stopping(number, _):
        # The unit signals only this supervisor, which saves and quits the game itself.
        supervisor.stop_signal = time.monotonic()

    previous = {number: signal.signal(number, stopping) for number in (signal.SIGINT, signal.SIGTERM)}
    try:
        # The game inherits the installation lock, so it stays held even if the supervisor is lost.
        child = subprocess.Popen(args, stdin=slave, stdout=slave, stderr=slave, start_new_session=True,
                                 pass_fds=(lock.fileno(),) if lock else (), preexec_fn=in_game)
        os.close(slave)
        os.set_blocking(master, False)
        status = supervisor.run(child)
        if status == 0 and supervisor.closed_cleanly and saved_and_closed:
            saved_and_closed()
        return status
    finally:
        for number, handler in previous.items():
            signal.signal(number, handler)
        os.close(master)
        if supervisor.listener:
            supervisor.listener.close()
            SOCKET.unlink(missing_ok=True)


class NoConsole(ValueError):
    pass


def console_request(request, timeout):
    """Ask the running server's supervisor. Root only."""
    try:
        with socket.socket(socket.AF_UNIX) as sock:
            sock.settimeout(timeout)
            sock.connect(str(SOCKET))
            # Checked before anything is sent: the folder belongs to the game account.
            _, uid, _ = struct.unpack('3i', sock.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
            require(uid == pwd.getpwnam(ACCOUNT).pw_uid, 'Unexpected owner of the console socket.')
            data = bytearray()
            # A refusal can close the connection before the request is read. Its reply still arrives.
            with contextlib.suppress(BrokenPipeError, ConnectionResetError):
                sock.sendall(json.dumps(request).encode() + b'\n')
            with contextlib.suppress(ConnectionResetError):
                for block in iter(lambda: sock.recv(65536), b''):
                    data.extend(block)
                    require(len(data) < 4 << 20, 'The console reply is too large.')
    except (FileNotFoundError, ConnectionRefusedError):
        raise NoConsole('The console is not available. The server must be running, started by this version: '
                        f'{command_name("restart")}') from None
    except TimeoutError:
        raise ValueError('The console did not answer in time. It may be busy. Try again.') from None
    require(data, 'The console closed the connection without a reply.')
    reply = json.loads(data)
    require(isinstance(reply, dict), 'Unreadable console reply.')
    return reply


def console_send(line, timeout=10):
    reply = console_request({'command': check_command(line)}, timeout)
    require(reply.get('ok') is True, printable(reply.get('error', 'The command was not accepted.')))
    return str(reply.get('output', ''))


def console_json(wanted, timeout=8):
    value = json_reply(console_send(wanted, timeout), wanted)
    require(value is not None, f'The game did not answer {wanted} in a readable form. Try again in a moment.')
    return value


def show_reply(text):
    # The game writes most lines twice on a terminal.
    for line in dict.fromkeys(printable(line) for line in text.splitlines()):
        if line and not private_line(line):
            print(line)


def show_players():
    players = console_json('playerlist')
    if not players:
        print('Nobody is connected.')
        return
    print(f'{"Steam64 ID":<19}{"Ping":>6}{"Minutes":>9}  Name')
    for player in players:
        seconds = player.get('ConnectedSeconds')
        minutes = int(seconds) // 60 if isinstance(seconds, (int, float)) and 0 <= seconds < 1e9 else '?'
        print(f'{printable(player.get("SteamID", "?"))[:18]:<19}{printable(player.get("Ping", "?"))[:5]:>6}'
              f'{minutes:>9}  {printable(player.get("DisplayName", "?"))[:40]}')


def steam_id(value):
    require(value and valid('owner', value), 'Give the Steam64 ID (17 digits). Use players to list it.')
    return value


UNCONFIRMED = 'Sent, not confirmed. Read any reply above, and use players to see who is still connected.'


def staff(identity, steam):
    """Whether users.cfg makes this ID an owner or moderator. Run as the server account."""
    path = GAME / 'server' / identity / 'cfg' / 'users.cfg'
    if not os.path.lexists(path):
        return False
    pattern = rf'\ufeff?\s*(ownerid|moderatorid)\s+"?{steam}"?(\s|$)'
    return any(re.match(pattern, line, re.I) for line in small_text(path).splitlines())


def stopped_ban(identity, action, steam, reason):
    """Edit bans.cfg of a stopped server, as the server account. A running one would overwrite it from memory."""
    path = GAME / 'server' / identity / 'cfg' / 'bans.cfg'
    require(not path.is_symlink(), 'Unexpected bans.cfg link.')
    previous = path.read_bytes() if path.exists() else b''
    pattern = rf'(?:\xef\xbb\xbf)?\s*banid\s+"?{steam}"?(?:\s|$)'.encode()
    lines = previous.splitlines(keepends=True)
    others = [line for line in lines if not re.match(pattern, line, re.I)]
    if action == 'ban':
        if len(others) != len(lines):
            print('That ID is already in the ban list file. Nothing changed.')
            return False
        if previous and not previous.endswith(b'\n'):
            previous += b'\n'
        text = previous + f'banid {steam} "banned" {reason}\n'.encode()
    else:
        require(len(others) != len(lines), 'That ID is not in the ban list file.')
        check_credentials(path.with_name('server.cfg'))
        backup(identity)
        text = b''.join(others)
    write_file(path, text, 0o600)
    return True


def moderate(action, args):
    """players, kick, ban, unban, say and console. Everything is checked before it is sent."""
    if action == 'players' and not args:
        return show_players()
    if action == 'console' and args:
        return show_reply(console_send(' '.join(args)))
    if action == 'say' and args:
        message = quoted_text(' '.join(args), 'Message')
        print('Everyone on the server will see:', message)
        require(ask('Send it? [y/N] ').lower() == 'y', 'Cancelled. Nothing was sent.')
        show_reply(console_send('say ' + message))
        print(UNCONFIRMED)
        return
    require(action in ('kick', 'ban', 'unban') and args and (action != 'unban' or len(args) == 1),
            'Usage: players | kick ID [REASON] | ban ID [REASON] | unban ID | say MESSAGE | console COMMAND')
    target = steam_id(args[0])
    reason = quoted_text(' '.join(args[1:]) or 'No reason given', 'Reason')
    meaning = dict(kick='disconnects the player, who can join again', ban='blocks the player from joining',
                   unban='lets the player join again')[action]
    identity = read_settings(SETTINGS)['identity']
    if action == 'ban':
        require(not as_account(lambda: staff(identity, target)), 'That ID is an owner or moderator. Stop the server '
                f'and remove the role first: {command()} remove {target}')
    print(f'{action.upper()} {target}: {meaning}.')
    confirm(f'{action.upper()} {target}')
    if action != 'kick' and unit_state(UNIT) == 'inactive':
        with stopped_server():
            if as_account(lambda: stopped_ban(identity, action, target, reason)):
                print(f'Saved: bans.cfg {"now holds" if action == "ban" else "no longer holds"} this ID. '
                      'The game reads the file at its next start.')
        return
    if action == 'kick':
        show_reply(console_send(f'kick {target} {reason}'))
    elif action == 'ban':
        show_reply(console_send(f'banid {target} "banned" {reason}'))
        show_reply(console_send(f'kick {target} {reason}'))
    else:
        show_reply(console_send(f'unban {target}'))
    if action != 'kick':
        # Without this the ban list is only kept in memory until the server stops.
        show_reply(console_send('server.writecfg'))
    print(UNCONFIRMED)


def console_stop():
    """Have the game save and then quit. False when there is no console to ask."""
    try:
        reply = console_request({'stop': True}, SAVE_WAIT + 20)
    except (NoConsole, KeyError):
        return False
    require(reply.get('ok') is True, f'{printable(reply.get("error", "No save confirmed."))} Server left running. '
            f'Check {command_name("logs")}.')
    return True


def wait_until_ended():
    for _ in range(180):
        if unit_state(UNIT) not in ('active', 'deactivating'):
            return
        time.sleep(1)
    print('The world is saved, but the game has not closed yet. Asking the service to stop it.', flush=True)


# Care while nobody is watching: notifications, player history, health checks and automatic updates.
#
# All four are off until the administrator turns them on. Their settings sit beside the server's settings,
# owned by root, so they move with a rename and leave with an uninstall.

EVENTS = {
    'crash': 'the server stopped unexpectedly.',
    'restart-limit': 'the server kept failing and is no longer restarted. Someone needs to look.',
    'hung': 'the server is running but has stopped answering.',
    'update-done': 'an automatic update finished and the server is running.',
    'update-failed': 'an automatic update did not succeed. Run auto-update on the server to see why.',
    'backup-failed': 'a backup could not be made.',
    'wipe-done': 'the scheduled wipe finished.',
    'wipe-failed': 'the scheduled wipe did not finish. Run status and check the logs on the server.',
    'wipe-skipped': 'a scheduled wipe was skipped because the next map could not be checked. The map was kept.',
    'manager-available': 'a new version of the management software is available. Run update-center on the server.',
    'manager-updated': 'the management software was updated.',
    'manager-update-failed': 'an update of the management software was not installed. Run update-center history.',
    'manager-update-waiting': 'an update of the management software is waiting. Run update-center history.',
    'test': 'this is a test message.',
}
SAMPLE_KEEP = 30 * 86400
SAMPLE_LIMIT = 9000  # 30 days at one sample every 5 minutes, with some room.
HUNG_AFTER = 3  # Missed samples in a row, 5 minutes apart.
HANG_RESTARTS = 3  # In 24 hours. Each cycle outlasts the ten minutes of the service's own limit.
UPDATE_WAIT = 360  # Startup checks of 5 seconds each: the first start of a new build can make a new world.


def read_record(name):
    """One of the small files above, or an empty record when missing or damaged."""
    value = known(lambda: json.loads(small_text(SETTINGS.parent / name)))
    return value if isinstance(value, dict) else {}


def write_record_file(name, value):
    write_file(SETTINGS.parent / name, json.dumps(value).encode(), 0o600)


# Notifications. The webhook address is a secret: it is typed at a hidden prompt, never taken from the
# command line, never printed, and kept in a file only root can read.


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, msg, headers, newurl):
        return None


def valid_webhook(url):
    if not (isinstance(url, str) and re.fullmatch(r'https://[!-~]{1,490}', url)):
        return False
    host = known(lambda: urllib.parse.urlsplit(url).netloc)
    return bool(host) and '@' not in host


def webhook():
    url = read_record('notify.json').get('url')
    return url if valid_webhook(url) else None


def notify(event):
    """Send one fixed message. Never raises: a failed message must not affect the server."""
    try:
        url = webhook()
        if not url:
            return False
        c = known(lambda: read_settings(SETTINGS))
        label = f'{NAME} ({c["hostname"]})' if c else NAME
        body = json.dumps(dict(content=f'Rust server {label}: {EVENTS[event]}', allowed_mentions=dict(parse=[])))
        request = urllib.request.Request(url, data=body.encode(), method='POST', headers={
            'Content-Type': 'application/json', 'User-Agent': 'rust-server-installer'})
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=10):
            pass
    except Exception as error:
        # The text of an error can hold the address, so only the number is shown.
        code = getattr(error, 'code', None)
        print('The notification could not be sent' + (f' (the service answered {code}).' if isinstance(code, int)
              else '. Check the internet connection and the webhook address.'), flush=True)
        return False
    return True


def notify_command(args):
    if args[:1] == ('send',):
        require(len(args) == 2 and args[1] in EVENTS, 'Unknown notification.')
        notify(args[1])
        return
    require(len(args) <= 1 and (not args or args[0] in ('set', 'test', 'off')), 'Usage: notify [set|test|off]')
    action = args[0] if args else ''
    if not action:
        screen('NOTIFICATIONS')
        print('A webhook is set.' if webhook() else 'Notifications are off.')
        print('A message is sent for: a crash, the restart limit, a server that stops answering (with history on), '
              'an automatic update done or failed, a failed daily, before-start or maintenance backup, and a '
              'finished, skipped or failed scheduled wipe.')
        action = ask('set, test, off or Enter to leave: ')
        if not action:
            return
    if action == 'set':
        print('Paste an https webhook address, for example from Discord: channel settings, Integrations, Webhooks.')
        print('It is a password for posting there. Nothing shows while you type or paste it.')
        try:
            url = getpass('Webhook address (Enter to cancel): ').strip()
        except EOFError:
            url = ''
        if not url:
            return
        require(valid_webhook(url), 'That is not a usable https address. Nothing was changed.')
        write_record_file('notify.json', dict(url=url))
        print(f'Saved. Try it with: {command()} notify test')
    elif action == 'test':
        require(webhook(), f'No webhook is set. Use {command()} notify set.')
        require(notify('test'), 'The test message was not delivered.')
        print('The test message was accepted.')
    elif action == 'off':
        (SETTINGS.parent / 'notify.json').unlink(missing_ok=True)
        print('Notifications are off. The webhook address was deleted.')
    else:
        raise ValueError('Usage: notify [set|test|off]')


def stopped_hook():
    """Run by the service each time the game ends. Never delays or fails the service."""
    backup_failed = False
    with contextlib.suppress(OSError):
        with folder() as home:
            os.unlink('backup-failed', dir_fd=home)
        backup_failed = True
    if not webhook():
        return
    crashed = os.environ.get('SERVICE_RESULT', 'success') != 'success' and os.environ.get('EXIT_STATUS') != '75'
    event = 'backup-failed' if backup_failed else 'crash' if crashed else None
    if event:
        # A unit of its own, so a slow web service never holds up a restart.
        run('systemd-run', '--no-block', '--collect', '--quiet', str(TOOL), *prefix(), 'notify', 'send', event,
            timeout=10)


def failure_alert():
    """Report a reached restart limit. systemd also runs this at each failure before an automatic restart."""
    shown = properties(UNIT, 'ActiveState', 'Result', 'NRestarts', 'ExecMainStatus')
    if shown.get('ActiveState') != 'failed':
        return  # A restart is coming.
    # A refused automatic restart keeps the result of the last run. Only a refused start says start-limit-hit.
    exhausted = (shown.get('NRestarts') not in (None, '', '0') and shown.get('Result') != 'timeout'
                 and shown.get('ExecMainStatus') != '75')
    if exhausted or shown.get('Result') == 'start-limit-hit':
        notify('restart-limit')


# Player and server speed history. Only counts are stored: no names, no Steam IDs.


def server_numbers():
    """(players, server FPS) as the running game reports them."""
    info = console_json('serverinfo', 5)
    players, rate = info.get('Players'), info.get('Framerate')
    require(all(type(v) in (int, float) and 0 <= v < 100000 for v in (players, rate)), 'Not reported.')
    return int(players), int(rate)


def samples():
    text = known(lambda: (SETTINGS.parent / 'activity.csv').read_text())
    found = []
    for line in (text or '').splitlines():
        match = re.fullmatch(r'([0-9]{1,12}),([0-9]{1,5}),([0-9]{1,5})', line)
        if match:
            found.append(tuple(map(int, match.groups())))
    return found


def add_sample(players, rate, now):
    kept = [row for row in samples() if now - SAMPLE_KEEP < row[0] <= now]
    kept = (kept + [(now, players, rate)])[-SAMPLE_LIMIT:]
    write_file(SETTINGS.parent / 'activity.csv', ''.join('%d,%d,%d\n' % row for row in kept).encode(), 0o600)


def health_restart_on():
    return os.path.isfile(SETTINGS.parent / 'health-restart')


def restart_hung(seen):
    try:
        with exclusive(NAME):
            if unit_state(UNIT) != 'active' or invocation() != seen or known(server_numbers):
                return
            print('The server has not answered for several checks. Ending it, so that the service starts it again.')
            # Treated as a crash: systemd restarts it, within its limit of three restarts in ten minutes.
            run('systemctl', 'kill', '--signal=SIGKILL', UNIT)
            return True
    except BlockingIOError:
        pass  # Maintenance is running. The next check decides.


def sample():
    """Record what the running game says, and notice one that has stopped saying anything."""
    if unit_state(UNIT) != 'active':
        return
    current = invocation()
    try:
        numbers = server_numbers()
    except NoConsole:
        return
    except (ValueError, OSError, KeyError):
        numbers = None
    health = read_record('health.json')
    if health.get('invocation') != current:
        health = dict(invocation=current, answered=False, misses=0, reported=False,
                      restarts=health.get('restarts', []))
    if numbers:
        add_sample(*numbers, int(time.time()))
        health.update(answered=True, misses=0, reported=False)
    elif health.get('answered') and not lock_held(LOCK):
        # Only a server that answered before can have stopped: one still loading is left alone.
        health['misses'] = int(health.get('misses', 0)) + 1
    hung = health.get('misses', 0) >= HUNG_AFTER
    tell = hung and not health.get('reported')
    health['reported'] = bool(health.get('reported')) or hung
    write_record_file('health.json', health)
    if tell:
        print('The server is running but has stopped answering.')
        notify('hung')
    if not (hung and health_restart_on()):
        return
    now = time.time()
    recent = [at for at in health.get('restarts') or [] if type(at) in (int, float) and 0 <= now - at < 86400]
    if len(recent) >= HANG_RESTARTS:
        if not health.get('capped'):
            print(f'The server was already restarted {HANG_RESTARTS} times in a day for not answering. '
                  'It is left alone.')
            notify('restart-limit')
            write_record_file('health.json', dict(health, capped=True))
    elif restart_hung(current):
        write_record_file('health.json', dict(health, restarts=[*recent, now]))


def day_rows(rows):
    days = {}
    for when, players, rate in rows:
        days.setdefault(datetime.fromtimestamp(when).date(), []).append((players, rate))
    return days


def show_history_report(rows, now):
    if not rows:
        print('No history yet. Nothing is recorded while the server is stopped or not answering.')
        return
    print('\nDay         Samples  Peak players  Average players  Average FPS  Lowest FPS')
    for day, values in sorted(day_rows(rows).items())[-7:]:
        players, rates = [v[0] for v in values], [v[1] for v in values]
        print(f'{day}  {len(values):>7}  {max(players):>12}  {sum(players) / len(players):>15.1f}'
              f'  {sum(rates) / len(rates):>11.0f}  {min(rates):>10}')
    hours = {}
    for when, players, _ in rows:
        if now - 86400 < when <= now:
            hours.setdefault(int(when // 3600), []).append(players)
    scale = max([1, *(sum(v) / len(v) for v in hours.values())])
    print('\nAverage players in each of the last 24 hours:')
    for hour in range(int(now // 3600) - 23, int(now // 3600) + 1):
        label = f'{datetime.fromtimestamp(hour * 3600):%H:%M}'
        if hour not in hours:
            print(f'  {label} | no data')
            continue
        average = sum(hours[hour]) / len(hours[hour])
        print(f'  {label} |{"#" * round(average / scale * 40):<40} {average:.1f}')


def set_recording(on):
    timer = HISTORY_UNIT + '.timer'
    if not on:
        (SETTINGS.parent / 'health-restart').unlink(missing_ok=True)
    run('systemctl', 'enable' if on else 'disable', '--now', timer)
    print('Recording every 5 minutes. Only player counts and server speed are kept, for 30 days.' if on
          else 'Recording is off. What was recorded is kept.')


def set_health_restart(on):
    path = SETTINGS.parent / 'health-restart'
    if not on:
        path.unlink(missing_ok=True)
        print('A server that stops answering is no longer restarted.')
        return
    print('A server that answered before and then misses three checks in a row (about 15 minutes) is ended and '
          f'started again, at most {HANG_RESTARTS} times in 24 hours. Progress since its last automatic save is lost.')
    require(ask('Turn this on? [y/N] ').lower() == 'y', 'Cancelled. Nothing was changed.')
    set_recording(True)
    write_file(path, b'', 0o600)


def history_command(args):
    if args == ('sample',):
        return sample()
    if args in (('on',), ('off',)):
        return set_recording(args == ('on',))
    if args in (('health', 'on'), ('health', 'off')):
        return set_health_restart(args[1] == 'on')
    require(not args, 'Usage: history [on|off|health on|health off]')
    screen('PLAYER AND FPS HISTORY')
    recording = bool(known(lambda: timer_on(HISTORY_UNIT + '.timer')[0]))
    print('Recording: ' + ('on, every 5 minutes, kept 30 days.' if recording else 'off.'))
    print('Restart when it stops answering: ' + ('on.' if recording and health_restart_on() else 'off.'))
    if unit_state(UNIT) != 'active':
        print('Now: the server is not running.')
    else:
        numbers = known(server_numbers)
        print(f'Now: {numbers[0]} players, {numbers[1]} server FPS.' if numbers
              else 'Now: the server did not answer.')
    show_history_report(samples(), time.time())
    action = ask('\non, off, health on, health off, or Enter to leave: ')
    if action:
        history_command(tuple(action.split()))


# Automatic updates.


def update_settings():
    """The saved schedule, or None when automatic updates were never set up."""
    saved = read_record('auto-update.json')
    try:
        require(re.fullmatch(r'([01][0-9]|2[0-3]):[0-5][0-9]', saved['time']) and type(saved['hours']) is int
                and 1 <= saved['hours'] <= 23 and saved['zone'] in available_timezones()
                and saved['players'] in ('wait', 'warn') and type(saved['warn']) is int and 1 <= saved['warn'] <= 30
                and type(saved['enabled']) is bool, 'Invalid schedule.')
    except (ValueError, KeyError, TypeError):
        return None
    return saved


def update_window(plan, now):
    """The date on which the window that holds `now` opened, or None outside it."""
    for day in (now.date(), now.date() - timedelta(days=1)):
        start = datetime.fromisoformat(f'{day}T{plan["time"]}').replace(tzinfo=now.tzinfo)
        if start <= now < start + timedelta(hours=plan['hours']):
            return day.isoformat()
    return None


def record_update(text, **changes):
    state = read_record('auto-update-state.json')
    state.update(changes, result=text, when=f'{datetime.now():%Y-%m-%d %H:%M}')
    write_record_file('auto-update-state.json', state)
    print(text, flush=True)


def finish_update(text, event, **changes):
    record_update(text, running=False, **changes)
    if event:
        notify(event)


def player_count():
    """Connected and joining players, or None when the game does not say."""
    try:
        info = console_json('serverinfo', 5)
        counts = [info['Players'], info.get('Queued', 0), info.get('Joining', 0)]
        require(all(type(v) is int and 0 <= v < 100000 for v in counts), 'Not reported.')
        return sum(counts)
    except (ValueError, OSError, KeyError):
        return None


def announce(message):
    try:
        console_send('say ' + quoted_text(message, 'Message'))
    except (ValueError, OSError, KeyError) as error:
        print('The announcement could not be sent:', error)


def newer_version(c):
    """(key, description) of what an update would install, (None, why) when it should not yet."""
    installed = installed_build()
    latest, published = as_account(lambda: published_build(c))
    if int(latest) <= int(installed):
        return None, 'No newer server build.'
    record = framework_record()
    name = record['name']
    if name == 'none':
        return latest, f'build {latest}'
    release = as_account(lambda: framework_release(name))
    title = FRAMEWORKS[name]['title']
    made = known(lambda: datetime.fromisoformat(release['published'].replace('Z', '+00:00')).timestamp())
    if release['sha256'] == record.get('sha256') or (made and made < published):
        return None, f'Waiting for a {title} release that follows server build {latest}.'
    return f'{latest}:{release["sha256"]}', f'build {latest} with {title} {release["version"]}'


def update_preflight(c):
    """Everything that would stop an update, checked while the server is still running."""
    require(pending(NAME) is None, 'An earlier management operation did not finish.')
    require(not os.path.lexists(HOME / RESTORE_JOURNAL), 'A restore did not finish.')
    require(shutil.disk_usage(HOME).free >= 20 * 1024**3,
            f'Less than 20 GiB is free. {command()} cleanup removes old version copies.')
    data = GAME / 'server'
    require(not data.is_symlink() and list(data.iterdir()) == [data / c['identity']], 'Expected one managed identity.')
    check_credentials(data / c['identity'] / 'cfg' / 'server.cfg')
    installed_framework()


def wipe_is_close(c, hours=3):
    """A wipe due soon, or just now: an update holding the server then would make it miss its only minute."""
    path = SETTINGS.parent / 'wipe.json'
    if not os.path.lexists(path):
        return False
    plan = json.loads(small_text(path))
    if not plan['enabled']:
        return False
    now = clock(plan, c)
    for day in (now.date(), now.date() + timedelta(days=1)):
        at = datetime.fromisoformat(f'{day}T{plan["time"]}').replace(tzinfo=now.tzinfo)
        if occurrence(plan, day) and timedelta(minutes=-5) <= at - now < timedelta(hours=hours):
            return True
    return False


def stage_folders():
    with folder() as home:
        return {name for name in os.listdir(home) if re.fullmatch(r'\.version-[a-z0-9_]{8}', name)}


def try_start(c):
    try:
        start_server(c, UPDATE_WAIT)
    except Exception as error:
        print('The server did not start:', error, flush=True)
        return False
    return True


def stop_unconfirmed_start():
    """End a start that could not be verified, so that the earlier version can be put back."""
    run('systemctl', 'stop', UNIT)
    if unit_state(UNIT) == 'failed':
        run('systemctl', 'reset-failed', UNIT)
    require(unit_state(UNIT) == 'inactive', 'The server did not stop.')


def recover_server(c):
    """Never leave the server down without trying to start it, and say which it is."""
    if unit_state(UNIT) == 'active':
        return 'The server is running.'
    return 'The server was started again.' if try_start(c) else 'The server is stopped. Run status.'


def verified(c):
    try:
        ready(c, UPDATE_WAIT)
    except Exception as error:
        print('The server is not ready:', error, flush=True)
        return False
    return True


def revert_update(c):
    """Change places with the previous installation. Unlike rollback it copies nothing, so it needs no space.

    The new version's files, world included, stay in previous, and the backup made before the update remains.
    """
    previous = HOME / 'previous'
    require(previous.is_dir() and not previous.is_symlink(), 'No previous installation.')
    expected = json.loads((previous / 'manifest.json').read_text())
    require(manifest(previous / 'game') == expected, 'Previous installation changed.')
    check_credentials(previous / 'game' / 'server' / c['identity'] / 'cfg' / 'server.cfg')
    leaving = known(lambda: manifest(GAME))
    exchange(GAME, previous / 'game')
    if leaving is not None:
        # So that rollback can still tell that previous is unchanged.
        with contextlib.suppress(OSError):
            write_file(previous / 'manifest.json', json.dumps(leaving).encode(), 0o600)


def go_back(c, key, description):
    """Put the earlier installation back after a new one did not start."""
    record_update('Putting the previous version back.', reverting=True)
    try:
        stop_unconfirmed_start()
        require(child_status(lambda: offline(c, 'revert', (), approved=True)) == 0,
                'The previous installation could not be put back.')
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        finish_update(f'The update to {description} failed and could not be undone: {error} {recover_server(c)}',
                      'update-failed', failed=key)
        return
    finish_update(f'The new version did not start, so the previous one was put back. {recover_server(c)} '
                  f'({description})', 'update-failed', failed=key)


def recover_update(c, reason):
    """Finish or undo an update that stopped part way. Call with the locks held."""
    state = read_record('auto-update-state.json')
    key, old = state.get('key'), state.get('game')
    remove_stages(state)
    now = known(lambda: os.lstat(GAME).st_ino)
    before = known(lambda: os.lstat(HOME / 'previous' / 'game').st_ino)
    if type(old) is int and now == old:
        # Not switched yet, or already put back.
        finish_update(f'{reason} The earlier installation is in place. {recover_server(c)}', 'update-failed',
                      failed=key if state.get('reverting') else state.get('failed'))
    elif type(old) is int and before == old:
        # The new version is in place and was never seen to start.
        if verified(c) if unit_state(UNIT) == 'active' else try_start(c):
            finish_update(f'{reason} The new version is running and was checked.', 'update-done', failed=None)
        elif player_count():
            finish_update(f'{reason} Startup could not be verified. Players are connected, so it was left running.',
                          'update-failed', failed=key)
        else:
            go_back(c, key, 'the new build')
    else:
        finish_update(f'{reason} The installation was changed since, so it was left as it is. {recover_server(c)}',
                      'update-failed')


def changes_server(action, args):
    """Whether an administrator asking for this has taken the server in hand."""
    read_only = {'plugins': ((),), 'config': (('show',), ('history',), ('saved',)), 'map': (('list',), ('rotation',), ('cache',))}
    return action in ('start', 'stop', 'restart', 'update', 'rollback', 'framework', 'restore', 'wipe', 'backup',
                      'admin', 'remove', 'edit', 'cleanup', 'import', 'plugins', 'map', 'config', 'presets',
                      *MANAGE) and args not in read_only.get(action, ())


def remove_stages(state):
    """Delete the staging folders an interrupted update left behind."""
    stages = state.get('stages')
    if isinstance(stages, list):
        for name in stage_folders() - set(stages):
            as_account(lambda: shutil.rmtree(HOME / name))


def settle_update(event=None):
    """Leave an interrupted update to the administrator: no timer may start the server or undo anything later.

    Call with the locks held, so that an update that is still running is never touched.
    """
    state = read_record('auto-update-state.json')
    if not state.get('running'):
        return
    old = state.get('game')
    unchecked = type(old) is int and known(lambda: os.lstat(HOME / 'previous' / 'game').st_ino) == old
    finish_update('An interrupted automatic update is now left to you.' + (
        f' Its new version was installed but not checked. {command()} rollback returns to the previous one.'
        if unchecked else ''), event)
    remove_stages(state)


def take_over():
    """Settle an interrupted update. False while this server is in use, as it is by a running update."""
    if not read_record('auto-update-state.json').get('running'):
        return True
    # This server's lock only: work on another server must not leave the update to the timer.
    with open(LOCK, 'a') as held:
        try:
            fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return False
        settle_update()
    return True


def apply_update(c, window, key, description):
    """With the locks held: save and stop, back up, update, start, verify, and go back if that fails."""
    before = stage_folders()
    # Enough to finish or undo this after a power cut.
    record_update(f'Updating to {description}.', running=True, reverting=False, window=window, key=key,
                  game=os.lstat(GAME).st_ino, stages=sorted(before))
    try:
        stop_server()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        finish_update(f'Not updated: {error} {recover_server(c)}', 'update-failed')
        return
    if unit_state(UNIT) != 'inactive':
        finish_update(f'Not updated: the server did not close normally. {recover_server(c)}', 'update-failed')
        return
    # The update takes its own verified backup before it changes anything.
    status = child_status(lambda: offline(c, 'update', (), approved=True))
    if status:
        for name in stage_folders() - before:
            as_account(lambda: shutil.rmtree(HOME / name))
        if status == BACKUP_STATUS:
            notify('backup-failed')
        finish_update(f'The update to {description} failed. {recover_server(c)}', 'update-failed')
        return
    if try_start(c):
        finish_update(f'Updated to {description}.', 'update-done', failed=None)
    elif player_count():
        finish_update('Updated, but startup could not be verified. Players are connected, so it was left running.',
                      'update-failed', failed=key)
    else:
        go_back(c, key, description)


def auto_update_run():
    """One check by the timer. Does nothing unless everything about this moment allows it."""
    if read_record('auto-update-state.json').get('running'):
        if os.path.lexists(HOME / RESTORE_JOURNAL):
            print(f'A restore did not finish. Run {command()} restore undo. Nothing is done until then.')
            return
        try:
            with exclusive(NAME):
                recover_update(read_settings(SETTINGS), 'An automatic update was interrupted.')
        except BlockingIOError:
            print('Another operation is running.')
        return
    plan = update_settings()
    if not plan or not plan['enabled']:
        print('Automatic updates are off.')
        return
    state = read_record('auto-update-state.json')
    window = update_window(plan, datetime.now(ZoneInfo(plan['zone'])))
    if not window or state.get('window') == window:
        return
    if unit_state(UNIT) != 'active':
        record_update('Skipped: the server was not running.')
        return
    c = read_settings(SETTINGS)
    if known(lambda: wipe_is_close(c)):
        record_update('Postponed: a scheduled wipe is less than three hours away.')
        return
    try:
        key, description = newer_version(c)
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as error:
        record_update(f'The check for updates failed: {error}')
        return
    if not key:
        record_update(description)
        return
    if state.get('failed') == key:
        record_update(f'Not retried: the update to {description} failed before.', window=window)
        return
    try:
        update_preflight(c)
    except (ValueError, OSError) as error:
        finish_update(f'Not updated: {error}', 'update-failed', window=window)
        return
    players = player_count()
    if players is None:
        record_update('Waiting: the server did not say whether anyone is connected.')
        return
    if players and plan['players'] == 'wait':
        if state.get('announced') != window:
            announce('A server update is ready. It is installed when everyone has left.')
        record_update(f'Waiting for {players} connected players to leave.', announced=window)
        return
    try:
        # Held from here on, countdown included, so no wipe, backup or manual maintenance runs at the same time,
        # and players are not warned of a restart that cannot happen.
        with exclusive(NAME):
            if players and not count_down(plan):
                record_update('Not updated: the server or the schedule changed during the countdown.')
                return
            if not SETTINGS.is_file():
                return  # Renamed or uninstalled meanwhile.
            if update_settings() != plan or unit_state(UNIT) != 'active':
                record_update('Not updated: the server or the schedule changed while waiting.')
                return
            if plan['players'] == 'wait' and player_count() != 0:
                record_update('Waiting: someone connected.')
                return
            c = read_settings(SETTINGS)
            try:
                apply_update(c, window, key, description)
            except Exception as error:
                # Whatever went wrong, do not leave a stopped server without trying and saying so.
                reason = f'The automatic update stopped with an error: {error}.'
                if read_record('auto-update-state.json').get('running'):
                    recover_update(c, reason)
                else:
                    finish_update(f'{reason} {recover_server(c)}', 'update-failed', window=window)
    except BlockingIOError:
        record_update('Postponed: another management operation is running.')


COUNTDOWN_CANCEL = 'countdown-cancel'


def count_down(plan):
    """Warn the players. False when updates are switched off or the server is stopped meanwhile."""
    cancel = SETTINGS.parent / COUNTDOWN_CANCEL
    cancel.unlink(missing_ok=True)
    record_update('Warning the players of an update.', counting=True)
    try:
        for left in range(plan['warn'], 0, -1):
            if left in (plan['warn'], 5, 1):
                announce(f'The server restarts for an update in {left} minute{"" if left == 1 else "s"}.')
            for _ in range(12):
                time.sleep(5)
                if os.path.lexists(cancel):
                    return False
            if update_settings() != plan or unit_state(UNIT) != 'active':
                return False
        return True
    finally:
        write_record_file('auto-update-state.json', dict(read_record('auto-update-state.json'), counting=False))
        cancel.unlink(missing_ok=True)


def cancel_countdown():
    """Ask a countdown to end, and wait for it to let go of the server."""
    if not (read_record('auto-update-state.json').get('counting') and lock_held(LOCK)):
        return
    print('Cancelling the update countdown.', flush=True)
    write_file(SETTINGS.parent / COUNTDOWN_CANCEL, b'', 0o600)
    for _ in range(30):
        if not lock_held(LOCK):
            return
        time.sleep(1)


def show_update_settings():
    plan = update_settings()
    if plan and plan['enabled']:
        print(f'Automatic updates: on, from {plan["time"]} for {plan["hours"]} hours ({plan["zone"]}). '
              + ('With players connected, it waits.' if plan['players'] == 'wait'
                 else f'With players connected, they are warned {plan["warn"]} minutes ahead.'))
    else:
        print('Automatic updates: off.')
    state = read_record('auto-update-state.json')
    if state.get('result'):
        print(f'Last: {printable(state.get("when", ""))} {printable(state["result"])}')


def number_answer(prompt, default, low, high):
    value = ask(f'{prompt} [{default}] ') or str(default)
    require(re.fullmatch('[0-9]{1,2}', value) and low <= int(value) <= high,
            f'Type a number from {low} to {high}. Nothing was changed.')
    return int(value)


def enable_updates():
    c = read_settings(SETTINGS)
    old = update_settings() or dict(time='05:00', hours=2, zone='UTC', warn=10, players='wait')
    print('Inside the time window the server is checked every 10 minutes. It is updated only while running, when a '
          'newer build (and a newer framework release, if a framework is installed) exists.')
    print('It saves and quits, makes a checked backup, updates, starts and verifies. A failed start goes back to '
          'the earlier version. A monthly Rust update can start a new world.')
    print(f'Each update keeps the earlier installation. Remove old ones with {command()} cleanup when disk runs low.')
    start = ask(f'Start of the window, HH:MM in 24 hour time [{old["time"]}] ') or old['time']
    require(re.fullmatch(r'([01][0-9]|2[0-3]):[0-5][0-9]', start), 'Type a time such as 05:00. Nothing was changed.')
    hours = number_answer('Length of the window in hours', old['hours'], 1, 23)
    zone = ask(f'Time zone, such as Europe/London [{old["zone"]}] ') or old['zone']
    require(zone in available_timezones(), 'Unknown time zone. Nothing was changed.')
    print('With players connected: wait (announce, and update only once they have left) or warn (announce a '
          'countdown, then update anyway).')
    players = ask(f'wait or warn [{old["players"]}] ') or old['players']
    require(players in ('wait', 'warn'), 'Type wait or warn. Nothing was changed.')
    warn = number_answer('Minutes of warning', old['warn'], 1, 30) if players == 'warn' else old['warn']
    with exclusive(NAME):
        confirm(f'AUTOMATIC UPDATES {c["identity"]}')
        settle_update()
        run('systemctl', 'enable', '--now', UPDATE_UNIT + '.timer')
        write_record_file('auto-update.json', dict(enabled=True, time=start, hours=hours, zone=zone,
                                                   players=players, warn=warn))
        write_record_file('auto-update-state.json', {})
    show_update_settings()


def disable_updates():
    run('systemctl', 'disable', '--now', UPDATE_UNIT + '.timer')
    if not take_over():
        print('This server is busy. An update that is running finishes; no further ones start. '
              'Run auto-update off again afterwards.')
    plan = update_settings()
    if plan:
        write_record_file('auto-update.json', dict(plan, enabled=False))
    print('Automatic updates are off.')


def auto_update_command(args):
    require(len(args) <= 1 and (not args or args[0] in ('on', 'off', 'status', 'run')),
            'Usage: auto-update [on|off|status]')
    action = args[0] if args else ''
    if not action:
        screen('AUTOMATIC UPDATES')
        show_update_settings()
        action = ask('on (set up or change), off, or Enter to leave: ')
        if not action:
            return
    if action == 'on':
        enable_updates()
    elif action == 'off':
        disable_updates()
    elif action == 'status':
        show_update_settings()
    elif action == 'run':
        auto_update_run()


# Update Center. It updates this management software and nothing else: not the game, not SteamCMD, not plugins,
# not worlds. docs/UPDATER.md is the contract. Downloads are trusted only through a signed index, and one manager
# serves every server on the computer.

UC_PRODUCT = 'wildcat-rust-server-installer'
UC_SOURCE = 'https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json'
UC_CHANNELS = ('stable', 'recommended', 'beta', 'alpha')
UC_UNIT = 'rust-manager-update'
UC_RESTART_UNIT = 'rust-manager-restart'
UC_RECOVER_UNIT = 'rust-manager-recover.service'
UC_RESTART_WINDOW = 3600  # How long after its approved minute a scheduled restart may still begin.
UC_START_AGAIN_WINDOW = 3600  # How long servers stopped for an update are still owed a start.
UC_INDEX_LIMIT = 1 << 20
UC_SEQUENCE_LIMIT = (1 << 63) - 1  # Windows stores the highest signed sequence as Int64.
UC_SIGNATURE_LIMIT = 4096
UC_ENTRY_LIMIT = 5000
UC_EXPANDED_LIMIT = 512 << 20
UC_VERSION = r'[0-9A-Za-z][0-9A-Za-z.+-]{0,63}'
UC_UNIT_FILE = r'rust-[a-z][a-z-]*@?\.(service|timer)'
UC_DOCUMENTS = (HANDBOOK, 'LICENSE', 'THIRD_PARTY.md')
# DER prefix of a SHA-256 DigestInfo, from RFC 8017 section 9.2.
UC_SHA256_INFO = bytes.fromhex('3031300d060960864801650304020105000420')
UC_USAGE = ('Usage: update-center [check|status|notes [VERSION]|install [VERSION]|from FILE.zip|channel [NAME]|'
            'schedule [HH:MM|off]|schedule-restart [VERSION HH:MM|off]|auto [on|off]|notifications [on|off]|'
            'rollback|history|diagnose]')


def uc_folder():
    return CONFIG / 'update'


def uc_staging():
    return STATE / 'update-staging'


def uc_checkpoint(name):
    """Called between the steps of a transaction. Does nothing; the tests end the process here."""


def uc_https(url):
    if not (isinstance(url, str) and re.fullmatch(r'https://[!-~]{1,2000}', url)):
        return False
    host = known(lambda: urllib.parse.urlsplit(url).netloc)
    return bool(host) and '@' not in host


UC_MIRRORS_LIMIT = 4
# All the addresses of one archive together may take this long when there are fallback addresses. A single address
# keeps its earlier behaviour, bounded only by the per-read timeout of open_url.
UC_DOWNLOAD_SECONDS = 30 * 60
uc_clock = time.monotonic


def uc_mirrors_ok(asset):
    """An asset's optional fallback addresses: at most four https addresses, none repeated and none the main one."""
    # A field named Mirrors or MIRRORS is refused, because Windows PowerShell reads property names without regard to
    # capitals and the managers must not disagree about it.
    if any(key.lower() == 'mirrors' and key != 'mirrors' for key in asset):
        return False
    if 'mirrors' not in asset:
        return True
    found = asset['mirrors']
    return (isinstance(found, list) and len(found) <= UC_MIRRORS_LIMIT
            and all(uc_https(url) and len(url) <= 2000 and '#' not in url for url in found)
            and len({asset['url'], *found}) == len(found) + 1)


def uc_trust_data(data):
    """The keys and index addresses in the bytes of an update-trust.json."""
    trust = json.loads(data)
    require(isinstance(trust, dict) and type(trust.get('format')) is int and trust['format'] == 1
            and isinstance(trust.get('keys'), list) and isinstance(trust.get('sources'), list)
            and all(uc_https(url) for url in trust['sources']), 'The update trust file is invalid.')
    keys = []
    for key in trust['keys']:
        require(isinstance(key, dict) and isinstance(key.get('id'), str) and isinstance(key.get('n'), str)
                and re.fullmatch(r'[0-9a-fA-F]+', key['n']) and type(key.get('e')) is int and key['e'] == 65537,
                'The update trust file holds an invalid key.')
        n = int(key['n'], 16)
        require(3072 <= n.bit_length() <= 16384 and n & 1, 'The update trust file holds a key that is too short or invalid.')
        keys.append(dict(id=key['id'], n=n, e=key['e']))
    return keys, trust['sources']


def uc_trust():
    path = CONFIG / 'update-trust.json'
    require(os.path.lexists(path), f'{path} is missing, so no update can be trusted. Nothing was downloaded or changed. '
            'Upgrade once from a package you extracted yourself: sudo bash ubuntu-install.sh --upgrade')
    keys, sources = uc_trust_data(small_text(path))
    require(keys, 'This build carries no update signing key, so the Update Center cannot tell a genuine release from '
            'any other file and installs nothing, online or offline. Upgrade from a package you downloaded and '
            'extracted yourself instead: sudo bash ubuntu-install.sh --upgrade')
    return keys, sources


def uc_signed_by(data, signature, key):
    """RSASSA-PKCS1-v1_5 with SHA-256. The whole expected block is built and compared; nothing is parsed."""
    n, e = key['n'], key['e']
    size = (n.bit_length() + 7) // 8
    if len(signature) != size:
        return False
    number = int.from_bytes(signature, 'big')
    if number >= n:
        return False
    digest = UC_SHA256_INFO + hashlib.sha256(data).digest()
    expected = b'\x00\x01' + b'\xff' * (size - len(digest) - 3) + b'\x00' + digest
    return hmac.compare_digest(pow(number, e, n).to_bytes(size, 'big'), expected)


def uc_time(value):
    require(isinstance(value, str) and re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ', value),
            'The update index holds an invalid date.')
    return datetime.fromisoformat(value[:-1] + '+00:00').timestamp()


def uc_parse_index(data):
    def wrong(what):
        return f'The update index is not usable ({what}). Nothing was changed.'

    index = json.loads(data.decode('utf-8'))
    require(isinstance(index, dict), wrong('not an object'))
    require(type(index.get('format')) is int and index['format'] == 1, wrong('unknown format'))
    require(index.get('product') == UC_PRODUCT, wrong('it is for another product'))
    require(type(index.get('sequence')) is int and 1 <= index['sequence'] <= UC_SEQUENCE_LIMIT, wrong('sequence'))
    uc_time(index.get('published'))
    uc_time(index.get('expires'))
    require('next_source' in index and (index['next_source'] is None or uc_https(index['next_source'])),
            wrong('next_source'))
    channels = index.get('channels')
    require(isinstance(channels, dict) and all(name in channels and (channels[name] is None
            or isinstance(channels[name], str)) for name in UC_CHANNELS), wrong('channels'))
    require(isinstance(index.get('releases'), list), wrong('releases'))
    versions = set()
    for release in index['releases']:
        require(isinstance(release, dict), wrong('release'))
        version = release.get('version')
        require(isinstance(version, str) and re.fullmatch(UC_VERSION, version) and version not in versions, wrong('version'))
        versions.add(version)
        for field in ('revision', 'config_schema'):
            require(type(release.get(field)) is int and release[field] >= 1, wrong(field))
        require(isinstance(release.get('notes'), str) and len(release['notes']) <= 4000, wrong('notes'))
        require(uc_https(release.get('notes_url')), wrong('notes_url'))
        assets = release.get('assets')
        require(isinstance(assets, dict) and assets, wrong('assets'))
        for asset in assets.values():
            require(isinstance(asset, dict) and uc_https(asset.get('url')), wrong('asset url'))
            require(uc_mirrors_ok(asset), wrong('asset mirrors'))
            require(type(asset.get('size')) is int and 0 < asset['size'] <= UC_EXPANDED_LIMIT, wrong('asset size'))
            require(isinstance(asset.get('sha256'), str) and re.fullmatch(r'[0-9a-f]{64}', asset['sha256']), wrong('asset sha256'))
            require(type(asset.get('restart_required')) is bool and isinstance(asset.get('restart_reason'), str)
                    and len(asset['restart_reason']) <= 4000, wrong('asset restart fields'))
    require(all(channels[name] is None or channels[name] in versions for name in UC_CHANNELS),
            wrong('a channel names a version that is not listed'))
    return index


def uc_verify_index(data, signature_text):
    """The parsed index, only after a trusted key has signed these exact bytes."""
    keys, _ = uc_trust()
    require(len(data) <= UC_INDEX_LIMIT, 'The update index is larger than allowed. Nothing was changed.')
    require(len(signature_text) <= UC_SIGNATURE_LIMIT, 'The update signature is larger than allowed. Nothing was changed.')
    try:
        signature = base64.b64decode(signature_text.strip(), validate=True)
    except ValueError:
        raise ValueError('The update signature is not valid base64. Nothing was changed.') from None
    require(any(uc_signed_by(data, signature, key) for key in keys),
            'The update index is not signed by a trusted key. It may have been altered. Nothing was changed.')
    return uc_parse_index(data)


def uc_settings():
    saved = known(lambda: json.loads(small_text(uc_folder() / 'settings.json')))
    saved = saved if isinstance(saved, dict) else {}
    channel = saved.get('channel')
    return dict(channel=channel if channel in UC_CHANNELS else 'recommended',
                source=saved['source'] if uc_https(saved.get('source')) else None,
                auto=saved.get('auto') is True, notifications=saved.get('notifications') is True,
                schedule=saved['schedule'] if isinstance(saved.get('schedule'), str) else None,
                failed=saved.get('failed') if isinstance(saved.get('failed'), str) else None,
                told=saved.get('told') if isinstance(saved.get('told'), str) else None,
                held=[key for key in saved['held'] if isinstance(key, str)] if isinstance(saved.get('held'), list) else [])


def uc_save(**changes):
    public_directory(uc_folder(), 0o700)
    write_file(uc_folder() / 'settings.json', json.dumps(dict(uc_settings(), **changes)).encode(), 0o600)


def uc_record(event, text):
    public_directory(uc_folder(), 0o700)
    path = uc_folder() / 'history.jsonl'
    lines = (known(lambda: path.read_text()) or '').splitlines()[-499:]
    lines.append(json.dumps(dict(time=time.strftime('%Y-%m-%d %H:%M:%S'), event=event, text=text)))
    write_file(path, ('\n'.join(lines) + '\n').encode(), 0o600)


def uc_sequence():
    path = uc_folder() / 'sequence'
    if not os.path.lexists(path):
        return 0
    # A damaged record must not quietly allow an old index to be replayed.
    value = small_text(path).strip()
    require(re.fullmatch(r'[0-9]{1,19}', value) and int(value) <= UC_SEQUENCE_LIMIT,
            f'{path} is damaged, so replayed indexes cannot be recognised.')
    return int(value)


def uc_accept(index, local=False):
    """Refuse a replayed or expired index, then remember what a good one says."""
    seen = uc_sequence()
    require(index['sequence'] >= seen, f'This update index (number {index["sequence"]}) is older than one already '
            f'accepted here (number {seen}). It is refused. Nothing was changed.')
    expired = uc_time(index['expires']) < time.time()
    if expired:
        require(local, f'This update index expired on {index["expires"]}. It is refused until the publisher signs a '
                'new one. Nothing was changed.')
        say('WARN', f'This update index expired on {index["expires"]}. Newer releases or fixes may exist.', 'warn')
    public_directory(uc_folder(), 0o700)
    if index['sequence'] > seen:
        write_file(uc_folder() / 'sequence', f'{index["sequence"]}\n'.encode(), 0o600)
    moved = index['next_source']
    if moved and not expired and moved != uc_settings()['source']:
        uc_save(source=moved)
        uc_record('source', f'Later update checks use {moved}, as signed index {index["sequence"]} says.')
    return index


def uc_open(url, headers):
    return open_url(url, headers)


def uc_read(url, limit):
    data = bytearray()
    try:
        with uc_open(url, {}) as response:
            while block := response.read(1 << 16):
                data += block
                require(len(data) <= limit, 'The download is larger than allowed. Nothing was changed.')
    except http.client.HTTPException as error:
        raise ValueError(f'The download broke off ({type(error).__name__}). Nothing was changed. Try again.') from None
    return bytes(data)


def uc_index():
    """The signed index from the first address that serves a good one.

    An address that is down, serves garbage or serves an old index must not keep later ones from being tried.
    Signature, sequence and expiry are checked for each address separately.
    """
    _, trusted = uc_trust()
    saved = uc_settings()['source']
    # The public address is used only when the trust file names it or names none. A private one stays private.
    sources = list(dict.fromkeys([*([saved] if saved else []), *(trusted or [UC_SOURCE])]))
    problems = []
    for source in sources:
        try:
            data = uc_read(source, UC_INDEX_LIMIT)
            signature = uc_read(source + '.sig', UC_SIGNATURE_LIMIT)
            return uc_accept(uc_verify_index(data, signature))
        except (OSError, ValueError, KeyError, TypeError, OverflowError, RecursionError,
                http.client.HTTPException) as error:
            problems.append(f'{source}: {error}')
    raise ValueError('No usable update index could be downloaded. Nothing was changed. Check the internet connection, '
                     'or use update-center from FILE.zip.\n  ' + '\n  '.join(problems))


def uc_identity(source):
    """Version, revision and schema constants of a manager file, read without running it."""
    found = dict(version=None, revision=0, schema=1, migrations=set())
    for node in ast.parse(source).body:
        if not (isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name)):
            continue
        name, value = node.targets[0].id, node.value
        constant = value.value if isinstance(value, ast.Constant) else None
        if name == 'PRODUCT' and isinstance(constant, str) and ' | ' in constant:
            found['version'] = constant.rsplit(' | ', 1)[1]
        elif name == 'MANAGER_REVISION' and type(constant) is int:
            found['revision'] = constant
        elif name == 'CONFIG_SCHEMA' and type(constant) is int:
            found['schema'] = constant
        elif name == 'MIGRATIONS' and isinstance(value, ast.Dict):
            found['migrations'] = {key.value for key in value.keys if isinstance(key, ast.Constant)}
    return found


def uc_installed():
    """Read from the installed file: a menu left open across an update still has the old code in memory."""
    require(TOOL.is_file() and not TOOL.is_symlink(), f'{TOOL} is not an installed manager.')
    found = uc_identity(TOOL.read_bytes())
    schema = known(lambda: int(small_text(uc_folder() / 'schema')))
    found['settings_schema'] = schema if schema else 1
    return found


def uc_servers():
    return [name for name in registered()
            if unit_state(layout(name)['UNIT']) not in ('inactive', 'failed')]


UC_SEMVER = re.compile(r'(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})(?:-([0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*))?')


def uc_version_order(left, right):
    """1, 0 or -1 in Semantic Versioning order: a prerelease comes before its release. Anything else is refused."""
    parts = []
    for text in (left, right):
        found = UC_SEMVER.fullmatch(text) if isinstance(text, str) else None
        require(found, f'Not a version this manager can order: {printable(str(text))}. Nothing was changed.')
        parts.append(found)
    a, b = parts
    for x, y in zip(a.groups()[:3], b.groups()[:3]):
        if int(x) != int(y):
            return 1 if int(x) > int(y) else -1
    if a.group(4) is None or b.group(4) is None:
        return (a.group(4) is None) - (b.group(4) is None)
    x, y = a.group(4).split('.'), b.group(4).split('.')
    for p, q in zip(x, y):
        if p.isdigit() and q.isdigit():
            if int(p) != int(q):
                return 1 if int(p) > int(q) else -1
        elif p.isdigit() or q.isdigit():
            return -1 if p.isdigit() else 1
        elif p != q:
            return 1 if p > q else -1
    return (len(x) > len(y)) - (len(x) < len(y))


def uc_relation(installed, release):
    """The one rule for offering an update, the same as on Windows. A release is offered only when its version is
    newer than the installed one and its revision is higher: 'newer'. The same version and revision is 'current'.
    A lower version or a lower revision is 'older' (a downgrade). Any other mix is 'inconsistent' and never offered."""
    order = uc_version_order(release['version'], installed['version'])
    revision = (release['revision'] > installed['revision']) - (release['revision'] < installed['revision'])
    if order > 0 and revision > 0:
        return 'newer'
    if order == 0 and revision == 0:
        return 'current'
    if order < 0 or revision < 0:
        return 'older'
    return 'inconsistent'


def uc_refusal(installed, release, state):
    now = f'{installed["version"]} (revision {installed["revision"]})'
    then = f'{release["version"]} (revision {release["revision"]})'
    if state == 'older':
        if uc_version_order(release['version'], installed['version']) >= 0:
            return (f'Version {then} is not newer than the installed {now}: its manager revision {release["revision"]} '
                    f'is not above the installed {installed["revision"]}. Downgrades are refused. The previous '
                    'version is available only through update-center rollback.')
        return (f'Version {then} is older than the installed {now}. Downgrades are refused. The previous '
                'version is available only through update-center rollback.')
    return (f'Version {then} is not newer than the installed {now} in both version and revision, so it is not offered. '
            'Nothing was changed.')


def uc_choose(index, version=None):
    """The release asked for, or None with the reason printed."""
    channel = uc_settings()['channel']
    wanted = version or index['channels'][channel]
    if wanted is None:
        print(f'The {channel} channel has no release at the moment. Nothing to do.')
        return None
    release = next((item for item in index['releases'] if item['version'] == wanted), None)
    require(release, f'Version {printable(str(wanted))} is not listed in the signed update index.')
    require('ubuntu' in release['assets'], f'Version {wanted} has no Ubuntu package.')
    installed = uc_installed()
    state = uc_relation(installed, release)
    if state != 'newer':
        if version and state in ('older', 'inconsistent'):
            raise ValueError(uc_refusal(installed, release, state))
        print(f'Installed: {installed["version"]}. ' + (f'{wanted} from the {channel} channel' if not version else wanted)
              + ' is not newer. Nothing to do.')
        return None
    return release


def uc_hash(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as stream:
        while block := stream.read(1 << 20):
            digest.update(block)
    return digest.hexdigest()


def uc_space(folder, needed):
    free = shutil.disk_usage(folder).free
    require(free >= needed, f'Not enough free disk space in {folder}: {needed >> 20} MiB are needed and {free >> 20} MiB '
            'are free. Nothing was changed.')


# Which address supplied the archive of each asset (by SHA-256) during this run, for the update history.
UC_SUPPLIED = {}


def uc_addresses(asset):
    """The main address first, then each fallback address in the order the signed index lists them."""
    return [asset['url'], *asset.get('mirrors', [])]


def uc_download(asset):
    """The verified archive, from the main address or else from the first fallback address that delivers it. Only the
    signed size and SHA-256 decide whether bytes are accepted, so no address needs to be trusted."""
    folder = uc_staging()
    public_directory(STATE, 0o700)
    public_directory(folder, 0o700)
    target = folder / f'{asset["sha256"]}.zip'
    partial = folder / f'{asset["sha256"]}.zip.partial'
    for stale in folder.iterdir():
        if stale not in (target, partial):
            remove_path(stale)
    UC_SUPPLIED.pop(asset['sha256'], None)
    if target.is_file() and not target.is_symlink():
        if target.stat().st_size == asset['size'] and uc_hash(target) == asset['sha256']:
            return target
        target.unlink()
    addresses = uc_addresses(asset)
    failures = []
    deadline = uc_clock() + UC_DOWNLOAD_SECONDS if len(addresses) > 1 else None
    for number, address in enumerate(addresses):
        if deadline is not None and uc_clock() > deadline:
            failures.append(f'{address}: not tried, the {UC_DOWNLOAD_SECONDS // 60} minutes allowed for this archive had run out.')
            continue
        if number:
            # Whatever the earlier address left is never reused for another: the next one starts from zero.
            remove_path(partial)
            print(f'Trying the next address: {address}', flush=True)
        try:
            uc_fetch(asset, address, folder, partial, resumable=len(addresses) == 1, deadline=deadline)
        except ValueError as error:
            if len(addresses) == 1:
                raise
            reason = printable(error)[:200]
            failures.append(f'{address}: {reason}')
            uc_record('mirror', f'The download from {address} failed: {reason}')
            continue
        os.replace(partial, target)
        UC_SUPPLIED[asset['sha256']] = address
        return target
    remove_path(partial)
    raise ValueError('The archive could not be downloaded from any of its signed addresses. Nothing was changed.\n'
                     + '\n'.join(failures))


def uc_fetch(asset, address, folder, partial, resumable=True, deadline=None):
    """One attempt at one address. Leaves a complete partial file whose size and SHA-256 match, or raises."""
    size = asset['size']
    have = partial.stat().st_size if partial.is_file() and not partial.is_symlink() else 0
    if os.path.lexists(partial) and not 0 < have < size:
        remove_path(partial)
        have = 0
    uc_space(folder, size - have + (64 << 20))
    print(f'Downloading {size_text(size)}. Servers keep running.' + (f' Resuming at {size_text(have)}.' if have else ''),
          flush=True)
    interrupted = 'The download was interrupted.' + (' What arrived is kept; run the same command again to resume.'
                                                    if resumable else '')

    def request(headers):
        try:
            return uc_open(address, headers)
        except urllib.error.HTTPError as error:
            # HTTPError owns the failed response even when no body is consumed.
            error.close()
            raise

    try:
        try:
            response = request({'Range': f'bytes={have}-'} if have else {})
        except OSError as error:
            if not (have and getattr(error, 'code', None) == 416):
                raise
            partial.unlink()
            have = 0
            response = request({})
        with response:
            status = getattr(response, 'status', 200)
            if have and status == 206:
                require(str(response.headers.get('Content-Range', '')).startswith(f'bytes {have}-'),
                        'The server answered the resumed download with the wrong range. Nothing was changed.')
            else:
                require(status == 200, f'The download server answered {status}. Nothing was changed.')
                have = 0
            flags = os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW | (os.O_APPEND if have else os.O_TRUNC)
            with os.fdopen(os.open(partial, flags, 0o600), 'ab' if have else 'wb') as out:
                total = have
                while block := response.read(1 << 16):
                    total += len(block)
                    if deadline is not None and uc_clock() > deadline:
                        raise ValueError(f'The {UC_DOWNLOAD_SECONDS // 60} minutes allowed for this archive ran out.')
                    if total > size:
                        out.close()
                        partial.unlink()
                        raise ValueError('The download is larger than the signed size. It was deleted. Nothing was changed.')
                    out.write(block)
                out.flush()
                os.fsync(out.fileno())
    except http.client.HTTPException:
        raise ValueError(interrupted) from None
    except OSError as error:
        raise ValueError(f'{interrupted} ({error})') from None
    require(total == size, interrupted)
    if uc_hash(partial) != asset['sha256']:
        partial.unlink()
        raise ValueError('The download does not match the SHA-256 in the signed index. It was deleted. Nothing was changed.')


def uc_extract(archive, version):
    """Unpack a verified archive into a new private folder and check it against its manifest. Returns the top folder."""
    def bad(what):
        return f'The update archive is refused: {what}. Nothing was changed.'

    target = Path(tempfile.mkdtemp(prefix='extract-', dir=uc_staging()))
    try:
        with zipfile.ZipFile(archive) as package:
            entries = package.infolist()
            require(len(entries) <= UC_ENTRY_LIMIT, bad(f'more than {UC_ENTRY_LIMIT} entries'))
            require(sum(entry.file_size for entry in entries) <= UC_EXPANDED_LIMIT, bad('it expands to more than 512 MiB'))
            uc_space(target, sum(entry.file_size for entry in entries) + (64 << 20))
            seen, folders, files, tops = {}, set(), [], set()
            for entry in entries:
                name = entry.orig_filename
                shown = ascii(name[:120])
                require(name and '\x00' not in name and '\\' not in name and not name.startswith('/')
                        and not re.match(r'[A-Za-z]:', name), bad(f'unsafe name {shown}'))
                parts = name.rstrip('/').split('/')
                require(all(part not in ('', '.', '..') and ':' not in part for part in parts), bad(f'unsafe name {shown}'))
                kind = stat.S_IFMT(entry.external_attr >> 16)
                require(kind != stat.S_IFLNK, bad(f'symbolic link {shown}'))
                require(kind in (0, stat.S_IFREG, stat.S_IFDIR) and not entry.flag_bits & 1, bad(f'special or encrypted entry {shown}'))
                key = '/'.join(parts).casefold()
                require(key not in seen, bad(f'duplicate or case-colliding name {shown}'))
                seen[key] = entry
                tops.add(parts[0])
                for depth in range(1, len(parts)):
                    folders.add('/'.join(parts[:depth]))
                if entry.is_dir():
                    folders.add('/'.join(parts))
                else:
                    require(len(parts) > 1, bad('a file outside the top folder'))
                    files.append(('/'.join(parts), entry))
            require(len(tops) == 1, bad('it does not have exactly one top folder'))
            spelled = {}
            for name in folders | {name for name, _ in files}:
                require(spelled.setdefault(name.casefold(), name) == name, bad(f'case-colliding name {ascii(name[:120])}'))
            require(not folders & {name for name, _ in files}, bad('a name is both a file and a folder'))
            for name in sorted(folders):
                (target / name).mkdir(mode=0o700)
            left = UC_EXPANDED_LIMIT
            for name, entry in files:
                fd = os.open(target / name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
                with os.fdopen(fd, 'wb') as out, package.open(entry) as source:
                    while block := source.read(1 << 16):
                        left -= len(block)
                        require(left >= 0, bad('it expands to more than 512 MiB'))
                        out.write(block)
        top = target / tops.pop()
        uc_check_manifest(top, {name.split('/', 1)[1] for name, _ in files}, version)
        return top
    except (zipfile.BadZipFile, zlib.error, EOFError, NotImplementedError, UnicodeDecodeError) as error:
        shutil.rmtree(target, ignore_errors=True)
        raise ValueError(bad(f'it is damaged ({type(error).__name__})')) from None
    except BaseException:
        shutil.rmtree(target, ignore_errors=True)
        raise


def uc_check_manifest(top, names, version):
    def bad(what):
        return f'The update archive is refused: {what}. Nothing was changed.'

    require({'MANIFEST.sha256', 'SOURCE.txt', 'ubuntu/rustctl.py'} <= names, bad('required files are missing'))
    listed = {}
    for line in (top / 'MANIFEST.sha256').read_bytes().decode('utf-8').splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  (.+)', line)
        require(match and match.group(2) not in listed, bad('MANIFEST.sha256 is malformed'))
        listed[match.group(2)] = match.group(1)
    actual = names - {'MANIFEST.sha256'}
    extra, missing = sorted(actual - set(listed)), sorted(set(listed) - actual)
    require(not extra, bad(f'file {ascii(extra[0]) if extra else ""} is not in its manifest'))
    require(not missing, bad(f'file {ascii(missing[0]) if missing else ""} from its manifest is missing'))
    for name, digest in listed.items():
        require(uc_hash(top / name) == digest, bad(f'file {ascii(name)} does not match its manifest'))
    first = (top / 'SOURCE.txt').read_bytes().split(b'\n', 1)[0].rstrip(b'\r')
    require(first == f'Version {version}'.encode(), bad(f'SOURCE.txt does not name version {version}'))


def uc_preflight(top, release):
    """Refuse a package whose manager is not what the signed index says, before anything is changed."""
    source = (top / 'ubuntu/rustctl.py').read_bytes()
    try:
        compile(source, 'rustctl.py', 'exec')
        new = uc_identity(source)
    except (SyntaxError, ValueError):
        raise ValueError('The manager in this update does not parse. Nothing was changed.') from None
    require(new['version'] == release['version'], f'The manager in this update reports version {new["version"]}, '
            f'not {release["version"]}. Nothing was changed.')
    require(new['revision'] == release['revision'], f'The manager in this update has revision {new["revision"]}, but the '
            f'index says {release["revision"]}. Nothing was changed.')
    require(new['schema'] == release['config_schema'], 'The settings schema of the manager in this update differs from the '
            'index. Nothing was changed.')
    trust = top / 'ubuntu/update-trust.json'
    try:
        keys, _ = uc_trust_data(trust.read_bytes())
    except (OSError, ValueError, KeyError, TypeError):
        raise ValueError('The update trust file in this update is invalid. Nothing was changed.') from None
    require(keys, 'This release carries no update signing key, so the version it installs could never verify another '
            'update. Nothing was changed.')
    installed = uc_installed()
    require(uc_relation(installed, release) == 'newer', 'This update is not newer than the installed manager in both version and revision. Nothing was changed.')
    current = installed['settings_schema']
    require(release['config_schema'] >= current, f'This update understands settings schema {release["config_schema"]}, but the '
            f'settings here are schema {current}. Nothing was changed.')
    if release['config_schema'] > current:
        steps = set(range(current + 1, release['config_schema'] + 1))
        require(steps <= new['migrations'], f'This update needs settings schema {release["config_schema"]} and does not '
                'ship the migration to it. Nothing was changed.')


def uc_changes(top, release):
    """(path, new bytes, mode) for every management file this update replaces or adds. The manager comes last."""
    changes = []

    def add(path, data, mode):
        require(not path.is_symlink() and (not os.path.lexists(path) or path.is_file()), f'Preserving unexpected {path}. Nothing was changed.')
        if not path.is_file() or path.read_bytes() != data:
            changes.append((path, data, mode))

    units = sorted(path for path in (top / 'ubuntu').iterdir()
                   if re.fullmatch(UC_UNIT_FILE, path.name) and path.is_file())
    added_servers = os.path.lexists(SYSTEMD / 'rust-dedicated@.service')
    for source in units:
        data = source.read_bytes()
        if '@' in source.name:
            add(CONFIG / 'templates' / source.name, data, 0o644)
            # As the manual upgrade does: templates are installed only where a second server was added.
            if not added_servers and not os.path.lexists(SYSTEMD / source.name):
                continue
        add(SYSTEMD / source.name, data, 0o644)
    for name in UC_DOCUMENTS:
        if (top / name).is_file():
            add(CONFIG / name, (top / name).read_bytes(), 0o644)
    # Keys only move forward. After a rollback, a release older than the one that brought the installed keys
    # must not bring back a key that was revoked since, and nor may a manual upgrade, which reads this record.
    recorded = known(lambda: int(small_text(uc_folder() / 'trust-revision'))) or 0
    if release['revision'] >= recorded:
        add(CONFIG / 'update-trust.json', (top / 'ubuntu/update-trust.json').read_bytes(), 0o644)
        add(uc_folder() / 'trust-revision', f'{release["revision"]}\n'.encode(), 0o600)
    installed = uc_installed()
    if release['config_schema'] != installed['settings_schema']:
        add(uc_folder() / 'schema', f'{release["config_schema"]}\n'.encode(), 0o600)
    add(TOOL, (top / 'ubuntu/rustctl.py').read_bytes(), 0o755)
    return changes


def uc_run_manager(path, *args):
    return subprocess.run([sys.executable, '-I', str(path), 'update-center', *args], capture_output=True, text=True,
                          errors='replace', timeout=180)


def uc_health(path, expected, readable):
    """The manager at `path` must start, report the expected version and read every settings file that was readable."""
    result = uc_run_manager(path, 'health')
    report = known(lambda: json.loads(result.stdout.strip().splitlines()[-1])) if result.returncode == 0 else None
    require(isinstance(report, dict), 'The health check failed: the manager did not start.')
    require(report.get('version') == expected['version'] and report.get('revision') == expected['revision'],
            f'The health check failed: the manager reports {report.get("version")} revision {report.get("revision")}.')
    lost = sorted(set(readable) - set(report.get('settings') or ()))
    require(not lost, f'The health check failed: the manager cannot read the settings of {", ".join(lost)}.')


def uc_readable():
    return [name for name in registered() if known(lambda: read_settings(layout(name)['SETTINGS']))]


def uc_health_report():
    found = uc_identity(Path(__file__).read_bytes())
    print(json.dumps(dict(version=found['version'], revision=found['revision'], schema=found['schema'],
                          settings=uc_readable())))


def uc_migrate(args):
    """Run by the Update Center on the new manager, inside a transaction that has saved every settings file."""
    require(os.getuid() == 0 and len(args) == 2 and all(value.isdecimal() for value in args)
            and os.path.lexists(uc_folder() / 'journal.json'), 'This is run by the Update Center during an update.')
    for name in registered():
        path = layout(name)['SETTINGS']
        value = json.loads(path.read_text())
        for step in range(int(args[0]) + 1, int(args[1]) + 1):
            value = MIGRATIONS[step](value)
        write_file(path, (json.dumps(value, indent=2) + '\n').encode(), stat.S_IMODE(path.stat().st_mode))


def uc_put(path, data, mode):
    """Replace one file by renaming a flushed copy over it."""
    temporary = uc_temporary(path)
    temporary.unlink(missing_ok=True)
    with os.fdopen(os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600), 'wb') as out:
        out.write(data)
        out.flush()
        os.fsync(out.fileno())
        os.fchmod(out.fileno(), mode)
    os.replace(temporary, path)
    sync_directory(path.parent)


def uc_temporary(path):
    return path.parent / f'.{path.name}.rsi-update'


def uc_digest(path):
    return uc_hash(path) if path.is_file() and not path.is_symlink() else None


def uc_journal():
    path = uc_folder() / 'journal.json'
    if not os.path.lexists(path):
        return None
    try:
        journal = json.loads(small_text(path))
        require(journal['state'] in ('activating', 'committed') and journal['kind'] in ('install', 'rollback'), '')
        for item in journal['files'] + journal['settings']:
            place = Path(item['path'])
            # Settings paths are checked by their shape, not by today's registrations: a rollback may run after a
            # server was removed or renamed, and its own record must still be readable.
            require(place == TOOL or place.parent in (SYSTEMD, CONFIG, CONFIG / 'templates', uc_folder())
                    or uc_settings_path(place), '')
            require(item['old'] is None or type(item['old']) is int, '')
    except (ValueError, KeyError, TypeError):
        raise ValueError(f'The record of an interrupted update in {path} cannot be read, so nothing was changed. '
                         'Run sudo bash ubuntu-install.sh --upgrade from a trusted package after moving it away.') from None
    return journal


def uc_settings_path(path):
    """True for the place where a server's settings file lives, whether or not that server is registered now."""
    return path == CONFIG / 'settings.json' or (path.name == 'settings.json' and path.parent.parent == CONFIG / 'instances'
                                                and instance_name(path.parent.name))


def uc_write_journal(journal):
    write_file(uc_folder() / 'journal.json', json.dumps(journal).encode(), 0o600)


def uc_reload():
    run('systemctl', 'daemon-reload')


def uc_transaction(kind, changes, expected, migration=None, meta=None):
    """Replace management files all together or not at all. Call with the locks held and no journal present.

    `changes` holds (path, new bytes or None to remove it, mode). Everything replaced is copied and flushed first,
    so that an error here, or uc_recover after a crash, puts it back.
    """
    work = uc_folder() / 'transaction'
    remove_path(work)
    work.mkdir(mode=0o700)
    (work / 'old').mkdir(mode=0o700)
    readable = uc_readable()
    before = uc_installed()

    def saved(number, path, new):
        item = dict(path=str(path), old=None, new=hashlib.sha256(new).hexdigest() if new is not None else None)
        if path.is_file():
            data = path.read_bytes()
            item.update(old=number, old_sha=hashlib.sha256(data).hexdigest(), mode=stat.S_IMODE(path.stat().st_mode))
            with open(work / 'old' / str(number), 'xb') as out:
                out.write(data)
                out.flush()
                os.fsync(out.fileno())
        return item

    files = [saved(number, path, data) for number, (path, data, _) in enumerate(changes)]
    # Settings files that this transaction puts back (a rollback of a migration) are in the other manager's format
    # until they are replaced, so only the final check can expect them to be readable.
    replaced = {path for path, _, _ in changes}
    early = [name for name in readable if layout(name)['SETTINGS'] not in replaced]
    settings = []
    if migration:
        settings = [saved(len(files) + number, layout(name)['SETTINGS'], None) for number, name in enumerate(registered())]
    sync_directory(work / 'old')
    sync_directory(work)
    uc_checkpoint('copied')
    units = any(path.parent == SYSTEMD for path, _, _ in changes)
    journal = dict(state='activating', kind=kind, files=files, settings=settings, units=units,
                   version=expected['version'], revision=expected['revision'],
                   from_version=before['version'], from_revision=before['revision'], **(meta or {}))
    uc_write_journal(journal)
    try:
        uc_checkpoint('journaled')
        for path, data, mode in changes:
            if path == TOOL:
                # Try the new manager beside the old one before it takes the old one's place.
                temporary = uc_temporary(path)
                temporary.unlink(missing_ok=True)
                with open(temporary, 'xb') as out:
                    out.write(data)
                uc_health(temporary, expected, () if migration else early)
                temporary.unlink()
        uc_checkpoint('tried')
        for number, (path, data, mode) in enumerate(changes):
            if data is None:
                path.unlink(missing_ok=True)
                sync_directory(path.parent)
            else:
                if not path.parent.exists():
                    path.parent.mkdir(mode=0o755)
                    path.parent.chmod(0o755)
                uc_put(path, data, mode)
            uc_checkpoint(f'activated-{number}')
        if units:
            uc_reload()
        uc_checkpoint('reloaded')
        if migration:
            result = uc_run_manager(TOOL, 'migrate', str(migration[0]), str(migration[1]))
            require(result.returncode == 0, 'The settings migration failed.')
            for item in settings:
                item['new'] = uc_digest(Path(item['path']))
            uc_write_journal(journal)
            uc_checkpoint('migrated')
        uc_health(TOOL, expected, readable)
        uc_checkpoint('healthy')
        uc_write_journal(dict(journal, state='committed'))
    except BaseException:
        # The commit record may have reached the disk even if writing it raised.
        current = uc_journal()
        if current and current['state'] != 'committed':
            uc_undo(current)
        raise
    uc_checkpoint('committed')
    try:
        uc_finish(dict(journal, state='committed'))
    except Exception as error:
        # The change is complete and stays. Only the bookkeeping is left, and the journal says how to finish it.
        raise UpdateUnfinished(str(error)) from error


def uc_undo(journal):
    """Put back everything an uncommitted transaction replaced. Safe to repeat."""
    work = uc_folder() / 'transaction'
    for item in journal['settings'] + journal['files']:
        path = Path(item['path'])
        uc_temporary(path).unlink(missing_ok=True)
        if item['old'] is None:
            if os.path.lexists(path):
                path.unlink()
                sync_directory(path.parent)
        elif uc_digest(path) != item['old_sha']:
            data = (work / 'old' / str(item['old'])).read_bytes()
            require(hashlib.sha256(data).hexdigest() == item['old_sha'],
                    f'The saved copy of {path} is damaged. Upgrade from a trusted package: sudo bash ubuntu-install.sh --upgrade')
            uc_put(path, data, item['mode'])
        uc_checkpoint('undoing')
    if journal['units']:
        uc_reload()
    (uc_folder() / 'journal.json').unlink()
    sync_directory(uc_folder())
    remove_path(work)


def uc_finish(journal):
    """After the commit: keep the replaced files for rollback, or drop them after a rollback. Safe to repeat."""
    work, previous, old = uc_folder() / 'transaction', uc_folder() / 'previous', uc_folder() / 'previous.old'
    if journal['kind'] == 'install':
        if work.is_dir():
            write_file(work / 'meta.json', json.dumps(journal).encode(), 0o600)
            remove_path(old)
            if os.path.lexists(previous):
                os.rename(previous, old)
            uc_checkpoint('promoting')
            os.rename(work, previous)
            sync_directory(uc_folder())
            uc_checkpoint('promoted')
    else:
        remove_path(previous)
        uc_checkpoint('promoted')
        remove_path(work)
    remove_path(old)
    (uc_folder() / 'journal.json').unlink(missing_ok=True)
    sync_directory(uc_folder())


@contextlib.contextmanager
def uc_locked():
    """One Update Center operation at a time on this computer."""
    with open(RUN / 'rust-manager-update.lock', 'a') as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError('Another Update Center operation is running. Try again when it has finished.') from None
        yield


@contextlib.contextmanager
def uc_exclusive():
    """Keep the installer, timers and management of every server away while files are swapped. Games keep running."""
    with contextlib.ExitStack() as held:
        try:
            held.enter_context(exclusive(*registered()))
        except BlockingIOError:
            raise UpdateWaiting('Another management operation is running (a start, stop, backup, update or installer). '
                             'Nothing was changed. Try again when it has finished.') from None
        yield


def uc_recover():
    """Finish or undo an interrupted update and drop a missed restart approval.

    Every Update Center command starts with this, under the lock.
    """
    journal = uc_journal()
    if journal:
        with uc_exclusive():
            if journal['state'] == 'committed':
                uc_finish(journal)
                text = f'An update to {journal["version"]} had completed; its bookkeeping was finished.'
            else:
                uc_undo(journal)
                text = (f'An interrupted {journal["kind"]} of {journal["version"]} was undone. The management files '
                        'are as they were before it.')
        uc_record('recovered', text)
        print(text)
    uc_start_again()
    uc_drop_missed_approval()


def uc_server_command(name, action):
    run(str(TOOL), '--instance', name, action)


def uc_boot_id():
    return Path('/proc/sys/kernel/random/boot_id').read_text().strip()


def uc_start_again(own=False):
    """Start the servers that were stopped for an update which needed that, however the update ended.

    A later run does so only in the same boot and shortly afterwards. After that, a stopped server may be stopped
    on purpose.
    """
    path = uc_folder() / 'restart.json'
    if not os.path.lexists(path):
        return
    record = known(lambda: json.loads(small_text(path)))
    record = record if isinstance(record, dict) else {}
    names, since = record.get('servers'), record.get('time')
    fresh = (record.get('boot') == uc_boot_id() and type(since) in (int, float)
             and 0 <= time.time() - since <= UC_START_AGAIN_WINDOW)
    if not isinstance(names, list) or not (own or fresh):
        text = ('A note from an earlier update about servers to start again is out of date, so no server was started. '
                'Check them with: sudo rustctl instances')
        say('WARN', text, 'warn')
        uc_record('warning', text)
        path.unlink()
        return
    for name in names:
        if name in registered() and unit_state(layout(name)['UNIT']) == 'inactive':
            try:
                uc_server_command(name, 'start')
            except (OSError, subprocess.SubprocessError):
                say('WARN', f'Server {name} was stopped for the update and did not start again. Check it with: '
                    f'sudo rustctl --instance {name} status', 'warn')
                uc_record('warning', f'Server {name} was stopped for an update and could not be started again.')
    path.unlink()


@contextlib.contextmanager
def uc_servers_stopped(needed, reason, unattended, approved=False):
    """For an update signed as needing a restart: ask, stop with the usual save check, and start again afterwards."""
    running = uc_servers() if needed else []
    if running:
        print('This update needs the running servers to restart:', ', '.join(running))
        if reason:
            print('Reason:', printable(reason))
        if unattended and not approved:
            raise UpdateWaiting('The update needs a server restart, so it waits until no server is running. To choose '
                                'a time for it, run: sudo rustctl update-center schedule-restart VERSION HH:MM')
        if not approved and ask('Type RESTART SERVERS to continue: ') != 'RESTART SERVERS':
            raise UpdateCancelled('Cancelled. Nothing was changed and every server keeps running.')
        public_directory(uc_folder(), 0o700)
        write_file(uc_folder() / 'restart.json',
                   json.dumps(dict(servers=running, boot=uc_boot_id(), time=time.time())).encode(), 0o600)
    try:
        for name in running:
            uc_server_command(name, 'stop')
            require(unit_state(layout(name)['UNIT']) == 'inactive',
                    f'Server {name} did not stop normally, so nothing was changed.')
        yield
    finally:
        # Not while an uncommitted journal is left: recovery starts them once the files are whole again.
        # A committed one only has bookkeeping left, and the files are already whole.
        left = os.path.lexists(uc_folder() / 'journal.json')
        if not left or (known(uc_journal) or {}).get('state') == 'committed':
            uc_start_again(own=True)


def uc_refuse_near_wipe():
    """An unattended update holds every server's lock, which would make a scheduled wipe miss its only minute."""
    chosen = NAME
    try:
        for name in registered():
            select(name)
            if known(lambda: wipe_is_close(read_settings(SETTINGS))):
                raise UpdateWaiting(f'A scheduled wipe of server {name} is less than three hours away, so the update waits.')
    finally:
        select(chosen)


def uc_notify(event):
    if not uc_settings()['notifications']:
        return
    chosen, sent = NAME, set()
    try:
        for name in known(registered) or ():
            select(name)
            url = webhook()
            if url and url not in sent:
                sent.add(url)
                notify(event)
    finally:
        select(chosen)


def uc_apply(index, release, archive=None, unattended=False, approved=False):
    """Download if needed, verify, and activate one release. Call under the Update Center lock."""
    asset = release['assets']['ubuntu']
    key = f'{release["version"]} {asset["sha256"]}'
    if unattended:
        uc_refuse_near_wipe()
    if unattended and not approved and asset['restart_required'] and uc_servers():
        raise UpdateWaiting(f'{release["version"]} needs a server restart, so it waits until no server is running.')
    package = archive or uc_download(asset)
    supplier = ('a local file' if archive else UC_SUPPLIED.pop(asset['sha256'], None)
                or 'a verified copy kept from an earlier download')
    top = uc_extract(package, release['version'])
    migration = unfinished = None
    try:
        uc_preflight(top, release)
        if unattended:
            uc_refuse_near_wipe()
        with uc_servers_stopped(asset['restart_required'], asset['restart_reason'], unattended, approved):
            with uc_exclusive():
                # Again with the locks held: a manual upgrade may have finished since the first look.
                uc_preflight(top, release)
                if asset['restart_required'] and uc_servers():
                    raise UpdateWaiting('A server is running again. Nothing was changed.')
                changes = uc_changes(top, release)
                current = uc_installed()['settings_schema']
                migration = (current, release['config_schema']) if release['config_schema'] > current else None
                uc_transaction('install', changes, dict(version=release['version'], revision=release['revision']),
                               migration, dict(restart_required=asset['restart_required'],
                                               restart_reason=asset['restart_reason'], sequence=index['sequence'],
                                               release=key))
    except UpdateWaiting:
        raise
    except UpdateUnfinished as error:
        unfinished = error
    except UpdateCancelled as cancelled:
        # Turning down the restart is a choice, not a failure: the version stays available to install later.
        uc_record('cancelled', f'The update to {release["version"]} was cancelled before anything was changed.')
        # An approved time installs from the online index, which a file install may not be able to reach.
        later = (f'run: sudo rustctl update-center schedule-restart {release["version"]} HH:MM' if archive is None else
                 'run the same update-center from command again then, and type RESTART SERVERS when asked')
        raise UpdateCancelled(f'{cancelled} To install {release["version"]} later at a quiet time, {later}') from None
    except Exception as error:
        uc_save(failed=key)
        uc_record('failed', f'The update to {release["version"]} was not installed: {error}')
        uc_notify('manager-update-failed')
        raise
    finally:
        shutil.rmtree(top.parent, ignore_errors=True)
    uc_save(failed=None, held=[held for held in uc_settings()['held'] if held != key])
    remove_path(package)
    uc_record('installed', f'Installed {release["version"]} (revision {release["revision"]}). The archive came from {supplier}.')
    uc_notify('manager-updated')
    print(f'The management software is now {release["version"]}.')
    if migration:
        print(f'The settings file of every server was converted to the format of this version (schema {migration[1]}). '
              'A copy from before is kept for a rollback. No world or backup was changed.')
    else:
        print('No world, setting or backup was changed.')
    if unfinished:
        uc_unfinished_warning(unfinished)
    else:
        print('To return to the previous version: sudo rustctl update-center rollback')


def uc_unfinished_warning(error):
    text = (f'The change is complete, but cleaning up afterwards failed: {error}. Nothing needs to be undone. '
            'The next Update Center command finishes the clean-up, so run: sudo rustctl update-center status. '
            'If the problem stays, check free disk space and then run sudo rustctl update-center diagnose.')
    say('WARN', text, 'warn')
    uc_record('warning', text)


class UpdateWaiting(ValueError):
    pass


class UpdateUnfinished(ValueError):
    """Raised after the commit point: the change is in place and only its bookkeeping is left for recovery."""


class UpdateCancelled(ValueError):
    """The administrator turned down a step that the update needed. Nothing was changed."""


def uc_describe(release):
    asset = release['assets']['ubuntu']
    print(f'Version {release["version"]} (revision {release["revision"]}), {size_text(asset["size"])}')
    for line in release['notes'].splitlines():
        print('  ' + printable(line))
    print('Full notes:', release['notes_url'])
    if asset['restart_required']:
        print('This update needs running game servers to restart.', printable(asset['restart_reason']))
    else:
        print('Game servers keep running during this update.')


def uc_check():
    release = uc_choose(uc_index())
    if release:
        uc_describe(release)
        print(f'Install it with: sudo rustctl update-center install')


def uc_notes(version=None):
    index = uc_index()
    wanted = version or index['channels'][uc_settings()['channel']]
    if wanted is None:
        print(f'The {uc_settings()["channel"]} channel has no release at the moment.')
        return
    release = next((item for item in index['releases'] if item['version'] == wanted), None)
    require(release and 'ubuntu' in release['assets'], f'Version {printable(wanted)} is not listed for Ubuntu in the signed update index.')
    uc_describe(release)


def uc_install(version=None):
    index = uc_index()
    release = uc_choose(index, version)
    if not release:
        return
    uc_describe(release)
    confirm(f'INSTALL {release["version"]}')
    uc_apply(index, release)


def uc_from(name):
    uc_trust()
    source = Path(name).expanduser()
    require(source.is_file(), f'There is no file {source}.')
    beside = source.resolve().parent
    index_path, signature_path = beside / 'update-index.json', beside / 'update-index.json.sig'
    require(index_path.is_file() and signature_path.is_file(),
            f'Put update-index.json and update-index.json.sig from the publisher beside {source.name}. Nothing was changed.')

    def capped(path, limit):
        with open(path, 'rb') as stream:
            return stream.read(limit + 1)

    index = uc_accept(uc_verify_index(capped(index_path, UC_INDEX_LIMIT), capped(signature_path, UC_SIGNATURE_LIMIT)),
                      local=True)
    public_directory(STATE, 0o700)
    public_directory(uc_staging(), 0o700)
    # Checked and used from a private copy, so the file cannot change between the two. The size is taken from the
    # open file and no more than that is copied, so a file that is swapped or keeps growing cannot fill the disk.
    try:
        stream = os.fdopen(os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), 'rb')
    except OSError as error:
        if error.errno == errno.ELOOP:
            raise ValueError(f'{source} is a symbolic link. Give the path of the .zip file itself. '
                             'Nothing was changed.') from None
        raise
    copy = uc_staging() / 'local.zip'
    try:
        with stream:
            info = os.fstat(stream.fileno())
            require(stat.S_ISREG(info.st_mode), f'{source} is not a regular file. Nothing was changed.')
            size = info.st_size
            require(size <= UC_EXPANDED_LIMIT, 'The file is larger than any update can be. Nothing was changed.')
            uc_space(uc_staging(), size + (64 << 20))
            remove_path(copy)
            with os.fdopen(os.open(copy, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600), 'wb') as out:
                left = size
                while left and (block := stream.read(min(left, 1 << 20))):
                    out.write(block)
                    left -= len(block)
        digest, size = uc_hash(copy), copy.stat().st_size
        release = next((item for item in index['releases']
                        if (asset := item['assets'].get('ubuntu')) and asset['sha256'] == digest and asset['size'] == size), None)
        require(release, f'{source.name} does not match the size and SHA-256 of any Ubuntu package in the signed index. '
                'Nothing was changed.')
        release = uc_choose(index, release['version'])
        if not release:
            return
        uc_describe(release)
        confirm(f'INSTALL {release["version"]}')
        uc_apply(index, release, archive=copy)
    finally:
        remove_path(copy)


def uc_rollback():
    previous = uc_folder() / 'previous'
    meta = known(lambda: json.loads(small_text(previous / 'meta.json')))
    require(isinstance(meta, dict), 'There is no previous version to roll back to.')
    print(f'This returns the management software from {meta["version"]} to {meta["from_version"]}. '
          'Worlds, backups and game files are not touched.')
    changes, altered, gone = [], [], []
    current = [layout(name)['SETTINGS'] for name in registered()]
    for item in meta['files'] + meta['settings']:
        path = Path(item['path'])
        # Keys are never taken back to an older set: the update may have revoked one.
        if path in (CONFIG / 'update-trust.json', uc_folder() / 'trust-revision'):
            continue
        # A server removed or renamed since the update keeps no registration: putting its old settings back would
        # bring a server back that no longer exists.
        if item in meta['settings'] and path not in current:
            gone.append(path)
            continue
        if uc_digest(path) != item['new']:
            altered.append(item)
        data = None
        if item['old'] is not None:
            data = (previous / 'old' / str(item['old'])).read_bytes()
            require(hashlib.sha256(data).hexdigest() == item['old_sha'], f'The saved copy of {path} is damaged. Nothing was changed.')
        changes.append((path, data, item.get('mode', 0o644)))
    changed_files = [item['path'] for item in altered if item not in meta['settings']]
    require(not changed_files, 'These files were changed after that update, for example by a manual upgrade, so rolling back '
            f'would overwrite newer work: {", ".join(changed_files)}. Nothing was changed.')
    if altered:
        print('That update converted the settings files, and they have been edited since. Rolling back puts back the '
              'copies from before the update, so those edits are lost.')
        confirm('REVERSE SETTINGS')
    for path in gone:
        print(f'The settings in {path} were converted by that update, but that server has been removed or renamed '
              'since, so they are left out.')
    converted = {Path(item['path']) for item in meta['settings']}
    for name in registered() if converted else ():
        if layout(name)['SETTINGS'] not in converted:
            print(f'Server {name} was added or renamed after that update, so its settings are in the format of '
                  f'{meta["version"]} and stay as they are. If {meta["from_version"]} cannot read them, the rollback '
                  'stops and nothing is changed.')
    confirm(f'ROLLBACK {meta["from_version"]}')
    changes.sort(key=lambda change: change[0] == TOOL)
    checked = {path: uc_digest(path) for path, _, _ in changes}
    with uc_servers_stopped(meta.get('restart_required') is True, meta.get('restart_reason') or '', False):
        with uc_exclusive():
            require(checked == {path: uc_digest(path) for path in checked},
                    'Management files changed while this was waiting. Nothing was changed.')
            # An approval given before the rollback must not stop servers to put this version back.
            if uc_approval():
                uc_cancel_restart()
                uc_record('schedule-restart', 'The scheduled restart update was cancelled by a rollback.')
            # Recorded first, so that no scheduled run puts the version straight back, however this ends.
            key = meta.get('release')
            before = uc_settings()
            if isinstance(key, str):
                uc_save(held=list(dict.fromkeys([*before['held'], key])))
            else:
                uc_save(auto=False)
            try:
                uc_transaction('rollback', changes, dict(version=meta['from_version'], revision=meta['from_revision']))
            except UpdateUnfinished as error:
                unfinished = error
            except BaseException:
                # The rollback did not go through and the newer version is still in place, so it is not held back,
                # as on Windows. While a journal is left, recovery may still finish either way, so the hold stays.
                if not os.path.lexists(uc_folder() / 'journal.json'):
                    if isinstance(key, str) and key not in before['held']:
                        uc_save(held=[held for held in uc_settings()['held'] if held != key])
                    elif not isinstance(key, str) and before['auto']:
                        uc_save(auto=True)
                raise
            else:
                unfinished = None
    uc_record('rollback', f'Rolled back from {meta["version"]} to {meta["from_version"]}.')
    print(f'The management software is {meta["from_version"]} again.')
    if unfinished:
        uc_unfinished_warning(unfinished)


def uc_status():
    installed, saved = uc_installed(), uc_settings()
    print(f'Installed: {installed["version"]} (revision {installed["revision"]})')
    print('Channel:', saved['channel'])
    print('Scheduled check:', f'daily at {saved["schedule"]}' if saved['schedule'] else 'off')
    print('Automatic installation:', 'on' if saved['auto'] else 'off')
    print('Notifications:', 'on' if saved['notifications'] else 'off')
    meta = known(lambda: json.loads(small_text(uc_folder() / 'previous' / 'meta.json')))
    print('Rollback:', f'available, to {meta["from_version"]}' if isinstance(meta, dict) else 'nothing to roll back to')
    uc_schedule_restart()


def uc_channel(name=None):
    if name is None:
        print('Channel:', uc_settings()['channel'])
        print('Choose with: sudo rustctl update-center channel ' + '|'.join(UC_CHANNELS))
        return
    require(name in UC_CHANNELS, 'Channels: ' + ', '.join(UC_CHANNELS))
    uc_save(channel=name)
    uc_record('channel', f'Channel set to {name}.')
    print('Channel:', name)


def uc_schedule(value=None):
    timer = UC_UNIT + '.timer'
    if value is None:
        saved = uc_settings()['schedule']
        print(f'The Update Center checks daily at {saved}.' if saved else 'No scheduled check. Set one with: sudo rustctl update-center schedule HH:MM')
    elif value == 'off':
        if os.path.lexists(SYSTEMD / timer):
            run('systemctl', 'disable', '--now', timer)
        uc_save(schedule=None)
        uc_record('schedule', 'Scheduled check turned off.')
        print('No scheduled check.')
    else:
        require(re.fullmatch(r'([01][0-9]|2[0-3]):[0-5][0-9]', value), 'Give the time as HH:MM, for example 05:30, or off.')
        uc_trust()
        require((SYSTEMD / timer).is_file() and (SYSTEMD / (UC_UNIT + '.service')).is_file(),
                f'{timer} is not installed. From the installer package run: sudo bash ubuntu-install.sh --upgrade')
        dropin = SYSTEMD / (timer + '.d')
        public_directory(dropin, 0o755)
        write_file(dropin / 'schedule.conf', f'[Timer]\nOnCalendar=\nOnCalendar=*-*-* {value}:00\n'.encode(), 0o644)
        uc_reload()
        run('systemctl', 'enable', timer)
        run('systemctl', 'restart', timer)
        uc_save(schedule=value)
        uc_record('schedule', f'Scheduled check set to {value}.')
        print(f'The Update Center checks daily at {value} local time. It installs by itself only with: '
              'sudo rustctl update-center auto on')


def uc_approval():
    record = known(lambda: json.loads(small_text(uc_folder() / 'restart-approval.json')))
    if (isinstance(record, dict) and isinstance(record.get('version'), str) and type(record.get('at')) is int
            and isinstance(record.get('sha256'), str)):
        return record
    return None


def uc_cancel_restart():
    """Withdraw the approval first, so that nothing can act on it even if the timer cannot be turned off."""
    (uc_folder() / 'restart-approval.json').unlink(missing_ok=True)
    timer = UC_RESTART_UNIT + '.timer'
    if os.path.lexists(SYSTEMD / timer):
        run('systemctl', 'disable', '--now', timer)


def uc_drop_missed_approval():
    """Withdraw an approval whose time is more than the allowed delay ago. Its run can no longer act on it.

    The timer does not catch up a minute missed while the computer was off, so without this the approval would
    keep looking pending.
    """
    approval = uc_approval()
    if not approval or time.time() - approval['at'] <= UC_RESTART_WINDOW:
        return
    uc_cancel_restart()
    when = time.strftime('%Y-%m-%d %H:%M', time.localtime(approval['at']))
    text = (f'The update of {approval["version"]} approved for {when} did not run at that time (the computer may '
            'have been off), so the approval was withdrawn and nothing was changed. To choose a new time, run: '
            f'sudo rustctl update-center schedule-restart {approval["version"]} HH:MM')
    say('WARN', text, 'warn')
    uc_record('schedule-restart', text)
    uc_notify('manager-update-waiting')


def uc_schedule_restart(*args):
    pending_approval = uc_approval()
    if not args:
        if pending_approval:
            version = pending_approval['version']
            when = time.strftime('%Y-%m-%d %H:%M', time.localtime(pending_approval['at']))
            if pending_approval['at'] > time.time():
                print(f'Version {version} is approved to install at {when}, restarting running servers.')
            else:
                until = time.strftime('%H:%M', time.localtime(pending_approval['at'] + UC_RESTART_WINDOW))
                print(f'Version {version} was approved to install at {when}, but it has not started. If the computer '
                      f'was off or busy at that minute, it does not run later; the approval is withdrawn at {until}. '
                      f'To choose a new time: sudo rustctl update-center schedule-restart {version} HH:MM')
            print('Cancel with: sudo rustctl update-center schedule-restart off')
        else:
            print('No update is scheduled to restart servers.')
        return
    if args == ('off',):
        uc_cancel_restart()
        uc_record('schedule-restart', 'The scheduled restart update was cancelled.')
        print('No update is scheduled to restart servers.')
        return
    require(len(args) == 2, UC_USAGE)
    version, value = args
    require(re.fullmatch(r'([01][0-9]|2[0-3]):[0-5][0-9]', value), 'Give the time as HH:MM, for example 05:30.')
    timer = UC_RESTART_UNIT + '.timer'
    require((SYSTEMD / timer).is_file() and (SYSTEMD / (UC_RESTART_UNIT + '.service')).is_file(),
            f'{timer} is not installed. From the installer package run: sudo bash ubuntu-install.sh --upgrade')
    release = uc_choose(uc_index(), version)
    if not release:
        return
    asset = release['assets']['ubuntu']
    require(asset['restart_required'], f'Version {version} does not need servers to restart. Install it now with: '
            f'sudo rustctl update-center install {version}')
    now = datetime.now()
    at = now.replace(hour=int(value[:2]), minute=int(value[3:]), second=0, microsecond=0)
    if at <= now:
        at += timedelta(days=1)
    uc_describe(release)
    print(f'At {at:%Y-%m-%d %H:%M} local time this version is installed without asking again. Every server running then '
          'is stopped after a confirmed world save and started again afterwards. It is tried once.')
    confirm(f'RESTART SERVERS FOR {version} AT {value}')
    dropin = SYSTEMD / (timer + '.d')
    public_directory(dropin, 0o755)
    write_file(dropin / 'schedule.conf', f'[Timer]\nOnCalendar=\nOnCalendar={at:%Y-%m-%d %H:%M}:00\n'.encode(), 0o644)
    record = dict(version=version, sha256=asset['sha256'], at=int(at.timestamp()))
    public_directory(uc_folder(), 0o700)
    write_file(uc_folder() / 'restart-approval.json', json.dumps(record).encode(), 0o600)
    uc_reload()
    run('systemctl', 'enable', timer)
    run('systemctl', 'restart', timer)
    uc_record('schedule-restart', f'Version {version} approved to install at {at:%Y-%m-%d %H:%M}, restarting servers.')
    print('Scheduled. Cancel with: sudo rustctl update-center schedule-restart off')


def uc_scheduled_restart():
    """The run of the one-shot timer. Only this, with a matching approval, may stop servers without asking."""
    approval = uc_approval()
    if not approval:
        print('No update is approved to restart servers.')
        return
    late = time.time() - approval['at']
    if late < 0:
        print('The approved time has not come yet.')
        return
    # Used up before anything is tried: one approval is one attempt.
    uc_cancel_restart()
    version = approval['version']
    if late > UC_RESTART_WINDOW:
        uc_record('schedule-restart', f'The time approved for {version} was missed, so nothing was done. Schedule it again.')
        uc_notify('manager-update-waiting')
        return
    try:
        index = uc_index()
        release = uc_choose(index, version)
        if not release:
            return
        require(release['assets']['ubuntu']['sha256'] == approval['sha256'],
                f'The package of {version} is not the one that was approved.')
        require(f'{version} {approval["sha256"]}' not in uc_settings()['held'],
                f'Version {version} was rolled back here after it was approved, so it is not installed.')
        uc_apply(index, release, unattended=True, approved=True)
    except UpdateWaiting as waiting:
        print(waiting)
        uc_record('schedule-restart', f'{version} was not installed at its approved time: {waiting} Schedule it again.')
        uc_notify('manager-update-waiting')
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        uc_record('schedule-restart', f'{version} was not installed at its approved time: {error}')
        raise


def uc_restart_blocked(error):
    """The one-shot timer has fired but its run could not begin, so its approval will never be acted on."""
    approval = uc_approval()
    if approval and approval['at'] <= time.time():
        uc_cancel_restart()
        uc_record('schedule-restart', f'{approval["version"]} was not installed at its approved time: {error} Schedule it again.')
        uc_notify('manager-update-waiting')


def uc_switch(key, label, value=None):
    if value is None:
        print(f'{label}:', 'on' if uc_settings()[key] else 'off')
        return
    require(value in ('on', 'off'), f'Use on or off.')
    if value == 'on':
        uc_trust()
    uc_save(**{key: value == 'on'})
    uc_record(key, f'{label} turned {value}.')
    print(f'{label}: {value}')
    if value == 'on' and not uc_settings()['schedule']:
        print('This works with the daily check, which is off. Set a time with: sudo rustctl update-center schedule HH:MM')
    if value == 'on' and key == 'notifications':
        print('Messages use the webhooks set with sudo rustctl notify.')


def uc_history():
    path = uc_folder() / 'history.jsonl'
    lines = (known(lambda: path.read_text()) or '').splitlines()
    if not lines:
        print('No update history yet.')
    for line in lines:
        entry = known(lambda: json.loads(line))
        if isinstance(entry, dict):
            print(printable(f'{entry.get("time")}  {entry.get("event")}  {entry.get("text")}'))


def uc_diagnose():
    installed, saved = uc_installed(), uc_settings()
    print(f'Manager: {TOOL}, version {installed["version"]}, revision {installed["revision"]}, settings schema {installed["settings_schema"]}')
    try:
        keys, sources = uc_trust()
        print('Trusted keys:', ', '.join(printable(key['id']) for key in keys))
        listed = [saved['source']] if saved['source'] else []
        listed += [url for url in (sources or [UC_SOURCE]) if url not in listed]
        print('Index addresses, in the order they are tried:')
        for number, url in enumerate(listed, 1):
            print(f'  {number}. {printable(url)}')
    except (ValueError, OSError, KeyError, TypeError) as error:
        print('Trust:', error)
    print('Highest accepted index number:', known(uc_sequence))
    print('Interrupted update:', 'none' if not os.path.lexists(uc_folder() / 'journal.json') else 'present')
    free = known(lambda: shutil.disk_usage(STATE if STATE.is_dir() else CONFIG).free)
    print('Free space for downloads:', f'{free >> 20} MiB' if free is not None else 'unknown')
    print('Timer:', known(lambda: unit_state(UC_UNIT + '.timer')) or 'unknown')
    for name in registered():
        good = known(lambda: read_settings(layout(name)['SETTINGS']))
        print(f'Server {name}: {known(lambda: unit_state(layout(name)["UNIT"])) or "unknown"}, settings {"readable" if good else "NOT readable"}')
    print('This check made no network request. To test the connection run: sudo rustctl update-center check')


def uc_scheduled():
    """One run of the daily timer. Never asks anything and never stops a server."""
    saved = uc_settings()
    if not saved['schedule']:
        print('The scheduled Update Center check is off.')
        return
    try:
        index = uc_index()
        release = uc_choose(index)
    except (ValueError, OSError) as error:
        uc_record('check-failed', f'The scheduled check failed: {error}')
        raise
    if not release:
        return
    version = release['version']
    key = f'{version} {release["assets"]["ubuntu"]["sha256"]}'
    if not saved['auto']:
        print(f'Version {version} is available. Automatic installation is off.')
        if saved['told'] != key:
            uc_record('available', f'Version {version} is available.')
            uc_notify('manager-available')
            uc_save(told=key)
        return
    if key in saved['held']:
        print(f'Version {version} was rolled back here. It is not installed again by itself; run update-center install.')
        return
    if saved['failed'] == key:
        print(f'Version {version} failed to install here before. It is not retried by itself; run update-center install.')
        return
    try:
        uc_apply(index, release, unattended=True)
    except UpdateWaiting as waiting:
        print(waiting)
        if saved['told'] != key:
            uc_record('waiting', str(waiting))
            uc_notify('manager-update-waiting')
            uc_save(told=key)


def uc_menu():
    items = (('Check for a new version', 'Looks only. Nothing is installed', ('check',)),
             ('Status', 'Your version and the choices you have made', ('status',)),
             ('Release notes', 'Read what changed', ('notes',)),
             ('Install the update', 'Shows it first and asks you to type INSTALL', ('install',)),
             ('Install a chosen version', 'The same, for a version you name', ('install', 'Version: ')),
             ('Install from a file', 'For a .zip you already have, with its signed index beside it', ('from', 'Path of the .zip file: ')),
             ('Channel', 'How early you want new versions', ('channel', 'stable, recommended, beta or alpha (Enter to show): ')),
             ('Daily check', 'Look for a new version every day at a time you pick', ('schedule', 'HH:MM or off (Enter to show): ')),
             ('Update with a server restart', 'Only for a version that needs one, once, at a time you approve', ('schedule-restart', 'Version (Enter to show): ', 'HH:MM: ')),
             ('Automatic installation', 'Off unless you turn it on. Never restarts a running server', ('auto', 'on or off (Enter to show): ')),
             ('Notifications', 'Get a message when a new version appears', ('notifications', 'on or off (Enter to show): ')),
             ('Roll back', 'Return to the version from before the last update', ('rollback',)),
             ('History', 'What the Update Center did and when', ('history',)),
             ('Diagnose', 'Details for when something is not working', ('diagnose',)))
    with uc_locked():
        uc_recover()
    while True:
        screen('UPDATE CENTER')
        print('This updates the management software. The Rust game is updated with: sudo rustctl update')
        print('New here? Choose 1. Nothing is installed until you type the confirmation it asks for.')
        for number, (label, explanation, _) in enumerate(items, 1):
            print(f'[{number:2}] {label}\n       {explanation}')
        choice = ask('Number, or Enter to go back: ')
        if choice in ('', '0', 'q', 'b'):
            return
        if choice not in map(str, range(1, len(items) + 1)):
            continue
        action, *prompts = items[int(choice) - 1][2]
        args = [value for value in (ask(prompt) for prompt in prompts) if value]
        try:
            uc_command((action, *args))
        except (ValueError, OSError, subprocess.SubprocessError) as error:
            print('Stopped:', error)
        except KeyboardInterrupt:
            print('Returned to the Update Center.')


def uc_command(args):
    action, rest = args[0], args[1:]
    optional = dict(notes=uc_notes, install=uc_install, channel=uc_channel, schedule=uc_schedule,
                    auto=lambda value=None: uc_switch('auto', 'Automatic installation', value),
                    notifications=lambda value=None: uc_switch('notifications', 'Notifications', value))
    plain = dict(check=uc_check, status=uc_status, rollback=uc_rollback, history=uc_history, diagnose=uc_diagnose,
                 scheduled=uc_scheduled, recover=lambda: None)
    plain['scheduled-restart'] = uc_scheduled_restart
    if action == 'schedule-restart' and len(rest) <= 2:
        work = lambda: uc_schedule_restart(*rest)
    elif action in optional and len(rest) <= 1:
        work = lambda: optional[action](*rest)
    elif action in plain and not rest:
        work = plain[action]
    elif action == 'from' and len(rest) == 1:
        work = lambda: uc_from(rest[0])
    else:
        raise ValueError(UC_USAGE)
    began = False
    try:
        with uc_locked():
            uc_recover()
            began = True
            work()
    except ValueError as error:
        if action == 'scheduled-restart' and not began:
            uc_restart_blocked(error)
        raise


def update_center(args):
    if args == ('health',):
        return uc_health_report()
    if args[:1] == ('migrate',):
        return uc_migrate(args[1:])
    require(os.getuid() == 0, 'Run sudo rustctl update-center')
    if not args:
        return uc_menu()
    return uc_command(tuple(args))


def process_ids(main):
    """The service's main process and its children: the game runs under the supervisor."""
    ids = [main]
    try:
        ids += Path(f'/proc/{int(main)}/task/{int(main)}/children').read_text().split()
    except (OSError, ValueError):
        pass
    return ids


def owns(main, row):
    return any(f'pid={pid},' in row for pid in process_ids(main))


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
                    if not private_line(line):
                        print(line.rstrip())
            finally:
                logs.terminate()
    elif action == 'status':
        dashboard(c)
        # Still fail, as before, when the service manager cannot be asked.
        properties(UNIT, 'ActiveState')
    elif action == 'finish':
        if c.get('launch', True):
            ready(c)
        if opt_in(f'Back up before each future launch? Copies accumulate unless you set {command()} retention'):
            SETTINGS.with_name('backup-before-start').touch()
        if sys.stdin.isatty() and opt_in('Enable daily 04:00 local backups? Requires a stopped server and free disk space'):
            run('systemctl', 'enable', '--now', BACKUP_UNIT + '.timer')
        if sys.stdin.isatty() and opt_in('Would you like to configure automatic server wipes?'):
            wipe_menu(c)
        print('Manual start is the default. Crash retries are limited to three restarts in ten minutes.')
        if opt_in('Start automatically at boot?'):
            run('systemctl', 'enable', UNIT)
        if c['ip'] != '127.0.0.1' and shutil.which('ufw') and 'Status: active' in run(
                'ufw', 'status', capture_output=True, text=True).stdout:
            if opt_in('Allow inbound game and query UDP in UFW?'):
                for key in ('port', 'queryport'):
                    run('ufw', 'allow', c[key] + '/udp')
        if sys.stdin.isatty() and not c.get('launch', True) and opt_in('Start now?'):
            control('start', c)
        completion(c)
    else:
        if action in ('stop', 'restart'):
            stop_server()
        if action in ('start', 'restart'):
            start_server(c)


def start_server(c, tries=180):
    require(unit_state(UNIT) != 'active', 'The server is already running. Use status, stop or restart.')
    conflicts(c)
    available(c)
    screen('SERVER START')
    quip()
    # The limit of three restarts in ten minutes is for crashes. A start asked for through the manager begins it
    # afresh, so that a few quick stops and starts do not leave the service failed.
    subprocess.run(['systemctl', 'reset-failed', UNIT], capture_output=True, timeout=30)
    run('systemctl', 'start', UNIT)
    try:
        ready(c, tries)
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
    action = 'map' if action in ('maps', 'seeds') else action
    if action == 'uninstall' and args == ('all',):
        require(os.getuid() == 0, 'Run with sudo.')
        require(not explicit, 'uninstall all removes every server, so leave out --instance.')
        os.environ.update(PATH='/usr/sbin:/usr/bin:/sbin:/bin', LC_ALL='C')
        return uninstall_all()
    if os.getuid() == 0:
        refuse_unfinished(action)
        if changes_server(action, args):
            require(take_over(), 'This server is in use by an update or another operation. Try again shortly.')
        if action == 'stop':
            cancel_countdown()
    if action == 'wizard' and len(args) == 1:
        return wizard(Path(args[0]))
    os.environ.update(PATH='/usr/sbin:/usr/bin:/sbin:/bin', LC_ALL='C')
    if action in ('stopped', 'alert') and not args:
        require(os.getuid() == 0, 'This is run by the service.')
        return stopped_hook() if action == 'stopped' else failure_alert()
    if action == 'update-center':
        return update_center(args)
    if action == 'instances' and not args:
        return show_instances()
    if action in ('about', 'help', 'handbook') and not args:
        return {'about': about, 'help': help_text, 'handbook': handbook}[action]()
    if action == 'appearance' and not args:
        require(os.getuid() == 0, 'Run sudo rustctl appearance')
        return appearance()
    if not args and action in ('', 'menu'):
        require(os.getuid() == 0, 'Run sudo rustctl')
        if not explicit and len(registered()) > 1:
            name = choose()
            if name is None:
                return
            select(name)
        return menu(load_settings())
    if action in MANAGE and len(args) == (0 if action == 'uninstall' else 1):
        require(os.getuid() == 0, 'Run with sudo.')
        return manage(action, args, explicit)
    if action == 'doctor' and not args:
        require(os.getuid() == 0, 'Run sudo rustctl doctor')
        require(NAME == 'default' or SETTINGS.parent.is_dir(), f'No instance named {NAME}. Run sudo rustctl instances.')
        return doctor()
    if action == 'support-report' and len(args) <= 1:
        require(os.getuid() == 0, 'Run sudo rustctl support-report')
        require(NAME == 'default' or SETTINGS.parent.is_dir(), f'No instance named {NAME}. Run sudo rustctl instances.')
        return support_report(*args)
    if action == 'config' and args == ('repair',):
        require(os.getuid() == 0, 'Run sudo rustctl config repair')
        # The settings file may be gone altogether, which is why this comes before the check below.
        require(NAME == 'default' or SETTINGS.parent.is_dir() or HOME.is_dir(),
                f'No instance named {NAME}. Run sudo rustctl instances.')
        return repair_settings()
    if action == 'notify':
        # Before the settings are read: a crash must be reported even when they are damaged.
        require(os.getuid() == 0, 'Run sudo rustctl notify')
        require(NAME == 'default' or SETTINGS.parent.is_dir(), f'No instance named {NAME}. Run sudo rustctl instances.')
        return notify_command(args)
    require(NAME == 'default' or SETTINGS.is_file(), f'No instance named {NAME}. Run sudo rustctl instances.'
            + (f' If its settings file is lost, run {command()} config repair.' if SETTINGS.parent.is_dir() else ''))
    c = load_settings()
    if not args and action == 'support':
        return visit(SUPPORT)
    if action in MODERATION:
        require(os.getuid() == 0, 'Run sudo rustctl ' + action)
        return moderate(action, args)
    if action in ('history', 'auto-update'):
        require(os.getuid() == 0, 'Run sudo rustctl ' + action)
        return (history_command if action == 'history' else auto_update_command)(args)
    if action == 'edit' and not args:
        require(os.getuid() == 0, 'Run sudo rustctl edit')
        return config_editor()
    if action in ('plugins', 'map', 'config', 'presets'):
        require(os.getuid() == 0, 'Run sudo rustctl ' + action)
        handlers = dict(plugins=plugins_command, map=map_command, config=config_command, presets=presets_command)
        return handlers[action](args)
    if not args and action == 'network':
        require(os.getuid() == 0, 'Run sudo rustctl network')
        return network(c)
    if action in ('start', 'stop', 'restart', 'status', 'logs', 'finish', 'startup', 'installed', 'schedule', 'launchers', 'wipes', 'due', 'retention', 'resume-pruning') and not args:
        require(os.getuid() == 0, 'Run sudo rustctl ' + action)
        if action in ('logs', 'status'):
            return control(action, c)
        with open(LOCK, 'a') as guard:
            try:
                fcntl.flock(guard, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                # The wipe has only this minute, so losing it to other maintenance is announced.
                if action == 'due' and known(lambda: wipe_due_now(c)):
                    notify('wipe-failed')
                raise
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
        if action == 'restore' and os.path.lexists(HOME / RESTORE_JOURNAL):
            args = ('undo',)
        elif action == 'restore':
            run('/usr/local/bin/rustctl', *prefix(), 'snapshots')
            args = (input('Snapshot ID: ').strip(),)
        else:
            args = (input('Reset map, blueprints or both: ').strip(),)
    exporting = action == 'export' and len(args) == 2
    importing = action == 'import' and len(args) == 1
    if exporting or importing or action == 'cleanup':
        require(os.getuid() == 0, 'Run with sudo.')
    if os.getuid() == 0:
        guard = open(LOCK, 'a')
        fcntl.flock(guard, fcntl.LOCK_EX | fcntl.LOCK_NB)
        state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                    capture_output=True, text=True).stdout.strip()
        if action == 'scheduled' and state != 'inactive':
            print('Skipped daily backup because server is not offline.')
            return
        if state == 'failed' and action == 'restore' and args == ('undo',):
            # A refused start of a half-restored server leaves the unit failed. A game still running keeps
            # its lock, which the undo checks.
            run('systemctl', 'reset-failed', UNIT)
            state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                        capture_output=True, text=True).stdout.strip()
        require(state != 'failed', f'The service failed and may not have saved. Read {command()} logs and check the world. '
                f'Make sure nothing is left running (pgrep -u {ACCOUNT} RustDedicated shows nothing), '
                f'then run: sudo systemctl reset-failed {UNIT}')
        require(state == 'inactive', 'Stop the service cleanly first.')
        if action == 'scheduled' and not args and webhook():
            return scheduled_backup(c)
    if exporting or importing:
        return transfer_action(c, action, args)
    if action == 'wipe' and len(args) == 1 and os.getuid() == 0:
        step = rotation_step(c, args[0])
        if step:
            return wipe_and_rotate(c, args[0], step)
    offline(c, action, args)


def offline(c, action, args, approved=False, incoming=None):
    account = pwd.getpwnam(ACCOUNT)
    drop_privileges(account)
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
        if action in ('admins', 'wipe', 'remove', 'admin', 'backup', 'restore', 'verify', 'update', 'rollback',
                      'cleanup', 'framework', 'revert'):
            require((HOME / 'configured').is_file(), 'Incomplete installation.')
        if action == 'serve' and not args:
            os.chdir(GAME)
            serve(c, lock)
        elif action == 'download' and not args:
            download(c)
        elif action == 'revert' and not args and approved:
            revert_update(c)
        elif action in ('update', 'rollback') and not args:
            screen(action.upper(), danger=action == 'rollback', art=WORKBENCH)
            update(c, rollback=action == 'rollback', approved=approved)
        elif action == 'framework' and len(args) <= 1:
            screen('PLUGIN FRAMEWORK', art=WORKBENCH)
            choice = args[0].lower() if args else choose_framework()
            if choice:
                update(c, switch=choice)
        elif action == 'check' and not args:
            check_build(c)
        elif action in ('backup', 'scheduled') and not args:
            screen('BACKUP', art=SUPPLY_CACHE)
            backup(identity, prune=True)
        elif action == 'verify' and len(args) == 1:
            verify(identity, args[0])
            print('Snapshot verified.')
        elif action == 'restore' and args == ('undo',):
            require(os.path.lexists(HOME / RESTORE_JOURNAL), 'There is no unfinished restore.')
            print('A restore was cut off, so this server may be half restored. This puts back the files from '
                  'before it. Afterwards you can restore the backup again.')
            confirm(f'UNDO RESTORE {identity}')
            undo_restore()
            print('The files from before the restore are back.')
        elif action == 'restore' and len(args) == 1:
            screen('RESTORE A BACKUP', danger=True, art=SUPPLY_CACHE)
            say('DANGER', 'The world, player data, admin list and server.cfg in this save folder are replaced '
                'by the chosen backup.', 'danger')
            say('INFO', f'Server name, map settings and ports stay as they are in {SETTINGS.parent}.', 'info')
            restore(identity, args[0])
        elif action == 'cleanup' and not args:
            screen('REMOVE OLD VERSION COPIES', danger=True, art=WORKBENCH)
            cleanup(identity)
        elif action == 'snapshots' and not args:
            snapshot_list()
        elif action == 'admins' and not args:
            roles(identity)
        elif action == 'remove' and len(args) == 1:
            roles(identity, args[0])
        elif action == 'wipe' and len(args) == 1:
            screen('WORLD WIPE', danger=True, art=WARNING_BOARD)
            say('DANGER', 'Players lose what this wipe resets. A verified backup is made before anything changes.', 'danger')
            wipe(c, args[0], approved, incoming)
        elif action == 'admin' and len(args) == 2:
            add_admin(GAME / 'server' / identity / 'cfg', *args)
        else:
            sys.exit('Usage: rustctl [--instance NAME] instances|start|stop|restart|status|logs|update|rollback|'
                     'backup|retention|resume-pruning|verify ID|restore ID|export ID DIRECTORY|import FOLDER|admin ROLE ID|'
                     'cleanup|doctor|network|support-report [DIRECTORY]|rename NAME|clone NAME|archive DIRECTORY|'
                     'framework [oxide|carbon|vanilla]|plugins [disable NAME|enable NAME|migrate]|'
                     'config [show|set|reset|history|restore|repair|save|load|saved|delete]|presets [NAME]|'
                     'map [LINK|procedural|list|save|use|random|rotation|forget]|'
                     'uninstall|players|say TEXT|kick ID|ban ID|unban ID|console COMMAND|appearance|about|help|handbook|'
                     'history [on|off|health on|health off]|auto-update [on|off|status]|notify [set|test|off]|'
                     'restore undo|update-center')


if __name__ == '__main__':
    try:
        main(*sys.argv[1:])
    except BlockingIOError:
        sys.exit('Another management operation is in progress. Retry after it finishes.')
    except (ValueError, OSError, subprocess.SubprocessError, EOFError, KeyError) as error:
        sys.exit(f'Stopped: {error} See ubuntu/README.md.')
