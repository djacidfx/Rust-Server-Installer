"""Check that the offline downloads reproduce the original Windows archives."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

with patch.object(sys, "path", [str(Path(__file__).resolve().parents[1]), *sys.path]):
    from academy.build import build


class AcademyArchive(unittest.TestCase):
    def test_zip_is_identical_across_host_defaults(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "example.txt"
            source.write_bytes(b"test\n")
            results = []
            for host in (0, 3):
                class HostInfo(zipfile.ZipInfo):
                    def __init__(self, *args, **kwargs):
                        super().__init__(*args, **kwargs)
                        self.create_system = host

                archive = root / f"{host}.zip"
                with patch.object(zipfile, "ZipInfo", HostInfo):
                    build.write_zip(archive, [("example.txt", source)])
                with zipfile.ZipFile(archive) as saved:
                    self.assertEqual(saved.read("example.txt"), source.read_bytes())
                    self.assertEqual(saved.getinfo("example.txt").create_system, 0)
                results.append(archive.read_bytes())
            self.assertEqual(*results)
