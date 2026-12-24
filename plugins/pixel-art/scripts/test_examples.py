import contextlib
import importlib.machinery
import importlib.util
import io
import json
import pathlib
import sys
import tempfile
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import backends
import palette
import render

ROOT = pathlib.Path(__file__).resolve().parents[1]
Png = tuple[int, int, list[list[tuple[int, ...]]]]


def load(name, relative):
    path = ROOT / relative
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class CopiedWalkerTest(unittest.TestCase):
    def test_blacksmith_finds_kit_from_a_folder_directly_under_the_root(self):
        source = ROOT / "examples/walker/blacksmith.py"
        copied = pathlib.Path(source.anchor) / "copied-walker" / source.name
        loader = importlib.machinery.SourceFileLoader("blacksmith", str(source))
        spec = importlib.machinery.ModuleSpec("blacksmith", loader, origin=str(copied))
        spec.has_location = True
        module = importlib.util.module_from_spec(spec)
        with mock.patch.object(sys, "path", sys.path.copy()):
            loader.exec_module(module)
        self.assertEqual(module.HERE, copied.parent)


class ExampleSheetTest(unittest.TestCase):
    def render_example(
        self, name: str, relative: str
    ) -> tuple[Any, pathlib.Path, Png, dict[str, Any]]:
        module = load(name, relative)
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        out = pathlib.Path(work.name)
        render.render(module.build(), out, scale=1)
        meta = json.loads((out / "sheet.json").read_text())
        return module, out, palette.read_png(out / "sheet.png"), meta

    def test_a2_ground_is_768_by_576(self):
        _module, _out, png, meta = self.render_example(
            "a2_ground", "examples/tileset/a2_ground.py"
        )
        width, height, sheet = png
        self.assertEqual((width, height), (768, 576))
        self.assertNotEqual(sheet[0][0][3], 0)
        self.assertEqual(meta["meta"]["size"], {"w": 768, "h": 576})
        self.assertEqual(
            meta["frames"]["b00"]["frame"], {"x": 0, "y": 0, "w": 96, "h": 144}
        )
        self.assertEqual(
            meta["frames"]["b08"]["frame"], {"x": 0, "y": 144, "w": 96, "h": 144}
        )
        self.assertEqual(len(meta["frames"]), 32)
        lip = {palette.hex_rgb("#c2a15a"), palette.hex_rgb("#9a7a3a")}
        for x, y in ((2, 100), (93, 100), (48, 50), (48, 141)):
            self.assertIn(sheet[y][x][:3], lip, (x, y))
        self.assertNotIn(sheet[96][48][:3], lip)
        self.assertIn(sheet[24][72][:3], lip)
        self.assertNotIn(sheet[2][50][:3], lip)
        self.assertNotIn(sheet[24][24][:3], lip)

    def test_window_png_is_192_and_regions_differ(self):
        module, _out, png, meta = self.render_example(
            "window_mz", "examples/ui/window_mz.py"
        )
        width, height, sheet = png
        self.assertEqual((width, height), (192, 192))
        background = sheet[0][0]
        frame = sheet[0][96]
        pattern = sheet[100][10]
        self.assertEqual(background[3], 255)
        self.assertNotEqual(background, frame)
        self.assertNotEqual(background, pattern)
        self.assertEqual(sheet[96][144][3], 255)
        self.assertEqual(sheet[24][132][:3], palette.hex_rgb("#f8f0c0"))
        self.assertEqual(sheet[150][102][:3], palette.hex_rgb(module.text_hex(0)))
        self.assertEqual(sheet[186][186][:3], palette.hex_rgb(module.text_hex(31)))
        self.assertEqual(
            meta["frames"]["window"]["frame"], {"x": 0, "y": 0, "w": 192, "h": 192}
        )
        self.assertEqual(meta["meta"]["size"], {"w": 192, "h": 192})

    def test_spark_sheet_is_five_columns(self):
        _module, out, png, meta = self.render_example(
            "spark_mz", "examples/vfx/spark_mz.py"
        )
        width, height, sheet = png
        self.assertEqual((width, height), (960, 192))
        self.assertEqual(sheet[96][96][3], 255)
        self.assertEqual(sheet[96][116][3], 0)
        self.assertEqual(sheet[96][384 + 116][3], 255)
        self.assertEqual(sheet[96][576 + 96][:3], palette.hex_rgb("#e05020"))
        self.assertTrue(
            all(sheet[y][x][3] == 0 for y in range(192) for x in range(768, 960))
        )
        self.assertTrue((out / "spark.gif").exists())
        self.assertEqual(meta["meta"]["size"], {"w": 960, "h": 192})
        self.assertEqual(
            meta["frames"]["fx0"]["frame"], {"x": 0, "y": 0, "w": 192, "h": 192}
        )
        self.assertEqual(
            meta["frames"]["fx2"]["frame"], {"x": 384, "y": 0, "w": 192, "h": 192}
        )
        self.assertEqual(meta["meta"]["frameTags"][0]["name"], "spark")


ROUTED = (
    ("a2_ground", "examples/tileset/a2_ground.py", 4),
    ("window_mz", "examples/ui/window_mz.py", 4),
    ("spark_mz", "examples/vfx/spark_mz.py", 2),
)


class BackendRoutingTest(unittest.TestCase):
    def test_native_backend_matches_render_for_tileset_ui_vfx(self):
        for name, relative, scale in ROUTED:
            with self.subTest(example=name), tempfile.TemporaryDirectory() as tmp:
                module = load(name, relative)
                direct, routed = (
                    pathlib.Path(tmp) / "direct",
                    pathlib.Path(tmp) / "routed",
                )
                expected = render.render(module.build(), direct, scale)
                with contextlib.redirect_stdout(io.StringIO()):
                    written = backends.run(
                        module.build(),
                        routed,
                        backends.RunOptions(backend="native", scale=scale, env={}),
                    )
                self.assertEqual(sorted(written), sorted(expected))
                self.assertEqual(
                    (routed / "sheet.png").read_bytes(),
                    (direct / "sheet.png").read_bytes(),
                )

    def test_missing_aseprite_notice_then_native_artifact_for_tileset(self):
        module = load("a2_ground", "examples/tileset/a2_ground.py")
        with tempfile.TemporaryDirectory() as tmp:
            out = pathlib.Path(tmp) / "out"
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                backends.run(
                    module.build(),
                    out,
                    backends.RunOptions(backend="aseprite", scale=1, env={"PATH": tmp}),
                )
            self.assertEqual(
                buf.getvalue().strip(), backends.NOTICES["aseprite-missing"]
            )
            self.assertTrue((out / "sheet.png").is_file())
            self.assertFalse((out / "source.aseprite").exists())


if __name__ == "__main__":
    unittest.main()
