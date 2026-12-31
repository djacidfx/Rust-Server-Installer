# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
"""Build the Windows and Ubuntu archives from one committed tree.

Usage: python3 tools/package.py OUTPUT_DIRECTORY [COMMIT]
The same commit always produces byte-identical archives.
"""
import argparse
import hashlib
import posixpath
from pathlib import Path
import re
import subprocess
import time
import zipfile

VERSION = '2.1.0-alpha.2'
REPOSITORY = 'https://github.com/djacidfx/Rust-Server-Installer/blob/main/'
COMMON = ['README.md', 'Rust_Server_Administrator_Handbook.html', 'LICENSE', 'COPYRIGHT', 'ATTRIBUTION.md', 'THIRD_PARTY.md', 'SECURITY.md',
          'RELEASE_NOTES.md', 'docs/QUICK_START.md', 'docs/PLATFORMS.md', 'docs/MIGRATION.md',
          'docs/OPERATIONS.md', 'docs/UPDATER.md', 'docs/EXTENSIONS.md', 'docs/REMOTE.md', 'docs/REMOTE_THREAT_MODEL.md', 'docs/CONFIGURATION.md', 'docs/BACKUP_RECOVERY.md',
          'docs/TROUBLESHOOTING.md', 'remote/rustremote.py',
          'docs/SYSTEM_REQUIREMENTS.md', 'docs/TEST_HISTORY.md', 'docs/QUALIFICATION.md',
          'config/prerequisites.json']
PLATFORMS = {
    'windows': ['Start-Installer.bat', 'Install-RustServer.ps1', 'Manage-RustServer.ps1', 'windows/README.md',
                'windows/Common.ps1', 'windows/Prerequisites.ps1', 'windows/Update.ps1', 'windows/Lifecycle.ps1',
                'windows/Maintenance.ps1', 'windows/Interface.ps1', 'windows/ConsoleCommand.ps1',
                'windows/ServerLaunch.ps1', 'windows/Theme.ps1', 'windows/Frameworks.ps1', 'windows/Plugins.ps1',
                'windows/Diagnostics.ps1', 'windows/Instances.ps1', 'windows/Doctor.ps1', 'windows/Config.ps1',
                'windows/Console.ps1', 'windows/Players.ps1', 'windows/Monitor.ps1', 'windows/Notify.ps1',
                'windows/AutoUpdate.ps1', 'windows/UpdateCenter.ps1', 'windows/UpdateRecover.ps1',
                'windows/update-trust.json', 'windows/Test-Prerequisites.ps1', 'windows/Remote.ps1', 'Remote-RustServer.ps1'],
    'ubuntu': ['ubuntu-install.sh', 'ubuntu/README.md', 'ubuntu/rustctl.py', 'ubuntu/update-trust.json',
               'ubuntu/check-prerequisites.sh',
               *(f'ubuntu/{unit}' for unit in (
                   'rust-dedicated.service', 'rust-dedicated@.service', 'rust-offline-backup.service',
                   'rust-offline-backup.timer', 'rust-offline-backup@.service', 'rust-offline-backup@.timer',
                   'rust-wipe.service', 'rust-wipe.timer', 'rust-wipe@.service', 'rust-wipe@.timer',
                   'rust-history.service', 'rust-history.timer', 'rust-history@.service', 'rust-history@.timer',
                   'rust-auto-update.service', 'rust-auto-update.timer', 'rust-auto-update@.service',
                   'rust-auto-update@.timer', 'rust-alert.service', 'rust-alert@.service',
                   'rust-manager-update.service', 'rust-manager-update.timer', 'rust-manager-recover.service',
                   'rust-manager-restart.service', 'rust-manager-restart.timer'))],
}


def git(*args):
    return subprocess.check_output(['git', *args])


def content(commit, name):
    if not git('ls-tree', commit, '--', name).startswith((b'100644 blob ', b'100755 blob ')):
        raise ValueError('Expected a tracked regular file: ' + name)
    return git('show', commit + ':' + name)


def images(commit):
    """The handbook's screenshots. Both archives carry every one, so it reads the same on either platform."""
    return git('ls-tree', '-r', '--name-only', commit, '--', 'img').decode().split()


def academy(commit):
    """The Plugin Development Academy, an offline site of plain files beside the handbook.

    Hundreds of small files, so they are read in two git calls instead of two per file.
    """
    listing = git('ls-tree', '-r', '-z', commit, '--', 'Plugin_Academy').split(b'\0')
    entries = [line.split(b'\t', 1) for line in listing if line]
    names = [path.decode() for _, path in entries]
    shas = [meta.split()[2].decode() for meta, _ in entries]
    if any(meta.split()[0] not in (b'100644', b'100755') for meta, _ in entries):
        raise ValueError('Expected only tracked regular files under Plugin_Academy')
    out = subprocess.run(['git', 'cat-file', '--batch'], input=''.join(sha + '\n' for sha in shas).encode(),
                         stdout=subprocess.PIPE, check=True).stdout
    blobs, at = {}, 0
    for name in names:
        header_end = out.index(b'\n', at)
        size = int(out[at:header_end].split()[2])
        blobs[name] = out[header_end + 1:header_end + 1 + size]
        at = header_end + size + 2
    return blobs


def linked(commit, name, blob, files):
    """Point links that leave this archive at the published copy; refuse links to nothing."""
    def rewrite(match):
        target = match.group(1)
        if target.startswith(('https://', '#')):
            return match.group(0)
        path, mark, anchor = target.partition('#')
        local = posixpath.normpath(posixpath.join(posixpath.dirname(name), path))
        if local in files:
            return match.group(0)
        if not git('ls-tree', commit, '--', local):
            raise ValueError(f'Missing documentation link in {name}: {target}')
        return f']({REPOSITORY}{local}{mark}{anchor})'
    return re.sub(r'\]\(([^)\s]+)\)', rewrite, blob.decode()).encode()


def archive(output, commit, platform, stamp):
    files = {name: content(commit, name) for name in COMMON + images(commit) + PLATFORMS[platform]}
    files.update(academy(commit))
    files['READ-ME-FIRST.txt'] = content(commit, f'{platform}/READ-ME-FIRST.txt')
    for name, blob in files.items():
        if name.endswith('.md') and not name.startswith('Plugin_Academy/'):
            files[name] = linked(commit, name, blob, files)
        elif name.endswith(('.bat', '.txt')) and platform == 'windows':
            # cmd can miss labels in LF files, and the archive carries raw repository bytes.
            files[name] = blob.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    files['SOURCE.txt'] = f'Version {VERSION}\nCommit {commit}\n'.encode()
    files['MANIFEST.sha256'] = ''.join(f'{hashlib.sha256(blob).hexdigest()}  {name}\n'
                                       for name, blob in sorted(files.items())).encode()
    package = output / f'WildCat-Rust-Server-Installer-{VERSION}-{platform}.zip'
    folder = f'Rust-Server-Installer-{VERSION}-{platform}/'
    with zipfile.ZipFile(package, 'x') as out:
        for name, blob in sorted(files.items()):
            entry = zipfile.ZipInfo(folder + name, date_time=stamp)
            entry.create_system = 3
            entry.external_attr = (0o100755 if name.endswith(('.py', '.sh')) else 0o100644) << 16
            out.writestr(entry, blob, compress_type=zipfile.ZIP_DEFLATED)
    return package


def verify_identity(commit):
    """An explicit commit must describe the same release as this packager."""
    def field(path, pattern):
        values = re.findall(pattern, content(commit, path).decode('utf-8-sig').replace('\r\n', '\n'), re.M)
        if len(values) != 1:
            raise ValueError('Missing or ambiguous release identifier in ' + path)
        return values[0]

    versions = [
        field('tools/package.py', r"^VERSION = '([^']+)'$"),
        field('ubuntu/rustctl.py', r"^PRODUCT = 'WildCat Studio [|] Rust Server Installer [|] ([^']+)'$"),
        field('windows/Interface.ps1', r"^[$]Product = 'WildCat Studio [|] Rust Server Installer [|] ([^']+)'$"),
        field('Start-Installer.bat', r"^echo WildCat Studio - Rust Server Installer (\S+)$"),
    ]
    if any(version != VERSION for version in versions):
        raise ValueError('Release version mismatch. Use the packaging tool from the selected commit.')
    ubuntu = field('ubuntu/rustctl.py', r'^MANAGER_REVISION = ([1-9][0-9]{0,8})$')
    windows = field('windows/Common.ps1', r'^[$]ManagementRevision = ([1-9][0-9]{0,8})$')
    if ubuntu != windows:
        raise ValueError('Manager revision mismatch between Ubuntu and Windows.')


def build(output, commit='HEAD'):
    commit = git('rev-parse', '--verify', '--end-of-options', commit + '^{commit}').decode().strip()
    verify_identity(commit)
    # The commit time, so that rebuilding later gives the same bytes.
    stamp = time.gmtime(int(git('show', '-s', '--format=%ct', commit)))[:6]
    output.mkdir()
    sums = ''
    for platform in PLATFORMS:
        package = archive(output, commit, platform, stamp)
        sums += f'{hashlib.sha256(package.read_bytes()).hexdigest()}  {package.name}\n'
    # Bytes, so that a Windows build writes the same LF file as a Linux one.
    (output / 'SHA256SUMS').write_bytes(sums.encode())
    print(sums, end='')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('output', type=Path, help='new output directory')
    parser.add_argument('commit', nargs='?', default='HEAD', help='source commit (default HEAD)')
    args = parser.parse_args()
    if not args.commit or args.commit.startswith('-'):
        parser.error('expected a commit, tag or branch name')
    try:
        build(args.output, args.commit)
    except ValueError as error:
        parser.error(str(error))
