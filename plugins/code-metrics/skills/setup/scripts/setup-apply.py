#!/usr/bin/env python3
"""Write or update the consumer's team configuration file, idempotently.

  setup-apply.py [--dir <repo-root> | --file <path>] [<key>=<value>...]

The target is `<repo-root>/docs/conventions/code-metrics.yaml` (or `--file`);
with neither option the root is what `git rev-parse --show-toplevel` reports
from the current directory, or the current directory outside a repository.
When that file does not exist yet and the retired `<repo-root>/.claude/
code-metrics.yaml` does, every key of the retired file is carried into the
new one in the same write, except a key the contract does not declare, which
is dropped and named on stderr; with no `<key>=<value>` the run is that move
alone. The plugin no longer reads the retired file; it is left in place for
the operator to delete.
Each `<key>=<value>` is a dotted key from the plugin's config contract and a
value written in the YAML subset the plugin reads (`500`, `true`, `null`,
`"quoted"`, `[a, b]`). The existing file is parsed, the keys are merged per
key (unknown keys the file already carries are preserved), and the result is
written in block style. A run that changes nothing prints `already configured`
and leaves the file byte-identical, so the command is safe to repeat.

The keys are validated against the bundled defaults: a key the contract does
not declare is written (unknown keys are inert to the plugin) but reported
as a warning, so a typo does not pass silently.

Path safety: docs/, docs/conventions/, .claude/, the target and the older file
are refused when a symlink, the wrong file type, or (for a file) more than one
hard link, and each must resolve under the repository root. An explicit
`--file` outside that layout gets the file checks only. The write goes to a
temp file opened O_CREAT|O_EXCL|O_NOFOLLOW beside the target, then renamed
over it. Exit 0 on success, 1 on an unsafe path or a failed write, 2 on a
usage error or a value outside the subset.
"""

from __future__ import annotations

import contextlib
import importlib.util
import json
import os
import pathlib
import shutil
import stat
import subprocess
import sys
from collections.abc import Callable
from typing import Any

MIN_PYTHON = (3, 12) if sys.platform == "win32" else (3, 9)
USAGE = "  setup-apply.py [--dir <repo-root> | --file <path>] [<key>=<value>...]"
HERE = pathlib.Path(__file__).resolve().parent
PLUGIN_ROOT = HERE.parents[2]
SCRIPTS = PLUGIN_ROOT / "scripts"

_spec = importlib.util.spec_from_file_location(
    "yaml_subset", SCRIPTS / "yaml_subset.py"
)
if _spec is None or _spec.loader is None:
    raise ImportError("cannot load yaml_subset.py")
yaml_subset = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(yaml_subset)

HEADER = (
    "# code-metrics configuration (team layer). Contract: the plugin's reference/config.md;\n"
    "# schema: the plugin's schemas/code-metrics.schema.json.\n"
    "# Layers: this file, then docs/conventions/code-metrics.local.yaml (per-key override).\n"
)
TEAM_PARTS = ["docs", "conventions"]
TEAM_FILE = str(pathlib.Path(*TEAM_PARTS, "code-metrics.yaml"))
LEGACY_FILE = str(pathlib.Path(".claude", "code-metrics.yaml"))
NOFOLLOW = getattr(os, "O_NOFOLLOW", 0)


class UnsafePathError(Exception):
    """A path shape that could send a read or write outside the repository."""


def _under(path: str, real_root: str | None, what: str) -> None:
    if real_root is None:
        return
    resolved = str(pathlib.Path(path).resolve())
    if resolved != real_root and not resolved.startswith(real_root + os.sep):
        raise UnsafePathError(f"{what} resolves outside the repository")


def check_dir(path: str, what: str, real_root: str | None) -> bool:
    """True when the directory exists; UnsafePath on any unsafe shape."""
    try:
        st = os.lstat(path)
    except FileNotFoundError:
        return False
    if stat.S_ISLNK(st.st_mode):
        raise UnsafePathError(f"{what} is a symlink; refusing to go through it")
    if not stat.S_ISDIR(st.st_mode):
        raise UnsafePathError(f"{what} exists and is not a directory")
    _under(path, real_root, what)
    return True


def check_file(path: str, what: str, real_root: str | None) -> bool:
    """True when the file exists; UnsafePath on any unsafe shape."""
    try:
        st = os.lstat(path)
    except FileNotFoundError:
        return False
    if stat.S_ISLNK(st.st_mode):
        raise UnsafePathError(
            f"{what} is a symlink; refusing to read or write through it"
        )
    if not stat.S_ISREG(st.st_mode):
        raise UnsafePathError(f"{what} exists and is not a regular file")
    if st.st_nlink > 1:
        raise UnsafePathError(
            f"{what} has {st.st_nlink} hard links; refusing to use it"
        )
    _under(path, real_root, what)
    return True


def check_chain(root: str, real_root: str, parts: list[str], name: str) -> bool:
    """Check each directory of parts under root, then the file parts/name."""
    root_path = pathlib.Path(root)
    for i in range(1, len(parts) + 1):
        rel_path = pathlib.Path(*parts[:i])
        if not check_dir(str(root_path / rel_path), str(rel_path), real_root):
            return False
    rel_file = pathlib.Path(*parts, name)
    return check_file(str(root_path / rel_file), str(rel_file), real_root)


def _needs_quotes(text: str) -> bool:
    if text == "" or text != text.strip():
        return True
    if text[0] in "-?:,[]{}#&*!|>'\"%@`":
        return True
    if ": " in text or " #" in text:
        return True
    try:
        parsed = yaml_subset.parse(f"v: {text}")["v"]
    except yaml_subset.YamlSubsetError:
        return True
    return not (isinstance(parsed, str) and parsed == text)


def _scalar(value: Any) -> str:
    if value is None:
        return "null"
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, (int, float)):
        return repr(value)
    text = str(value)
    if _needs_quotes(text):
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'
    return text


def dump(node: dict[str, Any], indent: int = 0) -> list[str]:
    pad = " " * indent
    lines: list[str] = []
    for key, value in node.items():
        key_text = _scalar(key) if _needs_quotes(str(key)) else str(key)
        if isinstance(value, dict):
            if value:
                lines.append(f"{pad}{key_text}:")
                lines.extend(dump(value, indent + 2))
            else:
                lines.append(f"{pad}{key_text}: null")
        elif isinstance(value, list):
            if all(not isinstance(item, (dict, list)) for item in value):
                lines.append(
                    f"{pad}{key_text}: [" + ", ".join(_scalar(v) for v in value) + "]"
                )
            else:
                lines.append(f"{pad}{key_text}:")
                for item in value:
                    if isinstance(item, dict):
                        body = dump(item, indent + 4)
                        lines.append(f"{pad}  - " + body[0].strip())
                        lines.extend(body[1:])
                    else:
                        lines.append(f"{pad}  - {_scalar(item)}")
        else:
            lines.append(f"{pad}{key_text}: {_scalar(value)}")
    return lines


class SetupValueError(ValueError):
    """A value outside the YAML subset; main() turns it into exit 2."""


def parse_value(text: str, key: str) -> Any:
    try:
        return yaml_subset.parse(f"v: {text}")["v"]
    except (yaml_subset.YamlSubsetError, KeyError, TypeError) as exc:
        raise SetupValueError(
            f"{key}: value {text!r} is outside the YAML subset ({exc})"
        ) from exc


def set_dotted(doc: dict[str, Any], dotted: str, value: Any) -> None:
    parts = dotted.split(".")
    node = doc
    for part in parts[:-1]:
        child = node.get(part)
        if not isinstance(child, dict):
            child = {}
            node[part] = child
        node = child
    node[parts[-1]] = value


def known_keys() -> set[str]:
    with (SCRIPTS / "config-defaults.json").open(encoding="utf-8") as handle:
        defaults = json.load(handle)
    keys: set[str] = set()

    def walk(node: Any, prefix: str) -> None:
        if isinstance(node, dict):
            for key, value in node.items():
                dotted = f"{prefix}.{key}" if prefix else key
                keys.add(dotted)
                walk(value, dotted)

    walk({k: v for k, v in defaults.items() if k != "thresholds"}, "")
    for language in defaults.get("languages") or {}:
        keys.add(f"languages.{language}.collectors")
    return keys


def _in_collectors(dotted: str, known: set[str]) -> bool:
    """True for a per-language `collectors` key or a key under one."""
    return any(
        dotted == k or dotted.startswith(k + ".")
        for k in known
        if k.endswith(".collectors")
    )


def drop_unknown(doc: dict[str, Any], known: set[str], prefix: str = "") -> list[str]:
    """Remove every key the contract does not declare; return their dotted names."""
    dropped: list[str] = []
    for key in list(doc):
        dotted = f"{prefix}{key}"
        if _in_collectors(dotted, known):
            continue
        if dotted not in known:
            del doc[key]
            dropped.append(dotted)
        elif isinstance(doc[key], dict) and any(
            k.startswith(dotted + ".") for k in known
        ):
            dropped.extend(drop_unknown(doc[key], known, dotted + "."))
    return dropped


def read_mapping(path: str) -> tuple[str, dict[str, Any]]:
    """The file's text and its top-level mapping; ValueError_ when unusable."""
    with os.fdopen(os.open(path, os.O_RDONLY | NOFOLLOW), encoding="utf-8") as handle:
        text = handle.read()
    try:
        parsed = yaml_subset.parse(text)
    except yaml_subset.YamlSubsetError as exc:
        raise SetupValueError(
            f"{path} is outside the YAML subset ({exc}); fix it by hand first"
        ) from exc
    if parsed is None:
        parsed = {}
    if not isinstance(parsed, dict):
        raise SetupValueError(f"{path}: the top level must be a mapping")
    return text, parsed


def write_file(target: str, text: str, recheck: Callable[[], bool]) -> None:
    """Write text through an O_EXCL|O_NOFOLLOW temp file renamed over target."""
    target_path = pathlib.Path(target)
    tmp_path = target_path.resolve().parent / f".{target_path.name}.{os.getpid()}.tmp"
    fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | NOFOLLOW, 0o644)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
        recheck()
        tmp_path.replace(target)
    except BaseException:
        with contextlib.suppress(OSError):
            tmp_path.unlink()
        raise


def _git_root() -> str:
    os.environ["NODEFAULTCURRENTDIRECTORYINEXEPATH"] = "1"
    git = shutil.which("git")
    if git is None:
        return str(pathlib.Path.cwd())
    try:
        probe = subprocess.run(  # noqa: S603  # trusted git executable from PATH
            [git, "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            check=False,
        )
        top = probe.stdout.strip() if probe.returncode == 0 else ""
    except OSError:
        top = ""
    return top or str(pathlib.Path.cwd())


def _parse_argv(
    argv: list[str],
) -> tuple[int | None, str | None, str | None, list[str]]:
    target: str | None = None
    root: str | None = None
    assignments: list[str] = []
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--dir", "--file"):
            if i + 1 >= len(argv):
                print(f"setup-apply.py: {arg} needs a value", file=sys.stderr)
                return 2, None, None, []
            value = argv[i + 1]
            if arg == "--dir":
                root = value
                target = str(pathlib.Path(value) / TEAM_FILE)
            else:
                target = value
            i += 2
            continue
        if arg in ("-h", "--help"):
            print((__doc__ or USAGE).strip())
            return 0, None, None, []
        if "=" not in arg or arg.startswith("-"):
            print(
                f"setup-apply.py: expected <key>=<value>, got {arg!r}", file=sys.stderr
            )
            return 2, None, None, []
        assignments.append(arg)
        i += 1
    return None, target, root, assignments


def _apply_assignments(
    doc: dict[str, Any], assignments: list[str], known: set[str]
) -> int:
    for assignment in assignments:
        key, _, raw = assignment.partition("=")
        key = key.strip()
        if not key:
            print(f"setup-apply.py: empty key in {assignment!r}", file=sys.stderr)
            return 2
        if key not in known and not _in_collectors(key, known):
            print(
                f"setup-apply.py: warning: {key} is not a key the contract declares; written anyway (unknown keys are inert)",
                file=sys.stderr,
            )
        try:
            set_dotted(doc, key, parse_value(raw.strip(), key))
        except SetupValueError as exc:
            print(f"setup-apply.py: {exc}", file=sys.stderr)
            return 2
    return 0


def _ensure_parent_dirs(
    team: bool, root: str | None, real_root: str, target: str
) -> None:
    if team:
        if root is None:
            raise UnsafePathError("missing repository root for team config")
        root_path = pathlib.Path(root)
        for depth in range(1, len(TEAM_PARTS) + 1):
            rel = pathlib.Path(*TEAM_PARTS[:depth])
            if not check_dir(str(root_path / rel), str(rel), real_root):
                (root_path / rel).mkdir()
    else:
        pathlib.Path(target).resolve().parent.mkdir(exist_ok=True, parents=True)


def _load_initial_doc(
    target: str,
    root: str | None,
    real_root: str,
    check_target: Callable[[], bool],
) -> tuple[str, dict[str, Any], str | None]:
    if check_target():
        existing_text, doc = read_mapping(target)
        return existing_text, doc, None
    if root is not None and check_chain(
        root, real_root, [".claude"], "code-metrics.yaml"
    ):
        carried_from = str(pathlib.Path(root) / LEGACY_FILE)
        _, doc = read_mapping(carried_from)
        return "", doc, carried_from
    return "", {}, None


def _migrate_carried(doc: dict[str, Any], carried_from: str, known: set[str]) -> None:
    if "lanes" in doc and "languages" not in doc:
        doc["languages"] = doc.pop("lanes")
    for dotted in drop_unknown(doc, known):
        print(
            f"setup-apply.py: dropped {dotted} from {carried_from}: not a key the contract declares",
            file=sys.stderr,
        )


def _report_written(target: str, carried_from: str | None) -> None:
    if carried_from is not None:
        print(
            f"carried every declared key of {carried_from}; the plugin does not read "
            "that file, so delete it"
        )
    print(f"written: {target}")


def main(argv: list[str]) -> int:
    exit_code, target, root, assignments = _parse_argv(argv)
    if exit_code is not None:
        return exit_code
    if target is None:
        root = _git_root()
        target = str(pathlib.Path(root) / TEAM_FILE)
    real_root = str(pathlib.Path(root).resolve()) if root is not None else ""
    team = (
        root is not None
        and pathlib.Path(target).resolve() == (pathlib.Path(root) / TEAM_FILE).resolve()
    )

    def check_target() -> bool:
        if team and root is not None:
            return check_chain(root, real_root, TEAM_PARTS, "code-metrics.yaml")
        return check_file(target, target, None)

    try:
        existing_text, doc, carried_from = _load_initial_doc(
            target, root, real_root, check_target
        )
    except (UnsafePathError, OSError) as exc:
        print(f"setup-apply.py: {exc}; nothing written", file=sys.stderr)
        return 1
    except SetupValueError as exc:
        print(f"setup-apply.py: {exc}", file=sys.stderr)
        return 2
    if not assignments and carried_from is None:
        print("setup-apply.py: at least one <key>=<value> is required", file=sys.stderr)
        return 2
    known = known_keys()
    if carried_from is not None:
        _migrate_carried(doc, carried_from, known)
    if _apply_assignments(doc, assignments, known) != 0:
        return 2
    body = "\n".join(dump(doc)) + "\n"
    if existing_text and yaml_subset.parse(existing_text) == doc:
        print(f"already configured: {target}")
        return 0
    try:
        _ensure_parent_dirs(team, root, real_root, target)
        check_target()
        write_file(target, HEADER + body, check_target)
    except (UnsafePathError, OSError) as exc:
        print(f"setup-apply.py: {exc}; nothing written", file=sys.stderr)
        return 1
    _report_written(target, carried_from)
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"setup-apply.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later, "
            f"not {sys.version_info[0]}.{sys.version_info[1]}: install it from "
            "https://www.python.org/downloads/ and run the script with it",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
