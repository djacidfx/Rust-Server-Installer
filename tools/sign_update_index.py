# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""Sign an Update Center index with the maintainer's offline key. Needs openssl on PATH. Never creates a key.

Usage: python3 tools/sign_update_index.py sign PRIVATE_KEY.pem update-index.json
           Writes update-index.json.sig beside the index.
       python3 tools/sign_update_index.py public PRIVATE_KEY.pem KEY_ID
           Prints the public key as an update-trust.json file.
"""
import base64
import json
from pathlib import Path
import re
import subprocess
import sys

SOURCE = 'https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json'


def openssl(*args, data=None):
    # openssl asks for the passphrase of an encrypted key itself.
    return subprocess.run(['openssl', *args], input=data, stdout=subprocess.PIPE, check=True).stdout


def public_key(key):
    text = openssl('rsa', '-in', key, '-noout', '-text').decode()
    modulus = re.search(r'modulus:\s*((?:[0-9a-f:]+\s+)+)publicExponent:\s*(\d+)', text)
    if not modulus:
        raise SystemExit('This is not an RSA private key that openssl can read.')
    n = int(re.sub(r'[^0-9a-f]', '', modulus.group(1)), 16)
    e = int(modulus.group(2))
    if n.bit_length() < 3072 or e != 65537:
        raise SystemExit('The Update Center requires an RSA key of at least 3072 bits with exponent 65537.')
    return n, e


def sign(key, index):
    public_key(key)
    index = Path(index)
    data = index.read_bytes()
    if len(data) > 1 << 20:
        raise SystemExit('The index is larger than the 1 MiB the Update Center accepts.')
    json.loads(data)
    signature = openssl('dgst', '-sha256', '-sign', key, data=data)
    target = index.with_name(index.name + '.sig')
    target.write_bytes(base64.b64encode(signature) + b'\n')
    print(target)


def main(argv):
    if len(argv) == 3 and argv[0] == 'sign':
        sign(argv[1], argv[2])
    elif len(argv) == 3 and argv[0] == 'public':
        n, e = public_key(argv[1])
        print(json.dumps(dict(format=1, keys=[dict(id=argv[2], n=f'{n:x}', e=e)], sources=[SOURCE]), indent=2))
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
