# test-scope: plugins/animation/requirements.in plugins/animation/scripts/pydeps.json
# test-scope: plugins/animation/.claude-plugin/plugin.json plugins/animation/skills/rotoscope/scripts/roto.js
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
import prereq

HERE = Path(__file__).resolve().parent
MISSING = [
    f"{name} ({detail})"
    for name, status, detail, _ in prereq.check()
    if status == "FAIL"
]


@unittest.skipUnless(
    not MISSING, f"animation prerequisites missing: {', '.join(MISSING)}"
)
class SyntheticRegress(unittest.TestCase):
    def test_synthetic(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = subprocess.run(
                [
                    sys.executable,
                    str(HERE / "regress.py"),
                    "--synthetic",
                    str(Path(tmp) / "work"),
                ],
                capture_output=True,
                text=True,
            )
        self.assertEqual(r.returncode, 0, r.stdout[-4000:] + r.stderr[-4000:])


if __name__ == "__main__":
    unittest.main()
