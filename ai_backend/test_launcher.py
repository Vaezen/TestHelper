import tempfile
import unittest
import zipfile
from pathlib import Path
import launcher

class UpdateTests(unittest.TestCase):
    def test_versions(self):
        self.assertGreater(launcher.version_tuple("ai-v0.10.0"), launcher.version_tuple("ai-v0.2.0"))
        with self.assertRaises(ValueError):
            launcher.version_tuple("../bad")

    def test_unsafe_archive(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            archive = root / "test.zip"
            with zipfile.ZipFile(archive, "w") as bundle:
                bundle.writestr("../outside.txt", "bad")
            with self.assertRaises(ValueError):
                launcher.extract_verified(archive, root / "out")
            self.assertFalse((root / "outside.txt").exists())

    def test_valid_archive(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            archive = root / "test.zip"
            with zipfile.ZipFile(archive, "w") as bundle:
                bundle.writestr("src/Launch.lua", "test")
            launcher.extract_verified(archive, root / "out")
            self.assertEqual((root / "out/src/Launch.lua").read_text(), "test")
