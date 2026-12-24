# test-scope: scripts/eval_grader_bundle_map.py scripts/check-eval-grader-separation.py
from __future__ import annotations

import importlib
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

bundle_map = importlib.import_module("eval_grader_bundle_map")

for _git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


class TestStripGeneratedBanner(unittest.TestCase):
    def test_markdown_with_frontmatter(self) -> None:
        canonical = "---\nname: demo\n---\n# Heading\nBody\n"
        rendered = (
            "---\nname: demo\n---\n\n"
            "<!-- GENERATED from lib/doc.md by scripts/sync-shared-copies.sh. Do not edit this copy:\n"
            "edit the canonical source, then rerun the script. -->\n"
            "# Heading\nBody\n"
        )
        self.assertEqual(
            bundle_map.strip_generated_banner(rendered, "plugins/p/reference/doc.md"),
            canonical,
        )

    def test_markdown_without_frontmatter(self) -> None:
        canonical = "# Heading\nBody\n"
        rendered = (
            "<!-- GENERATED from lib/doc.md by scripts/sync-shared-copies.sh. Do not edit this copy:\n"
            "edit the canonical source, then rerun the script. -->\n\n"
            "# Heading\nBody\n"
        )
        self.assertEqual(
            bundle_map.strip_generated_banner(rendered, "plugins/p/reference/doc.md"),
            canonical,
        )

    def test_html_doctype_and_css_and_shebang(self) -> None:
        html_canonical = "<!DOCTYPE html>\n<html><body>ok</body></html>\n"
        html_rendered = (
            "<!DOCTYPE html>\n"
            "<!-- GENERATED from lib/h.html by scripts/sync-shared-copies.sh. Do not edit this copy:\n"
            "edit the canonical source, then rerun the script. -->\n"
            "<html><body>ok</body></html>\n"
        )
        self.assertEqual(
            bundle_map.strip_generated_banner(html_rendered, "plugins/p/ref/h.html"),
            html_canonical,
        )
        css_canonical = ":root { --x: 1; }\n"
        css_rendered = (
            "/* GENERATED from lib/t.css by scripts/sync-shared-copies.sh. Do not edit this copy:\n"
            "   edit the canonical source, then rerun the script. */\n"
            ":root { --x: 1; }\n"
        )
        self.assertEqual(
            bundle_map.strip_generated_banner(css_rendered, "plugins/p/ref/t.css"),
            css_canonical,
        )
        sh_canonical = "#!/usr/bin/env bash\necho ok\n"
        sh_rendered = (
            "#!/usr/bin/env bash\n"
            "# GENERATED from lib/x.sh by scripts/sync-shared-copies.sh. Do not edit this copy:\n"
            "# edit the canonical source, then rerun the script.\n"
            "echo ok\n"
        )
        self.assertEqual(
            bundle_map.strip_generated_banner(sh_rendered, "plugins/p/lib/x.sh"),
            sh_canonical,
        )


class TestMigratedMarkdownCheck(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="eval-bundle-map-"))
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        self._git("init", "-q")
        self._git("config", "commit.gpgsign", "false")
        self._git("config", "core.autocrlf", "false")

    def _git(self, *args: str) -> bytes:
        git_bin = shutil.which("git")
        assert git_bin is not None
        return subprocess.run(
            [
                git_bin,
                "-C",
                str(self.root),
                "-c",
                "user.name=t",
                "-c",
                "user.email=t@t",
                *args,
            ],
            check=True,
            capture_output=True,
        ).stdout

    def _run_git(self, root: Path, args: list[str], *, check: bool = True) -> bytes:
        git_bin = shutil.which("git")
        assert git_bin is not None
        return subprocess.run(
            [git_bin, "-C", str(root), *args],
            check=check,
            capture_output=True,
        ).stdout

    def test_deleted_migrated_md_exempt_only_when_canonical_unchanged(self) -> None:
        canonical = "---\ntitle: Guide\n---\n# Guide\nDetails\n"
        rendered = (
            "---\ntitle: Guide\n---\n\n"
            "<!-- GENERATED from lib/guide.md by scripts/sync-shared-copies.sh. Do not edit this copy:\n"
            "edit the canonical source, then rerun the script. -->\n"
            "# Guide\nDetails\n"
        )
        (self.root / "lib").mkdir()
        (self.root / "plugins/demo/reference").mkdir(parents=True)
        (self.root / "lib/guide.md").write_text(canonical, encoding="utf-8")
        (self.root / "plugins/demo/reference/guide.md").write_text(
            rendered, encoding="utf-8"
        )
        self._git("add", "-A")
        self._git("commit", "-q", "-m", "base")
        base_sha = self._git("rev-parse", "HEAD").decode("utf-8").strip()

        (self.root / "plugins/demo/reference/guide.md").unlink()
        self._git("add", "-A")
        self._git("commit", "-q", "-m", "migrate-unchanged")
        check = bundle_map.MigratedCopyCheck(
            root=self.root,
            base_commit=base_sha,
            dest="plugins/demo/reference/guide.md",
            canonical="lib/guide.md",
            working_tree=False,
        )
        self.assertTrue(bundle_map.is_unchanged_migrated_copy(check, self._run_git))

        (self.root / "lib/guide.md").write_text(
            canonical + "Edited\n", encoding="utf-8"
        )
        self._git("add", "-A")
        self._git("commit", "-q", "-m", "canonical-changed")
        self.assertFalse(bundle_map.is_unchanged_migrated_copy(check, self._run_git))


if __name__ == "__main__":
    unittest.main()
