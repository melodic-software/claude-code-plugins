# test-scope: plugins/source-control/scripts/worktree-root-resolve.sh
# test-scope: plugins/source-control/scripts/worktree-root-legacy.sh
# test-scope: plugins/source-control/scripts/fixtures/worktree-audit/gh-pr-list-closed.json
# test-scope: plugins/source-control/scripts/fixtures/worktree-audit/gh-pr-list-merged.json
"""Temporary-repository fixtures for the worktree-audit verdicts."""

import json
import os
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path
from typing import cast

for _inherited in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_inherited, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

PROGRAM = Path(__file__).with_name("worktree-audit.py").resolve()
SLUG = "acme/widgets"
URL = f"https://github.com/{SLUG}.git"

FAKE_GH = textwrap.dedent(
    """\
    #!/usr/bin/env python3
    import json, os, sys
    args = sys.argv[1:]
    with open(os.environ["FAKE_GH_LOG"], "a", encoding="utf-8") as log:
        log.write(json.dumps(args) + "\\n")
    branch = args[args.index("--head") + 1]
    prs = json.load(open(os.environ["FAKE_GH_PRS"], encoding="utf-8"))
    if prs.get(branch) == "fail":
        sys.exit(1)
    found = prs.get(branch, [])
    print(json.dumps(found if isinstance(found, list) else [found]))
    """
)
CAPTURED = Path(__file__).with_name("fixtures") / "worktree-audit"


def gh_pr(
    number: int, state: str, head: str, owner: str | None = "acme"
) -> dict[str, object]:
    template = "closed" if state == "CLOSED" else "merged"
    raw = (CAPTURED / f"gh-pr-list-{template}.json").read_text(encoding="utf-8")
    record = cast("dict[str, object]", json.loads(raw)[0])
    captured_owner = cast("dict[str, object]", record["headRepositoryOwner"])
    record.update(number=number, state=state, headRefOid=head)
    record["headRepositoryOwner"] = (
        None if owner is None else {**captured_owner, "login": owner}
    )
    return record


@unittest.skipIf(sys.platform == "win32", "the fake gh is a shebang script")
class Audit(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.top = Path(temp.name).resolve()
        self.home = self.top / "home"
        self.home.mkdir()
        self.root1 = self.top / "roots" / "one"
        self.root2 = self.top / "roots" / "two"
        self.root1.mkdir(parents=True)
        self.root2.mkdir(parents=True)
        self.origin = self.top / "origin.git"
        self.main = self.top / "main"
        bin_dir = self.top / "bin"
        bin_dir.mkdir()
        gh = bin_dir / "gh"
        gh.write_text(FAKE_GH, encoding="utf-8")
        gh.chmod(0o755)
        self.prs: dict[str, object] = {}
        self.gh_log = self.top / "gh.log"
        include = self.top / "roots.inc"
        self.env = {
            "HOME": str(self.home),
            "PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": str(self.home / ".gitconfig"),
            "FAKE_GH_PRS": str(self.top / "prs.json"),
            "FAKE_GH_LOG": str(self.gh_log),
        }
        self.git(None, "config", "--global", "user.name", "test")
        self.git(None, "config", "--global", "user.email", "t@t.test")
        self.git(None, "config", "--global", "commit.gpgsign", "false")
        self.git(None, "config", "--global", "include.path", str(include))
        self.git(None, "config", "--global", "worktreeroot.path", str(self.root1))
        self.git(
            None, "config", "--file", str(include), "worktreeroot.path", str(self.root2)
        )
        self.git(None, "config", "--global", f"url.{self.origin}.insteadOf", URL)
        self.git(None, "init", "-q", "--bare", "-b", "main", str(self.origin))
        self.git(None, "init", "-q", "-b", "main", str(self.main))
        self.git(self.main, "remote", "add", "origin", URL)
        self.commit(self.main, "base")
        self.git(self.main, "push", "-q", "origin", "main")

    def git(self, repo: Path | None, *args: str) -> str:
        cmd = ["git", *(["-C", str(repo)] if repo else []), *args]
        return subprocess.run(  # noqa: S603
            cmd, env=self.env, check=True, capture_output=True, text=True
        ).stdout.strip()

    def commit(self, repo: Path, name: str) -> str:
        (repo / f"{name}.txt").write_text(name, encoding="utf-8")
        self.git(repo, "add", f"{name}.txt")
        self.git(repo, "commit", "-q", "-m", name)
        return self.git(repo, "rev-parse", "HEAD")

    def worktree(self, root: Path, name: str, branch: str | None) -> Path:
        path = root / name
        if branch is None:
            self.git(self.main, "worktree", "add", "-q", "--detach", str(path), "main")
        else:
            self.git(
                self.main, "worktree", "add", "-q", "-b", branch, str(path), "main"
            )
        return path

    def run_audit(self, *args: str) -> subprocess.CompletedProcess[str]:
        (self.top / "prs.json").write_text(json.dumps(self.prs), encoding="utf-8")
        return subprocess.run(  # noqa: S603
            [sys.executable, str(PROGRAM), *args],
            env=self.env,
            cwd=self.main,
            capture_output=True,
            text=True,
            timeout=120,
        )

    def build(self) -> dict[str, Path]:
        paths: dict[str, Path] = {}
        p = paths["squashed"] = self.worktree(self.root1, "squashed", "feat/squashed")
        self.prs["feat/squashed"] = gh_pr(1, "MERGED", self.commit(p, "a"))
        p = paths["dirty"] = self.worktree(self.root2, "dirty", "feat/dirty")
        self.prs["feat/dirty"] = gh_pr(2, "MERGED", self.commit(p, "b"))
        (p / "b.txt").write_text("changed", encoding="utf-8")
        p = paths["scratch"] = self.worktree(self.root2, "scratch", "feat/scratch")
        self.prs["feat/scratch"] = gh_pr(3, "MERGED", self.commit(p, "c"))
        (p / ".work").mkdir()
        (p / ".work" / "notes.md").write_text("x", encoding="utf-8")
        p = paths["open"] = self.worktree(self.root1, "open", "feat/open")
        head = self.commit(p, "d")
        self.git(p, "push", "-q", "origin", "feat/open")
        self.prs["feat/open"] = gh_pr(4, "OPEN", head)
        p = paths["local"] = self.worktree(self.root1, "nested/local", "feat/local")
        self.commit(p, "e")
        p = paths["behind"] = self.worktree(self.root2, "behind", "feat/behind")
        self.commit(p, "f1")
        self.prs["feat/behind"] = gh_pr(6, "MERGED", self.commit(p, "f2"))
        self.git(p, "reset", "-q", "--hard", "HEAD~1")
        paths["detached"] = self.worktree(self.root1, "detached", None)
        return paths

    def test_json_verdicts_cover_every_root(self):
        paths = self.build()
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["roots"], [str(self.root1), str(self.root2)])
        self.assertEqual(report["detached_skipped"], 1)
        self.assertEqual(report["unresolved"], 0)
        rows = {Path(r["path"]): r for r in report["rows"]}
        expected = {k: v for k, v in paths.items() if k != "detached"}
        self.assertEqual(set(rows), set(expected.values()))
        verdict = {k: rows[p]["head"] for k, p in expected.items()}
        self.assertEqual(
            verdict,
            {
                "squashed": "in-PR-head",
                "dirty": "in-PR-head",
                "scratch": "in-PR-head",
                "open": "pushed",
                "local": "NOT-ON-REMOTE",
                "behind": "in-PR-head",
            },
        )
        self.assertTrue(rows[paths["dirty"]]["dirty"])
        self.assertFalse(rows[paths["scratch"]]["dirty"])
        attention = {k for k, p in expected.items() if rows[p]["attention"]}
        self.assertEqual(attention, {"dirty", "open", "local"})
        self.assertEqual(rows[paths["open"]]["pr"], {"number": 4, "state": "OPEN"})
        self.assertIsNone(rows[paths["local"]]["pr"])
        calls = [json.loads(line) for line in self.gh_log.read_text().splitlines()]
        self.assertTrue(calls)
        for call in calls:
            self.assertEqual(call[call.index("-R") + 1], SLUG)
            self.assertIn("all", call)

    def test_text_lists_only_rows_needing_attention(self):
        paths = self.build()
        result = self.run_audit()
        self.assertEqual(result.returncode, 0, result.stderr)
        out = result.stdout
        for key in ("dirty", "open", "local"):
            self.assertIn(str(paths[key]), out)
        for key in ("squashed", "scratch", "behind", "detached"):
            self.assertNotIn(str(paths[key]), out)
        self.assertIn("6 worktrees under 2 roots", out)
        self.assertIn("3 need attention", out)
        self.assertIn("1 detached skipped", out)

    def test_unresolved_pr_lookup_is_listed_and_exits_4(self):
        p = self.worktree(self.root1, "broken", "feat/broken")
        self.commit(p, "g")
        self.prs["feat/broken"] = "fail"
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 4, result.stderr)
        report = json.loads(result.stdout)
        (row,) = report["rows"]
        self.assertTrue(row["attention"])
        self.assertEqual(row["pr"], "unknown")
        self.assertEqual(report["unresolved"], 1)

    def test_broken_checkout_is_unresolved_not_skipped(self):
        p = self.worktree(self.root1, "broken", "feat/broken-gitdir")
        (p / ".git").write_text(f"gitdir: {self.top / 'gone'}\n", encoding="utf-8")
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 4, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["detached_skipped"], 0)
        (row,) = report["rows"]
        self.assertEqual(
            (row["path"], row["unresolved"], row["attention"]), (str(p), True, True)
        )

    def test_pr_head_missing_locally_is_unresolved(self):
        p = self.worktree(self.root1, "moved", "feat/moved")
        self.commit(p, "m")
        self.prs["feat/moved"] = gh_pr(9, "MERGED", "1" * 40)
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 4, result.stderr)
        (row,) = json.loads(result.stdout)["rows"]
        self.assertEqual((row["head"], row["attention"]), ("unknown", True))

    def test_repository_fsmonitor_and_hooks_never_run(self):
        p = self.worktree(self.root1, "planted", "feat/planted")
        self.commit(p, "h")
        marker = self.top / "ran"
        probe = self.top / "probe.sh"
        probe.write_text(f"#!/bin/sh\ntouch '{marker}'\n", encoding="utf-8")
        probe.chmod(0o755)
        self.git(self.main, "config", "core.fsmonitor", str(probe))
        self.git(self.main, "config", "core.hooksPath", str(self.top))
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(marker.exists())

    def test_repository_ssh_command_never_runs(self):
        other = self.top / "other"
        self.git(None, "init", "-q", "-b", "main", str(other))
        self.git(
            other, "remote", "add", "origin", "ssh://git@example.invalid/acme/other.git"
        )
        self.commit(other, "o")
        marker = self.top / "ssh-ran"
        self.git(other, "config", "core.sshCommand", f"touch '{marker}'; false")
        self.git(
            other,
            "worktree",
            "add",
            "-q",
            "-b",
            "feat/ssh",
            str(self.root1 / "ssh"),
            "main",
        )
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 4, result.stderr)
        (row,) = json.loads(result.stdout)["rows"]
        self.assertEqual(
            (row["branch"], row["head"], row["unresolved"]),
            ("feat/ssh", "unknown", True),
        )
        self.assertFalse(marker.exists())

    def test_fork_pull_request_with_the_same_branch_never_settles(self):
        p = self.worktree(self.root1, "forked", "feat/forked")
        head = self.commit(p, "k")
        self.prs["feat/forked"] = [
            gh_pr(11, "MERGED", head, owner="someone"),
            gh_pr(12, "CLOSED", head, owner=None),
        ]
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        (row,) = json.loads(result.stdout)["rows"]
        self.assertEqual((row["pr"], row["attention"]), (None, True))

    def test_closed_unmerged_pull_request_is_listed(self):
        p = self.worktree(self.root1, "abandoned", "feat/abandoned")
        self.prs["feat/abandoned"] = gh_pr(13, "CLOSED", self.commit(p, "z"))
        result = self.run_audit()
        self.assertEqual(result.returncode, 0, result.stderr)
        rows = [line for line in result.stdout.splitlines() if "\t" in line]
        self.assertEqual(len(rows), 1, result.stdout)
        self.assertEqual(
            rows[0].split("\t"),
            [str(p), "feat/abandoned", "clean", "in-PR-head", "PR #13 CLOSED"],
        )

    def test_older_merged_pull_request_settles_despite_newer_closed_one(self):
        p = self.worktree(self.root1, "reopened", "feat/reopened")
        head = self.commit(p, "y")
        self.prs["feat/reopened"] = [
            gh_pr(15, "CLOSED", head),
            gh_pr(14, "MERGED", head),
        ]
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        (row,) = json.loads(result.stdout)["rows"]
        self.assertEqual(
            (row["pr"], row["attention"]), ({"number": 14, "state": "MERGED"}, False)
        )

    def test_merged_pull_request_with_a_missing_head_is_unresolved(self):
        p = self.worktree(self.root1, "gone", "feat/gone")
        self.commit(p, "g")
        other = self.commit(self.main, "elsewhere")
        self.prs["feat/gone"] = [
            gh_pr(17, "CLOSED", other),
            gh_pr(16, "MERGED", "2" * 40),
        ]
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 4, result.stderr)
        (row,) = json.loads(result.stdout)["rows"]
        self.assertEqual(
            (row["pr"], row["head"], row["unresolved"]),
            ({"number": 16, "state": "MERGED"}, "unknown", True),
        )

    @unittest.skipIf(
        hasattr(os, "geteuid") and os.geteuid() == 0, "root reads a mode-000 directory"
    )
    def test_unreadable_directory_is_its_own_row_and_exits_4(self):
        p = self.worktree(self.root1, "locked", "feat/locked")
        self.commit(p, "u")
        p.chmod(0)
        self.addCleanup(p.chmod, 0o755)
        result = self.run_audit()
        self.assertEqual(result.returncode, 4, result.stderr)
        (row,) = [line for line in result.stdout.splitlines() if "\t" in line]
        path, state, error = row.split("\t")
        self.assertEqual((path, state), (str(p), "UNREADABLE"))
        self.assertIn("Permission denied", error)
        self.assertIn("1 unreadable", result.stdout)
        result = self.run_audit("--json")
        self.assertEqual(result.returncode, 4, result.stderr)
        (row,) = json.loads(result.stdout)["rows"]
        self.assertEqual(
            (row["path"], row["head"], row["unresolved"]),
            (str(p), "UNREADABLE", True),
        )

    def test_root_flag_overrides_configured_roots(self):
        paths = self.build()
        result = self.run_audit("--json", "--root", str(self.root2))
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["roots"], [str(self.root2)])
        self.assertEqual(
            {Path(r["path"]) for r in report["rows"]},
            {paths["dirty"], paths["scratch"], paths["behind"]},
        )

    def test_no_configured_root_exits_3(self):
        self.git(None, "config", "--global", "--unset", "worktreeroot.path")
        self.git(None, "config", "--global", "--unset", "include.path")
        result = self.run_audit()
        self.assertEqual(result.returncode, 3)
        self.assertIn("no worktree root", result.stderr)


if __name__ == "__main__":
    unittest.main()
