"""Local git history checkouts, enabled-since lookups, and Pulumi directory listing."""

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
from babysit_merge_policy_types import CONFIG_PATH
from babysit_util import CommandOptions, is_json_array, json_object

CONFIG_HISTORY_LIMIT = 100


CONFIG_HISTORY_PAGES = 50


def _history_checkouts() -> list[Path]:
    """Where a local clone may hold the pipeline file's history: this
    script's own checkout (the pr-merge lane runs it from a checkout of main)
    and the working directory's (a local babysit run from a clone)."""
    return [Path(__file__).resolve().parent, Path.cwd()]


HISTORY_GIT_ENV = {"GIT_GRAFT_FILE": os.devnull, "GIT_NO_LAZY_FETCH": "1"}


def _git(root: Path, *args: str) -> str | None:
    """The stdout of `git` run in `root`, or None when it fails."""
    try:
        proc = _gh.run_command(
            ["git", "--no-replace-objects", "-C", str(root), *args],
            CommandOptions(
                allowed_executables=("git",),
                check=False,
                env_overrides=HISTORY_GIT_ENV,
            ),
        )
    except (RuntimeError, ValueError, OSError):
        return None
    return proc.stdout if proc.returncode == 0 else None


def _git_file_at(root: Path, path: str, sha: str) -> str | None:
    """The file's text at `sha` in the clone at `root`, its bytes decoded as
    `_file_at` decodes them with no newline translation, or None when absent
    from a readable tree."""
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
        proc = _gh.run_command(
            [
                "git",
                "--no-replace-objects",
                "-C",
                str(root),
                "cat-file",
                "blob",
                f"{sha}:{path}",
            ],
            CommandOptions(
                allowed_executables=("git",),
                check=False,
                env_overrides=HISTORY_GIT_ENV,
                binary=True,
            ),
        )
        if proc.returncode != 0:
            raise ValueError(f"git cat-file exited {proc.returncode}")
        return proc.stdout.decode("utf-8")
    except (RuntimeError, ValueError, OSError) as exc:
        raise _types.PolicyReadError(f"{path} at {sha} is unreadable") from exc


def _full_history_root(checkout: Path) -> Path | None:
    """The top of the clone holding `checkout` when it has its whole history
    (not shallow or partial), else None."""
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
    """The top of the first `CONFIG_CHECKOUT_ENV` checkout (`os.pathsep`-
    separated, shallow or sparse: ci-status's base-config and .base) whose
    HEAD is `sha`, else None. A file it cannot answer (a symlink, a blob a
    sparse partial checkout lacks, which is never fetched) is read through the
    API."""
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
    """The file's text at `sha` from an `env` checkout whose HEAD is `sha`
    (`_config_checkout`), or None when no checkout holds it, so the caller
    reads it through the API."""
    root = _config_checkout(sha, env) if _types.SHA_RE.fullmatch(sha or "") else None
    if root is None:
        return None
    try:
        return _git_file_at(root, path, sha)
    except _types.PolicyReadError:
        return None


def checkout_lacks(path: str, sha: str) -> bool:
    """Whether a `CONFIG_CHECKOUT_ENV` checkout whose HEAD is `sha` shows
    `path` absent from that commit's tree, which a shallow sparse partial
    clone still holds whole; False when no checkout can tell."""
    root = _config_checkout(sha) if _types.SHA_RE.fullmatch(sha or "") else None
    return root is not None and _git(root, "ls-tree", "-z", sha, "--", path) == ""


def _clones_holding(sha: str) -> Iterator[Path]:
    """The top of each clone in `_history_checkouts` that holds `sha` with its
    whole history (`_full_history_root`). A commit id names its whole
    ancestry and tree, so any clone holding it answers for the repository."""
    for checkout in _history_checkouts():
        root = _full_history_root(checkout)
        if root is None or _git(root, "cat-file", "-e", f"{sha}^{{commit}}") is None:
            continue
        yield root


def _local_history(base_sha: str) -> tuple[Path, list[tuple[str, str]]] | None:
    """The pipeline file's commits from `base_sha`, newest first, as (SHA,
    committer date), from the first clone holding `base_sha`
    (`_clones_holding`); None when none does."""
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
            _types.CONFIG_PATH,
        )
        if log is not None:
            pairs = [line.partition(" ") for line in log.splitlines()]
            return root, [(sha, date) for sha, _, date in pairs]
    return None


def _api_history(repo: str, base_sha: str) -> Iterator[tuple[str, str]]:
    """The pipeline file's commits from `base_sha`, newest first, as (SHA,
    committer date), from the commits API a page at a time, so a caller that
    stops early reads no further page. A short page ends the history. Raises
    `PolicyReadError` on a page that cannot be read, and on a full
    `CONFIG_HISTORY_PAGES`-th page, whose history goes on unread."""
    owner, name = _gh._split_repo(repo)
    for page in range(1, CONFIG_HISTORY_PAGES + 1):
        status, payload = _gh._get(
            f"repos/{owner}/{name}/commits?sha={base_sha}"
            f"&path={quote(_types.CONFIG_PATH, safe='')}"
            f"&per_page={CONFIG_HISTORY_LIMIT}&page={page}"
        )
        if status != 200 or not is_json_array(payload):
            raise _types.PolicyReadError(
                f"{_types.CONFIG_PATH} history could not be read"
            )
        for commit in map(json_object, payload):
            committer = json_object(json_object(commit.get("commit")).get("committer"))
            yield str(commit.get("sha")), str(committer.get("date"))
        if len(payload) < CONFIG_HISTORY_LIMIT:
            return
    raise _types.PolicyReadError(
        f"more than {CONFIG_HISTORY_PAGES * CONFIG_HISTORY_LIMIT} enabled "
        f"{_types.CONFIG_PATH} commits"
    )


def enabled_since(repo: str, base_sha: str, authority: str | None = None) -> datetime:
    """When the unattended path's current enabled run began: the committer
    date of the oldest commit in the unbroken run of pipeline-file commits,
    newest first from `base_sha`, whose config enables `authority`
    (`enabled_authority`; None means the one the config at `base_sha`
    enables). A later edit that keeps it enabled does not move the floor, so
    no merge since enabling escapes the check. Commits reach the default
    branch through the merge queue, whose squash commits GitHub dates.

    The history and each config come from a local clone holding `base_sha`
    (`_local_history`), else from the commits and contents APIs
    (`_api_history`). Raises `PolicyReadError` when no start can be read."""
    commits: Iterable[tuple[str, str]]
    local = _local_history(base_sha)
    if local is not None:
        root, commits = local

        def read(sha: str) -> PipelineConfig:
            return _config_read.read_config_at(
                repo, sha, lambda path, ref: _git_file_at(root, path, ref)
            )

    else:
        commits = _api_history(repo, base_sha)

        def read(sha: str) -> PipelineConfig:
            return _config_read.read_config_at(repo, sha)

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
    return _gh._time(start.replace("Z", "+00:00")).astimezone(UTC)


def merged_since_floor(
    repo: str, base_sha: str, demotion: Demotion, authority: str | None = None
) -> datetime:
    """The post-merge floor: the later of the enabling commit of `authority`
    (`enabled_since`) and the newest clear of a demotion record (a human
    close, or main's recovery from a red-main record; while a record holds,
    the newest before it), so a clear restarts the window, a new record does
    not reopen it, and a deleted or transferred record moves nothing. Raises
    `PolicyReadError` when the enabling commit cannot be read."""
    floor = enabled_since(repo, base_sha, authority)
    if demotion.cleared_at is not None:
        floor = max(floor, demotion.cleared_at)
    return floor


def pulumi_dirs_at(repo: str, pr: Mapping[str, Any]) -> tuple[str, ...] | None:
    """`diff_risk.RiskInput.pulumi_dirs`: each directory holding a
    Pulumi project file (`Pulumi.yaml`, `Pulumi.yml` or `Pulumi.json`) at
    the base ("" for the root); None when the base tree cannot be listed
    whole."""
    owner, name = _gh._split_repo(repo)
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
    "docs/conventions/pr-pipeline.yaml",
    "plugins/source-control/lib/yaml-subset.awk",
    "plugins/source-control/lib/parse-concern-value.sh",
)


CHECK_CODE_EXCLUDES = ("plugins/source-control/skills/babysit-prs/scripts/tests",)


CHECK_CODE_YAML = (CONFIG_PATH,)


CHECK_CODE_ROOT = Path(__file__).resolve().parents[5]


# A block scalar indicator (`key: |`, `- >-`), under which a `#` line is
# content, not a comment: https://yaml.org/spec/1.2.2/#3233-comments
_BLOCK_SCALAR = re.compile(r"(^|[\s:-])[|>][-+0-9]*\s*(#.*)?$")


_FOREIGN = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f\u2028\u2029]")


_STARTS_NODE = re.compile(r"[ \t]*([-?[{]|[^#]*?:([ \t]|$))")


def _opens_quote(line: str) -> bool:
    """Whether `line` ends inside a quoted scalar it opened. A quote opens
    only where a token starts (after a blank, `[`, `{`, `,`, `:` or `-`), so
    an apostrophe inside a plain value is not one."""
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
    """`text` less its blank lines, its whole-line comments and each line's
    trailing whitespace, which no YAML parser reads; `text` itself when a
    line opens a block scalar or leaves a quote open (a quoted value going on
    to the next line) or continues a plain scalar from the line before,
    where a blank or `#` line is content. Indentation and an
    inline comment stay: one is structure, and a `#` in a quoted value is
    not a comment. Lines, blanks and comments follow the config parser's
    rules: lines split on `\\n` only, one trailing `\\r` dropped, and only a
    space or tab is a blank; `text` itself when a line holds any other
    control or line-separator character."""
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


def _git_show(root: Path, sha: str, path: str) -> str:
    """`path` at commit `sha` in `root`, its line endings as stored (text
    mode would turn every `\\r` into `\\n`). Raises
    `subprocess.SubprocessError` when it cannot be read."""
    git_bin = shutil.which("git") or "git"
    return subprocess.run(  # noqa: S603 -- trusted internal git argv
        [git_bin, "-C", str(root), "show", f"{sha}:{path}"],
        capture_output=True,
        timeout=60,
        check=True,
    ).stdout.decode("utf-8")


def check_code_unchanged(code_sha: str, *, root: Path = CHECK_CODE_ROOT) -> bool:
    """Whether the check's code (`CHECK_CODE_PATHS` less
    `CHECK_CODE_EXCLUDES`) at `root`'s HEAD is the code at `code_sha`, the
    commit a kept post-merge report's check ran, with `CHECK_CODE_YAML`
    compared by `_yaml_meaning`. A sha that is not 40 hex digits, a commit
    missing from the clone, a path missing at HEAD (a diff of a path at
    neither commit is empty) or any git failure is not unchanged."""
    if not _types.SHA_RE.fullmatch(code_sha):
        return False
    git_bin = shutil.which("git") or "git"
    try:
        for path in CHECK_CODE_PATHS:
            if subprocess.run(  # noqa: S603 -- trusted internal git argv
                [git_bin, "-C", str(root), "cat-file", "-e", f"HEAD:{path}"],
                capture_output=True,
                timeout=60,
                check=False,
            ).returncode:
                return False
        done = subprocess.run(  # noqa: S603 -- trusted internal git argv
            [
                git_bin,
                "-C",
                str(root),
                "diff",
                "--quiet",
                code_sha,
                "HEAD",
                "--",
                *CHECK_CODE_PATHS,
                *(
                    f":(exclude){path}"
                    for path in CHECK_CODE_EXCLUDES + CHECK_CODE_YAML
                ),
            ],
            capture_output=True,
            timeout=60,
            check=False,
        )
        if done.returncode:
            return False
        return all(
            _yaml_meaning(_git_show(root, code_sha, path))
            == _yaml_meaning(_git_show(root, "HEAD", path))
            for path in CHECK_CODE_YAML
        )
    except (OSError, subprocess.SubprocessError, UnicodeDecodeError):
        return False


__all__ = (
    "CHECK_CODE_EXCLUDES",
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
