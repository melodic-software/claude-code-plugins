# test-scope: plugins/animation/requirements.in
# test-scope: plugins/animation/skills/rotoscope/scripts/extract.py
"""extract.py, learn.py and inkstats.py --pack in turn over a small synthetic work dir.

Standard library only at module level; the test skips, naming what is missing, when a prerequisite other than
the browser is absent.
"""

import contextlib
import importlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
PLUGIN = HERE.parents[2]
for folder in (PLUGIN / "scripts", PLUGIN / "skills/rotoscope/scripts", HERE):
    sys.path.insert(0, str(folder))
prereq = importlib.import_module("prereq")

MISSING = [
    f"{name} ({detail})"
    for name, status, detail, _ in prereq.check()
    if status == "FAIL" and name not in ("node", "chromium")
]
FPS, HOLD, DRAWINGS = 24, 3, 16
W, H = 480, 320


def write_work(work: Path) -> None:
    """Ink frames around DRAWINGS different scatters of polygons and gouges, each held HOLD frames."""
    cv2, np = importlib.import_module("cv2"), importlib.import_module("numpy")
    rng = np.random.default_rng(5)
    (work / "src").mkdir(parents=True)
    (work / "d").mkdir()
    times = [k * HOLD / FPS for k in range(DRAWINGS + 1)]
    for k in range(DRAWINGS):
        img = np.full((H, W, 3), (224, 233, 239), np.uint8)
        cv2.rectangle(img, (5 + k % 2, 5), (W - 6, H - 6), (17, 17, 19), 6)
        cv2.rectangle(img, (30, H // 3), (W - 40, H - 30), (17, 17, 19), -1)
        for _ in range(12):
            x, y = int(rng.integers(40, W - 90)), int(rng.integers(20, H - 50))
            points = np.array([x, y]) + rng.integers(0, 36, (3, 2))
            cv2.fillPoly(img, [points.astype(np.int32)], (17, 17, 19), cv2.LINE_AA)
            cv2.line(img, (x, y + 9), (x + 30, y + 12), (224, 233, 239), 3, cv2.LINE_AA)
        grain = rng.integers(0, 12, (H, W, 1))
        img = np.clip(img + grain, 0, 255).astype(np.uint8)
        cv2.imwrite(str(work / f"src/d{k:03d}.png"), img)
    index = {
        "w": W,
        "h": H,
        "duration": times[-1],
        "drawings": [[k, times[k], times[k + 1]] for k in range(DRAWINGS)],
    }
    (work / "d/index.json").write_text(json.dumps(index), encoding="utf-8")


def brute_miss(learn: Any, group: Any, parts: Any, s: str, ref: float) -> float:
    """The widening need by definition: every pair's values against the span of all other pairs' values."""
    sides = [[learn.value([parts[j] for j in side], s) for side in p] for p in group]
    need = 0.0
    for i, own in enumerate(sides):
        rest = [v for j, vs in enumerate(sides) if j != i for v in vs if v is not None]
        rest = rest or [ref]
        for v in own:
            if v is not None:
                need = max(need, min(rest) - v, v - max(rest))
    return need


@unittest.skipUnless(
    not MISSING, f"animation prerequisites missing: {', '.join(MISSING)}"
)
class LearnAndCheck(unittest.TestCase):
    def test_a_learned_pack_accepts_its_source(self) -> None:
        extract, inkstats, learn = map(
            importlib.import_module, ("extract", "inkstats", "learn")
        )
        with tempfile.TemporaryDirectory() as tmp:
            work, pack = Path(tmp) / "work", Path(tmp) / "pack"
            write_work(work)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                extract.main([str(work), "--jobs", "1", "--only", "0-7"])
                extract.main([str(work), "--jobs", "1", "--only", "8-15"])
                summary = Path(tmp) / "source.json"
                rows_out = Path(tmp) / "rows.json"
                inkstats.main(
                    [str(work), "--json", str(summary), "--rows", str(rows_out)]
                )
                near = json.loads(summary.read_text(encoding="utf-8"))
                near["per_second"] *= 3
                negative = Path(tmp) / "fast.json"
                negative.write_text(json.dumps(near), encoding="utf-8")
                learn.main(
                    [str(work), str(pack), "--seg", "0.25", "--negative", str(negative)]
                )
            with contextlib.redirect_stdout(out):
                code = inkstats.main([str(work), "--pack", str(pack)])
            rows = json.loads(rows_out.read_text(encoding="utf-8"))
            style = json.loads((pack / "style.json").read_text(encoding="utf-8"))
            trace = json.loads((work / "d/d000.json").read_text(encoding="utf-8"))

        self.assertEqual(list(rows[0])[-3:], ["t", "boil", "hold"])
        self.assertFalse({"mask", "anchor"} & set(rows[0]))
        self.assertEqual(trace["sharp"], [2.0, 0.9])
        self.assertEqual([t["lv"] for t in trace["tones"]], [50, 90, 165, 205])
        self.assertTrue(trace["paths"])
        self.assertEqual(code, 0, out.getvalue())
        self.assertRegex(out.getvalue(), r"\| offstep \| 0 \| .* \| 0\.00 \| yes \|")

        parts = list(inkstats.segment(rows, inkstats.edges(rows, None, 0.25)))
        calib = learn.pairs(parts)[0::2]
        rule = style["heldout"]["rule"]
        for s in style["check"]:
            with self.subTest(s):
                ref = learn.value(parts, s)
                self.assertEqual(
                    rule[s]["heldout_max_miss"],
                    round(brute_miss(learn, calib, parts, s, ref), 4),
                )
                sides = [
                    learn.value([parts[j] for j in side], s)
                    for p in calib
                    for side in p
                ]
                lo, hi = style["bands"][s]
                kept = [v for v in sides if v is not None]
                self.assertEqual(
                    rule[s]["calibration_pass"],
                    f"{sum(lo <= v <= hi for v in kept)}/{len(kept)}",
                )
        self.assertGreater(rule["per_second"]["control_margins"]["fast"], 0)
        self.assertEqual(rule["per_second"]["capped_by"], ["fast"])


if __name__ == "__main__":
    unittest.main()
