from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

GIT = shutil.which("git") or "git"
GIT_ENV = {**os.environ, "GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0"}


def git(path: str, *args: str) -> tuple[int, bytes]:
    r = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [GIT, "-C", path, *args], capture_output=True, env=GIT_ENV, check=False
    )
    return r.returncode, r.stdout


def strip_userinfo(url: str) -> str:
    if "://" in url:
        parts = urlsplit(url)
        host = re.sub(r":\d+$", "", parts.netloc.rsplit("@", 1)[-1])
        return urlunsplit((parts.scheme, host, parts.path, "", ""))
    return re.sub(r"^[^/]+@(?=[^/:]+:)", "", url)


def label_for(path: str) -> str:
    rc, out = git(path, "remote", "get-url", "origin")
    if rc == 0:
        url = strip_userinfo(out.decode("utf-8", "replace").strip())
        m = re.search(r"[:/]([^/:]+/[^/]+?)(\.git)?/?$", url)
        if m:
            return m.group(1)
    return Path(path).resolve().name


def resolve_ref(path: str, ref: str | None) -> tuple[str | None, str | None]:
    for cand in [ref] if ref else ["origin/HEAD", "HEAD"]:
        rc, out = git(
            path, "rev-parse", "--verify", "-q", "--end-of-options", cand + "^{commit}"
        )
        if rc == 0:
            return cand, out.decode().strip()
    return None, None


def read_specs(repos: list[str], repos_from: str | None) -> list[str]:
    if not repos_from:
        return list(repos)
    text = (
        sys.stdin.read()
        if repos_from == "-"
        else Path(repos_from).read_text(encoding="utf-8")
    )
    lines = text.split("\n")
    return repos + [ln.strip() for ln in lines if ln.strip() and not ln.startswith("#")]
