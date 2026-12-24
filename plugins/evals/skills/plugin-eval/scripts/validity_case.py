"""Shared path containment, trace primitives, and case metadata helpers for run-validity.

Python 3.10+, standard library only.
"""

from __future__ import annotations

import contextlib
import json
import re
import sys
import textwrap
from collections.abc import Iterator, Sequence
from pathlib import Path, PurePath, PureWindowsPath
from typing import Any, cast

from bash_reads import is_windows, rooted

PLUGIN_MANIFEST = (".claude-plugin", "plugin.json")
MANIFEST_NAME = "name"
CASE_DIR = "dir"
CASE_PROMPT = "prompt.md"
CASE_YAML = "case.yaml"
CASE_GRADER_DEFS = "graders"
GRADER_CONFIG = "config"
CONFIG_TOOL, CONFIG_MIN, CONFIG_MAX = "tool", "min", "max"
CONFIG_INPUT_MATCH = "input_match"
RUN_GRADERS = "graders"
GRADER_NAME = "name"
GRADER_TYPE = "type"
GRADER_PASSED = "passed"

LINE_TYPE, LINE_SUBTYPE = "type", "subtype"
TRACE_INIT = ("system", "init")
TRACE_RESULT = "result"
TRACE_RESULT_ERROR = "is_error"
RESULT_ERROR = "is_error"
MESSAGE, CONTENT = "message", "content"
DENIAL_TEXT = "denied by your permission settings"

SKILL_TOOL = "Skill"
FIRE_GRADER_TYPE = "tool_used"
CONTROL_TAGS = ("control", "no-trigger", "negative-control")
CONTROL_DESCRIPTION = re.compile(
    r"\bno[- ]trigger\b|\bwithout invoking\b|\bmust not (?:fire|trigger|invoke)\b",
    re.IGNORECASE,
)
PROBE_TAG = "invocation-probe"
NO_NETWORK_TAG = "no-network"


def as_list(value: object) -> list[dict[str, Any]]:
    if not isinstance(value, list):
        return []
    return [
        cast("dict[str, Any]", v)
        for v in cast("list[object]", value)
        if isinstance(v, dict)
    ]


def as_dict(value: object) -> dict[str, Any]:
    return cast("dict[str, Any]", value) if isinstance(value, dict) else {}


def trace_lines(run: Any) -> list[dict[str, Any]]:
    return as_list(run.trace)


def line_blocks(line: dict[str, Any]) -> list[dict[str, Any]]:
    return as_list(as_dict(line.get(MESSAGE)).get(CONTENT))


def message_blocks(run: Any) -> list[dict[str, Any]]:
    return [block for line in trace_lines(run) for block in line_blocks(line)]


def is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def plural(n: int, word: str, many: str = "") -> str:
    return f"{n} {word if n == 1 else many or word + 's'}"


def read_text(path: str | Path) -> str | None:
    try:
        with Path(path).open(encoding="utf-8") as handle:
            return handle.read()
    except (OSError, TypeError):
        return None


def norm_path(raw: str, *, windows: bool | None = None) -> str:
    use_win = is_windows() if windows is None else windows
    cls: type[PurePath] = PureWindowsPath if use_win else Path
    p = cls(raw)
    parts: list[str] = []
    for part in p.parts:
        if part in ("", "."):
            continue
        if part == ".." and parts and parts[-1] != "..":
            if parts[-1] != p.anchor:
                parts.pop()
        else:
            parts.append(part)
    return str(cls(*parts)) if parts else "."


def plugin_name(root: str | Path) -> str:
    """The name Claude Code gives the plugin at root: its manifest's, else its directory's."""
    path = Path(norm_path(str(root)))
    name: object = None
    with contextlib.suppress(ValueError):
        manifest = json.loads(read_text(path.joinpath(*PLUGIN_MANIFEST)) or "")
        name = as_dict(manifest).get(MANIFEST_NAME)
    return name if isinstance(name, str) and name else path.name


def normcase(raw: str, *, windows: bool | None = None) -> str:
    use_win = is_windows() if windows is None else windows
    return raw.replace("/", "\\").lower() if use_win else raw


def resolve_safe(raw: str | Path) -> Path:
    try:
        return Path(raw).resolve()
    except (OSError, RuntimeError):
        return Path(norm_path(str(raw), windows=sys.platform == "win32"))


def inside_path(raw: str, *, windows: bool | None = None) -> PurePath:
    use_win = is_windows() if windows is None else windows
    if use_win:
        resolved = str(resolve_safe(raw)) if sys.platform == "win32" else raw
        normed = norm_path(resolved, windows=True)
        return PureWindowsPath(normcase(normed, windows=True))
    return resolve_safe(raw)


def within_pair(left: PurePath, right: PurePath) -> bool:
    try:
        left.relative_to(right)
        return True
    except ValueError:
        pass
    try:
        right.relative_to(left)
        return True
    except ValueError:
        return False


def inside(
    path: str | None, roots: Sequence[str], *, windows: bool | None = None
) -> bool:
    """True unless path is rooted and neither under nor above any plugin root."""
    if (
        not isinstance(path, str)
        or not rooted(path, windows=windows)
        or not roots
        or "\0" in path
    ):
        return True
    path_p = inside_path(path, windows=windows)
    drive = normcase(path_p.drive, windows=windows)
    return any(
        within_pair(path_p, r_p)
        for r_p in (inside_path(root, windows=windows) for root in roots)
        if normcase(r_p.drive, windows=windows) == drive
    )


def under(path: str | None, directory: str) -> bool:
    return relative_parts(path, directory) is not None


def relative_parts(path: str | None, directory: str) -> tuple[str, ...] | None:
    if not isinstance(path, str) or not rooted(path) or "\0" in path:
        return None
    path_p, dir_p = resolve_safe(path), resolve_safe(directory)
    try:
        return path_p.relative_to(dir_p).parts
    except ValueError:
        return None


def trace_errored(run: Any) -> bool:
    return any(
        line.get(LINE_TYPE) == TRACE_RESULT and line.get(TRACE_RESULT_ERROR) is True
        for line in trace_lines(run)
    )


def is_denial(block: dict[str, Any]) -> bool:
    return block.get(RESULT_ERROR) is True and DENIAL_TEXT in json.dumps(
        block.get(CONTENT)
    )


def init_line(run: Any) -> dict[str, Any]:
    for line in trace_lines(run):
        if (line.get(LINE_TYPE), line.get(LINE_SUBTYPE)) == TRACE_INIT:
            return line
    return {}


def result_text(content: object) -> str:
    if isinstance(content, str):
        return content
    if not isinstance(content, list):
        return ""
    items = cast("list[object]", content)
    return "\n".join(
        b if isinstance(b, str) else str(cast("dict[str, Any]", b).get("text") or "")
        for b in items
        if isinstance(b, (str, dict))
    )


def _frontmatter_block(path: str | Path) -> str | None:
    text = read_text(path)
    if text is None or not text.startswith("---"):
        return None
    parts = text.split("---", 2)
    return parts[1] if len(parts) == 3 else None


def frontmatter(path: str | Path) -> dict[str, Any]:
    block = _frontmatter_block(path)
    return {} if block is None else top_level_fields(block)


def _block_scalar(text: str, key: str) -> str | None:
    found = re.search(
        rf"^{key}:[ \t]*([|>])([-+0-9]*)[ \t]*(?:#.*)?\n((?:[ \t]+.*\n?|\n)+)",
        text,
        re.MULTILINE,
    )
    if not found:
        return None
    style, header, body = found.groups()
    lines = textwrap.dedent(body).strip("\n").splitlines()
    end = "" if "-" in header else "\n"
    content = "\n".join(lines)
    if style == ">":
        content = re.sub(r"\n(\n*)", lambda m: m.group(1) or " ", content)
    return content + end


def _yaml_scalar(text: str, key: str, value: str) -> str | None:
    if value.startswith(("|", ">")):
        return _block_scalar(text, key)
    quoted = re.fullmatch(r"""('(?:[^']|'')*'|"(?:[^"\\]|\\.)*")(?:\s+#.*)?""", value)
    if not quoted:
        if value.startswith(("'", '"')):
            return value.strip(value[0])
        return re.split(r"(?:^|\s+)#", value, maxsplit=1)[0]
    scalar = quoted.group(1)
    if scalar.startswith("'"):
        return scalar[1:-1].replace("''", "'")
    try:
        return str(json.loads(scalar, strict=False))
    except ValueError:
        return scalar[1:-1]


def top_level_fields(text: str) -> dict[str, Any]:
    tags: list[str] = []
    fields: dict[str, Any] = {"tags": tags}
    key: str | None = None
    for line in text.splitlines():
        item = re.match(r"\s*-\s+(.+)", line)
        if item and key == "tags":
            tags.append(item.group(1).strip().strip("'\""))
            continue
        pair = re.match(r"(\w+):\s*(.*)", line)
        if not pair:
            continue
        key, value = pair.group(1), pair.group(2).strip()
        if key == "tags" and value.startswith("["):
            tags = [t.strip().strip("'\"") for t in value.strip("[]").split(",")]
            fields["tags"] = tags
        elif key == "description":
            fields["description"] = _yaml_scalar(text, key, value) or ""
    return fields


def grader_input_match(
    case: dict[str, Any], grader: dict[str, Any], root: str | None
) -> str | None:
    config = as_dict(grader.get(GRADER_CONFIG))
    if isinstance(config.get(CONFIG_INPUT_MATCH), str):
        return config[CONFIG_INPUT_MATCH]
    case_dir, name = case.get(CASE_DIR), grader.get(GRADER_NAME)
    if not root or not isinstance(case_dir, str) or not isinstance(name, str):
        return None
    block = _frontmatter_block(Path(root) / case_dir / "graders" / (name + ".md"))
    if block is None:
        return None
    pair = re.search(r"^input_match:\s*(.+?)\s*$", block, re.MULTILINE)
    if not pair:
        return None
    return _yaml_scalar(block, CONFIG_INPUT_MATCH, pair.group(1))


def targets_own_skills(pattern: str, root: str | None) -> bool:
    if not root:
        return False
    try:
        names = [entry.name for entry in (Path(root) / "skills").iterdir()]
        found = re.compile(pattern)
    except (OSError, re.error):
        return False
    plugin = plugin_name(root)
    return any(
        found.search(json.dumps({"skill": skill}))
        for name in names
        for skill in (name, f"{plugin}:{name}")
    )


def aims_elsewhere(pattern: str | None, root: str | None) -> bool:
    if pattern is None or not root or not (Path(root) / "skills").is_dir():
        return False
    plugin = plugin_name(root)
    skill_parts = re.findall(r'"skill".*?(?="args"|$)', pattern, re.DOTALL)
    prefixes = {
        prefix
        for part in skill_parts
        for prefix in re.findall(r"([a-z0-9][a-z0-9-]*):", part)
    } - {"skill"}
    return (
        bool(prefixes - {plugin})
        and plugin not in prefixes
        and not targets_own_skills(pattern, root)
    )


def _skill_fire_graders(
    case: dict[str, Any],
) -> Iterator[tuple[dict[str, Any], dict[str, Any]]]:
    for grader in as_list(case.get(CASE_GRADER_DEFS)):
        config = as_dict(grader.get(GRADER_CONFIG))
        if (
            grader.get(GRADER_TYPE) == FIRE_GRADER_TYPE
            and config.get(CONFIG_TOOL) == SKILL_TOOL
        ):
            yield grader, config


def skill_graders(case: dict[str, Any], root: str | None) -> tuple[list[Any], bool]:
    requiring: list[Any] = []
    forbids = False
    for grader, config in _skill_fire_graders(case):
        pattern = grader_input_match(case, grader, root)
        if config.get(CONFIG_MAX) == 0:
            if pattern is None or targets_own_skills(pattern, root):
                forbids = True
        elif not (
            is_number(config.get(CONFIG_MIN)) and config[CONFIG_MIN] < 1
        ) and not aims_elsewhere(pattern, root):
            requiring.append(grader.get(GRADER_NAME))
    return requiring, forbids


def prompt_fields(case: dict[str, Any], root: str | None) -> dict[str, Any]:
    case_dir = case.get(CASE_DIR)
    if not root or not isinstance(case_dir, str):
        return {}
    fields = frontmatter(Path(root) / case_dir / CASE_PROMPT)
    case_yaml = read_text(Path(root) / case_dir / CASE_YAML)
    yaml_tags: list[str] = top_level_fields(case_yaml)["tags"] if case_yaml else []
    existing_tags: list[str] = fields.get("tags", [])
    fields["tags"] = [t.lower() for t in existing_tags + yaml_tags]
    return fields


def is_probe(case: dict[str, Any], root: str | None) -> bool:
    return PROBE_TAG in prompt_fields(case, root).get("tags", [])


def is_no_network(case: dict[str, Any], root: str | None) -> bool:
    return NO_NETWORK_TAG in prompt_fields(case, root).get("tags", [])


def is_control(case: dict[str, Any], root: str | None) -> bool:
    fields = prompt_fields(case, root)
    if any(t in CONTROL_TAGS for t in fields.get("tags", [])) or (
        CONTROL_DESCRIPTION.search(fields.get("description", ""))
    ):
        return True
    requiring, forbids = skill_graders(case, root)
    return forbids and not requiring


def graded_call_made(run: Any, root: str | None) -> bool:
    _ = root
    results = {g.get(GRADER_NAME): g for g in as_list(run.row.get(RUN_GRADERS))}
    for grader, config in _skill_fire_graders(run.case):
        passed = as_dict(results.get(grader.get(GRADER_NAME))).get(GRADER_PASSED)
        if config.get(CONFIG_MAX) == 0:
            if passed is False:
                return True
        elif passed is True:
            return True
    return False
