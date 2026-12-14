# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""Build a deterministic preview ZIP from explicit source commits."""
import hashlib
import posixpath
from pathlib import Path
import re
import subprocess
import sys
import zipfile


def git(*args):
    return subprocess.check_output(['git', *args])


def build(output, ubuntu, windows):
    legacy = git('rev-parse', 'HEAD').decode().strip()
    sources = [
        (legacy, ['README.md', 'Rust_Server_Administrator_Handbook.html', 'LICENSE', 'Setup.bat', 'CONTRIBUTING.md', 'SECURITY.md',
                  'THIRD_PARTY.md', 'RELEASE_NOTES.md', 'docs/QUICK_START.md', 'docs/MIGRATION.md',
                  'docs/OPERATIONS.md', 'docs/EXTENSIONS.md']),
        (ubuntu, ['ubuntu-install.sh', 'ubuntu/README.md', 'tests/vm/README.md', 'ubuntu/rustctl.py',
                  'ubuntu/rust-dedicated.service', 'ubuntu/rust-offline-backup.service',
                  'ubuntu/rust-offline-backup.timer', 'ubuntu/rust-wipe.timer', 'ubuntu/rust-wipe.service',
                  'ubuntu/rust-dedicated@.service', 'ubuntu/rust-offline-backup@.service',
                  'ubuntu/rust-offline-backup@.timer', 'ubuntu/rust-wipe@.service', 'ubuntu/rust-wipe@.timer']),
        (windows, ['Install-RustServer.ps1', 'Manage-RustServer.ps1', 'windows/README.md',
                   'windows/Common.ps1', 'windows/Prerequisites.ps1', 'windows/Update.ps1',
                   'windows/Lifecycle.ps1', 'windows/Maintenance.ps1', 'windows/Interface.ps1',
                   'windows/ConsoleCommand.ps1', 'windows/ServerLaunch.ps1', 'windows/Theme.ps1', 'windows/Frameworks.ps1', 'windows/Diagnostics.ps1'])
    ]
    files = {}
    for sha, names in sources:
        if not re.fullmatch('[a-f0-9]{40}', sha):
            raise ValueError('Full commit IDs required')
        for name in names:
            if not git('ls-tree', sha, '--', name).startswith((b'100644 blob ', b'100755 blob ')):
                raise ValueError('Expected a tracked regular file: ' + name)
            files[name] = git('show', sha + ':' + name)
            if name.endswith('.bat'):
                # cmd can miss labels in LF files, and the package carries raw repository bytes.
                files[name] = files[name].replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    for name, blob in files.items():
        if name.endswith('.md'):
            for target in re.findall(r'\]\(([^)]+)\)', blob.decode()):
                if target.startswith(('https://', '#')):
                    continue
                local = posixpath.normpath(posixpath.join(posixpath.dirname(name), target.split('#')[0]))
                if local not in files:
                    raise ValueError(f'Missing documentation link in {name}: {target}')
    files['SOURCES.txt'] = f'Documentation and launcher {legacy}\nUbuntu {ubuntu}\nWindows {windows}\n'.encode()
    files['MANIFEST.sha256'] = ''.join(f'{hashlib.sha256(blob).hexdigest()}  {name}\n'
                                       for name, blob in sorted(files.items())).encode()
    output.mkdir()
    package = output / 'WildCat-Rust-Server-Installer-preview-1.zip'
    with zipfile.ZipFile(package, 'x') as archive:
        for name, blob in sorted(files.items()):
            entry = zipfile.ZipInfo('Rust-Server-Installer/' + name, date_time=(2026, 12, 13, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = (0o100755 if name.endswith(('.py', '.sh')) else 0o100644) << 16
            archive.writestr(entry, blob, compress_type=zipfile.ZIP_DEFLATED)
    digest = hashlib.sha256(package.read_bytes()).hexdigest()
    (output / 'SHA256SUMS').write_text(f'{digest}  {package.name}\n')
    print(digest)


if __name__ == '__main__':
    build(Path(sys.argv[1]), *sys.argv[2:])
