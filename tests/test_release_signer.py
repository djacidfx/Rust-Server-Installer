# SPDX-License-Identifier: GPL-3.0-only
"""Offline signer tests. Every key is disposable and local to this test."""
import base64
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

with patch.object(sys, 'path', [str(Path(__file__).resolve().parents[1]), *sys.path]):
    from tools import sign_update_index as signer


class ReleaseSigner(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.folder = Path(scratch.name)
        self.index = self.folder / 'index.json'
        self.index.write_text(json.dumps(dict(format=1, product=signer.PRODUCT, sequence=1,
                                             published='2026-01-01T00:00:00Z', expires='2099-01-01T00:00:00Z',
                                             channels=dict.fromkeys(signer.CHANNELS), next_source=None, releases=[])))
        self.output = self.folder / 'index.json.sig'
        self.key = self.generate('one')

    def generate(self, name):
        path = self.folder / name
        subprocess.run(['openssl', 'genrsa', '-out', path, '3072'], check=True, capture_output=True)
        return path

    def test_only_public_parameters_and_approved_fingerprint(self):
        public = subprocess.check_output(['openssl', 'pkey', '-in', self.key, '-pubout', '-outform', 'DER'])
        with patch.object(signer, 'openssl', wraps=signer.openssl) as calls:
            signer.main(['sign', str(self.key), str(self.index), '--expected-spki', hashlib.sha256(public).hexdigest(), '--allow-unlisted-key'])
        for call in calls.call_args_list:
            if '-text' in call.args:
                self.assertIn('-pubin', call.args)
                self.assertNotIn(self.key, call.args)
        self.assertEqual(len(base64.b64decode(self.output.read_bytes().strip(), validate=True)), 384)

    def test_unapproved_key_never_reaches_signing(self):
        with patch.object(signer, 'openssl', wraps=signer.openssl) as calls:
            with self.assertRaisesRegex(SystemExit, 'fingerprint'):
                signer.sign(self.key, self.index, '0'*64, allow_unlisted=True)
        self.assertFalse(any('-sign' in call.args for call in calls.call_args_list))
        self.assertFalse(self.output.exists())

    def test_changed_key_cannot_publish_signature(self):
        other = self.generate('two')
        original = signer.openssl

        def changed(*args, **kwargs):
            if '-sign' in args:
                args = (*args[:-1], other)
            return original(*args, **kwargs)

        with patch.object(signer, 'openssl', changed), self.assertRaisesRegex(SystemExit, 'OpenSSL'):
            signer.sign(self.key, self.index, allow_unlisted=True)
        self.assertFalse(self.output.exists())

    def test_changed_index_withholds_signature(self):
        original = signer.openssl

        def changed(*args, **kwargs):
            if '-sign' in args:
                self.index.write_bytes(b'changed')
            return original(*args, **kwargs)

        with patch.object(signer, 'openssl', changed), self.assertRaisesRegex(SystemExit, 'index changed'):
            signer.sign(self.key, self.index, allow_unlisted=True)
        self.assertFalse(self.output.exists())

    def test_key_outside_the_shipped_trust_files_is_refused(self):
        with patch.object(signer, 'openssl', wraps=signer.openssl) as calls:
            with self.assertRaisesRegex(SystemExit, 'not listed in both ubuntu/update-trust.json and windows/update-trust.json.*checkout or package of the release being signed'):
                signer.sign(self.key, self.index)
        self.assertFalse(any('-sign' in call.args for call in calls.call_args_list))
        self.assertFalse(self.output.exists())

    def test_key_listed_in_both_trust_files_signs(self):
        n, _, _ = signer.public_key(self.key)
        with patch.object(signer, 'trusted_moduli', return_value={f'{n:x}'}):
            signer.sign(self.key, self.index)
        self.assertTrue(self.output.exists())

    def test_shipped_trust_files_list_both_release_keys(self):
        self.assertEqual(len(signer.trusted_moduli()), 2)

    def test_existing_signature_or_link_is_never_replaced(self):
        self.output.write_bytes(b'keep')
        with self.assertRaises(SystemExit):
            signer.sign(self.key, self.index, allow_unlisted=True)
        self.assertEqual(self.output.read_bytes(), b'keep')
        self.output.unlink()
        self.output.symlink_to(self.folder / 'missing')
        with self.assertRaises(SystemExit):
            signer.sign(self.key, self.index, allow_unlisted=True)
        self.assertTrue(self.output.is_symlink())
        self.assertFalse(self.output.exists())
