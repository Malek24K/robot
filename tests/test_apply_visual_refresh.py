"""Integration tests against the supplied original and edited VIMO lib trees.

Run from the task workspace; alternatively set VIMO_TEST_ORIGINAL and
VIMO_TEST_UPDATED to folders containing the original/updated lib directories.
"""
from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

INSTALLER = Path(__file__).resolve().parents[1]
TASK = INSTALLER.parent
spec = importlib.util.spec_from_file_location(
    "vimo_visual_installer", INSTALLER / "tools/apply_visual_refresh.py"
)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def snapshot(path):
    return {str(p.relative_to(path)): p.read_bytes()
            for p in path.rglob("*") if p.is_file()}


class VisualRefreshTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="vimo visual test ")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.project = self.root / "Flutter project with spaces"
        self.package = self.root / "Visual package with spaces"
        original = Path(os.environ.get("VIMO_TEST_ORIGINAL", TASK / "original"))
        updated = Path(os.environ.get("VIMO_TEST_UPDATED", TASK / "project"))
        shutil.copytree(original / "lib", self.project / "lib")
        shutil.copytree(updated / "lib", self.package / "lib")
        shutil.copy2(INSTALLER / "visual_manifest.json", self.package / "visual_manifest.json")
        self.manifest = json.loads((self.package / "visual_manifest.json").read_text())
        self.entries = self.manifest["files"]
        for relative, content in {
            "pubspec.yaml": b"name: unchanged_vimo\ncustom_user_setting: keep\n",
            "android/app/src/main/kotlin/NativeBridge.kt": b"native bridge preserved",
            "ios/Runner/Info.plist": b"native permissions preserved",
            "assets/shop/vimo_front.png": b"existing robot artwork preserved",
            "lib/local_user_note.txt": b"unrelated local file preserved",
        }.items():
            target = self.project / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(content)
        self.before = snapshot(self.project)

    def backups(self):
        return list(self.root.glob("Flutter project with spaces_VIMO_UI_BACKUP_*"))

    def install(self):
        return module.apply(self.project, self.package)

    def test_check_and_apply_only_reviewed_28_keep_all_other_files(self):
        self.assertEqual(len(self.entries), 28)
        self.assertEqual(len(list((self.project / "lib").rglob("*.dart"))), 194)
        checked = module.apply(self.project, self.package, check=True)
        self.assertEqual(checked["files_to_change"], 28)
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(self.backups(), [])
        result = self.install()
        self.assertEqual(result["files_to_change"], 28)
        expected = dict(self.before)
        for entry in self.entries:
            expected[entry["path"]] = (self.package / entry["path"]).read_bytes()
        self.assertEqual(snapshot(self.project), expected)
        self.assertEqual(sum(self.before[p] != expected[p] for p in expected), 28)
        backup = Path(result["backup"])
        self.assertEqual(backup.parent, self.project.parent)
        self.assertFalse(module._inside(backup, self.project))
        for entry in self.entries:
            self.assertEqual((backup / entry["path"]).read_bytes(), self.before[entry["path"]])

    def test_cli_locates_payload_from_its_package_and_accepts_spaces(self):
        tools = self.package / "tools"
        tools.mkdir()
        script = tools / "apply_visual_refresh.py"
        shutil.copy2(INSTALLER / "tools/apply_visual_refresh.py", script)
        result = subprocess.run(
            [sys.executable, str(script), "--project", str(self.project), "--check"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('"files_to_change": 28', result.stdout)
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(self.backups(), [])

    def test_manifest_cannot_expand_patch_to_business_logic(self):
        self.manifest["files"][0]["path"] = "lib/features/shop/domain/entities/shop_models.dart"
        (self.package / "visual_manifest.json").write_text(json.dumps(self.manifest))
        with self.assertRaisesRegex(module.RefreshError, "outside this visual-only patch"):
            self.install()
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(self.backups(), [])

    def test_idempotent_second_apply_makes_no_backup_or_changes(self):
        self.install()
        once = snapshot(self.project)
        backups = self.backups()
        result = self.install()
        self.assertEqual(result["files_to_change"], 0)
        self.assertEqual(result["already_current"], 28)
        self.assertIsNone(result["backup"])
        self.assertEqual(snapshot(self.project), once)
        self.assertEqual(self.backups(), backups)

    def test_conflict_is_refused_before_any_write(self):
        target = self.project / self.entries[-1]["path"]
        target.write_bytes(target.read_bytes() + b"\n// later user changes\n")
        before = snapshot(self.project)
        with self.assertRaisesRegex(module.RefreshError, "Local changes"):
            self.install()
        self.assertEqual(snapshot(self.project), before)
        self.assertEqual(self.backups(), [])

    def test_restore_returns_exact_original_project_and_is_idempotent(self):
        result = self.install()
        backup = Path(result["backup"])
        checked = module.restore(backup, check=True)
        self.assertEqual(checked["files_to_change"], 28)
        restored = module.restore(backup)
        self.assertEqual(restored["files_to_change"], 28)
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(module.restore(backup)["files_to_change"], 0)

    def test_restore_refuses_to_clobber_later_edits(self):
        result = self.install()
        target = self.project / self.entries[-1]["path"]
        target.write_bytes(target.read_bytes() + b"\n// newer UI edit\n")
        before = snapshot(self.project)
        with self.assertRaisesRegex(module.RefreshError, "Later edits"):
            module.restore(Path(result["backup"]))
        self.assertEqual(snapshot(self.project), before)

    def test_tampered_payload_refused_without_project_mutation(self):
        target = self.package / self.entries[0]["path"]
        target.write_bytes(target.read_bytes() + b"\n// tampered\n")
        with self.assertRaisesRegex(module.RefreshError, "integrity"):
            self.install()
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(self.backups(), [])

    def test_traversal_manifest_refused_without_touching_outside_file(self):
        outside = self.root / "outside.dart"
        outside.write_bytes(b"must remain unchanged")
        self.manifest["files"][0]["path"] = "../outside.dart"
        (self.package / "visual_manifest.json").write_text(json.dumps(self.manifest))
        with self.assertRaisesRegex(module.RefreshError, "Unsafe manifest path"):
            self.install()
        self.assertEqual(outside.read_bytes(), b"must remain unchanged")
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(self.backups(), [])

    def test_symlink_target_refused(self):
        target = self.project / self.entries[0]["path"]
        outside = self.root / "outside.dart"
        outside.write_bytes(target.read_bytes())
        target.unlink()
        try:
            target.symlink_to(outside)
        except OSError as exc:
            self.skipTest(f"Symlinks are unavailable: {exc}")
        before = outside.read_bytes()
        with self.assertRaisesRegex(module.RefreshError, "Symbolic links"):
            self.install()
        self.assertEqual(outside.read_bytes(), before)
        self.assertTrue(target.is_symlink())
        self.assertEqual(self.backups(), [])

    def test_mid_write_failure_rolls_back_already_written_targets(self):
        fail_target = self.project / self.entries[1]["path"]
        actual_write = module._atomic_write
        def write(path, data):
            if path == fail_target:
                raise OSError("simulated write failure")
            return actual_write(path, data)
        with patch.object(module, "_atomic_write", side_effect=write):
            with self.assertRaisesRegex(module.RefreshError, "rolled back"):
                self.install()
        self.assertEqual(snapshot(self.project), self.before)
        self.assertEqual(len(self.backups()), 1)
        metadata = json.loads((self.backups()[0] / "backup_manifest.json").read_text())
        self.assertEqual(metadata["state"], "interrupted")


if __name__ == "__main__":
    unittest.main(verbosity=2)
