# test-scope: plugins/animation/requirements.in
import importlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
prereq = importlib.import_module("prereq")

URL = "https://ffmpeg.org/download.html"


def rows(
    tools: set[str], output: dict[str, str], core: str | None = None, code: int = 0
) -> dict[str, tuple[str, str, str]]:
    def which(name: str) -> str | None:
        return name if name in tools else None

    def run(*cmd: str) -> SimpleNamespace:
        return SimpleNamespace(
            returncode=code, stdout=output.get(cmd[-1], ""), stderr="capture.mjs: hint"
        )

    with (
        mock.patch.object(prereq.shutil, "which", which),
        mock.patch.object(prereq, "_run", run),
    ):
        return {
            name: (status, detail, remedy)
            for name, status, detail, remedy in prereq.check(core)
        }


class Rows(unittest.TestCase):
    def test_missing_tools_name_their_remedy(self) -> None:
        got = rows(set(), {})
        missing = ("FAIL", "ffmpeg missing", f"install ffmpeg ({URL})")
        self.assertEqual(got["libx264"], missing)
        self.assertEqual(got["ffmpeg-version"], missing)
        self.assertEqual(
            got["ffprobe"],
            ("FAIL", "not on PATH", f"install ffmpeg ({URL}); it ships ffprobe"),
        )
        self.assertEqual(
            got["chromium"],
            ("FAIL", "node missing", "install Node.js (https://nodejs.org)"),
        )
        self.assertNotIn("playwright_core", got)

    def test_present_tools_pass(self) -> None:
        got = rows(
            {"ffmpeg", "ffprobe", "node"},
            {
                "-encoders": " V....D libx264  H.264",
                "-version": "ffmpeg version 8.0 Copyright",
                "--probe": json.dumps({"browser_build": "1.2"}),
            },
        )
        self.assertEqual(
            tuple(got),
            prereq.ROWS,
        )
        self.assertEqual(got["libx264"], ("PASS", "ffmpeg -encoders lists libx264", ""))
        self.assertEqual(got["ffmpeg-version"], ("PASS", "8.0", ""))
        self.assertEqual(
            got["chromium"], ("PASS", "playwright-core with Chromium 1.2", "")
        )

    def test_unfit_builds(self) -> None:
        got = rows({"ffmpeg", "node"}, {"-version": "ffmpeg version 5.0.1"}, code=1)
        self.assertEqual(
            got["libx264"],
            (
                "FAIL",
                "this ffmpeg has no libx264 encoder",
                f"install an ffmpeg build with libx264 ({URL})",
            ),
        )
        self.assertEqual(
            got["ffmpeg-version"],
            (
                "FAIL",
                "5.0 is older than 5.1 (-fps_mode)",
                f"install ffmpeg 5.1 or later ({URL})",
            ),
        )
        self.assertEqual(
            got["chromium"], ("FAIL", "playwright-core or Chromium not found", "hint")
        )
        self.assertEqual(
            rows({"ffmpeg"}, {"-version": "ffmpeg version N-1"})["ffmpeg-version"],
            (
                "INFO",
                "'ffmpeg version N-1': version not parsed; -fps_mode needs 5.1",
                "",
            ),
        )

    def test_a_given_playwright_core_adds_its_row(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(rows(set(), {}, tmp)["playwright_core"][0], "FAIL")
            (Path(tmp) / "package.json").write_text(
                '{"name": "playwright-core"}', encoding="utf-8"
            )
            self.assertEqual(rows(set(), {}, tmp)["playwright_core"], ("PASS", tmp, ""))


class DecodeImport(unittest.TestCase):
    def refusal(self, modules: tuple[str, ...]) -> tuple[int, str]:
        with tempfile.TemporaryDirectory() as tmp:
            for module in modules:
                (Path(tmp) / f"{module}.py").touch()
            run = subprocess.run(
                [
                    sys.executable,
                    "-I",
                    "-S",
                    "-B",
                    "-c",
                    "import sys; sys.path[:0] = sys.argv[1:]; import decode",
                    str(HERE),
                    tmp,
                ],
                capture_output=True,
                text=True,
            )
        return run.returncode, run.stderr

    def test_packages_that_are_absent_or_lack_metadata_get_the_remedy(self) -> None:
        for modules in ((), ("cv2", "numpy")):
            with self.subTest(modules=modules):
                code, stderr = self.refusal(modules)
                self.assertEqual(code, 2, stderr)
                self.assertTrue(
                    stderr.startswith("animation: numpy: numpy not installed; run "),
                    stderr,
                )


if __name__ == "__main__":
    unittest.main()
