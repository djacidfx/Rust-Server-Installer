#!/usr/bin/python3 -I
"""Control a single vanilla instance. Only system operations run as root."""
import ctypes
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
import subprocess
import sys
import tempfile
import time

HOME = Path('/opt/rustserver')
GAME = HOME / 'game'
BACKUPS = HOME / 'backups'
UNIT = 'rust-dedicated.service'
SETTINGS = Path('/etc/rust-dedicated/settings.json')
STEAM = '/usr/games/steamcmd'
FIELDS = {
    'identity': ('Save folder name', 'rustserver', r'[a-zA-Z0-9][a-zA-Z0-9_-]{0,31}'),
    'hostname': ('Name players see', 'My Rust Server', r'[\w][\w .,!()-]{0,79}'),
    'branch': ('Build (staging is experimental)', 'stable', 'stable|staging'),
    'seed': ('Map seed', '1337', (1, 2147483647)),
    'worldsize': ('Map size', '3500', (1000, 6000)),
    'maxplayers': ('Player limit', '50', (1, 500)),
    'port': ('Game UDP', '28015', (1024, 65535)),
    'queryport': ('Server list UDP', '28017', (1024, 65535)),
    'rcon': ('Local administration TCP', '28016', (1024, 65535)),
    'owner': ('Owner Steam64 ID (optional)', '', r'(?:7656119[0-9]{10})?'),
}
PORTS = ('port', 'queryport', 'rcon')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def valid(key, value):
    rule = FIELDS[key][2]
    if isinstance(rule, tuple):
        return bool(re.fullmatch('[1-9][0-9]{0,9}', value)) and rule[0] <= int(value) <= rule[1]
    return bool(re.fullmatch(rule, value))


def available(c):
    require(len({c[k] for k in PORTS}) == 3, 'Choose three different ports.')
    for key in PORTS:
        tcp = key == 'rcon'
        with socket.socket(type=socket.SOCK_STREAM if tcp else socket.SOCK_DGRAM) as sock:
            sock.bind(('127.0.0.1' if tcp else '', int(c[key])))


def wizard(dest):
    free = shutil.disk_usage('/opt').free >> 30
    ram = os.sysconf('SC_PHYS_PAGES') * os.sysconf('SC_PAGE_SIZE') >> 30
    print(f'Vanilla procedural server. {free} GiB free, {ram} GiB RAM.')
    require(free >= 20, 'Free at least 20 GiB on /opt before installing.')
    if ram < 12:
        print('Low memory. Consider a smaller map and fewer players.')
    advanced = input('Advanced settings? Enter for Quick Start [y/N] ').lower() == 'y'
    c = {}
    for key, (label, default, rule) in FIELDS.items():
        value = default
        if advanced or key in ('hostname', 'owner'):
            while True:
                value = input(f'{label} [{default}] ').strip() or default
                if valid(key, value):
                    break
                print('Invalid entry. Expected', rule)
        c[key] = value
    available(c)
    print(json.dumps(c, indent=2, ensure_ascii=False))
    print('Adds i386, Ubuntu multiverse if needed, packages, rustserver account,')
    print('and systemd service. Downloads app 258550 to /opt/rustserver and starts it.')
    if input('Type INSTALL to proceed: ') == 'INSTALL':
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
    log = HOME / 'install.log'
    with log.open('w') as out:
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
    cfg = GAME / 'server' / c['identity'] / 'cfg' / 'server.cfg'
    check_credentials(cfg)
    if SETTINGS.with_name('backup-before-start').exists():
        backup(c['identity'])
    args = ['./RustDedicated', '-batchmode', '-nographics', '-logfile', '-',
            '+server.level', 'Procedural Map', '+rcon.ip', '127.0.0.1',
            '+rcon.port', c['rcon'], '+rcon.web', '1']
    for key in ('identity', 'hostname', 'port', 'queryport', 'worldsize', 'maxplayers', 'seed'):
        args.extend(['+server.' + key, c[key]])
    os.set_inheritable(lock.fileno(), True)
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


def backup(identity):
    src = GAME / 'server' / identity
    expected = manifest(src)
    require('server.cfg' in expected.get('cfg', {}), 'Missing server.cfg.')
    BACKUPS.mkdir(exist_ok=True)
    name = time.strftime('%Y%m%d-%H%M%S-') + secrets.token_hex(4)
    pending = BACKUPS / ('.partial-' + name)
    pending.mkdir()
    checked_copy(src, pending / identity, expected)
    (pending / 'manifest.json').write_text(json.dumps(expected))
    pending.rename(BACKUPS / name)
    print('Verified local snapshot', name)


def verify(identity, name):
    require(re.fullmatch('[0-9]{8}-[0-9]{6}-[a-f0-9]{8}', name), 'Invalid snapshot ID.')
    folder = BACKUPS / name
    require(not folder.is_symlink(), 'Unexpected link.')
    expected = json.loads((folder / 'manifest.json').read_text())
    require(manifest(folder / identity) == expected and 'server.cfg' in expected.get('cfg', {}),
            'Snapshot failed verification.')
    return folder / identity, expected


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
    print('Switched versions. Run sudo rustctl start and verify your world before inviting players.')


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
    return found == set(PORTS)


def ready(c):
    for _ in range(180):
        run('systemctl', 'is-active', '--quiet', UNIT)
        pid = run('systemctl', 'show', '-p', 'MainPID', '--value', UNIT,
                  capture_output=True, text=True).stdout.strip()
        sockets = run('ss', '-Hlnutp', capture_output=True, text=True).stdout
        if pid != '0' and listening(c, pid, sockets):
            print('Listening on game/query UDP and local RCON. Verify joining from the game.')
            return
        time.sleep(5)
    raise ValueError('Startup timed out. See sudo rustctl logs.')


def opt_in(prompt):
    try:
        return input(prompt + ' [y/N] ').strip().lower() == 'y'
    except EOFError:
        print('No response. Leaving this setting unchanged.')
        return False


def control(action, c):
    if action == 'logs':
        run('journalctl', '--no-pager', '-u', UNIT, '-n', '100', '-f')
    elif action == 'status':
        run('systemctl', '--no-pager', '--lines=0', 'status', UNIT)
    elif action == 'finish':
        ready(c)
        if opt_in('Back up before each future launch? Copies accumulate on disk'):
            SETTINGS.with_name('backup-before-start').touch()
        if opt_in('Start automatically at boot?'):
            run('systemctl', 'enable', UNIT)
        if shutil.which('ufw') and 'Status: active' in run(
                'ufw', 'status', capture_output=True, text=True).stdout:
            if opt_in('Allow inbound game and query UDP in UFW?'):
                for key in ('port', 'queryport'):
                    run('ufw', 'allow', c[key] + '/udp')
        print('Rust F1 console: client.connect SERVER_LAN_IP:' + c['port'])
        print('Keep RCON private. Run sudo rustctl status or sudo rustctl logs.')
    else:
        if action in ('stop', 'restart'):
            run('systemctl', 'stop', UNIT)
        if action in ('start', 'restart'):
            available(c)
            run('systemctl', 'start', UNIT)
            try:
                ready(c)
            except (Exception, KeyboardInterrupt):
                run('systemctl', 'stop', UNIT)
                raise


def main(action='', *args):
    os.umask(0o077)
    if action == 'wizard' and len(args) == 1:
        return wizard(Path(args[0]))
    os.environ.update(PATH='/usr/sbin:/usr/bin:/sbin:/bin', LC_ALL='C')
    c = json.loads(SETTINGS.read_text())
    require(all(valid(k, c[k]) for k in FIELDS) and len({c[k] for k in PORTS}) == 3,
            'Invalid installation settings.')
    if action in ('start', 'stop', 'restart', 'status', 'logs', 'finish') and not args:
        require(os.getuid() == 0, 'Run sudo rustctl ' + action)
        return control(action, c)
    account = pwd.getpwnam('rustserver')
    if os.getuid() == 0:
        state = run('systemctl', 'show', '-p', 'ActiveState', '--value', UNIT,
                    capture_output=True, text=True).stdout.strip()
        require(state == 'inactive', 'Stop the service cleanly first.')
        os.setgroups([])
        os.setgid(account.pw_gid)
        os.setuid(account.pw_uid)
    require(os.getuid() == account.pw_uid, 'Run with sudo.')
    os.environ.clear()
    os.environ.update(HOME=str(HOME), USER='rustserver', PATH='/usr/bin:/bin', LANG='C.UTF-8')
    os.chdir(HOME)
    identity = c['identity']
    with (HOME / '.lock').open('a') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            sys.exit(75)
        if action in ('admin', 'backup', 'restore', 'verify', 'update', 'rollback'):
            require((HOME / 'configured').is_file(), 'Incomplete installation.')
        if action == 'serve' and not args:
            os.chdir(GAME)
            serve(c, lock)
        elif action == 'download' and not args:
            download(c)
        elif action in ('update', 'rollback') and not args:
            update(c, rollback=action == 'rollback')
        elif action == 'backup' and not args:
            backup(identity)
        elif action == 'verify' and len(args) == 1:
            verify(identity, args[0])
            print('Snapshot verified.')
        elif action == 'restore' and len(args) == 1:
            restore(identity, args[0])
        elif action == 'admin' and len(args) == 2:
            add_admin(GAME / 'server' / identity / 'cfg', *args)
        else:
            sys.exit('Usage: rustctl start|stop|restart|status|logs|update|rollback|backup|verify ID|restore ID|admin ROLE ID')


if __name__ == '__main__':
    try:
        main(*sys.argv[1:])
    except (ValueError, OSError, subprocess.SubprocessError, EOFError, KeyError) as error:
        sys.exit(f'Stopped: {error} See ubuntu/README.md.')
