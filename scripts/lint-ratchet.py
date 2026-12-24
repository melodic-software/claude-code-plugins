#!/usr/bin/env python3
"""Hold Pyright findings at or under those of the merge base.

pyright  With --base-ref, run Pyright on the Python files the change touches, at
         the merge base and in the working tree, each file at the pythonVersion
         of its folder in executionEnvironments of pyrightconfig.json. Fail when
         a file has more findings of a rule than its base version, or when new
         files bring more than the other changed files gave up. A comment that
         turns checks off counts as a finding. Without a base, print the total.

Exit: 0 nothing rose; 1 a count rose; 2 the tool could not run.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import posixpath
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import tokenize
import venv
from collections import Counter
from collections.abc import Generator
from pathlib import Path, PurePosixPath
from types import FrameType
from typing import NamedTuple, NoReturn, cast

REPO_ROOT = Path(__file__).resolve().parent.parent
PYRIGHT_REQUIREMENTS = REPO_ROOT / ".github/requirements-pyright.txt"
PYRIGHT_CONFIG = "pyrightconfig.json"
PYTHON_PATHSPECS = ("*.py", "*.pyi")
PYRIGHT_IGNORED_IMPORT_RULES = frozenset(
    {"reportMissingImports", "reportMissingModuleSource"}
)
HIDDEN_PART = re.compile(r"(?<![^/])\.(?=[^/])")
SHOWN_DOT = "_dot_."
CONFIG_COMMENT_RULE = "pyrightComment"
LOOSENING_COMMENT = re.compile(
    r"#\s*pyright:(?!\s*ignore\b).*(\b(basic|standard)\b|=\s*(false|none)\b)"
)


class Diagnostic(NamedTuple):
    path: str
    line: int | None
    code: str
    message: str


def fail(message: str) -> NoReturn:
    print(f"lint-ratchet: {message}", file=sys.stderr)
    raise SystemExit(2)


def rel_posix(raw_path: str, root: Path) -> str:
    norm_raw = posixpath.normpath(raw_path.replace("\\", "/"))
    norm_root = posixpath.normpath(root.as_posix())
    if norm_raw == norm_root:
        return "."
    if norm_raw.startswith(f"{norm_root}/"):
        return norm_raw.removeprefix(f"{norm_root}/")
    resolved_root = posixpath.normpath(root.resolve().as_posix())
    if norm_raw.startswith(f"{resolved_root}/"):
        return norm_raw.removeprefix(f"{resolved_root}/")
    return norm_raw.removeprefix("./")


def run_tool(
    cmd: list[str],
    root: Path,
    extra_env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    if extra_env:
        env.update(extra_env)
    try:
        return subprocess.run(  # noqa: S603  # runs pinned repo linter/tool commands
            cmd,
            cwd=root,
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError as error:
        fail(f"failed to run {cmd[0]}: {error}")


def parse_json(raw: str, label: str) -> object:
    try:
        return cast(object, json.loads(raw))
    except json.JSONDecodeError as error:
        fail(f"invalid {label} JSON output: {error}")


def _extract_int(mapping: object, key: str) -> int | None:
    if not isinstance(mapping, dict):
        return None
    value = cast(dict[str, object], mapping).get(key)
    if isinstance(value, int) and not isinstance(value, bool):
        return value
    return None


def pinned_pyright_version() -> str:
    match = re.search(
        r"^pyright==([\w.]+)",
        PYRIGHT_REQUIREMENTS.read_text(encoding="utf-8"),
        re.MULTILINE,
    )
    if match is None:
        fail(f"no pyright==<version> in {PYRIGHT_REQUIREMENTS}")
    return match.group(1)


def resolve_pyright() -> tuple[list[str], dict[str, str]]:
    pin = pinned_pyright_version()
    found = shutil.which("pyright")
    if found:
        version_run = run_tool([found, "--version"], REPO_ROOT)
        if (
            version_run.returncode == 0
            and version_run.stdout.strip() == f"pyright {pin}"
        ):
            return [found], {}
    uvx_bin = shutil.which("uvx")
    if uvx_bin:
        return (
            [uvx_bin, "--from", f"pyright=={pin}", "pyright"],
            {"PYRIGHT_PYTHON_FORCE_VERSION": pin},
        )
    fail(f"pinned pyright=={pin} not available (no matching pyright on PATH, no uvx)")


def venv_python_path(venv_dir: Path) -> Path:
    unix = venv_dir / "bin" / "python"
    if unix.exists():
        return unix
    return venv_dir / "Scripts" / "python.exe"


def parse_pyright_output(raw: str, tree: Path) -> PyrightRun:
    payload = parse_json(raw, "pyright")
    if not isinstance(payload, dict):
        fail("pyright JSON output is not an object")
    raw_diags = cast(dict[str, object], payload).get("generalDiagnostics")
    if not isinstance(raw_diags, list):
        fail("pyright JSON output missing generalDiagnostics list")
    diagnostics: list[Diagnostic] = []
    for raw_diag in cast(list[dict[str, object]], raw_diags):
        rule = str(raw_diag.get("rule") or raw_diag.get("severity") or "pyright")
        if rule in PYRIGHT_IGNORED_IMPORT_RULES:
            continue
        raw_path = raw_diag.get("file")
        if not isinstance(raw_path, str) or not raw_path:
            fail("pyright diagnostic entry missing file")
        start = cast(dict[str, object], raw_diag.get("range") or {}).get("start")
        line = _extract_int(start, "line")
        diagnostics.append(
            Diagnostic(
                rel_posix(raw_path, tree),
                None if line is None else line + 1,
                rule,
                str(raw_diag.get("message") or ""),
            )
        )
    analyzed = _extract_int(
        cast(dict[str, object], payload).get("summary"), "filesAnalyzed"
    )
    if analyzed is None:
        fail("pyright JSON output missing summary.filesAnalyzed")
    return PyrightRun(diagnostics, analyzed)


def configured_floors(tree: Path) -> list[tuple[str, str | None]]:
    config = tree / PYRIGHT_CONFIG
    if not config.exists():
        return []
    try:
        environments = json.loads(config.read_text(encoding="utf-8")).get(
            "executionEnvironments", []
        )
        return [
            (environment["root"], environment.get("pythonVersion"))
            for environment in environments
        ]
    except json.JSONDecodeError as error:
        fail(
            f"{PYRIGHT_CONFIG}:{error.lineno} is not plain JSON ({error.msg}). Fix: "
            "remove the comment, trailing comma or other text there that JSON does "
            "not allow. Removing an entry of executionEnvironments is not a fix."
        )
    except KeyError:
        fail(
            f"an entry of executionEnvironments in {PYRIGHT_CONFIG} has no root. Fix: "
            'add the folder that the entry is for, such as "root": "lib". Removing '
            "the entry is not a fix."
        )


def floor_of(file: str, floors: list[tuple[str, str | None]]) -> str | None:
    path = PurePosixPath(file)
    return next(
        (version for root, version in floors if path.is_relative_to(root)), None
    )


def group_by_floor(tree: Path, files: list[str]) -> dict[str | None, list[str]]:
    floors = configured_floors(tree)
    grouped: dict[str | None, list[str]] = {}
    for file in files:
        grouped.setdefault(floor_of(file, floors), []).append(file)
    return grouped


class PyrightRun(NamedTuple):
    diagnostics: list[Diagnostic]
    files_analyzed: int


class Pyright(NamedTuple):
    command: list[str]
    env: dict[str, str]

    def check(self, tree: Path, *files: str, floor: str | None = None) -> PyrightRun:
        version = [] if floor is None else ["--pythonversion", floor]
        result = run_tool([*self.command, *version, *files], tree, self.env)
        if result.returncode not in (0, 1):
            detail = f"{result.stdout.strip()[:500]} {result.stderr.strip()}".strip()
            fail(f"pyright exited {result.returncode}: {detail}")
        return parse_pyright_output(result.stdout, tree)

    def check_exported(self, tree: Path, files: list[str]) -> PyrightRun:
        if not files:
            return PyrightRun([], 0)
        real_paths = {shown(file): file for file in files}
        runs = [
            self.check(tree, *group, floor=floor)
            for floor, group in group_by_floor(tree, list(real_paths)).items()
        ]
        return PyrightRun(
            [
                diag._replace(path=real_paths.get(diag.path, diag.path))
                for run in runs
                for diag in run.diagnostics
            ],
            sum(run.files_analyzed for run in runs),
        )


@contextlib.contextmanager
def pinned_pyright() -> Generator[Pyright, None, None]:
    cmd, extra_env = resolve_pyright()
    with tempfile.TemporaryDirectory() as tmp_venv:
        venv_dir = Path(tmp_venv)
        venv.create(venv_dir, with_pip=False, symlinks=os.name != "nt")
        python = str(venv_python_path(venv_dir))
        yield Pyright(
            [*cmd, "--pythonpath", python, "--warnings", "--outputjson"], extra_env
        )


def git(root: Path, *args: str) -> str:
    result = run_tool(["git", *args], root)
    if result.returncode != 0:
        fail(f"git {args[0]} exited {result.returncode}: {result.stderr.strip()}")
    return result.stdout


def merge_base(root: Path, ref: str) -> str:
    result = run_tool(["git", "merge-base", ref, "HEAD"], root)
    if result.returncode == 1:
        fail(
            f"{ref} and HEAD have no common commit in this clone. Fetch the full "
            "history of both (git fetch --unshallow, or a full checkout in CI), or "
            "pass the ref that this branch started from."
        )
    if result.returncode != 0:
        fail(f"git cannot resolve --base-ref {ref}: {result.stderr.strip()}")
    return result.stdout.strip()


def git_paths(root: Path, *args: str) -> list[str]:
    return [path for path in git(root, *args).split("\0") if path]


class ChangedFile(NamedTuple):
    base: str | None
    head: str | None


def changed_python_files(root: Path, base: str) -> list[ChangedFile]:
    fields = iter(
        git_paths(
            root, "diff", "--name-status", "-z", "-M", base, "--", *PYTHON_PATHSPECS
        )
    )
    changed: list[ChangedFile] = []
    for status in fields:
        path = next(fields)
        if status.startswith("R"):
            changed.append(ChangedFile(path, next(fields)))
        else:
            changed.append(
                ChangedFile(
                    None if status == "A" else path, None if status == "D" else path
                )
            )
    untracked = git_paths(
        root, "ls-files", "-z", "--others", "--exclude-standard", *PYTHON_PATHSPECS
    )
    return changed + [ChangedFile(None, path) for path in untracked]


def shown(path: str) -> str:
    """Rename hidden parts, because Pyright always excludes `**/.*`.

    https://github.com/microsoft/pyright/blob/main/docs/configuration.md
    """
    return HIDDEN_PART.sub(SHOWN_DOT, path)


def export_base(root: Path, base: str, tree: Path) -> None:
    tracked = git_paths(root, "ls-tree", "-r", "-z", "--name-only", base)
    suffixes = {Path(path).suffix for path in tracked}
    wanted = [spec for spec in PYTHON_PATHSPECS if Path(spec).suffix in suffixes]
    if PYRIGHT_CONFIG in tracked:
        wanted.append(PYRIGHT_CONFIG)
    if not wanted:
        return
    with tempfile.TemporaryDirectory() as tmp:
        archive = Path(tmp) / "base.tar"
        git(root, "archive", f"--output={archive}", base, "--", *wanted)
        with tarfile.open(archive) as tar:
            tar.extractall(tree, filter="data")
    for hidden in sorted(tree.rglob(".*"), reverse=True):
        hidden.rename(hidden.with_name(shown(hidden.name)))


def export_head(root: Path, tree: Path) -> None:
    present = git_paths(
        root,
        "ls-files",
        "-z",
        "--cached",
        "--others",
        "--exclude-standard",
        *PYTHON_PATHSPECS,
    )
    for path in [*present, PYRIGHT_CONFIG]:
        if (root / path).is_file():
            (tree / shown(path)).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / path, tree / shown(path))


def use_base_config(pyright: Pyright, base_tree: Path, head_tree: Path) -> None:
    base_config, head_config = base_tree / PYRIGHT_CONFIG, head_tree / PYRIGHT_CONFIG
    if not head_config.exists() and not base_config.exists():
        return
    if not base_config.exists():
        shutil.copyfile(head_config, base_config)
    elif not head_config.exists() or (
        head_config.read_bytes() != base_config.read_bytes()
    ):
        probe = head_tree / "config_probe.py"
        probe.touch()
        pyright.check(head_tree, probe.name)
        probe.unlink()
        configured_floors(head_tree)
        shutil.copyfile(base_config, head_config)
        print(
            f"NOTE   {PYRIGHT_CONFIG} changed; this change is checked with the merge "
            "base's copy, and later ones with the new copy."
        )


def excluded_files(pyright: Pyright, config: Path, files: set[str]) -> set[str]:
    with tempfile.TemporaryDirectory() as tmp:
        tree = Path(tmp)
        if config.exists():
            shutil.copyfile(config, tree / PYRIGHT_CONFIG)
        for file in files:
            (tree / shown(file)).parent.mkdir(parents=True, exist_ok=True)
            (tree / shown(file)).write_text("syntax error\n", encoding="utf-8")
        found, _ = pyright.check_exported(tree, sorted(files))
    return files - {diag.path for diag in found}


def without_excluded(
    changed: list[ChangedFile], excluded: set[str]
) -> list[ChangedFile]:
    return [
        ChangedFile(None if file.base in excluded else file.base, file.head)
        for file in changed
        if file.head not in excluded and (file.head or file.base not in excluded)
    ]


def loosening_comments(tree: Path, files: list[str]) -> list[Diagnostic]:
    found: list[Diagnostic] = []
    for file in files:
        with (
            (tree / shown(file)).open("rb") as source,
            contextlib.suppress(SyntaxError, tokenize.TokenError),
        ):
            found.extend(
                Diagnostic(
                    file,
                    token.start[0],
                    CONFIG_COMMENT_RULE,
                    f"this comment turns checks off: {token.string}",
                )
                for token in tokenize.tokenize(source.readline)
                if token.type == tokenize.COMMENT
                and LOOSENING_COMMENT.match(token.string)
            )
    return found


def group_by_file_and_rule(
    diagnostics: list[Diagnostic],
) -> dict[tuple[str, str], list[Diagnostic]]:
    grouped: dict[tuple[str, str], list[Diagnostic]] = {}
    for diag in diagnostics:
        grouped.setdefault((diag.path, diag.code), []).append(diag)
    return grouped


def not_seen_before(found: list[Diagnostic], before: Counter[str]) -> list[Diagnostic]:
    left = before.copy()
    fresh: list[Diagnostic] = []
    for diag in found:
        if left[diag.message] > 0:
            left[diag.message] -= 1
        else:
            fresh.append(diag)
    return fresh or found


def pyright_rises(
    changed: list[ChangedFile],
    at_base: list[Diagnostic],
    at_head: list[Diagnostic],
) -> list[tuple[str, list[Diagnostic]]]:
    base = group_by_file_and_rule(at_base)
    head = group_by_file_and_rule(at_head)
    rises: list[tuple[str, list[Diagnostic]]] = []
    for rule in sorted({diag.code for diag in [*at_base, *at_head]}):
        given_up = 0
        gone: Counter[str] = Counter()
        added: list[Diagnostic] = []
        for file in changed:
            old = base.get((file.base or "", rule), [])
            new = head.get((file.head or "", rule), [])
            if file.base is None:
                added.extend(new)
                continue
            messages = Counter(diag.message for diag in old)
            if len(new) > len(old):
                rises.append(
                    (
                        f"{file.head} {rule}: {len(new)} > {len(old)} at the merge base",
                        not_seen_before(new, messages),
                    )
                )
                continue
            given_up += len(old) - len(new)
            gone += messages - Counter(diag.message for diag in new)
        if len(added) > given_up:
            rises.append(
                (
                    f"{rule}: {len(added)} in new files > {given_up} that the other "
                    "changed files gave up",
                    not_seen_before(added, gone),
                )
            )
    return rises


def compare_pyright(directory: Path, base_ref: str) -> int:
    root = Path(git(directory, "rev-parse", "--show-toplevel").strip())
    base = merge_base(root, base_ref)
    changed = changed_python_files(root, base)
    config_changed = git_paths(
        root, "diff", "--name-only", "-z", base, "--", PYRIGHT_CONFIG
    )
    if not changed and not config_changed:
        print(f"OK     pyright: no Python file changed since {base_ref}")
        return 0
    with (
        pinned_pyright() as pyright,
        tempfile.TemporaryDirectory() as base_tmp,
        tempfile.TemporaryDirectory() as head_tmp,
    ):
        base_tree, head_tree = Path(base_tmp), Path(head_tmp)
        export_base(root, base, base_tree)
        export_head(root, head_tree)
        use_base_config(pyright, base_tree, head_tree)
        base_files = [file.base for file in changed if file.base]
        head_files = [file.head for file in changed if file.head]
        at_base, base_count = pyright.check_exported(base_tree, base_files)
        at_head, head_count = pyright.check_exported(head_tree, head_files)
        if base_count + head_count < len(base_files) + len(head_files):
            excluded = excluded_files(
                pyright, head_tree / PYRIGHT_CONFIG, {*base_files, *head_files}
            )
            changed = without_excluded(changed, excluded)
            for path in sorted(excluded & set(head_files)):
                print(f"NOTE   pyright: {PYRIGHT_CONFIG} excludes {path}: not checked")
        at_base += loosening_comments(base_tree, base_files)
        at_head += loosening_comments(head_tree, head_files)
    rises = pyright_rises(changed, at_base, at_head)
    for headline, found in rises:
        print(f"ABOVE  pyright: {headline}")
        for diag in found:
            print(_format_diagnostic(diag))
    if rises:
        print(
            "FIX    pyright: fix the code at the places above until no count is above "
            "the merge base. If Pyright does not know a name that your Python has, the "
            "name is newer than the pythonVersion of that folder in "
            f"{PYRIGHT_CONFIG}: use an older one. A type: ignore or # pyright: comment, a cast to Any, an "
            f"excluded folder or a looser {PYRIGHT_CONFIG} is not a fix, and there is no "
            f"ceiling to raise. Check again with: python3 scripts/lint-ratchet.py pyright --base-ref {base_ref}"
        )
        return 1
    print(
        f"OK     pyright: no rule rose in {len(changed)} changed Python file(s) "
        f"({len(at_head)} findings, {len(at_base)} at the merge base)"
    )
    return 0


def print_pyright_total(root: Path) -> int:
    with pinned_pyright() as pyright:
        diagnostics, _ = pyright.check(root)
    files = len({diag.path for diag in diagnostics})
    print(
        f"OK     pyright: {len(diagnostics)} findings in {files} files; "
        "no --base-ref, so nothing to compare them with"
    )
    return 0


def given_ref(text: str) -> str:
    if not text.strip():
        raise argparse.ArgumentTypeError(
            "is empty, so nothing would be compared: pass the ref this change is "
            "merged into, or leave the option out"
        )
    return text


def _format_diagnostic(diag: Diagnostic) -> str:
    loc = f"{diag.path}:{diag.line}" if diag.line is not None else diag.path
    if diag.message:
        return f"  {loc} {diag.code}: {diag.message.splitlines()[0]}"
    return f"  {loc} {diag.code}"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("linter", choices=("pyright",))
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--base-ref", type=given_ref)
    args = parser.parse_args(argv)
    root = cast(Path, args.root).resolve()
    base_ref = cast(str | None, args.base_ref)
    return compare_pyright(root, base_ref) if base_ref else print_pyright_total(root)


def unwind_temporary_directories(signum: int, _frame: FrameType | None) -> NoReturn:
    raise SystemExit(128 + signum)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, unwind_temporary_directories)
    raise SystemExit(main())
