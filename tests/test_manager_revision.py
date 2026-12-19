# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""A manual or signed upgrade must advance the manager revision on both platforms."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
# Lower bounds allocated to each line. Keep later lines ahead when carrying changes forward.
MINIMUM = {'2.0.0': 12, '2.0.1': 13, '2.1.0': 14}


class ManagerRevision(unittest.TestCase):
    def test_release_line(self):
        package = (ROOT / 'tools/package.py').read_text(encoding='utf-8')
        line, = re.findall(r"^VERSION = '(\d+\.\d+\.\d+)(?:-[^']+)?'$", package, re.M)
        self.assertIn(line, MINIMUM, 'Allocate a higher manager revision for the new release line')
        ubuntu = (ROOT / 'ubuntu/rustctl.py').read_text(encoding='utf-8')
        windows = (ROOT / 'windows/Common.ps1').read_text(encoding='utf-8-sig')
        linux_revision, = re.findall(r'^MANAGER_REVISION = (\d+)$', ubuntu, re.M)
        windows_revision, = re.findall(r'^\$ManagementRevision = (\d+)$', windows, re.M)
        self.assertEqual(linux_revision, windows_revision)
        self.assertGreaterEqual(int(linux_revision), MINIMUM[line],
                                'The revision must advance beyond the previous release line')
