from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from typing import Any, ClassVar

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_check_inputs as check_inputs

for _leaked_git_var in (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_COMMON_DIR",
    "GIT_PREFIX",
    "GIT_OBJECT_DIRECTORY",
    "GIT_CONFIG",
):
    os.environ.pop(_leaked_git_var, None)
del _leaked_git_var

GIT_ENV = {
    "GIT_CONFIG_GLOBAL": "/dev/null",
    "GIT_CONFIG_NOSYSTEM": "1",
    "GIT_AUTHOR_NAME": "t",
    "GIT_AUTHOR_EMAIL": "t@example.invalid",
    "GIT_COMMITTER_NAME": "t",
    "GIT_COMMITTER_EMAIL": "t@example.invalid",
    "PATH": os.environ.get("PATH", ""),
}
REGISTRY = "scripts/shared-copies.txt"
PARTS = "scripts/shared-copy-parts.txt"
ALLOWLIST = "scripts/docs-only-paths.txt"


def git(root: pathlib.Path, *args: str) -> str:
    return subprocess.run(
        [shutil.which("git") or "git", "-C", str(root), *args],
        check=True,
        capture_output=True,
        text=True,
        env=GIT_ENV,
    ).stdout.strip()


def commit(root: pathlib.Path, path: str, text: str) -> str:
    file = root / path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(text, encoding="utf-8")
    git(root, "add", path)
    git(root, "commit", "-q", "-m", path)
    return git(root, "rev-parse", "HEAD")


def branch(root: pathlib.Path, start: str, name: str, path: str, text: str) -> str:
    git(root, "checkout", "-q", "-b", name, start)
    sha = commit(root, path, text)
    git(root, "checkout", "-q", "main")
    return sha


class OriginCase(unittest.TestCase):
    built: ClassVar[pathlib.Path]
    a: ClassVar[str]

    @classmethod
    def setUpClass(cls) -> None:
        tmp = cls.enterClassContext(tempfile.TemporaryDirectory())
        cls.built = pathlib.Path(tmp) / "origin"
        cls.built.mkdir()
        git(cls.built, "init", "-q", "-b", "main")
        git(cls.built, "config", "uploadpack.allowAnySHA1InWant", "true")

    def setUp(self) -> None:
        self.tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.origin = self.tmp / "origin"
        shutil.copytree(self.built, self.origin)
        self.clone = self.tmp / "clone"

    def pr(self, name: str, path: str, text: str = "pr\n") -> str:
        return branch(self.origin, self.a, name, path, text)


class ChangedSinceMergeBase(OriginCase):
    p: ClassVar[str]
    k: ClassVar[str]
    y: ClassVar[str]
    c: ClassVar[str]

    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        origin = cls.built
        cls.a = commit(origin, REGISTRY, "lib/a.sh plugins/x/a.sh\n")
        cls.p = branch(origin, cls.a, "feat", "feat.txt", "feat\n")
        cls.k = branch(origin, cls.a, "canon", "lib/a.sh", "canon\n")
        cls.y = branch(origin, cls.a, "copy", "plugins/y/a.sh", "copy\n")
        commit(
            origin,
            REGISTRY,
            "# comment\nlib/a.sh plugins/x/a.sh\nlib/a.sh plugins/y/a.sh\n",
        )
        cls.c = commit(origin, "README.md", "readme\n")

    def setUp(self) -> None:
        super().setUp()
        git(self.tmp, "clone", "-q", str(self.origin), str(self.clone))

    def read(
        self, paths: tuple[str, ...], head: str, root: pathlib.Path | None = None
    ) -> dict:
        return check_inputs.changed_since_merge_base(
            paths, head, "main", [root or self.clone]
        )

    def test_the_default_branch_heads_list_is_read_on_its_own(self) -> None:
        for paths in (("docs/none.md", ":!README.md"), ()):
            with self.subTest(paths=paths):
                out = check_inputs.changed_since_merge_base(
                    paths, self.p, "main", [self.clone], extra=("README.md",)
                )
                self.assertEqual(out["state"], "stale")
                self.assertEqual(out["changed"], ["README.md"])

    def test_a_bad_entry_on_the_heads_list_leaves_the_bases_read(self) -> None:
        out = check_inputs.changed_since_merge_base(
            ("README.md",), self.p, "main", [self.clone], extra=("../x",)
        )
        self.assertEqual(out["state"], "stale")
        self.assertEqual(out["changed"], ["README.md"])
        self.assertIn("headInputsError", out)

    def test_a_registry_change_is_stale_for_a_pr_touching_a_registered_path(
        self,
    ) -> None:
        for head in (self.k, self.y):
            for paths in ((REGISTRY,), ("scripts",), ("docs/none.md", REGISTRY)):
                with self.subTest(head=head, paths=paths):
                    out = self.read(paths, head)
                    self.assertEqual(out["state"], "stale")
                    self.assertEqual(out["changed"], [REGISTRY])
                    self.assertEqual(out["mergeBase"], self.a)
                    self.assertEqual(out["baseTip"], self.c)

    def test_a_registry_change_is_current_for_a_pr_touching_no_registered_path(
        self,
    ) -> None:
        out = self.read((REGISTRY,), self.p)
        self.assertEqual(out["state"], "current")
        self.assertEqual(out["changed"], [])
        self.assertEqual(out["notApplicable"], [REGISTRY])

    def test_a_registry_change_is_stale_for_a_pr_editing_the_registry(self) -> None:
        edit = self.pr("edit", REGISTRY, "edit\n")
        out = self.read((REGISTRY,), edit)
        self.assertEqual(out["state"], "stale")
        self.assertEqual(out["changed"], [REGISTRY])

    def test_a_registry_absent_at_the_tip_registers_nothing(self) -> None:
        git(self.origin, "rm", "-q", REGISTRY)
        git(self.origin, "commit", "-q", "-m", "retire")
        git(self.clone, "fetch", "-q", "origin")
        out = self.read((REGISTRY,), self.k)
        self.assertEqual(out["state"], "current")
        self.assertEqual(out["notApplicable"], [REGISTRY])

    def test_an_unscoped_input_is_stale_for_every_pr(self) -> None:
        commit(self.origin, ALLOWLIST, "docs/**\n")
        git(self.clone, "fetch", "-q", "origin")
        out = self.read((REGISTRY, ALLOWLIST), self.p)
        self.assertEqual(out["state"], "stale")
        self.assertEqual(out["changed"], [ALLOWLIST])
        self.assertEqual(out["notApplicable"], [REGISTRY])

    def test_a_base_change_off_the_listed_paths_is_current(self) -> None:
        out = self.read(("docs/none.md", ".github/workflows"), self.p)
        self.assertEqual(out["state"], "current")
        self.assertEqual(out["changed"], [])

    def test_a_head_updated_from_the_base_is_current(self) -> None:
        git(self.origin, "checkout", "-q", "feat")
        git(self.origin, "merge", "-q", "--no-edit", "main")
        merged = git(self.origin, "rev-parse", "HEAD")
        out = self.read((REGISTRY,), merged)
        self.assertEqual(out["state"], "current")
        self.assertEqual(out["mergeBase"], self.c)

    def test_a_head_the_clone_lacks_is_fetched_by_sha(self) -> None:
        late = self.pr("late", "lib/a.sh", "late\n")
        out = self.read((REGISTRY,), late)
        self.assertEqual(out["state"], "stale")
        self.assertEqual(out["changed"], [REGISTRY])
        self.assertEqual(git(self.clone, "cat-file", "-t", late), "commit")
        self.assertEqual(git(self.clone, "for-each-ref", "--contains", late), "")

    def test_doubt_is_unknown(self) -> None:
        shallow = self.tmp / "shallow"
        git(
            self.tmp,
            "clone",
            "-q",
            "--depth",
            "1",
            f"file://{self.origin}",
            str(shallow),
        )
        cases = (
            ("unfetchable head", (REGISTRY,), "f" * 40, self.clone),
            ("shallow clone", (REGISTRY,), self.p, shallow),
            ("not a clone", (REGISTRY,), self.p, self.tmp),
            ("not a sha", (REGISTRY,), "main", self.clone),
        )
        for name, paths, head, root in cases:
            with self.subTest(name):
                out = self.read(paths, head, root)
                self.assertEqual(out["state"], "unknown")
                self.assertTrue(out["reason"])

    def test_a_partial_clone_is_unknown(self) -> None:
        git(self.origin, "config", "uploadpack.allowFilter", "true")
        partial = self.tmp / "partial"
        git(
            self.tmp,
            "clone",
            "-q",
            "--filter=blob:none",
            f"file://{self.origin}",
            str(partial),
        )
        commit(self.origin, REGISTRY, "lib/a.sh plugins/z/a.sh\n")
        git(partial, "fetch", "-q", "origin")
        out = self.read((REGISTRY,), self.k, partial)
        self.assertEqual(out["state"], "unknown")
        self.assertTrue(out["reason"])

    def test_no_paths_is_off(self) -> None:
        self.assertEqual(self.read((), self.p), {"state": "off"})


class SharedCopySources(OriginCase):
    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        for path in ("lib/a.sh", "plugins/x/a.sh", "lib/b.sh", "plugins/x/b.sh"):
            commit(cls.built, path, "v1\n")
        cls.a = commit(
            cls.built, REGISTRY, "lib/a.sh plugins/x/a.sh\nlib/b.sh plugins/x/b.sh\n"
        )

    def read(self, head: str, paths: tuple[str, ...] = (REGISTRY, ALLOWLIST)) -> dict:
        if not self.clone.exists():
            git(self.tmp, "clone", "-q", str(self.origin), str(self.clone))
        return check_inputs.changed_since_merge_base(paths, head, "main", [self.clone])

    def test_a_pathspec_matching_the_registry_turns_the_check_on(self) -> None:
        head = self.pr("copy", "plugins/x/a.sh")
        commit(self.origin, "lib/a.sh", "v2\n")
        for paths in (("scripts/*",), (":(glob)scripts/**",)):
            with self.subTest(paths=paths):
                out = self.read(head, paths)
                self.assertEqual(out["state"], "stale")
                self.assertEqual(out["regenerate"], ["lib/a.sh"])

    def test_a_pathspec_missing_the_registry_leaves_it_off(self) -> None:
        head = self.pr("copy", "plugins/x/a.sh")
        commit(self.origin, "lib/a.sh", "v2\n")
        for paths in (("docs/**",), (":(glob)scripts/*.md",)):
            with self.subTest(paths=paths):
                out = self.read(head, paths)
                self.assertEqual(out["state"], "current")
                self.assertNotIn("regenerate", out)

    def test_a_carried_canonical_changed_on_main_needs_regenerating(self) -> None:
        heads = (self.pr("copy", "plugins/x/a.sh"), self.pr("canon", "lib/a.sh"))
        commit(self.origin, "lib/a.sh", "v2\n")
        for head in heads:
            with self.subTest(head=head):
                out = self.read(head)
                self.assertEqual(out["state"], "stale")
                self.assertEqual(out["changed"], ["lib/a.sh"])
                self.assertEqual(out["regenerate"], ["lib/a.sh"])

    def test_a_pr_registering_a_copy_of_a_changed_canonical_needs_regenerating(
        self,
    ) -> None:
        head = self.pr(
            "add",
            REGISTRY,
            "lib/a.sh plugins/x/a.sh\nlib/b.sh plugins/x/b.sh\nlib/a.sh plugins/y/a.sh\n",
        )
        commit(self.origin, "lib/a.sh", "v2\n")
        out = self.read(head)
        self.assertEqual(out["state"], "stale")
        self.assertEqual(out["regenerate"], ["lib/a.sh"])

    def test_an_unrelated_canonical_changed_on_main_is_current(self) -> None:
        head = self.pr("copy", "plugins/x/a.sh")
        commit(self.origin, "lib/b.sh", "v2\n")
        out = self.read(head)
        self.assertEqual(out["state"], "current")
        self.assertEqual(out["changed"], [])
        self.assertNotIn("regenerate", out)

    def test_a_registry_change_on_main_is_stale_for_a_pr_touching_a_listed_path(
        self,
    ) -> None:
        head = self.pr("copy", "plugins/x/a.sh")
        commit(
            self.origin,
            REGISTRY,
            "lib/a.sh plugins/x/a.sh\nlib/b.sh plugins/x/b.sh\nlib/b.sh plugins/z/b.sh\n",
        )
        out = self.read(head)
        self.assertEqual(out["state"], "stale")
        self.assertEqual(out["changed"], [REGISTRY])
        self.assertNotIn("regenerate", out)


class SharedCopyParts(OriginCase):
    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        for path in (
            "lib/a.mjs",
            "lib/a-rules.mjs",
            "plugins/x/lib/a.mjs",
            "plugins/x/lib/a-rules.mjs",
            "lib/b.mjs",
            "plugins/x/lib/b.mjs",
        ):
            commit(cls.built, path, "v1\n")
        commit(cls.built, PARTS, "# rows\nlib/a.mjs lib/a-rules.mjs\n")
        cls.a = commit(
            cls.built,
            REGISTRY,
            "lib/a.mjs plugins/x/lib/a.mjs\nlib/b.mjs plugins/x/lib/b.mjs\n",
        )

    def read(self, head: str) -> dict[str, Any]:
        git(self.tmp, "clone", "-q", str(self.origin), str(self.clone))
        return check_inputs.changed_since_merge_base(
            (REGISTRY, PARTS), head, "main", [self.clone]
        )

    def test_a_part_changed_on_main_needs_regenerating_by_a_pr_changing_it(
        self,
    ) -> None:
        head = self.pr("part", "lib/a-rules.mjs")
        commit(self.origin, "lib/a-rules.mjs", "v2\n")
        self.assertEqual(self.read(head)["regenerate"], ["lib/a-rules.mjs"])

    def test_a_part_changed_on_main_needs_regenerating_by_a_pr_changing_its_copy(
        self,
    ) -> None:
        head = self.pr("part-copy", "plugins/x/lib/a-rules.mjs")
        commit(self.origin, "lib/a-rules.mjs", "v2\n")
        self.assertEqual(self.read(head)["regenerate"], ["lib/a-rules.mjs"])

    def test_a_part_changed_on_main_needs_regenerating_by_a_pr_adding_a_copy(
        self,
    ) -> None:
        head = self.pr("add-copy", REGISTRY, "lib/a.mjs plugins/y/hooks/a.mjs\n")
        commit(self.origin, "lib/a-rules.mjs", "v2\n")
        self.assertEqual(self.read(head)["regenerate"], ["lib/a-rules.mjs"])

    def test_a_part_changed_on_main_needs_regenerating_by_a_pr_listing_it(
        self,
    ) -> None:
        head = self.pr("add-part", PARTS, "lib/b.mjs lib/b-rules.mjs\n")
        commit(self.origin, "lib/b-rules.mjs", "v2\n")
        self.assertEqual(self.read(head)["regenerate"], ["lib/b-rules.mjs"])

    def test_a_part_changed_on_main_is_current_for_a_pr_changing_only_its_canonical(
        self,
    ) -> None:
        head = self.pr("canonical", "lib/a.mjs")
        commit(self.origin, "lib/a-rules.mjs", "v2\n")
        self.assertEqual(self.read(head)["state"], "current")

    def test_a_parts_list_change_is_current_for_a_pr_touching_no_shared_copy(
        self,
    ) -> None:
        head = self.pr("feat", "feat.txt")
        commit(self.origin, PARTS, "lib/b.mjs lib/b-rules.mjs\n")
        out = self.read(head)
        self.assertEqual(out["state"], "current")
        self.assertEqual(out["notApplicable"], [PARTS])

    def test_a_change_to_one_list_is_stale_for_a_pr_editing_the_other(self) -> None:
        rows = {REGISTRY: "lib/a.mjs plugins/y/lib/a.mjs\n", PARTS: "lib/b.mjs lib/c\n"}
        for changed, edited in ((REGISTRY, PARTS), (PARTS, REGISTRY)):
            with self.subTest(changed=changed):
                head = self.pr(
                    f"edit-{pathlib.Path(edited).stem}", edited, rows[edited]
                )
                git(self.origin, "checkout", "-q", "-B", "main", self.a)
                commit(self.origin, changed, rows[changed])
                self.assertEqual(self.read(head)["changed"], [changed])
                shutil.rmtree(self.clone)


class PluginBundlesDirManifests(OriginCase):
    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        commit(cls.built, "lib/a.sh", "v1\n")
        commit(cls.built, "lib/b.sh", "v1\n")
        commit(
            cls.built,
            "scripts/plugin-bundles.d/a-shell.txt",
            "lib/a.sh plugins/x/lib/a.sh\n",
        )
        cls.a = commit(
            cls.built,
            "scripts/plugin-bundles.d/b-shell.txt",
            "lib/b.sh plugins/y/lib/b.sh\n",
        )

    def test_domain_manifests_under_plugin_bundles_d_trigger_regeneration(self) -> None:
        head = self.pr("edit-b", "lib/b.sh", "pr\n")
        commit(self.origin, "lib/b.sh", "v2\n")
        git(self.tmp, "clone", "-q", str(self.origin), str(self.clone))
        out = check_inputs.changed_since_merge_base(
            (
                "scripts/plugin-bundles.d/a-shell.txt",
                "scripts/plugin-bundles.d/b-shell.txt",
            ),
            head,
            "main",
            [self.clone],
        )
        self.assertEqual(out["regenerate"], ["lib/b.sh"])


if __name__ == "__main__":
    unittest.main()
