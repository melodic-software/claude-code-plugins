#!/usr/bin/env python3
"""Check that an integrated app's control-skill folder in its checkout is the pinned commit.

    python3 -I verify_pin.py <checkout> <app> <sha>

Implements "Checkout off the pin" in reference/control-skill.md; that section is the rule. <sha> is
pins.<app> from the including control skill's committed config, or an empty string when unset.
Exit 0: the folder is the pinned one. Exit 1: refused; stderr carries the contract's message and a
`reason:` line naming the first check that failed. Exit 2: usage. Writes nothing into the checkout.
"""

import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

SHA = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")
APP = re.compile(r"[A-Za-z0-9_-][A-Za-z0-9._-]*")
ENV = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}


class RefusedError(Exception):
    pass


def git(top, *args, stdin=None):
    git_bin = shutil.which("git")
    if git_bin is None:
        raise RefusedError("git executable not found on PATH")
    return subprocess.run(  # noqa: S603  # resolved git binary with literal pathspecs
        [
            git_bin,
            "--no-replace-objects",
            "--literal-pathspecs",
            "-C",
            str(top),
            "-c",
            "core.fsmonitor=false",
            *args,
        ],
        input=stdin,
        capture_output=True,
        env=ENV,
        check=False,
    )


def git_ok(top, *args, stdin=None, why):
    res = git(top, *args, stdin=stdin)
    if res.returncode != 0:
        raise RefusedError(why)
    return res.stdout


def blob_id(top, data):
    why = "git hash-object failed"
    out = git_ok(top, "hash-object", "--no-filters", "--stdin", stdin=data, why=why)
    return out.strip().decode()


def records(out):
    return [r for r in out.split(b"\0") if r]


def show(path):
    return os.fsdecode(path).encode("unicode_escape").decode("ascii")


def walk(root, rel):
    """Yield (relative path, absolute path) of every non-directory entry, never following a link."""
    with os.scandir(root) as it:
        for entry in it:
            sub = rel + b"/" + entry.name
            if entry.is_dir(follow_symlinks=False):
                yield from walk(entry.path, sub)
            else:
                yield sub, entry.path


def _verify_entry(
    top: Path, abs_path: Path, rel: bytes, path: bytes, entry_meta: tuple[bytes, str]
) -> None:
    mode, oid = entry_meta
    p = Path(os.fsdecode(path))
    if mode == b"120000":
        text = git_ok(top, "cat-file", "blob", oid, why="git cat-file failed")
        if not p.is_symlink() or os.readlink(path) != text:  # noqa: PTH115  # raw bytes symlink target must preserve trailing slashes
            raise RefusedError(f"symlink {show(rel)} does not match the pin")
        try:
            target = p.resolve(strict=True)
        except (OSError, RuntimeError):
            raise RefusedError(f"symlink {show(rel)} does not resolve") from None
        if not target.is_relative_to(abs_path):
            raise RefusedError(f"symlink {show(rel)} resolves outside the folder")
        return
    if p.is_symlink() or not p.is_file():
        raise RefusedError(f"{show(rel)} is not a regular file")
    with p.open("rb") as f:
        data = f.read()
    forms = [data] if b"\r\n" not in data else [data, data.replace(b"\r\n", b"\n")]
    if not any(blob_id(top, d) == oid for d in forms):
        raise RefusedError(f"{show(rel)} differs from the pin")


def _load_pinned_tree(
    top: Path, sha: str, pathspec: str
) -> dict[bytes, tuple[bytes, str]]:
    tree: dict[bytes, tuple[bytes, str]] = {}
    for rec in records(
        git_ok(
            top,
            "ls-tree",
            "-r",
            "-z",
            "--end-of-options",
            sha,
            "--",
            pathspec,
            why="git ls-tree failed",
        )
    ):
        meta, _, path = rec.partition(b"\t")
        mode, _, oid = meta.split(b" ")
        tree[path] = (mode, oid.decode())
    return tree


def _check_filters(top: Path, paths: list[bytes]) -> None:
    out = git_ok(
        top,
        "check-attr",
        "--stdin",
        "-z",
        "filter",
        stdin=b"".join(p + b"\0" for p in paths),
        why="git check-attr failed",
    )
    fields = records(out)
    for i in range(0, len(fields) - 2, 3):
        if fields[i + 2] != b"unspecified":
            raise RefusedError(f"{show(fields[i])} has a filter attribute")


def _check_git_pin(top: Path, sha: str, pathspec: str) -> None:
    git_ok(
        top,
        "cat-file",
        "-e",
        "--end-of-options",
        f"{sha}^{{commit}}",
        why="the pin is not a commit in the checkout's object store",
    )

    diff = git(
        top,
        "diff",
        "--quiet",
        "--no-ext-diff",
        "--no-textconv",
        "--end-of-options",
        sha,
        "HEAD",
        "--",
        pathspec,
    )
    if diff.returncode == 1:
        raise RefusedError(f"HEAD differs from the pin in {pathspec}")
    if diff.returncode != 0:
        raise RefusedError("git diff against HEAD failed")

    for rec in records(
        git_ok(top, "ls-files", "-v", "-z", "--", pathspec, why="git ls-files failed")
    ):
        tag, _, path = rec.partition(b" ")
        if tag != b"H":
            raise RefusedError(
                f"index flag {tag.decode(errors='replace')} on {show(path)}"
            )


def check(checkout, app, sha):
    if not APP.fullmatch(app):
        raise RefusedError(f"app name {show(os.fsencode(app))} is not a folder name")
    checkout_path = Path(checkout)
    if not checkout_path.is_dir():
        raise RefusedError("the checkout is not a directory")
    top = checkout_path.resolve()
    shown = git_ok(
        top, "rev-parse", "--show-toplevel", why="the checkout is not a git checkout"
    )
    if Path(os.fsdecode(shown.rstrip(b"\n"))).resolve() != top:
        raise RefusedError("the checkout is not the top of its repository")
    rel_dir = os.fsencode(f".claude/skills/control-{app}")
    abs_path = top / f".claude/skills/control-{app}"
    abs_dir = os.fsencode(str(abs_path))
    if not abs_path.is_dir() or abs_path.resolve() != abs_path:
        raise RefusedError(f"{show(rel_dir)} is missing or passes through a symlink")
    pathspec = rel_dir.decode() + "/"

    _check_git_pin(top, sha, pathspec)

    tree = _load_pinned_tree(top, sha, pathspec)
    local_json = rel_dir + b"/config/local.json"
    walked: dict[bytes, bytes] = {}
    for rel, path in walk(abs_dir, rel_dir):
        walked[rel] = path
        if rel == local_json:
            continue
        if rel not in tree:
            raise RefusedError(f"untracked or ignored {show(rel)}")
        _verify_entry(top, abs_path, rel, path, tree[rel])

    for path, (mode, _) in tree.items():
        if mode != b"160000" and path not in walked:
            raise RefusedError(f"missing {show(path)}")

    _check_filters(top, sorted(set(tree) | set(walked)))


def main(argv):
    if len(argv) != 4:
        print("usage: verify_pin.py <checkout> <app> <sha>", file=sys.stderr)
        return 2
    checkout, app, sha = argv[1:]
    setting = f"pins.{app}"
    if not sha:
        print(
            f"{setting} is unset: commit {setting}, for example through /app-control:map",
            file=sys.stderr,
        )
        return 1
    try:
        if not SHA.fullmatch(sha):
            raise RefusedError("not 40 or 64 lowercase hex characters")
        check(checkout, app, sha)
    except RefusedError as why:
        print(
            f"{setting} {show(os.fsencode(sha))}: fetch or check out", file=sys.stderr
        )
        print(f"reason: {why}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
