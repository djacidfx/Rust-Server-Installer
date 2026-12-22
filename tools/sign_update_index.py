# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""Sign an Update Center index with the maintainer's offline key. Needs openssl on PATH. Never creates a key.

Usage: python3 tools/sign_update_index.py sign PRIVATE_KEY.pem update-index.json [--expected-spki HEX] [--allow-unlisted-key]
           Checks that the index is one the Update Center accepts, then creates a new update-index.json.sig beside it.
           For release use, pin the independently reviewed SHA-256 of the public DER SubjectPublicKeyInfo.
           The key must be one of those in ubuntu/update-trust.json and windows/update-trust.json beside this tool, or
           every installed manager would refuse the index. --allow-unlisted-key skips that check and is for tests only.
       python3 tools/sign_update_index.py public PRIVATE_KEY.pem KEY_ID [SPARE_KEY.pem SPARE_ID ...]
           Prints the public keys as an update-trust.json file. Ship a spare beside the signing key.
"""
import base64
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import urllib.parse

SOURCES = ['https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json',
           'https://wildcatstudio.us/rust-server-installer/update/v1/update-index.json']
# The stricter of the two managers' rules for every field (ubuntu/rustctl.py uc_parse_index and
# windows/UpdateCenter.ps1 ConvertFrom-UpdateIndex), so that both accept every index signed here. A manager
# refuses the whole index when one field is wrong, so an index only one of them accepts strands the other.
PRODUCT = 'wildcat-rust-server-installer'
CHANNELS = ('stable', 'recommended', 'beta', 'alpha')
# Ubuntu: at most 64 characters of this set. Windows: Semantic Versioning with numbers of at most six digits.
VERSION = r'[0-9A-Za-z][0-9A-Za-z.+-]{0,63}'
SEMVER = r'(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?'
INDEX_LIMIT = 1 << 20
EXPANDED_LIMIT = 512 << 20
# Windows reads revision and config_schema up to 999999999 and sequence as a 64-bit number.
REVISION_LIMIT = 999999999
# Earlier Ubuntu readers cannot reopen a saved sequence longer than 18 digits.
SEQUENCE_LIMIT = 10**18 - 1
# Windows counts text in UTF-16 units and allows 1000 for restart_reason; Ubuntu allows 4000.
NOTES_LIMIT = 4000
REASON_LIMIT = 1000
URL_LIMIT = 2000
# The deepest nesting the format has: index, releases, a release, its assets, an asset, its mirrors.
DEPTH_LIMIT = 6
# An asset may list up to this many fallback download addresses, besides its url.
MIRRORS_LIMIT = 4
# PowerShell 7.0 to 7.4 turns a string that is exactly a date and time (ISO 8601, or /Date(...)/) into a DateTime,
# and then refuses notes and restart_reason that are not text.
DATE_TEXT = (r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-][0-9]{2}(:?[0-9]{2})?)?'
             r'|/Date\(-?[0-9]+([+-][0-9]{4})?\)/')
# SHA-256 of the hex modulus of tests/fixtures/update-test-key.json. That private key is public, so nothing signed
# with it and no trust file naming it may ever be published.
TEST_KEYS = {'c1d87a5c691a67045890969fedd266f4ce8ce4ef1d988e2c129fe1342195e811'}


def https(url):
    """An address both managers accept: printable ASCII without quotes, angle brackets or backslashes, at most
    2000 characters, an ordinary host name and a valid port, and no user name."""
    if not (isinstance(url, str) and len(url) <= URL_LIMIT and re.fullmatch(r'https://[!-~]+', url)
            and not re.search(r'["<>\\]', url)):
        return False
    try:
        parts = urllib.parse.urlsplit(url)
        parts.port
    except ValueError:
        return False
    host = parts.hostname or ''
    return '@' not in parts.netloc and bool(re.fullmatch(r'[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*', host))


def length(text):
    """The length Windows sees: UTF-16 units, so a character outside the Basic Multilingual Plane counts twice."""
    return len(text.encode('utf-16-le')) // 2


def moment(value):
    if not (isinstance(value, str) and re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ', value)):
        raise ValueError('a date is not written as YYYY-MM-DDTHH:MM:SSZ')
    return datetime.fromisoformat(value[:-1] + '+00:00')


def whole(value, low, high):
    return type(value) is int and low <= value <= high


def unique_names(pairs):
    """Windows PowerShell refuses an object with an empty name or two names that differ only in capitals."""
    seen = set()
    for name, _ in pairs:
        if not name or name.lower() in seen:
            raise ValueError(f'the name {name!r} is empty or used twice (capitals are not told apart on Windows)')
        seen.add(name.lower())
    return dict(pairs)


def depth(text):
    """How deeply objects and lists nest, counted outside strings, before anything is parsed."""
    level = deepest = 0
    quoted = escaped = False
    for char in text:
        if quoted:
            if escaped:
                escaped = False
            elif char == '\\':
                escaped = True
            elif char == '"':
                quoted = False
        elif char == '"':
            quoted = True
        elif char in '[{':
            level += 1
            deepest = max(deepest, level)
        elif char in ']}':
            level -= 1
    return deepest


def no_constant(name):
    raise ValueError(f'{name} is not a number the Update Center reads')


def finite(text):
    value = float(text)
    if not math.isfinite(value):
        raise ValueError(f'{text} is too large for a number the Update Center reads')
    return value


def plain_text(value):
    """Text that every PowerShell version reads as text."""
    return isinstance(value, str) and not re.fullmatch(DATE_TEXT, value)


def check_index(data):
    """Refuse anything either manager would refuse to parse, so a signature is never spent on it."""
    def require(ok, what):
        if not ok:
            raise ValueError(what)

    require(len(data) <= INDEX_LIMIT, 'it is larger than the 1 MiB the Update Center accepts')
    text = data.decode('utf-8')
    require(depth(text) <= DEPTH_LIMIT, f'objects and lists nest deeper than the {DEPTH_LIMIT} levels of the index format')
    index = json.loads(text, object_pairs_hook=unique_names, parse_constant=no_constant, parse_float=finite)
    require(isinstance(index, dict), 'it is not a JSON object')
    require(type(index.get('format')) is int and index['format'] == 1, 'format must be 1')
    require(index.get('product') == PRODUCT, f'product must be {PRODUCT}')
    require(whole(index.get('sequence'), 1, SEQUENCE_LIMIT), f'sequence must be a whole number from 1 to {SEQUENCE_LIMIT}')
    moment(index.get('published'))
    expires = moment(index.get('expires'))
    require('next_source' in index and (index['next_source'] is None or https(index['next_source'])),
            'next_source must be null or an https address')
    channels = index.get('channels')
    require(isinstance(channels, dict) and all(name in channels and (channels[name] is None or isinstance(channels[name], str))
                                               for name in CHANNELS), 'channels must name ' + ', '.join(CHANNELS))
    require(isinstance(index.get('releases'), list), 'releases must be a list')
    versions = set()
    for release in index['releases']:
        require(isinstance(release, dict), 'a release is not an object')
        version = release.get('version')
        # Windows compares versions without regard to capitals when it looks for one listed twice.
        require(isinstance(version, str) and re.fullmatch(VERSION, version) and re.fullmatch(SEMVER, version)
                and version.lower() not in {v.lower() for v in versions},
                f'version {version!r} is not a version both managers read (such as 2.0.0 or 2.0.0-rc.3), or is listed twice')
        versions.add(version)
        for field in ('revision', 'config_schema'):
            require(whole(release.get(field), 1, REVISION_LIMIT), f'{version}: {field} must be a whole number from 1 to {REVISION_LIMIT}')
        require(plain_text(release.get('notes')) and length(release['notes']) <= NOTES_LIMIT,
                f'{version}: notes must be text of at most {NOTES_LIMIT} characters, not only a date and time')
        require(https(release.get('notes_url')), f'{version}: notes_url must be an https address')
        assets = release.get('assets')
        require(isinstance(assets, dict) and assets, f'{version}: assets')
        for name, asset in assets.items():
            where = f'{version} {name}'
            require(isinstance(asset, dict) and https(asset.get('url')), f'{where}: url must be an https address')
            require(not any(key.lower() == 'mirrors' and key != 'mirrors' for key in asset),
                    f'{where}: the field is named mirrors in small letters only (Windows reads names without regard to capitals)')
            if 'mirrors' in asset:
                mirrors = asset['mirrors']
                require(isinstance(mirrors, list) and len(mirrors) <= MIRRORS_LIMIT and all(https(m) for m in mirrors)
                        and not any('#' in m for m in mirrors) and len({asset['url'], *mirrors}) == len(mirrors) + 1,
                        f'{where}: mirrors must be a list of at most {MIRRORS_LIMIT} different https addresses, '
                        'none of them the url and none with a fragment')
            require(whole(asset.get('size'), 1, EXPANDED_LIMIT), f'{where}: size')
            require(isinstance(asset.get('sha256'), str) and re.fullmatch(r'[0-9a-f]{64}', asset['sha256']),
                    f'{where}: sha256 must be 64 lowercase hex digits')
            require(type(asset.get('restart_required')) is bool and plain_text(asset.get('restart_reason'))
                    and length(asset['restart_reason']) <= REASON_LIMIT,
                    f'{where}: restart_required must be true or false and restart_reason text of at most {REASON_LIMIT} characters, not only a date and time')
    require(all(channels[name] is None or channels[name] in versions for name in CHANNELS),
            'a channel names a version that is not listed')
    require(expires > datetime.now(timezone.utc), 'it has already expired, so the Update Center would refuse it')
    return index


def openssl(*args, data=None):
    # openssl asks for the passphrase of an encrypted key itself.
    try:
        return subprocess.run(['openssl', *args], input=data, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        raise SystemExit('OpenSSL failed. Check the key, signature and interactive terminal.') from None


def public_key(key):
    # Only the public encoding crosses from the key reader into Python.
    public = openssl('pkey', '-in', key, '-pubout', '-outform', 'DER')
    text = openssl('rsa', '-pubin', '-inform', 'DER', '-noout', '-text', data=public).decode()
    modulus = re.search(r'Modulus:\s*((?:[0-9a-f:]+\s+)+)Exponent:\s*(\d+)', text)
    if not modulus:
        raise SystemExit('This is not an RSA private key that openssl can read.')
    n = int(re.sub(r'[^0-9a-f]', '', modulus.group(1)), 16)
    e = int(modulus.group(2))
    if n.bit_length() < 3072 or e != 65537:
        raise SystemExit('The Update Center requires an RSA key of at least 3072 bits with exponent 65537.')
    if hashlib.sha256(f'{n:x}'.encode()).hexdigest() in TEST_KEYS:
        raise SystemExit('This is the public test key from tests/fixtures. Anyone can sign with it, so it is refused. '
                         'Use the release signing key.')
    return n, e, public


def trusted_moduli():
    """The key moduli that both shipped trust files list, as hex text."""
    found = []
    for name in ('ubuntu', 'windows'):
        try:
            data = json.loads((Path(__file__).resolve().parents[1] / name / 'update-trust.json').read_text(encoding='utf-8'))
            found.append({key['n'].lower() for key in data['keys']})
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            raise SystemExit(f'The shipped {name}/update-trust.json cannot be read, so the key cannot be checked against it. '
                             'Nothing was signed.') from None
    return found[0] & found[1]


def sign(key, index, expected_spki=None, allow_unlisted=False):
    index = Path(index)
    target = index.with_name(index.name + '.sig')
    if index.is_symlink() or not index.is_file() or os.path.lexists(target):
        raise SystemExit('Use a regular index in a fresh directory. No existing signature will be replaced.')
    with index.open('rb') as source:
        data = source.read(INDEX_LIMIT + 1)
    try:
        check_index(data)
    except (ValueError, UnicodeDecodeError, RecursionError) as error:
        raise SystemExit(f'{index} is not an update index the Update Center accepts ({error}). Nothing was signed.')
    n, _, public = public_key(key)
    if not allow_unlisted and f'{n:x}' not in trusted_moduli():
        raise SystemExit('This key is not listed in both ubuntu/update-trust.json and windows/update-trust.json, the two trust '
                         f'files checked beside this tool ({Path(__file__).resolve().parents[1]}), so no installed manager '
                         'would accept what it signs. Run this tool from a checkout or package of the release being '
                         'signed, whose trust files list the key. Nothing was signed.')
    if expected_spki is not None and hashlib.sha256(public).hexdigest() != expected_spki:
        raise SystemExit('The selected key does not match the approved public fingerprint. Nothing was signed.')
    signature = openssl('dgst', '-sha256', '-sign', key, data=data)
    # Verify against the original identity even if the key file changed between prompts.
    with tempfile.TemporaryDirectory(dir=index.parent) as tmp:
        folder = Path(tmp)
        verify, raw, encoded = folder / 'public.der', folder / 'signature', folder / 'signature.b64'
        verify.write_bytes(public)
        raw.write_bytes(signature)
        openssl('dgst', '-sha256', '-keyform', 'DER', '-verify', verify, '-signature', raw, data=data)
        encoded.write_bytes(base64.b64encode(signature) + b'\n')
        with index.open('rb') as source:
            if index.is_symlink() or source.read(INDEX_LIMIT + 1) != data:
                raise SystemExit('The index changed during signing. Signature withheld.')
        # Publish the complete sidecar without following links or clobbering another run.
        try:
            os.link(encoded, target)
        except OSError:
            raise SystemExit('Cannot create a new signature. Use a fresh local directory supporting hard links.') from None
    print(target)


def main(argv):
    allow = '--allow-unlisted-key' in argv
    if allow:
        argv = [word for word in argv if word != '--allow-unlisted-key']
    if len(argv) == 3 and argv[0] == 'sign':
        sign(argv[1], argv[2], None, allow)
    elif len(argv) == 5 and argv[0] == 'sign' and argv[3] == '--expected-spki':
        if not re.fullmatch('[0-9a-f]{64}', argv[4]):
            raise SystemExit('Expected a lowercase SHA-256 public fingerprint.')
        sign(argv[1], argv[2], argv[4], allow)
    elif len(argv) >= 3 and len(argv) % 2 == 1 and argv[0] == 'public':
        keys = []
        for path, name in zip(argv[1::2], argv[2::2]):
            n, e, _ = public_key(path)
            keys.append(dict(id=name, n=f'{n:x}', e=e))
        if len({key['id'] for key in keys}) != len(keys) or len({key['n'] for key in keys}) != len(keys):
            raise SystemExit('Each key needs its own name and its own key file.')
        print(json.dumps(dict(format=1, keys=keys, sources=SOURCES), indent=2))
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
