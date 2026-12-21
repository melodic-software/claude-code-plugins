"""Verdict for every worktree under the configured worktree roots.

Lists each checkout that is dirty, or whose branch is not in a merged pull
request's head (a closed, unmerged pull request never landed, so it is listed); only a pull request whose head repository belongs to origin's owner
counts, so a fork's pull request with the same branch name never settles it. A branch counts as pushed when origin's branch equals HEAD, in-PR-head
when HEAD is the PR head or an ancestor of it (a squash merge with its remote branch
deleted still reads as merged), else NOT-ON-REMOTE. Detached HEADs are skipped.
Read-only: it removes, fetches and writes nothing.

Exit codes: 0 audit complete; 2 usage or no bash; 3 no worktree root resolved;
4 a row could not be resolved or a directory could not be read (each is listed as
needing attention; an unreadable one as UNREADABLE with its error).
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
from typing import Literal, TypedDict, cast

HERE = Path(__file__).resolve().parent
GITHUB = re.compile(r"github\.com[:/]+([^/]+)/([^/]+?)(?:\.git)?/?$")
SHA = re.compile(r"^[0-9a-f]{40}(?:[0-9a-f]{24})?$")
LANDED = "MERGED"
ENV = {
    **{k: v for k, v in os.environ.items() if k not in {"GIT_DIR", "GIT_WORK_TREE"}},
    "GIT_TERMINAL_PROMPT": "0",
    "GIT_OPTIONAL_LOCKS": "0",
}
OUTSIDE_EVERY_REPOSITORY = str(Path(os.sep).resolve())
UNTRUSTED_CHECKOUT = (
    "-c",
    "core.fsmonitor=false",
    "-c",
    "core.hooksPath=/dev/null",
    "-c",
    "protocol.ext.allow=never",
)

Unknown = Literal["unknown"]


class PullRequest(TypedDict):
    number: int
    state: str
    headRefOid: str


class PullRequestSummary(TypedDict):
    number: int
    state: str


class Facts(TypedDict):
    path: str
    detached: bool
    branch: str | None
    sha: str | None
    dirty: bool | None
    url: str


class Row(TypedDict):
    path: str
    branch: str | None
    dirty: bool | None
    head: str
    pr: PullRequestSummary | Unknown | None
    attention: bool
    unresolved: bool
    error: str | None


def run(args: list[str], cwd: str | None = None, timeout: int = 30) -> tuple[int, str]:
    try:
        done = subprocess.run(  # noqa: S603
            args,
            cwd=cwd,
            env=ENV,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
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
            for candidate in (
                top / "bin" / "bash.exe",
                top / "usr" / "bin" / "bash.exe",
            ):
                if candidate.is_file():
                    return str(candidate)
        return None
    return shutil.which("bash")


def configured_roots(bash: str) -> list[Path]:
    code, out = run(
        [bash, (HERE / "worktree-root-resolve.sh").as_posix(), "--all"],
        cwd=OUTSIDE_EVERY_REPOSITORY,
    )
    if code:
        return []
    return [Path(line) for line in dict.fromkeys(out.splitlines()) if line.strip()]


def unreadable_row(error: OSError) -> Row:
    return Row(
        path=str(error.filename),
        branch=None,
        dirty=None,
        head="UNREADABLE",
        pr=None,
        attention=True,
        unresolved=True,
        error=error.strerror or str(error),
    )


def checkouts(root: Path, unreadable: list[Row]) -> list[Path]:
    found: list[Path] = []
    for here, dirs, files in os.walk(
        root, onerror=lambda e: unreadable.append(unreadable_row(e))
    ):
        if ".git" in dirs or ".git" in files:
            found.append(Path(here))
            dirs[:] = []
        else:
            dirs[:] = sorted(d for d in dirs if not (Path(here) / d).is_symlink())
    return found


def dirty(path: Path) -> bool | None:
    code, out = git(path, "status", "--porcelain=v1", "-z", "--untracked-files=normal")
    if code:
        return None
    for field in filter(None, out.split("\0")):
        if field[:2] == "??" and (
            field[3:] == ".work/" or field[3:].startswith(".work/")
        ):
            continue
        return True
    return False


def parse_pull_requests(raw: str, owner: str) -> list[PullRequest] | Unknown:
    try:
        found: object = json.loads(raw)
    except ValueError:
        return "unknown"
    if not isinstance(found, list):
        return "unknown"
    same_owner: list[PullRequest] = []
    for item in cast("list[object]", found):
        if not isinstance(item, dict):
            return "unknown"
        fields = cast("dict[str, object]", item)
        number, state, head, head_owner = (
            fields.get("number"),
            fields.get("state"),
            fields.get("headRefOid"),
            fields.get("headRepositoryOwner"),
        )
        login = (
            cast("dict[str, object]", head_owner).get("login")
            if isinstance(head_owner, dict)
            else None
        )
        if not (
            isinstance(number, int) and isinstance(state, str) and isinstance(head, str)
        ):
            return "unknown"
        if isinstance(login, str) and login.lower() == owner.lower():
            same_owner.append(PullRequest(number=number, state=state, headRefOid=head))
    return same_owner


def holds(path: Path, sha: str | None, pr: PullRequest) -> bool | None:
    if not sha or not SHA.match(pr["headRefOid"]):
        return False
    if pr["headRefOid"] == sha:
        return True
    ancestor = git(path, "merge-base", "--is-ancestor", sha, pr["headRefOid"])[0]
    return {0: True, 1: False}.get(ancestor)


def pick(
    path: Path, sha: str | None, prs: list[PullRequest] | Unknown
) -> tuple[PullRequest | Unknown | None, bool | None]:
    if prs == "unknown":
        return "unknown", False
    if not prs:
        return None, False
    undecided: PullRequest | None = None
    for pr in prs:
        if pr["state"] != LANDED:
            continue
        held = holds(path, sha, pr)
        if held is True:
            return pr, True
        if held is None and undecided is None:
            undecided = pr
    if undecided is not None:
        return undecided, None
    return prs[0], holds(path, sha, prs[0])


class Audit:
    def __init__(self) -> None:
        self.heads: dict[str, dict[str, str] | None] = {}

    def remote_heads(self, url: str) -> dict[str, str] | None:
        if url not in self.heads:
            code, out = 127, ""
            if not url.startswith("-"):
                code, out = run(
                    ["git", *UNTRUSTED_CHECKOUT, "ls-remote", "--heads", url],
                    cwd=OUTSIDE_EVERY_REPOSITORY,
                    timeout=60,
                )
            heads: dict[str, str] | None = None
            if not code:
                heads = {}
                for line in out.splitlines():
                    sha, _, ref = line.partition("\t")
                    heads[ref.removeprefix("refs/heads/")] = sha
            self.heads[url] = heads
        return self.heads[url]

    @staticmethod
    def facts(path: Path) -> Facts:
        code, branch = git(path, "symbolic-ref", "-q", "--short", "HEAD")
        if code == 1:
            return Facts(
                path=str(path), detached=True, branch=None, sha=None, dirty=None, url=""
            )
        head_code, head = git(path, "rev-parse", "HEAD")
        _, url = git(path, "config", "--get", "remote.origin.url")
        return Facts(
            path=str(path),
            detached=False,
            branch=branch.strip() if not code else None,
            sha=head.strip() if not head_code else None,
            dirty=dirty(path),
            url=url.strip(),
        )

    @staticmethod
    def pull_requests(url: str, branch: str) -> list[PullRequest] | Unknown:
        match = GITHUB.search(url)
        if not match:
            return []
        code, out = run(
            [
                "gh",
                "pr",
                "list",
                "-R",
                f"{match[1]}/{match[2]}",
                "--head",
                branch,
                "--state",
                "all",
                "--limit",
                "20",
                "--json",
                "number,state,headRefOid,headRepositoryOwner",
            ],
            timeout=60,
        )
        return "unknown" if code else parse_pull_requests(out, match[1])

    def verdict(self, facts: Facts) -> Row:
        path, sha, branch, url = (
            Path(facts["path"]),
            facts["sha"],
            facts["branch"],
            facts["url"],
        )
        heads: dict[str, str] | None = {}
        prs: list[PullRequest] | Unknown = []
        if branch is None:
            heads, prs = None, "unknown"
        elif url:
            heads, prs = self.remote_heads(url), self.pull_requests(url, branch)
        pr, in_pr = pick(path, sha, prs)
        if sha is None or heads is None or branch is None:
            head = "unknown"
        elif heads.get(branch) == sha:
            head = "pushed"
        elif in_pr is None:
            head = "unknown"
        elif in_pr:
            head = "in-PR-head"
        else:
            head = "NOT-ON-REMOTE"
        unresolved = head == "unknown" or pr == "unknown" or facts["dirty"] is None
        settled = isinstance(pr, dict) and pr["state"] == LANDED and in_pr is True
        summary: PullRequestSummary | Unknown | None = (
            PullRequestSummary(number=pr["number"], state=pr["state"])
            if isinstance(pr, dict)
            else pr
        )
        return Row(
            path=facts["path"],
            branch=branch,
            dirty=facts["dirty"],
            head=head,
            pr=summary,
            attention=unresolved or not (settled and facts["dirty"] is False),
            unresolved=unresolved,
            error=None,
        )


def pr_text(pr: PullRequestSummary | Unknown | None) -> str:
    if pr is None:
        return "no PR"
    if pr == "unknown":
        return "PR unknown"
    return f"PR #{pr['number']} {pr['state']}"


def main() -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    parser.add_argument(
        "--root",
        action="append",
        default=[],
        help="audit this root instead of the configured ones (repeatable)",
    )
    parser.add_argument("--json", action="store_true", help="print every row as JSON")
    parser.add_argument(
        "--bash",
        help="bash used to resolve the configured roots (Git for Windows bash on Windows)",
    )
    args = parser.parse_args()
    given_roots: list[str] = args.root
    as_json: bool = args.json
    given_bash: str | None = args.bash

    if given_roots:
        roots = [Path(r).resolve() for r in dict.fromkeys(given_roots)]
    else:
        bash = find_bash(given_bash)
        if not bash:
            print(
                "worktree-audit: no bash found; pass --bash or --root", file=sys.stderr
            )
            return 2
        roots = configured_roots(bash)
    for missing in [r for r in roots if not r.is_dir()]:
        print(
            f"worktree-audit: configured root is not a directory, skipped: {missing}",
            file=sys.stderr,
        )
    roots = [r for r in roots if r.is_dir()]
    if not roots:
        print(
            "worktree-audit: no worktree root resolved (git config worktreeroot.path)",
            file=sys.stderr,
        )
        return 3

    unreadable: list[Row] = []
    paths = [p for root in roots for p in checkouts(root, unreadable)]
    audit = Audit()
    with ThreadPoolExecutor(max_workers=8) as pool:
        facts = list(pool.map(Audit.facts, paths))
        live = [f for f in facts if not f["detached"]]
        list(pool.map(audit.remote_heads, {f["url"] for f in live if f["url"]}))
        rows = list(pool.map(audit.verdict, live))
    detached = len(facts) - len(live)
    worktrees = len(rows)
    rows += sorted(unreadable, key=lambda r: r["path"])

    listed = [r for r in rows if r["attention"]]
    unresolved = sum(r["unresolved"] for r in rows)
    if as_json:
        print(
            json.dumps(
                {
                    "roots": [str(r) for r in roots],
                    "rows": rows,
                    "detached_skipped": detached,
                    "unresolved": unresolved,
                },
                indent=1,
            )
        )
    else:
        for r in listed:
            if r["head"] == "UNREADABLE":
                print(f"{r['path']}\tUNREADABLE\t{r['error']}")
                continue
            state = (
                "dirty"
                if r["dirty"]
                else "clean"
                if r["dirty"] is False
                else "status unknown"
            )
            print(
                f"{r['path']}\t{r['branch'] or 'branch unknown'}\t{state}\t{r['head']}\t{pr_text(r['pr'])}"
            )
        print(
            f"worktree-audit: {worktrees} worktrees under {len(roots)} roots "
            f"({', '.join(map(str, roots))}); {len(listed)} need attention; "
            f"{detached} detached skipped; {len(unreadable)} unreadable; "
            f"{unresolved} unresolved"
        )
    return 4 if unresolved else 0


if __name__ == "__main__":
    sys.exit(main())
