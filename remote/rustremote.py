#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
"""Maintain Rust servers that live somewhere else, from this computer.

Profiles name a place and what it allows. Nothing here installs software on the remote side, opens RCON, or
turns off any check that SSH or HTTPS make by themselves. See docs/REMOTE.md.
"""
import base64
import codecs
import contextlib
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import ssl
import stat
import subprocess
import sys
import tempfile
import time
import types
import urllib.error
import urllib.parse
import urllib.request

HOME = Path(os.environ.get('RUST_REMOTE_HOME') or Path.home() / '.config' / 'rust-server-installer')
TYPES = ('ssh-linux', 'ssh-windows', 'pterodactyl', 'sftp', 'amp')

# What each kind of profile can do. Anything else is refused with a reason, never attempted.
# SSH profiles pass the word on to the manager installed there, which asks its own questions.
CAPABILITIES = {
    'ssh-linux': {'status', 'start', 'stop', 'restart', 'logs', 'backup', 'snapshots', 'verify', 'check', 'update',
                  'doctor', 'network', 'players', 'cleanup', 'wipe', 'restore', 'config', 'map', 'plugins', 'framework'},
    'ssh-windows': {'status', 'start', 'stop', 'restart', 'logs', 'backup', 'snapshots', 'verify', 'check', 'update',
                    'doctor', 'network', 'players', 'cleanup', 'wipe', 'restore', 'config', 'map', 'plugins', 'framework'},
    'pterodactyl': {'status', 'start', 'stop', 'restart', 'console', 'backups', 'backup', 'plugins', 'plugin-put', 'plugin-delete',
                    'files', 'download', 'upload', 'backup-download', 'backup-restore'},
    'sftp': {'files', 'download', 'upload', 'plugins', 'plugin-put', 'plugin-delete'},
    'amp': {'status', 'start', 'stop', 'restart', 'console', 'backup', 'backups'},
}
# Every profile can also be asked what it can do, and what became of a change whose outcome is unknown.
LOOKS = ('capabilities', 'recheck')
for actions in CAPABILITIES.values():
    actions.update(LOOKS)
HINT = {
    'pterodactyl': 'The panel decides what can be done here. Use your host\'s control panel for the rest.',
    'ssh-linux': 'That is not a command of the manager on the server.',
    'ssh-windows': 'That is not a command of the manager on the server.',
    'amp': 'AMP is used here only for status, start, stop, restart, console, backup and backups. Use AMP itself for the rest.',
    'sftp': 'A host that only gives file access cannot start, stop or run anything. Use its own control panel for that.',
}
# Profiles that never run a command over there: every change asks for a typed phrase here instead.
NO_SHELL = ('pterodactyl', 'sftp', 'amp')
AMPUSER = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_.@-]{0,63}')
AMPINSTANCE = re.compile(r'[A-Za-z0-9][A-Za-z0-9-]{0,63}')
# AMP's state numbers, as published for its API. Any other number is shown as it is.
AMP_STATES = {0: 'Stopped', 5: 'Pre-start', 7: 'Configuring', 10: 'Starting', 20: 'Ready', 30: 'Restarting', 40: 'Stopping',
              45: 'Preparing for sleep', 50: 'Sleeping', 60: 'Waiting', 70: 'Installing', 75: 'Updating', 80: 'Awaiting input',
              100: 'Failed', 200: 'Suspended', 250: 'Maintenance', 999: 'Indeterminate'}
NAME = re.compile(r'[a-z]([a-z0-9-]{0,22}[a-z0-9])?')
HOST = re.compile(r'[A-Za-z0-9][A-Za-z0-9.-]{0,252}')
USER = re.compile(r'[a-z_][a-z0-9_-]{0,31}')
WINUSER = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_.@\\-]{0,63}')
RESERVED = {'list', 'add', 'remove', 'key', 'setup', 'menu'}
WORD = re.compile(r'[A-Za-z0-9][A-Za-z0-9._-]{0,63}')
WINPATH = re.compile(r'[A-Za-z]:(\\[A-Za-z0-9_.-]([A-Za-z0-9 _.-]{0,100}[A-Za-z0-9_.-])?){1,10}')
SERVER = re.compile(r'[a-z0-9]{8}')
KEY = re.compile(r'ptlc_[A-Za-z0-9]{20,80}')
PLUGIN = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_-]{0,63}\.cs')
PLUGIN_FOLDER = {'oxide': '/oxide/plugins', 'carbon': '/carbon/plugins'}
PLUGIN_LIMIT = 1 << 20
SFTPUSER = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}')
LISTING = re.compile(r'([-dl])\S{9}[+.@]?\s+(?:\d+|\?)\s+\S+\s+\S+\s+(\d+)\s+\w{3}\s+\d+\s+[\d:]+\s+(.*)')
UUID = re.compile(r'[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}')
PART = re.compile(r'[A-Za-z0-9._-]{1,100}')
FILE_LIMIT = 64 << 20
BACKUP_LIMIT = 4 << 30
PANEL_UPLOAD_LIMIT = 1 << 20


def require(ok, message):
    if not ok:
        raise ValueError(message)


def program(name, windows=None, paths=None):
    """What to start for ssh or sftp. Windows would take one from the current folder first, so it is found on PATH only."""
    if not (os.name == 'nt' if windows is None else windows):
        return name
    for folder in (os.environ.get('PATH', '') if paths is None else paths).split(os.pathsep):
        folder = folder.strip('"')
        if os.path.isabs(folder) and os.path.isfile(os.path.join(folder, name + '.exe')):
            return os.path.join(folder, name + '.exe')
    raise ValueError(f'The OpenSSH client ({name}) is not installed, or its folder is not on PATH.')


def printable(text):
    return ''.join(ch for ch in str(text) if ch.isprintable())


ODD_ANSWER = 'The panel answered in a form not understood.'


def number(value):
    """A count from a panel, or a refusal."""
    require(type(value) is int and 0 <= value < 1 << 63, ODD_ANSWER)
    return value


def listed(value):
    """The attribute records of a panel listing, or a refusal."""
    rows = value.get('data', []) if isinstance(value, dict) else None
    require(isinstance(rows, list) and all(isinstance(row, dict) and isinstance(row.get('attributes'), dict) for row in rows), ODD_ANSWER)
    return [row['attributes'] for row in rows]


# Storage. The folder and every file in it can be read only by this account.

def private_folder(path):
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    if os.name == 'posix':
        require(not path.is_symlink() and path.stat().st_uid == os.getuid(), f'{path} is not your own folder.')
        path.chmod(0o700)
    return path


def write_private(path, data):
    private_folder(path.parent)
    temporary = path.with_name(path.name + f'.{os.getpid()}.tmp')
    descriptor = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(descriptor, 'wb') as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    except BaseException:
        temporary.unlink(missing_ok=True)
        raise


def load():
    file = HOME / 'remote.json'
    if not file.is_file():
        return {}
    value = json.loads(file.read_text(encoding='utf-8'))
    require(isinstance(value, dict), 'The profile file cannot be read.')
    return value


def save(profiles):
    write_private(HOME / 'remote.json', json.dumps(profiles, indent=2, sort_keys=True).encode())


def audit(profile, action, outcome):
    """One line per attempt. Never a secret, a file's content or a console line."""
    private_folder(HOME)
    line = json.dumps(dict(time=time.strftime('%Y-%m-%dT%H:%M:%S%z'), profile=profile, action=action, outcome=outcome))
    descriptor = os.open(HOME / 'remote-audit.log', os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(descriptor, 'a', encoding='utf-8') as stream:
        stream.write(line + '\n')


# A change is noted before it is sent and the note is dropped when its outcome is known. A ConnectionError, an
# interruption or a killed client leaves it: the change may have happened. A ValueError is a definite refusal.

def pending():
    file = HOME / 'remote-pending.json'
    if not file.is_file():
        return {}
    value = json.loads(file.read_text(encoding='utf-8'))
    require(isinstance(value, dict), 'The note of unfinished changes cannot be read.')
    return value


def set_pending(name, record):
    value = pending()
    if record is None and name not in value:
        return
    value.pop(name, None)
    if record is not None:
        value[name] = record
    write_private(HOME / 'remote-pending.json', json.dumps(value, indent=2, sort_keys=True).encode())


@contextlib.contextmanager
def changing(name, action, **detail):
    earlier = pending().get(name)
    set_pending(name, dict(action=action, time=int(time.time()), **detail))
    try:
        yield
    except ValueError:
        set_pending(name, earlier)
        raise
    set_pending(name, None)


# Profiles.

def panel_address(fields):
    parsed = urllib.parse.urlsplit(fields.get('url', ''))
    require(parsed.scheme == 'https' and parsed.hostname and HOST.fullmatch(parsed.hostname) and not parsed.username
            and parsed.path in ('', '/') and not parsed.query and not parsed.fragment,
            'The panel address must be a plain https address such as https://panel.example.com')
    return f'https://{parsed.hostname}' + (f':{parsed.port}' if parsed.port else '')


def check_profile(kind, fields):
    require(kind in TYPES, f'The type must be one of: {", ".join(TYPES)}.')
    out = dict(type=kind)
    if kind == 'amp':
        out['url'] = panel_address(fields)
        require(AMPUSER.fullmatch(fields.get('user', '')), 'Give the AMP account name to sign in as.')
        out['user'] = fields['user']
        instance = fields.get('instance', '')
        require(not instance or AMPINSTANCE.fullmatch(instance),
                'The instance is the id AMP shows for the server, letters, digits and hyphens. Leave it empty for a panel of one server.')
        out['instance'] = instance
        return out
    if kind == 'pterodactyl':
        out['url'] = panel_address(fields)
        require(SERVER.fullmatch(fields.get('server', '')), 'The server ID is the 8 letters and digits in the panel address.')
        out['server'] = fields['server']
        out['framework'] = fields.get('framework') or 'oxide'
        require(out['framework'] in PLUGIN_FOLDER, 'The framework is oxide or carbon.')
        return out
    require(HOST.fullmatch(fields.get('host', '')), 'Give the host name or address, without spaces.')
    require((WINUSER if kind == 'ssh-windows' else SFTPUSER if kind == 'sftp' else USER).fullmatch(fields.get('user', '')),
            'Give the account name to sign in as.')
    port = str(fields.get('port') or '22')
    require(port.isdigit() and 1 <= int(port) <= 65535, 'The port must be from 1 to 65535.')
    out.update(host=fields['host'], user=fields['user'], port=int(port))
    if kind == 'sftp':
        out['root'] = remote_path(fields.get('root', '') or '/')
        out['framework'] = fields.get('framework') or 'oxide'
        require(out['framework'] in PLUGIN_FOLDER, 'The framework is oxide or carbon.')
    elif kind == 'ssh-linux':
        instance = fields.get('instance', '') or 'default'
        require(instance == 'default' or NAME.fullmatch(instance),
                'The instance is default, or the name given to an added server.')
        out['instance'] = instance
    else:
        root = fields.get('root', '')
        require(WINPATH.fullmatch(root) and not {'.', '..'} & set(root.split('\\')[1:]),
                'Give the server folder, such as C:\\Users\\you\\AppData\\Local\\RustServer')
        out['root'] = root
    return out


def add(name, kind, fields):
    require(NAME.fullmatch(name) and name not in RESERVED,
            'A profile name is lowercase letters, digits and hyphens, starting with a letter. list, add, remove, key and setup are taken.')
    profiles = load()
    require(name not in profiles, f'A profile named {name} already exists.')
    profiles[name] = check_profile(kind, fields)
    save(profiles)


def remove(name):
    profiles = load()
    require(name in profiles, f'No profile named {name}.')
    del profiles[name]
    save(profiles)
    set_pending(name, None)
    (HOME / 'keys' / name).unlink(missing_ok=True)


def store_key(name, key):
    require(name in load(), f'No profile named {name}. Add it first.')
    require(load()[name]['type'] == 'pterodactyl', 'Only panel profiles use a key.')
    require(KEY.fullmatch(key), 'That does not look like a panel client key. It starts with ptlc_.')
    write_private(HOME / 'keys' / name, key.encode())


def read_key(name):
    file = HOME / 'keys' / name
    require(file.is_file(), f'No key is stored for {name}. Run: remote key {name}')
    require(os.name != 'posix' or file.stat().st_mode & 0o077 == 0, f'The key file {file} can be read by others. Store the key again.')
    key = file.read_text(encoding='ascii').strip()
    require(KEY.fullmatch(key), 'The stored key is damaged. Store it again.')
    return key


# SSH. The remote side's own manager asks its own questions, so the session is interactive.

def remote_words(profile, words):
    """The command line to run over there, built from checked pieces only."""
    for word in words:
        # Windows manager options such as -Snapshot name their value. On Linux only plain words are passed.
        require(WORD.fullmatch(word) or (profile['type'] == 'ssh-windows' and re.fullmatch('-[A-Za-z]{2,20}', word)),
                f'Unexpected word: {printable(word)}')
    if profile['type'] == 'ssh-linux':
        return ' '.join(['sudo', 'rustctl', *(['--instance', profile['instance']] if profile['instance'] != 'default' else []),
                         *words])
    manager = profile['root'] + '\\management\\Manage-RustServer.ps1'
    action, rest = words[0], words[1:]
    return (f'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{manager}" {action} -InstallRoot "{profile["root"]}"'
            + ''.join(f' {word}' for word in rest))


# The other computer is never handed this computer's SSH keys or screen.
NO_FORWARDING = ('-o', 'ForwardAgent=no', '-o', 'ForwardX11=no')


def ssh_command(profile, words):
    return [program('ssh'), '-t', *NO_FORWARDING, '-o', 'ConnectTimeout=15', '-o', 'BatchMode=no', '-p', str(profile['port']),
            '-l', profile['user'], '--', profile['host'], remote_words(profile, words)]


class Screen:
    """What the other computer prints, without what could drive this terminal beyond drawing text. Newlines, tabs,
    carriage returns, backspaces, colours, cursor movement and erasing stay (a Windows host draws with them);
    titles, clipboard writes, questions the terminal would answer and other control characters go."""
    SAFE = r'\x1b\[(?:[0-9;]*[A-HJKXdfmsu]|\?25[hl])'
    SEQUENCE = re.compile(r'\x1b(\[[0-?]*[ -/]*[@-~]|[\]P^_X][^\x07\x1b\n]*(?:\x07|\x1b\\)|[ -/]+[0-~]|[^\[\]P^_X\r\n])')
    # A title or other string that never ends must not hold back what follows: it ends at a newline.
    PARTIAL = re.compile(r'\x1b(\[[0-?]*[ -/]*|[\]P^_X][^\x07\x1b\n]*\x1b?|[ -/]*)?\Z')
    CONTROL = re.compile(r'\x1b(?!' + SAFE[4:] + r')|[\x00-\x07\x0b\x0c\x0e-\x1a\x1c-\x1f\x7f-\x9f\u200e\u200f\u202a-\u202e\u2066-\u2069]')

    def __init__(self):
        self.held = ''

    def clean(self, text):
        text, self.held = self.held + text, ''
        partial = self.PARTIAL.search(text)
        if partial and len(partial[0]) <= 256:
            # A sequence may be cut between two reads. A longer one is not waited for.
            text, self.held = text[:partial.start()], partial[0]
        text = self.SEQUENCE.sub(lambda m: m[0] if re.fullmatch(self.SAFE, m[0]) else '', text)
        return self.CONTROL.sub('', text)


UNFILTERED = 'Note: on Windows, what the other computer prints is shown as it is, without filtering.'


def relayed_ssh(command):
    """Run ssh with the keyboard as it is and its output passed through Screen as it arrives.

    On Windows ssh keeps the console itself: it takes the window size from its output, which a relay would hide."""
    if os.name == 'nt':
        print(UNFILTERED, flush=True)
        return subprocess.run(command)
    screen, decoder = Screen(), codecs.getincrementaldecoder('utf-8')('replace')
    sys.stdout.flush()
    with subprocess.Popen(command, stdout=subprocess.PIPE) as process:
        for block in iter(lambda: process.stdout.read1(4096), b''):
            text = screen.clean(decoder.decode(block))
            binary = getattr(sys.stdout, 'buffer', None)
            if binary:
                binary.write(text.encode('utf-8'))
            else:
                sys.stdout.write(text)
            sys.stdout.flush()
    return types.SimpleNamespace(returncode=process.returncode)


# Pterodactyl client API over https. Keys are sent only to the panel's own address; redirects are refused.

class Refuse(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        raise urllib.error.URLError('The panel redirected the request. Nothing was sent on.')


def panel_request(profile, name, method, path, body=None, raw=None):
    request = urllib.request.Request(
        profile['url'] + '/api/client' + path, method=method,
        data=raw if raw is not None else None if body is None else json.dumps(body).encode(),
        headers={'Authorization': 'Bearer ' + read_key(name), 'Accept': 'Application/vnd.pterodactyl.v1+json',
                 'Content-Type': 'text/plain' if raw is not None else 'application/json',
                 'User-Agent': 'rust-server-installer-remote'})
    opener = urllib.request.build_opener(Refuse, urllib.request.HTTPSHandler(context=ssl.create_default_context()))
    try:
        with opener.open(request, timeout=30) as response:
            data = response.read(4 << 20)
    except urllib.error.HTTPError as error:
        unsure = method != 'GET' and (error.code >= 500 or error.code == 408)
        raise (ConnectionError if unsure else ValueError)(
            f'The panel answered {error.code}. ' + ('Check the key and its rights.' if error.code in (401, 403) else
                                                    'Nothing was changed.' if error.code == 404 else
                                                    'The change may still have happened. Check status.' if unsure else '')) from None
    except (urllib.error.URLError, OSError, http.client.HTTPException) as error:
        raise ConnectionError(f'The panel could not be reached: {printable(getattr(error, "reason", error))}'
                              + ('' if method == 'GET' else ' The change may still have happened. Check status.')) from None
    try:
        return json.loads(data) if data else {}
    except ValueError:
        if method == 'GET':
            raise ValueError(ODD_ANSWER) from None
        raise ConnectionError(ODD_ANSWER + ' The change may still have happened. Check status.') from None


def checked_plugin_file(words):
    """(bytes, SHA-256, plain name) of one ordinary UTF-8 .cs file of up to 1 MiB, read once."""
    require(len(words) == 1, 'Usage: plugin-put FILE.cs')
    path = Path(words[0])
    require(PLUGIN.fullmatch(path.name), 'A plugin file has a plain name ending in .cs, for example MyPlugin.cs')
    try:
        info = os.lstat(path)
    except OSError:
        raise ValueError('That file cannot be read.') from None
    require(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= PLUGIN_LIMIT, 'Give an ordinary file of up to 1 MiB.')
    data = path.read_bytes()
    require(len(data) == info.st_size, 'The file changed while it was read. Try again.')
    try:
        data.decode('utf-8')
    except UnicodeDecodeError:
        raise ValueError('A plugin file is plain text in UTF-8.') from None
    return data, hashlib.sha256(data).hexdigest(), path.name


def checked_upload(words, limit):
    """(bytes, SHA-256, remote path) for upload LOCAL-FILE /remote/path. The local file is read once."""
    require(len(words) == 2, 'Usage: upload LOCAL-FILE /remote/path/name')
    path = remote_path(words[1])
    last = path.rsplit('/', 1)[1]
    require(last and not last.startswith(('.', '-')) and not last.endswith(('.', ' ')) and not words[1].endswith('/'),
            'Name the file to write. Names that start with a dot or a hyphen, or end with a dot, are not written.')
    local = Path(words[0])
    try:
        info = os.lstat(local)
    except OSError:
        raise ValueError('That file cannot be read.') from None
    require(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= limit,
            f'Give an ordinary file, not empty, of up to {limit >> 20} MiB.')
    data = local.read_bytes()
    require(len(data) == info.st_size, 'The file changed while it was read. Try again.')
    return data, hashlib.sha256(data).hexdigest(), path


def uploaded(data, digest, path, saved):
    before = (f'The file that was there is saved as {saved}\nTo put it back: upload that file {path}' if saved
              else 'There was no file of that name before.')
    return (f'Sent {len(data)} bytes, SHA-256 {digest}, to {path}.\n{before}\n'
            'A running server may not read the change until it restarts, and may write over it.')


def panel_plugins(profile, name, action, words):
    """Plugin files in the one folder of the chosen framework. Only .cs files with plain names are ever touched."""
    server = f'/servers/{profile["server"]}'
    folder = PLUGIN_FOLDER[profile.get('framework', 'oxide')]
    if action == 'plugins':
        require(not words, 'Usage: plugins')
        value = panel_request(profile, name, 'GET', f'{server}/files/list?directory=' + urllib.parse.quote(folder, safe=''))
        rows = listed(value)
        shown = [f'{printable(row.get("name"))} | {number(row.get("size"))} bytes' for row in rows
                 if row.get('is_file') and PLUGIN.fullmatch(str(row.get('name', '')))]
        return '\n'.join(shown) or f'No plugin files in {folder}.'
    if action == 'plugin-delete':
        require(len(words) == 1 and PLUGIN.fullmatch(words[0]), 'Usage: plugin-delete NAME.cs')
        with changing(name, action, path=f'{folder}/{words[0]}'):
            panel_request(profile, name, 'POST', f'{server}/files/delete', {'root': folder, 'files': [words[0]]})
        return f'Asked the panel to delete {words[0]} from {folder}. Check with: plugins'
    data, digest, plain = checked_plugin_file(words)
    with changing(name, action, path=f'{folder}/{plain}', size=len(data), sha256=digest):
        panel_request(profile, name, 'POST', f'{server}/files/write?file=' + urllib.parse.quote(f'{folder}/{plain}', safe=''), raw=data)
    return (f'Sent {plain}, {len(data)} bytes, SHA-256 {digest}, to {folder}. '
            'A plugin is a program that runs inside the game server: only use ones you trust. Check with: plugins')


def remote_path(text):
    """A folder or file on the server: absolute, plain parts, no dots-only parts."""
    require(len(text) <= 300 and text.startswith('/') and not text.endswith('//'), 'Give a path that starts with /, for example /server/rust/cfg')
    parts = [part for part in text.split('/') if part]
    require(all(PART.fullmatch(part) and part not in ('.', '..') for part in parts),
            'A path has plain parts of letters, digits, . _ and - only, and no .. part.')
    return '/' + '/'.join(parts)


def fetch_signed(url, limit, folder, filename):
    """Save what a one-time https address returns, never overwriting, never following a redirect, never sending the key.

    Returns (path, bytes, SHA-256, whether the host said the length, so that a cut-off file would have been noticed)."""
    parts = urllib.parse.urlsplit(url)
    require(parts.scheme == 'https' and parts.hostname and not parts.username and not parts.password,
            'The panel gave a download address that is not plain https. Nothing was fetched.')
    request = urllib.request.Request(url, headers={'User-Agent': 'rust-server-installer-remote'})
    opener = urllib.request.build_opener(Refuse, urllib.request.HTTPSHandler(context=ssl.create_default_context()))
    private_folder(folder)
    # A name no other download can share, so cleanup can only ever remove a file this call created.
    target = folder / (time.strftime('%Y%m%d-%H%M%S-') + secrets.token_hex(3) + '-' + filename)
    digest, size, created = hashlib.sha256(), 0, False
    try:
        with opener.open(request, timeout=60) as response:
            declared = response.headers.get('Content-Length')
            require(not declared or int(declared) <= limit, 'The file is larger than this client takes. Nothing was saved.')
            descriptor = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            created = True
            with os.fdopen(descriptor, 'wb') as stream:
                while True:
                    block = response.read(1 << 20)
                    if not block:
                        break
                    size += len(block)
                    require(size <= limit, 'The file is larger than this client takes. Nothing was saved.')
                    digest.update(block)
                    stream.write(block)
                stream.flush()
                os.fsync(stream.fileno())
                # A connection that drops early ends the reading without an error.
                require(not declared or size == int(declared), 'The download stopped early. Nothing was kept.')
    except BaseException as error:
        if created:
            target.unlink(missing_ok=True)
        if isinstance(error, (urllib.error.URLError, OSError, http.client.HTTPException)) and not isinstance(error, FileExistsError):
            raise ConnectionError(f'The download failed: {printable(getattr(error, "reason", error))}. Nothing was kept.') from None
        raise
    return target, size, digest.hexdigest(), bool(declared)


UNCHECKED = '\nThe host did not say how long the file is, so whether it is complete could not be checked.'


def panel_files(profile, name, action, words):
    """Look at files and backups on the host, fetch them to this computer, send one file or restore a backup."""
    server = f'/servers/{profile["server"]}'
    folder = HOME / 'downloads' / name
    if action == 'files':
        require(len(words) <= 1, 'Usage: files [FOLDER]')
        directory = remote_path(words[0]) if words else '/'
        value = panel_request(profile, name, 'GET', f'{server}/files/list?directory=' + urllib.parse.quote(directory, safe=''))
        return '\n'.join(f'{printable(row.get("name"))}{"" if row.get("is_file") else "/"} | {number(row.get("size", 0))} bytes'
                         for row in listed(value)) or f'Nothing in {directory}.'
    if action == 'download':
        require(len(words) == 1, 'Usage: download FILE')
        path = remote_path(words[0])
        require(path != '/', 'Name a file, not the top folder.')
        link = panel_request(profile, name, 'GET', f'{server}/files/download?file=' + urllib.parse.quote(path, safe=''))
        target, size, digest, whole = fetch_signed(link['attributes']['url'], FILE_LIMIT, folder, path.rsplit('/', 1)[1])
        return f'Saved {size} bytes to {target}\nSHA-256 {digest}' + ('' if whole else UNCHECKED)
    if action == 'upload':
        data, digest, path = checked_upload(words, PANEL_UPLOAD_LIMIT)
        parent, last = path.rsplit('/', 1)
        value = panel_request(profile, name, 'GET', f'{server}/files/list?directory=' + urllib.parse.quote(parent or '/', safe=''))
        found = [row for row in listed(value) if row.get('name') == last]
        saved = None
        if found:
            require(found[0].get('is_file') and not found[0].get('is_symlink'), 'That is not an ordinary file. Nothing was sent.')
            expected = number(found[0].get('size'))
            require(expected <= FILE_LIMIT, 'The file there is too large to keep a copy of, so it is not replaced.')
            link = panel_request(profile, name, 'GET', f'{server}/files/download?file=' + urllib.parse.quote(path, safe=''))
            saved, got = fetch_signed(link['attributes']['url'], FILE_LIMIT, folder, last)[:2]
            require(got == expected, f'The copy in {saved} is not the size the panel lists. Nothing was sent.')
        with keeping(saved), changing(name, action, path=path, size=len(data), sha256=digest, saved=str(saved or '')):
            panel_request(profile, name, 'POST', f'{server}/files/write?file=' + urllib.parse.quote(path, safe=''), raw=data)
        return uploaded(data, digest, path, saved)
    require(len(words) == 1 and UUID.fullmatch(words[0]), f'Usage: {action} BACKUP-ID (the long id shown by: backups)')
    if action == 'backup-download':
        link = panel_request(profile, name, 'GET', f'{server}/backups/{words[0]}/download')
        target, size, digest, whole = fetch_signed(link['attributes']['url'], BACKUP_LIMIT, folder, f'backup-{words[0]}.tar.gz')
        return (f'Saved {size} bytes to {target}\nSHA-256 {digest}\nA backup copy on this computer is only as private as this folder.'
                + ('' if whole else UNCHECKED))
    # Never asks the panel to delete the existing files first; files not in the backup stay.
    with changing(name, action, id=words[0]):
        panel_request(profile, name, 'POST', f'{server}/backups/{words[0]}/restore', {'truncate': False})
    return ('Restore requested. The panel needs the server stopped, replaces files with the backup\'s versions and keeps files '
            'that are not in it. Watch the result with: status')


def watched_run(arguments, input, cwd=None, timeout=300, **options):
    """subprocess.run for sftp that stops a download as soon as it grows past the limit."""
    got = re.fullmatch(r'get "[^"]*" "([^"]*)"\n', input)
    if not got:
        return subprocess.run(arguments, input=input, cwd=cwd, timeout=timeout, **options)
    target = Path(cwd, got.group(1))
    process = subprocess.Popen(arguments, cwd=cwd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    deadline, pending = time.monotonic() + timeout, input
    try:
        while True:
            try:
                out, err = process.communicate(pending, timeout=0.2)
                return subprocess.CompletedProcess(arguments, process.returncode, out, err)
            except subprocess.TimeoutExpired:
                pending = None
                require(not target.exists() or target.stat().st_size <= FILE_LIMIT,
                        'The file is larger than this client takes. Nothing was saved.')
                if time.monotonic() > deadline:
                    raise
    finally:
        if process.poll() is None:
            # terminate lets sftp stop its ssh child; never wait without a limit.
            for stop in (process.terminate, process.kill):
                stop()
                try:
                    process.communicate(timeout=10)
                    break
                except subprocess.TimeoutExpired:
                    pass


def sftp_run(profile, commands, folder=None, runner=None):
    """Run file commands over OpenSSH's sftp with a key, a known host key and a batch from this program only."""
    arguments = [program('sftp'), '-b', '-', '-P', str(profile['port']), '-o', 'StrictHostKeyChecking=yes', '-o', 'ConnectTimeout=20', *NO_FORWARDING,
                 '--', f'{profile["user"]}@{profile["host"]}']
    try:
        done = (runner or watched_run)(arguments, input=''.join(line + '\n' for line in commands), capture_output=True, text=True,
                      timeout=300, cwd=folder)
    except FileNotFoundError:
        raise ValueError('The OpenSSH client (sftp) is not installed.') from None
    except subprocess.TimeoutExpired:
        raise ConnectionError('The host did not finish in time. What happened there is not known.') from None
    if done.returncode != 0:
        detail = printable((done.stderr or '').strip().splitlines()[-1]) if (done.stderr or '').strip() else ''
        raise ConnectionError('The file connection failed or was refused'
                              + (f': {detail}' if detail else '') + '. Connect once by hand with sftp so that the host key is known, and use an SSH key.')
    return done.stdout or ''


def sftp_join(profile, path):
    return ('' if profile['root'] == '/' else profile['root']) + path


def listing_lines(text):
    """The lines of a listing, without sftp's echo of the command."""
    return [line for line in text.split('\n') if line.strip() and not line.startswith('sftp> ')]


def sftp_entries(text):
    return [(m.group(1), int(m.group(2)), m.group(3)) for m in map(LISTING.fullmatch, listing_lines(text)) if m]


def unread_note(text, rows):
    unread = len(listing_lines(text)) - len(rows)
    return f'\n{unread} line(s) of the listing were not understood and are not shown.' if unread else ''


def existing_size(profile, path, run_sftp):
    """The size of the ordinary file that upload would replace, or None when the host says nothing is there.

    Anything that cannot be told for certain is refused, so that a file is never replaced without a copy."""
    parent, last = path.rsplit('/', 1)
    listing = run_sftp(profile, [f'ls -l "{sftp_join(profile, parent or "/")}"'])
    rows = sftp_entries(listing)
    require(len(rows) == len(listing_lines(listing)), 'The host lists that folder in a form not understood. Nothing was sent.')
    names = [(row[0], row[1], (row[2].split(' -> ')[0] if row[0] == 'l' else row[2]).rsplit('/', 1)[-1]) for row in rows]
    # Some hosts treat names that differ in case, or by a dot or space at the end, as the same file.
    near = [entry for entry in names if entry[2].rstrip(' .').casefold() == last.casefold()]
    require(len(near) <= 1 and all(entry[2] == last for entry in near),
            'The folder has a name that differs from yours only in case or at the end. Use the exact name. Nothing was sent.')
    full = sftp_join(profile, path)
    try:
        probe = run_sftp(profile, [f'ls -l "{full}"'])
    except ConnectionError as error:
        if not near and (f'"{full}" not found' in str(error)):
            return None
        raise ConnectionError(f'{error} Nothing was sent.') from None
    exact = sftp_entries(probe)
    require(near and near[0][0] == '-' and len(listing_lines(probe)) == 1 and len(exact) == 1 and exact[0][0] == '-',
            'What is at that path is not an ordinary file, or cannot be read. Nothing was sent.')
    return max(near[0][1], exact[0][1])


@contextlib.contextmanager
def keeping(saved):
    """A failure while writing must still say where the old copy is."""
    try:
        yield
    except (ValueError, ConnectionError) as error:
        if not saved:
            raise
        # Not type(error): some subclasses, such as the JSON one, cannot be rebuilt from a message.
        kind = ConnectionError if isinstance(error, ConnectionError) else ValueError
        raise kind(f'{error} The file that was there is saved as {saved}') from None


def sftp_fetch(profile, path, folder, run_sftp):
    """Copy one checked remote file into folder, never over an existing one. Returns (local path, bytes)."""
    private_folder(folder)
    local = time.strftime('%Y%m%d-%H%M%S-') + path.rsplit('/', 1)[1]
    target = folder / local
    require(not target.exists(), 'A file with that name was just saved. Try again in a moment.')
    try:
        run_sftp(profile, [f'get "{sftp_join(profile, path)}" "{local}"'], folder)
        info = os.lstat(target)
        require(stat.S_ISREG(info.st_mode) and info.st_size <= FILE_LIMIT, 'The file is larger than this client takes. Nothing was saved.')
        data = target.read_bytes()
    except BaseException:
        target.unlink(missing_ok=True)
        raise
    return target, data


def sftp_send(profile, data, remote, run_sftp):
    """Send bytes already read and checked, through a staging folder of this call's own."""
    stage = Path(tempfile.mkdtemp(dir=private_folder(HOME / 'sftp-stage')))
    staged = stage / 'payload'
    try:
        write_private(staged, data)
        run_sftp(profile, [f'put "payload" "{remote}"'], stage)
    finally:
        staged.unlink(missing_ok=True)
        stage.rmdir()


def panel_sftp(profile, name, action, words, runner=None):
    """Files on a host that offers only SFTP. Paths are under the profile's folder, in plain parts, and nothing else is run."""
    run_sftp = runner or sftp_run
    quote = lambda text: '"' + text + '"'
    folder = HOME / 'downloads' / name
    if action == 'files':
        require(len(words) <= 1, 'Usage: files [FOLDER]')
        directory = remote_path(words[0]) if words else '/'
        text = run_sftp(profile, [f'ls -l {quote(sftp_join(profile, directory))}'])
        rows = sftp_entries(text)
        shown = [f'{printable(row[2].rsplit("/", 1)[-1])}{"/" if row[0] == "d" else ""} | {row[1]} bytes' for row in rows]
        return ('\n'.join(shown) or f'Nothing in {directory}.') + unread_note(text, rows)
    if action == 'download':
        require(len(words) == 1, 'Usage: download FILE')
        path = remote_path(words[0])
        require(path != '/', 'Name a file, not the top folder.')
        rows = sftp_entries(run_sftp(profile, [f'ls -l {quote(sftp_join(profile, path))}']))
        require(len(rows) == 1 and rows[0][0] == '-', 'That is not an ordinary file.')
        require(rows[0][1] <= FILE_LIMIT, 'The file is larger than this client takes. Nothing was saved.')
        target, data = sftp_fetch(profile, path, folder, run_sftp)
        return f'Saved {len(data)} bytes to {target}\nSHA-256 {hashlib.sha256(data).hexdigest()}'
    if action == 'upload':
        data, digest, path = checked_upload(words, FILE_LIMIT)
        size = existing_size(profile, path, run_sftp)
        saved = None
        if size is not None:
            require(size <= FILE_LIMIT, 'The file there is too large to keep a copy of, so it is not replaced.')
            saved, copy = sftp_fetch(profile, path, folder, run_sftp)
            require(len(copy) == size, f'The copy in {saved} is not the size the host lists. Nothing was sent.')
        with keeping(saved), changing(name, action, path=path, size=len(data), sha256=digest, saved=str(saved or '')):
            sftp_send(profile, data, sftp_join(profile, path), run_sftp)
        return uploaded(data, digest, path, saved)
    plugins = sftp_join(profile, PLUGIN_FOLDER[profile['framework']])
    if action == 'plugins':
        require(not words, 'Usage: plugins')
        text = run_sftp(profile, [f'ls -l {quote(plugins)}'])
        rows = sftp_entries(text)
        shown = [f'{printable(n.rsplit("/", 1)[-1])} | {size} bytes' for kind, size, n in rows if kind == '-' and PLUGIN.fullmatch(n.rsplit('/', 1)[-1])]
        return ('\n'.join(shown) or f'No plugin files in {PLUGIN_FOLDER[profile["framework"]]}.') + unread_note(text, rows)
    if action == 'plugin-delete':
        require(len(words) == 1 and PLUGIN.fullmatch(words[0]), 'Usage: plugin-delete NAME.cs')
        with changing(name, action, path=f'{PLUGIN_FOLDER[profile["framework"]]}/{words[0]}'):
            run_sftp(profile, [f'rm {quote(plugins + "/" + words[0])}'])
        return f'Deleted {words[0]} from {PLUGIN_FOLDER[profile["framework"]]}. Check with: plugins'
    data, digest, plain = checked_plugin_file(words)
    with changing(name, action, path=f'{PLUGIN_FOLDER[profile["framework"]]}/{plain}', size=len(data), sha256=digest):
        sftp_send(profile, data, plugins + '/' + plain, run_sftp)
    return (f'Sent {plain}, {len(data)} bytes, SHA-256 {digest}, to {PLUGIN_FOLDER[profile["framework"]]}. '
            'A plugin is a program that runs inside the game server: only use ones you trust. Check with: plugins')


AMP_READS = ('Core/Login', 'Core/GetStatus', 'Core/Logout', 'LocalFileBackupPlugin/GetBackups')


def amp_call(profile, path, body):
    """One AMP API call over https. Redirects are refused and the answer is size limited."""
    base = profile['url'] + '/API' + (f'/ADSModule/Servers/{profile["instance"]}/API' if profile.get('instance') and path != 'Core/Login' else '')
    request = urllib.request.Request(f'{base}/{path}' if path != 'Core/Login' else f'{profile["url"]}/API/Core/Login', method='POST',
                                     data=json.dumps(body).encode(),
                                     headers={'Accept': 'text/javascript', 'Content-Type': 'application/json',
                                              'User-Agent': 'rust-server-installer-remote'})
    opener = urllib.request.build_opener(Refuse, urllib.request.HTTPSHandler(context=ssl.create_default_context()))
    changes = path not in AMP_READS
    maybe = ' The change may still have happened. Check status.' if changes else ''
    try:
        with opener.open(request, timeout=30) as response:
            data = response.read(4 << 20)
    except urllib.error.HTTPError as error:
        unsure = changes and (error.code >= 500 or error.code == 408)
        raise (ConnectionError if unsure else ValueError)(f'AMP answered {error.code}.{maybe if unsure else ""}') from None
    except (urllib.error.URLError, OSError, http.client.HTTPException) as error:
        raise ConnectionError(f'AMP could not be reached: {printable(getattr(error, "reason", error))}{maybe}') from None
    try:
        value = json.loads(data) if data else {}
    except ValueError:
        raise (ConnectionError if changes else ValueError)('AMP answered in a form not understood.' + maybe) from None
    require(not (isinstance(value, dict) and value.get('Status') is False), 'AMP refused: ' + printable(value.get('Title') or value.get('Message') or ''))
    return value


def amp(profile, name, action, words, password, call=None):
    """Status and the basic controls of one AMP server. The password signs in once and is never stored."""
    call = call or amp_call
    login = call(profile, 'Core/Login', {'username': profile['user'], 'password': password, 'token': '', 'rememberMe': False})
    session = login.get('sessionID') if isinstance(login, dict) and login.get('success') else None
    require(isinstance(session, str) and re.fullmatch(r'[A-Za-z0-9-]{8,128}', session), 'AMP did not accept the account name and password.')
    try:
        if action == 'status':
            value = call(profile, 'Core/GetStatus', {'SESSIONID': session})
            state = value.get('State')
            shown = AMP_STATES.get(state, printable(state))
            metrics = value.get('Metrics') if isinstance(value.get('Metrics'), dict) else {}
            parts = [str(shown)]
            for label in ('CPU Usage', 'Memory Usage', 'Active Users'):
                raw = metrics.get(label, {}).get('RawValue') if isinstance(metrics.get(label), dict) else None
                if isinstance(raw, (int, float)):
                    parts.append(f'{label.lower()} {raw:g}')
            return ' | '.join(parts)
        if action == 'capabilities':
            return amp_capabilities(profile, name, session, call)
        if action in ('start', 'stop', 'restart'):
            with changing(name, action):
                call(profile, 'Core/' + action.capitalize(), {'SESSIONID': session})
            return f'Sent {action}. AMP carries it out; check status. Whether the game saved first is not reported.'
        if action == 'console':
            require(len(words) >= 1, 'Usage: console LINE')
            line = ' '.join(words)
            require(len(line) <= 200 and line.isascii() and line.isprintable(), 'A console line is up to 200 plain characters.')
            with changing(name, action):
                call(profile, 'Core/SendConsoleMessage', {'SESSIONID': session, 'message': line})
            return 'Sent. The console output is not read back here.'
        if action == 'backup':
            require(not words, 'Usage: backup')
            title = 'Remote backup ' + time.strftime('%Y-%m-%d %H:%M:%S')
            with changing(name, action, title=title):
                call(profile, 'LocalFileBackupPlugin/TakeBackup',
                     {'SESSIONID': session, 'Title': title, 'Description': 'Taken by the remote client', 'Sticky': False})
            return 'Backup requested. Check with: backups'
        require(action == 'backups' and not words, 'Usage: backups')
        value = call(profile, 'LocalFileBackupPlugin/GetBackups', {'SESSIONID': session})
        rows = value if isinstance(value, list) else value.get('result', []) if isinstance(value, dict) else []
        shown = [f'{printable(row.get("Title", "?"))} | {printable(row.get("Id", "?"))}' for row in rows if isinstance(row, dict)]
        return '\n'.join(shown) or 'No backups.'
    finally:
        try:
            call(profile, 'Core/Logout', {'SESSIONID': session})
        except (ValueError, ConnectionError, OSError):
            pass


def panel(profile, name, action, words):
    server = f'/servers/{profile["server"]}'
    if action == 'status':
        value = panel_request(profile, name, 'GET', server + '/resources').get('attributes')
        require(isinstance(value, dict) and isinstance(value.get('resources'), dict), ODD_ANSWER)
        resources = value['resources']
        return (f'{printable(value.get("current_state"))} | memory {number(resources.get("memory_bytes")) >> 20} MiB | '
                f'disk {number(resources.get("disk_bytes")) >> 20} MiB | uptime {number(resources.get("uptime")) // 1000} s')
    if action in ('start', 'stop', 'restart'):
        with changing(name, action):
            panel_request(profile, name, 'POST', server + '/power', {'signal': action})
        return f'Sent {action}. The panel carries it out; check status. Whether the game saved first is not reported.'
    if action == 'console':
        require(len(words) >= 1, 'Usage: console LINE')
        line = ' '.join(words)
        require(len(line) <= 200 and line.isascii() and line.isprintable(), 'A console line is up to 200 plain characters.')
        with changing(name, action):
            panel_request(profile, name, 'POST', server + '/command', {'command': line})
        return 'Sent. The server does not report whether it understood.'
    if action == 'backup':
        with changing(name, action):
            panel_request(profile, name, 'POST', server + '/backups', {})
        return 'Backup requested. It is made on the host; list it with: backups'
    if action in ('plugins', 'plugin-put', 'plugin-delete'):
        return panel_plugins(profile, name, action, words)
    if action in ('files', 'download', 'upload', 'backup-download', 'backup-restore'):
        return panel_files(profile, name, action, words)
    value = panel_request(profile, name, 'GET', server + '/backups')
    return '\n'.join(f'{printable(row.get("uuid"))} | {printable(row.get("name"))} | {number(row.get("bytes")) >> 20} MiB | '
                     f'{"done" if row.get("completed_at") else "running"}' for row in listed(value)) or 'No backups.'


# What a profile can really do, found by reading only. Anything that could only be learned by doing it is unknown.

READ_ERRORS = (ValueError, ConnectionError, OSError, KeyError, TypeError, AttributeError)


def reason_of(error):
    return 'the answer was not in the expected form' if isinstance(error, (KeyError, TypeError, AttributeError)) else printable(error)


def capability_report(name, kind, facts, found):
    """found maps each action to (yes, no or unknown, reason)."""
    lines = [f'Checked {name} ({kind}). Nothing was changed.', *facts]
    for state, label in (('yes', 'Available'), ('no', 'Not available'), ('unknown', 'Unknown')):
        groups = {}
        for action in sorted(found):
            if found[action][0] == state:
                groups.setdefault(found[action][1], []).append(action)
        lines += [f'{label}: {", ".join(actions)}' + (f' - {why}' if why else '') for why, actions in groups.items()]
    if kind in NO_SHELL:
        lines.append(HINT[kind])
    return '\n'.join(lines)


def every(kind, state, why):
    return {action: (state, why) for action in CAPABILITIES[kind] if action not in LOOKS}


# Fixed read-only commands. The Linux one has no quotes inside, so it survives the sign-in shell as one word.
LINUX_PROBE = ("sh -c 'if test -r /usr/local/bin/rustctl; then echo manager=present; grep -m1 ^PRODUCT /usr/local/bin/rustctl; "
               "grep -m1 ^MANAGER_REVISION /usr/local/bin/rustctl; elif test -e /usr/local/bin/rustctl; then echo manager=unreadable; "
               "else echo manager=absent; fi; if sudo -n /usr/local/bin/rustctl about >/dev/null 2>&1; then echo sudo=ok; "
               "else echo sudo=ask; fi'")


def windows_probe(root):
    # root is a checked Windows folder, which cannot hold a quote.
    script = '\n'.join([
        "$ProgressPreference='SilentlyContinue'",
        "$m='" + root + "\\management'",
        "if (Test-Path -LiteralPath \"$m\\Manage-RustServer.ps1\") { 'manager=present' } else { 'manager=absent' }",
        "foreach ($pair in @(@('Interface.ps1','^\\$Product = '),@('Common.ps1','^\\$ManagementRevision = '))) {",
        "  $file = \"$m\\windows\\$($pair[0])\"",
        "  if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file | Where-Object { $_ -match $pair[1] } | Select-Object -First 1 }",
        "}"])
    return ('powershell.exe -NoProfile -NonInteractive -EncodedCommand '
            + base64.b64encode(script.encode('utf-16-le')).decode('ascii'))


def ssh_capabilities(profile, name, ssh):
    kind = profile['type']
    command = [program('ssh'), *NO_FORWARDING, '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes', '-o', 'ConnectTimeout=15',
               '-p', str(profile['port']), '-l', profile['user'], '--', profile['host'],
               LINUX_PROBE if kind == 'ssh-linux' else windows_probe(profile['root'])]
    try:
        done = ssh(command, capture_output=True, text=True, errors='replace', stdin=subprocess.DEVNULL, timeout=60)
    except FileNotFoundError:
        raise ValueError('The OpenSSH client (ssh) is not installed.') from None
    except subprocess.TimeoutExpired:
        return capability_report(name, kind, ['The host did not answer in time.'], every(kind, 'unknown', 'the host did not answer in time'))
    out = done.stdout or ''
    present = re.search(r'(?m)^manager=(present|absent|unreadable)\r?$', out)
    if done.returncode == 255 or not present:
        lines = (done.stderr or '').strip().splitlines()
        facts = [f'The check could not run there: {printable(lines[-1]) if lines else f"exit {done.returncode}"}',
                 'This check never asks for a password or accepts a new host key. Connect once by hand with ssh, and use an SSH key.']
        return capability_report(name, kind, facts, every(kind, 'unknown', 'the check could not run'))
    if present[1] != 'present':
        why = 'the manager of this project is not there' if present[1] == 'absent' else 'the manager there cannot be read by this account'
        return capability_report(name, kind, [why[0].upper() + why[1:] + '.'],
                                 every(kind, 'no' if present[1] == 'absent' else 'unknown', why))
    version = re.search(r"(?m)^\$?(?:PRODUCT|Product) = '[^'|]*\|[^'|]*\| ([^'|]+)'", out)
    revision = re.search(r'(?m)^\$?(?:MANAGER_REVISION|ManagementRevision) = (\d{1,9})', out)
    facts = [f'Manager found, version {printable(version[1]) if version else "unknown"}, revision {revision[1] if revision else "unknown"}. '
             'An older manager may not have every command.']
    state = ('yes', 'the manager asks its own questions')
    if kind == 'ssh-linux':
        sudo = re.search(r'(?m)^sudo=ok\r?$', out)
        facts.append('sudo runs the manager without a password.' if sudo else 'sudo would not run the manager without a password.')
        if not sudo:
            state = ('unknown', 'sudo may ask for a password, or may not allow this account')
        if profile['instance'] != 'default':
            facts.append(f'Whether the server named {profile["instance"]} exists there was not checked.')
    return capability_report(name, kind, facts, every(kind, *state))


# The permission the panel's own client API asks for, from the public Pterodactyl panel source.
PANEL_PERMISSION = {'status': (), 'start': ('control.start',), 'stop': ('control.stop',), 'restart': ('control.restart',),
                    'console': ('control.console',), 'backups': ('backup.read',), 'backup': ('backup.create',),
                    'backup-download': ('backup.download',), 'backup-restore': ('backup.restore',), 'files': ('file.read',),
                    'download': ('file.read-content',), 'upload': ('file.read', 'file.read-content', 'file.create'),
                    'plugins': ('file.read',),
                    'plugin-put': ('file.create',), 'plugin-delete': ('file.delete',)}


def panel_capabilities(profile, name):
    server = f'/servers/{profile["server"]}'
    try:
        value = panel_request(profile, name, 'GET', server)
        attributes = value['attributes']
        require(isinstance(attributes, dict), ODD_ANSWER)
    except READ_ERRORS as error:
        return capability_report(name, 'pterodactyl', [f'The panel did not describe the server: {reason_of(error)}'],
                                 every('pterodactyl', 'unknown', 'the server could not be read'))
    meta = value.get('meta') if isinstance(value.get('meta'), dict) else {}
    granted = meta.get('user_permissions') if isinstance(meta.get('user_permissions'), list) else None
    owner = meta.get('is_server_owner') is True
    facts = ['The key belongs to the owner of this server.' if owner else
             'The panel did not say what this key may do.' if granted is None else 'The panel listed what this key may do.']
    blocked = next((text for field, text in (('is_suspended', 'the server is suspended'), ('is_installing', 'the server is installing'),
                                             ('is_transferring', 'the server is being moved'),
                                             ('is_node_under_maintenance', 'the panel\'s node is under maintenance'))
                    if attributes.get(field) is True), None)
    found = {}
    for action, needed in PANEL_PERMISSION.items():
        missing = [] if owner or granted is None or '*' in granted else [p for p in needed if p not in granted]
        if missing:
            found[action] = ('no', f'the key lacks {", ".join(missing)}')
        elif needed and granted is None and not owner:
            found[action] = ('unknown', 'the panel did not list permissions')
        else:
            found[action] = ('yes', '')
    limits = attributes.get('feature_limits')
    if isinstance(limits, dict) and limits.get('backups') == 0:
        found['backup'] = ('no', 'the panel allows this server no backups')
    folder = PLUGIN_FOLDER[profile.get('framework', 'oxide')]
    reads = (('/resources', ('status',), 'the panel did not answer for the status'),
             ('/files/list?directory=%2F', ('files', 'download', 'upload'), 'the top folder could not be listed'),
             ('/files/list?directory=' + urllib.parse.quote(folder, safe=''), ('plugins', 'plugin-put', 'plugin-delete'),
              f'{folder} could not be listed'),
             ('/backups', ('backups', 'backup-download', 'backup-restore'), 'the backups could not be listed'))
    for path, actions, what in reads:
        if found[actions[0]][0] == 'no':
            continue
        try:
            listing = panel_request(profile, name, 'GET', server + path)
            if path != '/resources':
                listed(listing)
        except READ_ERRORS as error:
            found.update({a: ('unknown', f'{what}: {reason_of(error)}') for a in actions if found[a][0] == 'yes'})
    if blocked:
        facts.append(blocked[0].upper() + blocked[1:] + '.')
        found = {a: (('no', blocked) if a != 'status' else state) for a, state in found.items()}
    facts.append('A permission listed by the panel is not a promise that the action succeeds.')
    return capability_report(name, 'pterodactyl', facts, found)


def sftp_folder(profile, path, run_sftp):
    """(yes, no or unknown, reason) for whether path is a folder there. cd changes nothing."""
    try:
        run_sftp(profile, [f'cd "{path}"'])
    except ConnectionError as error:
        if any(text in str(error) for text in (f'"{path}" not found', 'No such file', 'is not a directory')):
            return 'no', f'there is no folder {path}'
        return 'unknown', printable(error)
    return 'yes', ''


def sftp_capabilities(profile, name, run_sftp):
    root = profile['root']
    top = sftp_folder(profile, root, run_sftp)
    if top[0] != 'yes':
        return capability_report(name, 'sftp', [f'The server folder could not be opened: {top[1]}'], every('sftp', *top))
    folder = sftp_join(profile, PLUGIN_FOLDER[profile['framework']])
    plugins = sftp_folder(profile, folder, run_sftp)
    write = ('unknown', 'nothing is written by this check, so the right to write is not known')
    found = {'files': top, 'download': top, 'upload': write, 'plugins': plugins,
             'plugin-put': write if plugins[0] == 'yes' else plugins, 'plugin-delete': write if plugins[0] == 'yes' else plugins}
    facts = [f'The server folder {root} is there.',
             f'The plugin folder {folder} is there.' if plugins[0] == 'yes' else f'Plugin folder: {plugins[1]}']
    return capability_report(name, 'sftp', facts, found)


def amp_capabilities(profile, name, session, call):
    found = every('amp', 'unknown', 'only doing it would show whether AMP allows it')
    for action, path, expected in (('status', 'Core/GetStatus', lambda v: isinstance(v, dict) and 'State' in v),
                                   ('backups', 'LocalFileBackupPlugin/GetBackups',
                                    lambda v: isinstance(v, list) or isinstance(v, dict) and isinstance(v.get('result'), list))):
        try:
            found[action] = (('yes', '') if expected(call(profile, path, {'SESSIONID': session})) else
                             ('unknown', 'AMP\'s answer was not in the expected form'))
        except READ_ERRORS as error:
            found[action] = ('unknown', reason_of(error))
    return capability_report(name, 'amp', ['AMP accepted the sign-in.'], found)


# What became of a change whose outcome is unknown.

def pending_line(record):
    what = ' '.join(printable(record[k]) for k in ('action', 'path', 'id') if record.get(k))
    when = time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(record.get('time', 0)))
    return f'An earlier change has no known outcome: {what}, sent {when}.'


def file_state(profile, name, record, run_sftp):
    """(text, settled) for a file that was to be written or deleted. Only reads."""
    path = remote_path(record['path'])
    parent, last = path.rsplit('/', 1)
    if profile['type'] == 'sftp':
        size = existing_size(profile, path, run_sftp)
    else:
        server = f'/servers/{profile["server"]}'
        value = panel_request(profile, name, 'GET', f'{server}/files/list?directory=' + urllib.parse.quote(parent or '/', safe=''))
        size = next((number(row.get('size')) for row in listed(value) if row.get('name') == last), None)
    if record['action'] == 'plugin-delete':
        return (f'{path} is not there: the delete happened.', True) if size is None else (f'{path} is still there.', False)
    if size is None:
        return f'{path} is not there: the file has not been written.', False
    if size != record['size']:
        return (f'{path} has {size} bytes, not the {record["size"]} that were sent: it is not your file. '
                'It may be the old one or only part of the new one.'), False
    stage = Path(tempfile.mkdtemp(dir=private_folder(HOME / 'recheck')))
    try:
        if profile['type'] == 'sftp':
            digest = hashlib.sha256(sftp_fetch(profile, path, stage, run_sftp)[1]).hexdigest()
        else:
            link = panel_request(profile, name, 'GET', f'{server}/files/download?file=' + urllib.parse.quote(path, safe=''))
            digest = fetch_signed(link['attributes']['url'], FILE_LIMIT, stage, last)[2]
    finally:
        shutil.rmtree(stage, ignore_errors=True)
    if digest == record['sha256']:
        return f'{path} is exactly what was sent: the change happened.', True
    return f'{path} has the size of your file but other content: it is not your file.', False


def recheck(profile, name, password=None, ssh=None):
    """Read what can be read about the noted change and say it. Returns True when that settles it."""
    record = pending().get(name)
    if not record:
        print(f'Nothing is waiting to be checked for {name}.')
        return True
    print(pending_line(record))
    kind, action, settled = profile['type'], record.get('action'), False
    try:
        if kind.startswith('ssh-'):
            print('Its status now, from the manager there:')
            require((ssh or relayed_ssh)(ssh_command(profile, ('status',))).returncode != 255, 'The connection failed.')
            text = f'The status does not say by itself whether {printable(action)} finished.'
        elif kind == 'amp':
            text = 'Server now: ' + amp(profile, name, 'status', (), password)
            if action == 'backup':
                text += '\nBackups:\n' + amp(profile, name, 'backups', (), password) + f'\nLook for: {printable(record.get("title", ""))}'
            elif action == 'console':
                text += '\nWhether the console line arrived cannot be read here.'
        elif record.get('path'):
            text, settled = file_state(profile, name, record, sftp_run)
            if record.get('saved'):
                text += f'\nThe copy of what was there before the change is saved as {record["saved"]}'
        elif action == 'backup':
            text = 'Backups:\n' + panel(profile, name, 'backups', ()) + '\nLook for one made since the request.'
        else:
            text = 'Server now: ' + panel(profile, name, 'status', ())
            if action == 'backup-restore':
                text += '\nWhich files the restore replaced cannot be read here.'
            elif action == 'console':
                text += '\nWhether the console line arrived cannot be read here.'
            else:
                text += f'\nThe request was sent {max(0, int(time.time() - record.get("time", 0)))} s ago.'
    except READ_ERRORS as error:
        text = f'The state could not be read: {reason_of(error)}'
    print(text)
    if settled:
        set_pending(name, None)
    return settled


# Commands.

CHANGES = {'start', 'stop', 'restart', 'backup', 'console', 'update', 'wipe', 'restore', 'cleanup', 'config', 'map', 'plugins',
           'framework', 'plugin-put', 'plugin-delete', 'backup-restore', 'upload'}


def confirm(phrase, ask=input):
    require(ask(f'Type {phrase} to go on: ').strip() == phrase, 'Cancelled. Nothing was changed.')


def run(name, action, words=(), ask=input, ssh=None, secret=None):
    profiles = load()
    require(name in profiles, f'No profile named {name}. Run: remote list')
    profile = profiles[name]
    require(action in CAPABILITIES[profile['type']],
            f'{profile["type"]} servers cannot do "{printable(action)}" from here. {HINT[profile["type"]]}')
    # The remote manager asks for its own phrases. Over the panel's API nothing else would, so this does.
    changes = CHANGES - {'plugins'} if profile['type'] in NO_SHELL else CHANGES
    require(action not in LOOKS or not words, f'Usage: {action}')
    restore = profile['type'] == 'pterodactyl' and action == 'backup-restore'
    if restore:
        require(len(words) == 1 and UUID.fullmatch(words[0]), 'Usage: backup-restore BACKUP-ID (the long id shown by: backups)')
    password = None

    def amp_password():
        import getpass
        return (secret or getpass.getpass)(f'AMP password for {profile["user"]} (hidden, never stored): ')

    # Before anything is changed again, say what can be read about a change whose outcome is unknown.
    if action in changes and name in pending():
        if profile['type'] == 'amp':
            password = amp_password()
        if not recheck(profile, name, password, ssh) and profile['type'] not in NO_SHELL:
            confirm(f'RETRY {name}', ask)
    if restore:
        confirm(f'RESTORE {words[0]}', ask)
    elif profile['type'] in NO_SHELL and action in changes:
        confirm(f'CHANGE {name}', ask)
    audit(name, action, 'started')
    outcome = 'interrupted'
    try:
        code = 0
        if action == 'recheck':
            recheck(profile, name, amp_password() if profile['type'] == 'amp' and name in pending() else None, ssh)
        elif profile['type'] == 'pterodactyl':
            print(panel_capabilities(profile, name) if action == 'capabilities' else panel(profile, name, action, tuple(words)))
        elif profile['type'] == 'sftp':
            print(sftp_capabilities(profile, name, sftp_run) if action == 'capabilities' else panel_sftp(profile, name, action, tuple(words)))
        elif profile['type'] == 'amp':
            print(amp(profile, name, action, tuple(words), password if password is not None else amp_password()))
        elif action == 'capabilities':
            print(ssh_capabilities(profile, name, ssh or subprocess.run))
        else:
            command = ssh_command(profile, (action, *words))
            earlier = pending().get(name)
            # These forms may only have looked, so they never replace or drop an earlier note.
            looking = (action == 'plugins' and not words or action == 'config' and tuple(words[:1]) in (('show',), ('history',), ('saved',))
                       or action == 'map' and tuple(words[:1]) == ('list',))
            noting = action in changes and not (looking and earlier)
            if noting:
                set_pending(name, dict(action=action, time=int(time.time())))
            try:
                code = (ssh or relayed_ssh)(command).returncode
            except FileNotFoundError:
                set_pending(name, earlier)
                raise
            # 255 is ssh's own failure, so nothing is known about what the other side did.
            require(code != 255, 'The connection failed or broke off. What happened on the server is not known: '
                    f'look at it with: remote {name} status' + (f', or: remote {name} recheck' if action in changes else ''))
            if noting:
                set_pending(name, None)
        outcome = 'finished' if code == 0 else f'exit {code}'
    except (ValueError, ConnectionError, OSError, KeyError, TypeError, AttributeError) as error:
        outcome = 'failed' if action not in changes else 'outcome unknown or failed'
        if isinstance(error, ValueError):
            raise
        raise ValueError(ODD_ANSWER if isinstance(error, (KeyError, TypeError, AttributeError)) else printable(error)) from None
    finally:
        audit(name, action, outcome)
    return code


def usage():
    return ('remote add NAME TYPE KEY=VALUE ...   TYPE is ssh-linux (host user [port instance]), ssh-windows '
            '(host user [port] root) or pterodactyl (url server)\n'
            'remote menu (pick from lists) | setup (asks questions) | key NAME | list | remove NAME | NAME ACTION [WORDS]')


def setup(ask=input, secret=None, test=None):
    """Questions in plain words, then the same checked profile as `add`."""
    import getpass
    secret = secret or getpass.getpass
    test = test or run
    print('Which kind of server is it?\n'
          '  1  A rented Linux computer (VPS or dedicated server), reached over SSH\n'
          '  2  A rented Windows computer, reached over SSH\n'
          '  3  A game host with a Pterodactyl control panel\n'
          '  4  A host that only gives file access over SFTP (needs an SSH key)\n'
          '  5  A server run by AMP (the panel asks for your AMP password each time)')
    kind = {'1': 'ssh-linux', '2': 'ssh-windows', '3': 'pterodactyl', '4': 'sftp', '5': 'amp'}.get(ask('Number: ').strip())
    require(kind, 'Choose 1, 2, 3, 4 or 5. Nothing was saved.')
    name = ask('A short name for it (lowercase letters, digits and hyphens): ').strip()
    fields = {}
    if kind == 'amp':
        fields['url'] = ask('AMP address, such as https://amp.example.com:8080: ').strip()
        fields['user'] = ask('AMP account name: ').strip()
        fields['instance'] = ask('Instance id of the server (empty if this AMP runs only one): ').strip()
    elif kind == 'pterodactyl':
        fields['url'] = ask('Panel address, such as https://panel.example.com: ').strip()
        fields['server'] = ask('Server ID (the 8 letters and digits in the panel address): ').strip()
        fields['framework'] = ask('Plugin framework, oxide or carbon [oxide]: ').strip()
    else:
        fields['host'] = ask('Host name or address of the computer: ').strip()
        fields['user'] = ask('Account to sign in as: ').strip()
        fields['port'] = ask('SSH port [22]: ').strip()
        if kind == 'sftp':
            fields['root'] = ask('Server folder there, such as /home/you/server [/]: ').strip()
            fields['framework'] = ask('Plugin framework, oxide or carbon [oxide]: ').strip()
        elif kind == 'ssh-linux':
            fields['instance'] = ask('Name of the server there [default]: ').strip()
        else:
            fields['root'] = ask('Folder of the server there, such as C:\\Users\\you\\AppData\\Local\\RustServer: ').strip()
    add(name, kind, {key: value for key, value in fields.items() if value})
    print(f'Saved {name}.')
    if kind == 'pterodactyl':
        try:
            store_key(name, secret('Panel client key (hidden): ').strip())
        except ValueError as error:
            raise ValueError(f'{error} The profile {name} was saved without a key. Run: key {name}') from None
        print('Key stored. Every change through the panel will ask you to type CHANGE ' + name + '.')
    elif kind == 'amp':
        print(f'Your AMP password is asked for each time and never stored. Every change through AMP will ask you to type CHANGE {name}.')
    else:
        print('Connect once by hand so that your computer learns the server\'s host key, and check that it is the right one: '
              + (f'sftp -P {fields.get("port") or 22} {fields["user"]}@{fields["host"]}' if kind == 'sftp'
                 else f'ssh -p {fields.get("port") or 22} {fields["user"]}@{fields["host"]}'))
    if ask(f'Look at {"its files" if kind == "sftp" else "its status"} now? [Y/n] ').strip().lower() in ('', 'y', 'yes'):
        return test(name, 'files' if kind == 'sftp' else 'status', (), ask)
    return 0


# What the menu shows for each action: a plain description and, when the action needs more, what to type.
ACTION_TEXT = {
    'capabilities': ('Check what can be done here (changes nothing)', None),
    'recheck': ('Look at a change whose outcome is unknown', None),
    'status': ('Show whether the server is running', None), 'logs': ('Show recent log lines', None),
    'start': ('Start the server', None), 'stop': ('Stop the server', None), 'restart': ('Restart the server', None),
    'backup': ('Make a backup now', None), 'backups': ('List the backups', None), 'snapshots': ('List the saved snapshots', None),
    'verify': ('Verify the server files', None), 'check': ('Run the manager\'s checks', None), 'doctor': ('Look for problems', None),
    'network': ('Check ports and the firewall', None), 'players': ('Show who is playing', None), 'update': ('Update the server', None),
    'cleanup': ('Remove leftovers of failed changes', None), 'wipe': ('Wipe the map', None), 'restore': ('Restore a snapshot', None),
    'config': ('Show or change settings', 'Words after config, for example: show'), 'map': ('Show or change the map', 'Words after map, or leave empty'),
    'plugins': ('List plugin files', None), 'framework': ('Show or change the plugin framework', 'Words after framework, or leave empty'),
    'console': ('Send one console line', 'The line to send'), 'files': ('List a folder', 'Folder such as /server, or leave empty'),
    'download': ('Download one file', 'File such as /server/cfg/users.cfg'), 'plugin-put': ('Send a plugin file', 'Path of the .cs file here'),
    'upload': ('Put a file on the server (keeps a copy of the old one)', 'File here, then the path there, such as server.cfg /server/cfg/server.cfg'),
    'plugin-delete': ('Delete a plugin file', 'Plugin file name such as MyPlugin.cs'),
    'backup-download': ('Download a backup', 'Backup id (shown by: list the backups)'),
    'backup-restore': ('Restore a backup', 'Backup id (shown by: list the backups)'),
}


def menu(ask=input, runner=None):
    """Pick a server, then something to do with it. Every choice goes through run(), with all its checks and phrases."""
    runner = runner or run
    while True:
        profiles = sorted(load())
        print('\nRemote servers')
        for number, name in enumerate(profiles, 1):
            print(f'  {number}  {name} ({load()[name]["type"]})')
        print('  S  Set up a new server\n  Q  Quit')
        choice = ask('Choose: ').strip().lower()
        if choice in ('q', 'quit', ''):
            return 0
        if choice == 's':
            try:
                setup(ask)
            except (ValueError, ConnectionError, OSError, KeyError) as error:
                print('Stopped:', printable(error))
            continue
        if not (re.fullmatch('[0-9]{1,3}', choice) and 1 <= int(choice) <= len(profiles)):
            print('Choose one of the numbers, S or Q.')
            continue
        name = profiles[int(choice) - 1]
        kind = load()[name]['type']
        changes = CHANGES - {'plugins'} if kind in NO_SHELL else CHANGES
        actions = sorted(CAPABILITIES[kind], key=lambda action: (action in changes, action in LOOKS, action))
        while True:
            print(f'\n{name}')
            for number, action in enumerate(actions, 1):
                print(f'  {number:>2}  {ACTION_TEXT.get(action, (action, None))[0]}{"  (asks you to confirm)" if action in changes else ""}')
            print('   B  Back')
            pick = ask('Choose: ').strip().lower()
            if pick in ('b', 'back', ''):
                break
            if not (re.fullmatch('[0-9]{1,3}', pick) and 1 <= int(pick) <= len(actions)):
                print('Choose one of the numbers or B.')
                continue
            action = actions[int(pick) - 1]
            prompt = ACTION_TEXT.get(action, (action, None))[1]
            try:
                words = ask(prompt + ': ').split() if prompt else []
                runner(name, action, words, ask)
            except (ValueError, ConnectionError, OSError, KeyError) as error:
                print('Stopped:', printable(error))
            ask('Press Enter to go on. ')


def main(argv, ask=input):
    if not argv:
        print(usage())
        return 0
    word, rest = argv[0], argv[1:]
    try:
        if word == 'list':
            for name, profile in sorted(load().items()):
                place = profile.get('url') or f'{profile["user"]}@{profile["host"]}'
                print(f'{name} | {profile["type"]} | {place}')
        elif word == 'setup' and not rest:
            return setup(ask)
        elif word == 'menu' and not rest:
            return menu(ask)
        elif word == 'add' and len(rest) >= 2:
            fields = dict(item.split('=', 1) for item in rest[2:] if '=' in item)
            add(rest[0], rest[1], fields)
            print(f'Saved {rest[0]}. Try it with: remote {rest[0]} status')
        elif word == 'remove' and len(rest) == 1:
            confirm(f'REMOVE {rest[0]}', ask)
            remove(rest[0])
        elif word == 'key' and len(rest) == 1:
            import getpass
            store_key(rest[0], getpass.getpass('Panel client key (hidden): ').strip())
            print('Stored.')
        elif len(rest) >= 1:
            return run(word, rest[0], rest[1:], ask)
        else:
            print(usage())
    except (EOFError, KeyboardInterrupt):
        print('Stopped: nothing more was typed.', file=sys.stderr)
        return 1
    except (ValueError, ConnectionError, OSError, json.JSONDecodeError, KeyError) as error:
        print('Stopped:', printable(error), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
