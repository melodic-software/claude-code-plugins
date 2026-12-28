from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from collections.abc import Iterable, Iterator, Mapping
from datetime import UTC, datetime
from pathlib import Path
from typing import TYPE_CHECKING, Any
from urllib.parse import quote

if TYPE_CHECKING:
    from babysit_merge_policy_demotion import Demotion
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_files as _files
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
from babysit_merge_policy_models import PipelineConfig
from babysit_util import CommandOptions, dig, is_json_array, json_object

CONFIG_HISTORY_LIMIT = 100


CONFIG_HISTORY_PAGES = 50


def _history_checkouts() -> list[Path]:
    return [Path(__file__).resolve().parent, Path.cwd()]


HISTORY_GIT_ENV = {"GIT_GRAFT_FILE": os.devnull, "GIT_NO_LAZY_FETCH": "1"}


def _run_git(
    root: Path, *args: str, binary: bool = False
) -> subprocess.CompletedProcess[Any]:
    return _gh.run_command(
        ["git", "--no-replace-objects", "-C", str(root), *args],
        CommandOptions(
            allowed_executables=("git",),
            check=False,
            env_overrides=HISTORY_GIT_ENV,
            binary=binary,
        ),
    )


def _git(root: Path, *args: str) -> str | None:
    try:
        proc = _run_git(root, *args)
    except (RuntimeError, ValueError, OSError):
        return None
    return proc.stdout if proc.returncode == 0 else None


def _git_file_at(root: Path, path: str, sha: str) -> str | None:
    entry = _git(root, "ls-tree", "-z", sha, "--", path)
    if entry is None:
        raise _types.PolicyReadError(f"the tree at {sha} could not be read")
    if not entry:
        return None
    mode, kind = entry.split(" ", 2)[:2]
    if mode == "120000":
        raise _types._SymlinkAt(f"{path} at {sha} is a symlink")
    if kind != "blob":
        raise _types.PolicyReadError(f"{path} at {sha} is not a file")
    try:
        proc = _run_git(root, "cat-file", "blob", f"{sha}:{path}", binary=True)
        if proc.returncode != 0:
            raise ValueError(f"git cat-file exited {proc.returncode}")
        return proc.stdout.decode("utf-8")
    except (RuntimeError, ValueError, OSError) as exc:
        raise _types.PolicyReadError(f"{path} at {sha} is unreadable") from exc


def _full_history_root(checkout: Path) -> Path | None:
    top = _git(checkout, "rev-parse", "--show-toplevel")
    if not top or not top.strip():
        return None
    root = Path(top.strip())
    if _git(root, "rev-parse", "--is-shallow-repository") != "false\n":
        return None
    promisor = r"^(extensions\.partialclone|remote\..*\.promisor)$"
    if _git(root, "config", "--get-regexp", promisor) is not None:
        return None
    return root


CONFIG_CHECKOUT_ENV = "BABYSIT_CONFIG_CHECKOUT"


STANDARDS_CHECKOUT_ENV = "STANDARDS_DIR"


def _config_checkout(sha: str, env: str = CONFIG_CHECKOUT_ENV) -> Path | None:
    for raw in os.environ.get(env, "").split(os.pathsep):
        raw = raw.strip()
        if not raw or not Path(raw).is_dir():
            continue
        root = Path(raw).resolve()
        top = _git(root, "rev-parse", "--show-toplevel")
        head = _git(root, "rev-parse", "--verify", "HEAD^{commit}")
        if top and Path(top.strip()).resolve() == root and head and head.strip() == sha:
            return root
    return None


def checkout_file_at(path: str, sha: str, env: str = CONFIG_CHECKOUT_ENV) -> str | None:
    root = _config_checkout(sha, env) if _types.SHA_RE.fullmatch(sha or "") else None
    if root is None:
        return None
    try:
        return _git_file_at(root, path, sha)
    except _types.PolicyReadError:
        return None


def checkout_lacks(path: str, sha: str) -> bool:
    root = _config_checkout(sha) if _types.SHA_RE.fullmatch(sha or "") else None
    return root is not None and _git(root, "ls-tree", "-z", sha, "--", path) == ""


def _clones_holding(sha: str) -> Iterator[Path]:
    for checkout in _history_checkouts():
        root = _full_history_root(checkout)
        if root is None or _git(root, "cat-file", "-e", f"{sha}^{{commit}}") is None:
            continue
        yield root


def _local_history(base_sha: str) -> tuple[Path, list[tuple[str, str]]] | None:
    for root in _clones_holding(base_sha):
        log = _git(
            root,
            "-c",
            "log.follow=false",
            "log",
            "--no-show-signature",
            "--format=%H %cI",
            base_sha,
            "--",
            *_types.CONFIG_PATHS,
        )
        if log is not None:
            pairs = [line.partition(" ") for line in log.splitlines()]
            return root, [(sha, date) for sha, _, date in pairs]
    return None


def _api_path_history(
    owner: str, name: str, base_sha: str, cfg_path: str
) -> Iterator[tuple[str, str]]:
    for page in range(1, CONFIG_HISTORY_PAGES + 1):
        status, payload = _gh.get(
            f"repos/{owner}/{name}/commits?sha={base_sha}"
            f"&path={quote(cfg_path, safe='')}"
            f"&per_page={CONFIG_HISTORY_LIMIT}&page={page}"
        )
        if status != 200 or not is_json_array(payload):
            raise _types.PolicyReadError(f"{cfg_path} history could not be read")
        for commit in map(json_object, payload):
            yield (
                str(commit.get("sha")),
                str(dig(commit, "commit", "committer", "date")),
            )
        if len(payload) < CONFIG_HISTORY_LIMIT:
            return
    raise _types.PolicyReadError(
        f"more than {CONFIG_HISTORY_PAGES * CONFIG_HISTORY_LIMIT} enabled "
        f"{cfg_path} commits"
    )


def _api_history(repo: str, base_sha: str) -> Iterator[tuple[str, str]]:
    owner, name = _gh.split_repo(repo)
    streams = [
        _api_path_history(owner, name, base_sha, cfg_path)
        for cfg_path in _types.CONFIG_PATHS
    ]
    heads: list[tuple[str, str] | None] = [next(stream, None) for stream in streams]
    seen: set[str] = set()
    while True:
        candidates = [(idx, head) for idx, head in enumerate(heads) if head is not None]
        if not candidates:
            return
        best_idx, (sha, date) = max(
            candidates,
            key=lambda pair: _gh.parse_time(pair[1][1].replace("Z", "+00:00")),
        )
        if sha not in seen:
            seen.add(sha)
            yield (sha, date)
        heads[best_idx] = next(streams[best_idx], None)


def enabled_since(repo: str, base_sha: str, authority: str | None = None) -> datetime:
    commits: Iterable[tuple[str, str]]
    local = _local_history(base_sha)
    if local is None:
        commits = _api_history(repo, base_sha)

        def read(sha: str) -> PipelineConfig:
            return _config_read.read_config_at(repo, sha)
    else:
        root, commits = local

        def read(sha: str) -> PipelineConfig:
            return _config_read.read_config_at(
                repo,
                sha,
                lambda path, ref: (
                    _git_file_at(root, path, ref)
                    if path in _types.CONFIG_PATHS
                    else None
                ),
            )

    seen = False
    start: str | None = None
    for sha, date in commits:
        seen = True
        config = read(sha)
        enabled = None if config.error else _models.enabled_authority(config)
        authority = authority or enabled
        if enabled is None or enabled != authority:
            break
        start = date
    if not seen:
        raise _types.PolicyReadError(f"{_types.CONFIG_PATH} history could not be read")
    if start is None:
        raise _types.PolicyReadError(
            f"{_types.CONFIG_PATH} at {base_sha} does not enable the path"
        )
    return _gh.parse_time(start.replace("Z", "+00:00")).astimezone(UTC)


def merged_since_floor(
    repo: str, base_sha: str, demotion: Demotion, authority: str | None = None
) -> datetime:
    floor = enabled_since(repo, base_sha, authority)
    if demotion.cleared_at is not None:
        floor = max(floor, demotion.cleared_at)
    return floor


def pulumi_dirs_at(repo: str, pr: Mapping[str, Any]) -> tuple[str, ...] | None:
    owner, name = _gh.split_repo(repo)
    base = str(json_object(pr.get("base")).get("sha"))
    try:
        if not _types.SHA_RE.fullmatch(base):
            raise _types.PolicyReadError("the pull request record names no base SHA")
        modes = _files._tree_modes(owner, name, base)
    except (_types.PolicyReadError, ValueError) as exc:
        print(
            f"Pulumi projects at the base: {type(exc).__name__}: {exc}", file=sys.stderr
        )
        return None
    if modes is None:
        return None
    return tuple(
        sorted(
            folder
            for folder, _, file in (path.rpartition("/") for path in modes)
            if file.casefold() in ("pulumi.yaml", "pulumi.yml", "pulumi.json")
        )
    )


CHECK_CODE_PATHS = (
    "plugins/source-control/skills/babysit-prs/scripts",
    "package.json",
    "shared-files.json",
    "lib/parse-concern-value.sh",
)

CHECK_CODE_OPTIONAL_PATHS = (
    "shared-files.mjs",
    "scripts/prepare-shared-files.sh",
    "scripts/plugin-bundles/link-library.ts",
    "lib/yaml-subset.awk",
    "plugins/source-control/lib/yaml-subset.awk",
    "plugins/source-control/lib/parse-concern-value.sh",
)


CHECK_CODE_EXCLUDES = ("plugins/source-control/skills/babysit-prs/scripts/tests",)


CHECK_CODE_YAML = _types.CONFIG_PATHS


_RAW_CHECK_CODE_ROOT = Path(__file__).resolve().parents[5]
CHECK_CODE_ROOT = (
    _RAW_CHECK_CODE_ROOT.parents[1]
    if _RAW_CHECK_CODE_ROOT.name == "test-root"
    and _RAW_CHECK_CODE_ROOT.parent.name == ".dist"
    else _RAW_CHECK_CODE_ROOT
)


# A block scalar indicator (`key: |`, `- >-`), under which a `#` line is
# content, not a comment: https://yaml.org/spec/1.2.2/#3233-comments
_BLOCK_SCALAR = re.compile(r"(^|[\s:-])[|>][-+0-9]*\s*(#.*)?$")


_FOREIGN = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f\u2028\u2029]")


_STARTS_NODE = re.compile(r"[ \t]*([-?[{]|[^#]*?:([ \t]|$))")


def _opens_quote(line: str) -> bool:
    quote_char, prev, i = "", " ", 0
    while i < len(line):
        c = line[i]
        if quote_char == '"' and c == "\\":
            i += 1
        elif quote_char and c == quote_char:
            if quote_char == "'" and line[i + 1 : i + 2] == "'":
                i += 1
            else:
                quote_char = ""
        elif not quote_char and c in "\"'" and prev in " \t[{,:-":
            quote_char = c
        elif not quote_char and c == "#" and prev in " \t":
            break
        prev = c
        i += 1
    return bool(quote_char)


def _yaml_meaning(text: str) -> str:
    lines = [line.removesuffix("\r") for line in text.split("\n")]
    if any(_FOREIGN.search(line) for line in lines):
        return text
    lines = [line.rstrip(" \t") for line in lines]
    kept = [line for line in lines if line and not line.lstrip(" \t").startswith("#")]
    if any(
        _BLOCK_SCALAR.search(line) or _opens_quote(line) or not _STARTS_NODE.match(line)
        for line in kept
    ):
        return text
    return "\n".join(kept)


def _check_git(
    root: Path, *args: str, check: bool = False
) -> subprocess.CompletedProcess[bytes]:
    git_bin = shutil.which("git") or "git"
    return subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [git_bin, "-C", str(root), *args],
        capture_output=True,
        timeout=60,
        check=check,
    )


def _git_show(root: Path, sha: str, path: str) -> str:
    return _check_git(root, "show", f"{sha}:{path}", check=True).stdout.decode("utf-8")


def _first_yaml_at(root: Path, sha: str) -> str | None:
    for path in CHECK_CODE_YAML:
        if _check_git(root, "cat-file", "-e", f"{sha}:{path}").returncode == 0:
            return _git_show(root, sha, path)
    return None


def check_code_unchanged(code_sha: str, *, root: Path = CHECK_CODE_ROOT) -> bool:
    if not _types.SHA_RE.fullmatch(code_sha):
        return False
    try:
        for path in CHECK_CODE_PATHS:
            if _check_git(root, "cat-file", "-e", f"HEAD:{path}").returncode:
                return False
        head_yaml = _first_yaml_at(root, "HEAD")
        if head_yaml is None:
            return False
        done = _check_git(
            root,
            "diff",
            "--quiet",
            code_sha,
            "HEAD",
            "--",
            *CHECK_CODE_PATHS,
            *CHECK_CODE_OPTIONAL_PATHS,
            *(f":(exclude){path}" for path in CHECK_CODE_EXCLUDES + CHECK_CODE_YAML),
        )
        if done.returncode:
            return False
        code_yaml = _first_yaml_at(root, code_sha)
        if code_yaml is None:
            return False
        return _yaml_meaning(code_yaml) == _yaml_meaning(head_yaml)
    except (OSError, subprocess.SubprocessError, UnicodeDecodeError):
        return False


__all__ = (
    "CHECK_CODE_EXCLUDES",
    "CHECK_CODE_OPTIONAL_PATHS",
    "CHECK_CODE_PATHS",
    "CHECK_CODE_ROOT",
    "CHECK_CODE_YAML",
    "CONFIG_CHECKOUT_ENV",
    "CONFIG_HISTORY_LIMIT",
    "CONFIG_HISTORY_PAGES",
    "HISTORY_GIT_ENV",
    "STANDARDS_CHECKOUT_ENV",
    "_BLOCK_SCALAR",
    "_FOREIGN",
    "_STARTS_NODE",
    "_api_history",
    "_clones_holding",
    "_config_checkout",
    "_full_history_root",
    "_git",
    "_git_file_at",
    "_git_show",
    "_history_checkouts",
    "_local_history",
    "_opens_quote",
    "_yaml_meaning",
    "check_code_unchanged",
    "checkout_file_at",
    "checkout_lacks",
    "enabled_since",
    "merged_since_floor",
    "pulumi_dirs_at",
)
