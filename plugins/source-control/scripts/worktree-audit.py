"""Verdict for every worktree under the configured worktree roots.

Lists each checkout that is dirty, or whose branch is not in a merged or closed pull
request's head. A branch counts as pushed when origin's branch equals HEAD, in-PR-head
when HEAD is the PR head or an ancestor of it (a squash merge with its remote branch
deleted still reads as merged), else NOT-ON-REMOTE. Detached HEADs are skipped.
Read-only: it removes, fetches and writes nothing.

Exit codes: 0 audit complete; 2 usage or no bash; 3 no worktree root resolved;
4 a row could not be resolved (it is listed as needing attention).
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
GITHUB = re.compile(r"github\.com[:/]+([^/]+)/([^/]+?)(?:\.git)?/?$")
SHA = re.compile(r"^[0-9a-f]{40}(?:[0-9a-f]{24})?$")
DONE = {"MERGED", "CLOSED"}
ENV = {
    **{k: v for k, v in os.environ.items() if k not in ("GIT_DIR", "GIT_WORK_TREE")},
    "GIT_TERMINAL_PROMPT": "0",
    "GIT_OPTIONAL_LOCKS": "0",
}
UNTRUSTED_CHECKOUT = (
    "-c", "core.fsmonitor=false",
    "-c", "core.hooksPath=/dev/null",
    "-c", "protocol.ext.allow=never",
)


def run(args: list[str], cwd: str | None = None, timeout: int = 30) -> tuple[int, str]:
    try:
        done = subprocess.run(
            args,
            cwd=cwd,
            env=ENV,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=timeout,
        )
    except (OSError, subprocess.TimeoutExpired):
        return 127, ""
    return done.returncode, done.stdout


def git(path: Path, *args: str, timeout: int = 30) -> tuple[int, str]:
    return run(["git", "-C", str(path), *UNTRUSTED_CHECKOUT, *args], timeout=timeout)


def find_bash(given: str | None) -> str | None:
    if given:
        return given
    if sys.platform == "win32":
        git_exe = shutil.which("git")
        if git_exe:
            top = Path(git_exe).resolve().parent.parent
            for candidate in (top / "bin" / "bash.exe", top / "usr" / "bin" / "bash.exe"):
                if candidate.is_file():
                    return str(candidate)
        return None
    return shutil.which("bash")


def configured_roots(bash: str) -> list[Path]:
    outside_every_includeif_gitdir = os.path.abspath(os.sep)
    code, out = run(
        [bash, (HERE / "worktree-root-resolve.sh").as_posix(), "--all"],
        cwd=outside_every_includeif_gitdir,
    )
    if code:
        return []
    return [Path(line) for line in dict.fromkeys(out.splitlines()) if line.strip()]


def checkouts(root: Path) -> list[Path]:
    found = []
    for here, dirs, files in os.walk(root):
        if ".git" in dirs or ".git" in files:
            found.append(Path(here))
            dirs[:] = []
        else:
            dirs[:] = sorted(d for d in dirs if not os.path.islink(os.path.join(here, d)))
    return found


def dirty(path: Path) -> bool | None:
    code, out = git(path, "status", "--porcelain=v1", "-z", "--untracked-files=normal")
    if code:
        return None
    for field in filter(None, out.split("\0")):
        if field[:2] == "??" and (field[3:] == ".work/" or field[3:].startswith(".work/")):
            continue
        return True
    return False


class Audit:
    def __init__(self) -> None:
        self.heads: dict[str, dict[str, str] | None] = {}

    def remote_heads(self, path: Path, common: str) -> dict[str, str] | None:
        if common not in self.heads:
            code, out = git(path, "ls-remote", "--heads", "origin", timeout=60)
            heads = None
            if not code:
                heads = {}
                for line in out.splitlines():
                    sha, _, ref = line.partition("\t")
                    heads[ref.removeprefix("refs/heads/")] = sha
            self.heads[common] = heads
        return self.heads[common]

    def facts(self, path: Path) -> dict:
        code, branch = git(path, "symbolic-ref", "-q", "--short", "HEAD")
        if code == 1:
            return {"path": str(path), "detached": True}
        row: dict = {"path": str(path), "branch": branch.strip() if not code else None, "detached": False}
        code, head = git(path, "rev-parse", "HEAD")
        row["sha"] = head.strip() if not code else None
        row["dirty"] = dirty(path)
        _, common = git(path, "rev-parse", "--path-format=absolute", "--git-common-dir")
        row["common"] = common.strip() or str(path)
        _, url = git(path, "config", "--get", "remote.origin.url")
        row["url"] = url.strip()
        return row

    def pr(self, row: dict) -> dict | str | None:
        match = GITHUB.search(row["url"])
        if not match:
            return None
        code, out = run(
            [
                "gh", "pr", "list", "-R", f"{match[1]}/{match[2]}",
                "--head", row["branch"], "--state", "all", "--limit", "1",
                "--json", "number,state,headRefOid",
            ],
            timeout=60,
        )
        try:
            found = json.loads(out) if not code else None
        except ValueError:
            found = None
        if not isinstance(found, list):
            return "unknown"
        return found[0] if found else None

    def verdict(self, row: dict) -> dict:
        path, sha = Path(row["path"]), row["sha"]
        if row["branch"] is None:
            heads, pr = None, "unknown"
        else:
            heads = self.remote_heads(path, row["common"]) if row["url"] else {}
            pr = self.pr(row) if row["url"] else None
        in_pr: bool | None = False
        if isinstance(pr, dict) and sha and SHA.match(str(pr.get("headRefOid", ""))):
            if pr["headRefOid"] == sha:
                in_pr = True
            else:
                ancestor = git(path, "merge-base", "--is-ancestor", sha, pr["headRefOid"])[0]
                in_pr = {0: True, 1: False}.get(ancestor)
        if sha is None or heads is None:
            head = "unknown"
        elif heads.get(row["branch"]) == sha:
            head = "pushed"
        elif in_pr is None:
            head = "unknown"
        elif in_pr:
            head = "in-PR-head"
        else:
            head = "NOT-ON-REMOTE"
        unresolved = head == "unknown" or pr == "unknown" or row["dirty"] is None
        settled = isinstance(pr, dict) and pr.get("state") in DONE and in_pr is True
        return {
            "path": row["path"],
            "branch": row["branch"],
            "dirty": row["dirty"],
            "head": head,
            "pr": {"number": pr["number"], "state": pr["state"]} if isinstance(pr, dict) else pr,
            "attention": unresolved or not (settled and row["dirty"] is False),
            "unresolved": unresolved,
        }


def pr_text(pr: dict | str | None) -> str:
    if pr is None:
        return "no PR"
    if pr == "unknown":
        return "PR unknown"
    return f"PR #{pr['number']} {pr['state']}"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", action="append", default=[], help="audit this root instead of the configured ones (repeatable)")
    parser.add_argument("--json", action="store_true", help="print every row as JSON")
    parser.add_argument("--bash", help="bash used to resolve the configured roots (Git for Windows bash on Windows)")
    args = parser.parse_args()

    if args.root:
        roots = [Path(r).resolve() for r in dict.fromkeys(args.root)]
    else:
        bash = find_bash(args.bash)
        if not bash:
            print("worktree-audit: no bash found; pass --bash or --root", file=sys.stderr)
            return 2
        roots = configured_roots(bash)
    for missing in [r for r in roots if not r.is_dir()]:
        print(f"worktree-audit: configured root is not a directory, skipped: {missing}", file=sys.stderr)
    roots = [r for r in roots if r.is_dir()]
    if not roots:
        print("worktree-audit: no worktree root resolved (git config worktreeroot.path)", file=sys.stderr)
        return 3

    paths = [p for root in roots for p in checkouts(root)]
    audit = Audit()
    with ThreadPoolExecutor(max_workers=8) as pool:
        facts = list(pool.map(audit.facts, paths))
        live = [f for f in facts if not f["detached"]]
        stores = {f["common"]: Path(f["path"]) for f in live if f["url"]}
        list(pool.map(audit.remote_heads, stores.values(), stores.keys()))
        rows = list(pool.map(audit.verdict, live))
    detached = len(facts) - len(live)

    listed = [r for r in rows if r["attention"]]
    unresolved = sum(r["unresolved"] for r in rows)
    if args.json:
        print(json.dumps({
            "roots": [str(r) for r in roots],
            "rows": rows,
            "detached_skipped": detached,
            "unresolved": unresolved,
        }, indent=1))
    else:
        for r in listed:
            state = "dirty" if r["dirty"] else "clean" if r["dirty"] is False else "status unknown"
            print(f"{r['path']}\t{r['branch'] or 'branch unknown'}\t{state}\t{r['head']}\t{pr_text(r['pr'])}")
        print(
            f"worktree-audit: {len(rows)} worktrees under {len(roots)} roots "
            f"({', '.join(map(str, roots))}); {len(listed)} need attention; "
            f"{detached} detached skipped; {unresolved} unresolved"
        )
    return 4 if unresolved else 0


if __name__ == "__main__":
    sys.exit(main())
