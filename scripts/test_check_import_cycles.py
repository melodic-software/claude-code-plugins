# test-scope: scripts/check-import-cycles.py
from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

GATE = Path(__file__).resolve().parent / "check-import-cycles.py"


def run_checker(files: dict[str, str], *extra_args: str) -> tuple[int, str, str]:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for rel, body in files.items():
            target = root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(body + "\n", encoding="utf-8")
        result = subprocess.run(
            [sys.executable, str(GATE), "--root", str(root), *extra_args],
            capture_output=True,
            text=True,
            check=False,
        )
        return result.returncode, result.stdout, result.stderr


class ImportCycleCheckerTest(unittest.TestCase):
    def test_acyclic_python_and_typescript_pass(self) -> None:
        files = {
            "plugins/demo/leaf.py": "VALUE = 1",
            "plugins/demo/mid.py": "from leaf import VALUE\nX = VALUE + 1",
            "plugins/demo/top.py": "import mid\nY = mid.X",
            "plugins/demo/types.ts": "export type Item = { id: string };",
            "plugins/demo/view.ts": "import type { Item } from './types.js';\nexport const id = (x: Item) => x.id;",
        }
        code, out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 0, out + err)
        self.assertIn("0 unallowlisted import cycles", out)

    def test_planted_python_top_level_cycle_fails(self) -> None:
        files = {
            "plugins/demo/a.py": "import b",
            "plugins/demo/b.py": "import a",
        }
        code, _out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("IMPORT CYCLE (python", err)
        self.assertIn("plugins/demo/a.py", err)
        self.assertIn("plugins/demo/b.py", err)

    def test_planted_python_function_local_cycle_fails(self) -> None:
        files = {
            "plugins/demo/exporter.py": "from responder import handle",
            "plugins/demo/responder.py": (
                "def handle() -> None:\n    from exporter import helper\n    helper()"
            ),
        }
        code, _out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("plugins/demo/exporter.py", err)
        self.assertIn("plugins/demo/responder.py", err)

    def test_planted_typescript_cycle_fails(self) -> None:
        files = {
            "plugins/demo/lib.ts": "import type { Sky } from './sky.js';\nexport const x = 1;",
            "plugins/demo/sky.ts": "import { x } from './lib.js';\nexport type Sky = typeof x;",
        }
        code, _out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("IMPORT CYCLE (js/ts", err)
        self.assertIn("plugins/demo/lib.ts", err)
        self.assertIn("plugins/demo/sky.ts", err)

    def test_js_comments_do_not_trigger_false_cycle(self) -> None:
        files = {
            "plugins/demo/lib.ts": "// import './sky.js'\n/* import './sky.js' */\nexport const x = 1;",
            "plugins/demo/sky.ts": "import { x } from './lib.js';\nexport const y = x;",
        }
        code, out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 0, out + err)

    def test_js_string_and_template_literals_do_not_trigger_false_cycle(self) -> None:
        files = {
            "plugins/demo/a.ts": (
                "export const snippet = `\n"
                'import "./b.js";\n'
                'import { x } from "./b.js";\n'
                "`;\n"
                "export const quoted = \"import './b.js';\";\n"
                "export const x = 1;"
            ),
            "plugins/demo/b.ts": "import { x } from './a.js';\nexport const y = x;",
        }
        code, out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 0, out + err)

    def test_dotted_typescript_basenames_detect_cycles(self) -> None:
        with_js_ext = {
            "plugins/demo/signals.gen.ts": "import { x } from './consumer.js';\nexport const s = x;",
            "plugins/demo/consumer.ts": "import { s } from './signals.gen.js';\nexport const x = s;",
        }
        code, _out, err = run_checker(with_js_ext, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("plugins/demo/signals.gen.ts", err)
        self.assertIn("plugins/demo/consumer.ts", err)

        extensionless = {
            "plugins/demo/foo.gen.ts": "import { x } from './bar';\nexport const f = x;",
            "plugins/demo/bar.ts": "import { f } from './foo.gen';\nexport const x = f;",
        }
        code, _out, err = run_checker(extensionless, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("plugins/demo/foo.gen.ts", err)
        self.assertIn("plugins/demo/bar.ts", err)

    def test_js_regex_literals_do_not_corrupt_scanning(self) -> None:
        regex_with_import = {
            "plugins/demo/a.ts": 'export const pattern = /import(".")/;\nexport const x = 1;',
            "plugins/demo/index.ts": "import { x } from './a.js';\nexport const y = x;",
        }
        code, out, err = run_checker(regex_with_import, "--no-allowlist")
        self.assertEqual(code, 0, out + err)

        backtick_regex_then_real_cycle = {
            "plugins/demo/a.ts": (
                "export const re = /`/g;\n"
                "export async function load() { return import('./b.js'); }"
            ),
            "plugins/demo/b.ts": "import { re } from './a.js';\nexport const copy = re;",
        }
        code, _out, err = run_checker(backtick_regex_then_real_cycle, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("plugins/demo/a.ts", err)
        self.assertIn("plugins/demo/b.ts", err)

        backtick_regex_then_template = {
            "plugins/demo/a.ts": (
                "export const re = /`/g;\n"
                'export const snippet = `import "./b.js";`;\n'
                "export const x = 1;"
            ),
            "plugins/demo/b.ts": "import { x } from './a.js';\nexport const y = x;",
        }
        code, out, err = run_checker(backtick_regex_then_template, "--no-allowlist")
        self.assertEqual(code, 0, out + err)

    def test_python_relative_import_from_package_init_detects_cycle(self) -> None:
        files = {
            "plugins/pkg/__init__.py": "VERSION = '1.0'\nfrom .a import run",
            "plugins/pkg/a.py": "from . import VERSION\ndef run() -> str: return VERSION",
        }
        code, _out, err = run_checker(files, "--no-allowlist")
        self.assertEqual(code, 1, err)
        self.assertIn("plugins/pkg/__init__.py", err)
        self.assertIn("plugins/pkg/a.py", err)

    def test_allowlist_permits_contained_cycle_and_rejects_escape(self) -> None:
        contained = {
            "plugins/legacy/a.py": "import b",
            "plugins/legacy/b.py": "import a",
        }
        code, out, err = run_checker(contained, "--allowlist-prefix", "plugins/legacy/")
        self.assertEqual(code, 0, out + err)

        escaped = {
            "plugins/legacy/a.py": "from ..clean import b",
            "plugins/legacy/__init__.py": "",
            "plugins/clean/__init__.py": "",
            "plugins/clean/b.py": "from ..legacy import a",
        }
        code, _out, err = run_checker(escaped, "--allowlist-prefix", "plugins/legacy/")
        self.assertEqual(code, 1, err)
        self.assertIn("IMPORT CYCLE (python", err)

    def test_stale_allowlist_entry_fails_ratchet(self) -> None:
        clean = {
            "plugins/legacy/a.py": "X = 1",
            "plugins/legacy/b.py": "from a import X",
        }
        code, _out, err = run_checker(clean, "--allowlist-prefix", "plugins/legacy/")
        self.assertEqual(code, 1, err)
        self.assertIn("STALE ALLOWLIST ENTRY", err)
        self.assertIn("plugins/legacy/", err)


if __name__ == "__main__":
    unittest.main()
