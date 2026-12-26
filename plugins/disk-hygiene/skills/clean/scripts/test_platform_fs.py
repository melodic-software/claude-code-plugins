# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene.py plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py lib/claude_config_dir.py
from __future__ import annotations

import ntpath
import sys
import tempfile
import unittest
from pathlib import Path, PurePosixPath
from typing import Any
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import hygiene as hygiene_facade
from hygiene_lib import constants, platform_fs, protection, rollup

hygiene: Any = hygiene_facade


class WindowsEscapingEntryTests(unittest.TestCase):
    ESCAPING = (
        "C:/Escaped/victim",
        "C:\\Escaped\\victim",
        "C:victim",
        "\\Escaped\\victim",
        "//server/share/victim",
        "\\\\server\\share\\victim",
        "..\\outside\\victim",
        "sub\\..\\..\\outside\\victim",
    )

    @staticmethod
    def snapshot_with(path: str) -> dict[str, Any]:
        return {"entries": [{"path": "ok.tmp"}, {"path": path}]}

    def test_escaping_forms_really_leave_a_windows_target(self) -> None:
        for value in self.ESCAPING:
            with self.subTest(path=value):
                joined = ntpath.normpath(
                    ntpath.join("D:\\target", *PurePosixPath(value).parts)
                )
                self.assertFalse(joined.startswith("D:\\target\\"), joined)

    def test_snapshot_entry_that_can_leave_the_target_is_refused_on_windows(
        self,
    ) -> None:
        with mock.patch.object(platform_fs, "os_key", return_value="windows"):
            for value in self.ESCAPING:
                with (
                    self.subTest(path=value),
                    self.assertRaisesRegex(constants.HygieneError, "leave the target"),
                ):
                    rollup.entry_map(self.snapshot_with(value))
            self.assertEqual(
                {"ok.tmp", "a/b.txt"},
                set(rollup.entry_map(self.snapshot_with("a/b.txt"))),
            )

    def test_vcs_evidence_repository_path_cannot_leave_the_approved_path(
        self,
    ) -> None:
        with mock.patch.object(platform_fs, "os_key", return_value="windows"):
            for value in (
                "checkout/..\\..\\outside",
                "checkout/C:\\Escaped",
                "checkout/\\x",
            ):
                with self.subTest(path=value):
                    payload = {
                        "version": 1,
                        "repositories": [
                            {"path": value, "remote": None, "stash_copies": []}
                        ],
                    }
                    with self.assertRaisesRegex(
                        constants.HygieneError, "outside approved"
                    ):
                        hygiene.validate_vcs_evidence(payload, ["checkout"])

    def test_the_same_names_stay_legal_on_linux(self) -> None:
        with mock.patch.object(platform_fs, "os_key", return_value="linux"):
            entries = rollup.entry_map(self.snapshot_with("C:\\Escaped\\victim"))
        self.assertIn("C:\\Escaped\\victim", entries)


class DirectPlatformFsOwnerPatchTests(unittest.TestCase):
    def test_protection_reads_platform_fs_directly_when_patched(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            child = root / "artifact.tmp"
            child.write_text("x", encoding="utf-8")
            with (
                mock.patch.object(
                    platform_fs, "mount_state", return_value=(True, None)
                ),
                mock.patch.object(platform_fs, "system_roots", return_value=[]),
            ):
                reasons = protection.hard_protection(child, root, exact_names=set())
        self.assertIn("nested-mount-point", reasons)

    def test_owner_patch_reaches_engine_after_facade_rebind(self) -> None:
        from hygiene_lib._runtime import bind_facade, current_facade, engine

        previous = current_facade()
        self.addCleanup(bind_facade, previous)
        bind_facade(previous)
        with mock.patch.object(platform_fs, "mount_state", return_value=(True, None)):
            self.assertEqual((True, None), engine.mount_state(Path("/any"), None))

    def test_mountinfo_decoder_decodes_octal_escapes(self) -> None:
        self.assertEqual(
            "/mnt/data disk", platform_fs.decode_mountinfo_path("/mnt/data\\040disk")
        )
        self.assertEqual("/mnt/a\tb", platform_fs.decode_mountinfo_path("/mnt/a\\011b"))
        self.assertEqual(
            "/mnt/back\\slash",
            platform_fs.decode_mountinfo_path("/mnt/back\\134slash"),
        )
        self.assertEqual(
            "/mnt/two  spaces",
            platform_fs.decode_mountinfo_path("/mnt/two\\040\\040spaces"),
        )

    def test_mountinfo_decoder_leaves_non_octal_sequences_verbatim(self) -> None:
        self.assertEqual(
            "/plain/path", platform_fs.decode_mountinfo_path("/plain/path")
        )
        self.assertEqual(
            "/mnt/x\\81a", platform_fs.decode_mountinfo_path("/mnt/x\\81a")
        )
        self.assertEqual("/mnt/x\\04", platform_fs.decode_mountinfo_path("/mnt/x\\04"))

    def test_os_drive_markers_exclude_per_volume_metadata(self) -> None:
        markers = {
            str(path).replace("\\", "/").casefold()
            for path in platform_fs.os_drive_markers(
                platform_key="windows", windows_roots=[Path("C:/"), Path("D:/")]
            )
        }
        self.assertIn("d:/windows", markers)
        self.assertIn("d:/programdata", markers)
        self.assertNotIn("d:/system volume information", markers)
        self.assertNotIn("d:/$recycle.bin", markers)

    def test_windows_system_folders_are_protected_on_every_drive(self) -> None:
        roots = {
            str(path).replace("\\", "/").casefold()
            for path in platform_fs.system_roots(
                platform_key="windows", windows_roots=[Path("C:/"), Path("D:/")]
            )
        }
        self.assertIn("c:/system volume information", roots)
        self.assertIn("d:/system volume information", roots)
        self.assertIn("d:/$recycle.bin", roots)


if __name__ == "__main__":
    unittest.main()
