from __future__ import annotations

import json
import re
from pathlib import Path
from typing import cast

DEFAULT_HOME = Path("docs") / "conventions"
_CONVENTION_BEGIN = "<!-- BEGIN GENERATED: convention-home -->"
_CONVENTION_END = "<!-- END GENERATED: convention-home -->"
_CONVENTION_MAX_LINE = 4096
_CONVENTION_SEG_RE = re.compile(r"^[A-Za-z0-9._-]+$")
_YAML_QUOTED = r"""'(?:[^']|'')*'|"(?:[^"\\]|\\.)*\""""
_YAML_QUOTED_RE = re.compile(_YAML_QUOTED)
_YAML_FLOW_ITEM_RE = re.compile(rf"\s*(?:{_YAML_QUOTED}|[^,]+)")
_YAML_KEY_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_-]*):[ \t]*(.*)$")


def _trim_convention_line(raw: str) -> str:
    line = raw[:-1] if raw.endswith("\r") else raw
    if len(line) > _CONVENTION_MAX_LINE:
        line = line[:_CONVENTION_MAX_LINE]
    if line.startswith("\ufeff"):
        line = line[1:]
    return line.strip()


def is_pure_agents_shim(text: str) -> bool:
    seen = False
    for raw in text.split("\n"):
        trimmed = _trim_convention_line(raw)
        if not trimmed:
            continue
        if trimmed != "@AGENTS.md":
            return False
        seen = True
    return seen


def _classify_convention_scan(
    in_region: bool, regions: int, pointers: int, declined: bool, token: str
) -> tuple[str, str]:
    if in_region:
        return ("unterminated", "")
    if regions == 0:
        return ("none", "")
    if declined and pointers > 0:
        return ("mixed", "")
    if declined:
        return ("declined", "")
    if pointers == 0:
        return ("empty", "")
    return ("one", token) if pointers == 1 else ("many", "")


def scan_convention_home(text: str) -> tuple[str, str]:
    in_region = False
    regions = 0
    pointers = 0
    declined = False
    token = ""
    for raw in text.split("\n"):
        line = raw[:-1] if raw.endswith("\r") else raw
        line = line[:_CONVENTION_MAX_LINE]
        trimmed = _trim_convention_line(line)
        if trimmed == _CONVENTION_BEGIN:
            if in_region:
                return ("nested", "")
            in_region = True
            regions += 1
        elif trimmed == _CONVENTION_END:
            in_region = False
        elif in_region and trimmed == "declined":
            declined = True
        elif in_region:
            first_tick = line.find("`")
            second_tick = line.find("`", first_tick + 1) if first_tick >= 0 else -1
            if second_tick > first_tick:
                pointers += 1
                if pointers == 1:
                    token = line[first_tick + 1 : second_tick]
    return _classify_convention_scan(in_region, regions, pointers, declined, token)


def is_valid_convention_home(token: str) -> bool:
    if not token or token.startswith(("/", "~")) or "\\" in token or ":" in token:
        return False
    cleaned = token.rstrip("/")
    if not cleaned:
        return False
    for seg in cleaned.split("/"):
        if not seg or not _CONVENTION_SEG_RE.fullmatch(seg):
            return False
        if seg in (".", "..") or seg.rstrip(".").lower() == ".git":
            return False
    return True


def _valid_convention_relpath(token: str) -> Path | None:
    if not is_valid_convention_home(token):
        return None
    return Path(*token.rstrip("/").split("/"))


def _resolve_dir_within(
    target: Path, top: Path, rel: Path | None = None
) -> Path | None:
    if not target.is_dir() or target.is_symlink():
        return None
    try:
        resolved = target.resolve()
        resolved_top = top.resolve()
    except (OSError, RuntimeError):
        return None
    if rel is not None:
        return resolved if resolved == resolved_top / rel else None
    return resolved if resolved.is_relative_to(resolved_top) else None


def _read_regular_doc(path: Path) -> str | None:
    if not path.is_file():
        return None
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None


def _scan_docs_convention_home(top: Path) -> tuple[str, str]:
    agents_path = top / "AGENTS.md"
    claude_path = top / "CLAUDE.md"
    agents_text = _read_regular_doc(agents_path)
    claude_text = _read_regular_doc(claude_path)
    if agents_text is not None and claude_text is not None:
        try:
            if agents_path.samefile(claude_path):
                claude_text = None
        except OSError:
            pass
    if agents_text is not None:
        agents_scan = scan_convention_home(agents_text)
        if agents_scan[0] != "none":
            return agents_scan
    if claude_text is not None and not is_pure_agents_shim(claude_text):
        return scan_convention_home(claude_text)
    return ("none", "")


def _automation_home_dir(top: Path) -> tuple[bool, Path | None]:
    auto_file = top / "automation.json"
    if not auto_file.is_file() or auto_file.is_symlink():
        return (False, None)
    try:
        loaded: object = json.loads(auto_file.read_text(encoding="utf-8-sig"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError):
        return (False, None)
    if not isinstance(loaded, dict):
        return (False, None)
    doc = cast(dict[object, object], loaded)
    conv_obj: object = doc.get("conventions")
    if not isinstance(conv_obj, dict):
        return (False, None)
    conv = cast(dict[object, object], conv_obj)
    if "home" not in conv or conv["home"] is None:
        return (False, None)
    raw: object = conv["home"]
    if not isinstance(raw, str):
        return (True, None)
    rel = _valid_convention_relpath(raw)
    if rel is None:
        return (True, None)
    return (True, _resolve_dir_within(top / rel, top, rel))


def convention_home_dir(top: Path, when_declined: Path | None = None) -> Path | None:
    bound, auto_dir = _automation_home_dir(top)
    if bound:
        return auto_dir
    state, token = _scan_docs_convention_home(top)
    if state in ("none", "empty"):
        return top / DEFAULT_HOME
    if state == "declined":
        return when_declined
    if state == "one":
        rel = _valid_convention_relpath(token)
        return _resolve_dir_within(top / rel, top, rel) if rel is not None else None
    return None


def resolve_convention_home(
    repo_top: Path | None, home: Path | None = None
) -> Path | None:
    if repo_top is None:
        return None
    top = repo_top.resolve()
    user_home = (home if home is not None else Path.home()).resolve()
    if top == user_home or top in user_home.parents:
        return None

    folder = convention_home_dir(top)
    return _resolve_dir_within(folder, top) if folder is not None else None


def _strip_yaml_comment(raw: str) -> str:
    idx = 0
    while idx < len(raw):
        if raw[idx] in "'\"" and raw[:idx].rstrip()[-1:] in ("", ":", "-", "[", ","):
            quoted = _YAML_QUOTED_RE.match(raw, idx)
            if quoted:
                idx = quoted.end()
                continue
        if raw[idx] == "#" and (idx == 0 or raw[idx - 1].isspace()):
            return raw[:idx].rstrip()
        idx += 1
    return raw.rstrip()


def _unquote_yaml_scalar(value: str) -> str:
    s = value.strip()
    if len(s) >= 2 and s[0] == s[-1] and s[0] in ("'", '"'):
        return s[1:-1]
    return s


def _parse_yaml_value(val: str) -> object:
    if val.startswith("[") and val.endswith("]"):
        parts = _YAML_FLOW_ITEM_RE.findall(val[1:-1])
        return [_unquote_yaml_scalar(part) for part in parts if part.strip()]
    return _unquote_yaml_scalar(val)


def _parse_session_flow_yaml_lines(lines: list[str]) -> dict[str, object]:
    parsed: dict[str, object] = {}
    current_list: list[str] | None = None
    for raw in lines:
        stripped = _strip_yaml_comment(raw.rstrip("\r"))
        if not stripped.strip():
            continue
        if stripped[0].isspace() or stripped.split()[0] == "-":
            item_text = stripped.lstrip()
            if current_list is not None and item_text.startswith("-"):
                rest = item_text[1:].strip()
                if rest:
                    current_list.append(_unquote_yaml_scalar(rest))
            continue
        current_list = None
        match = _YAML_KEY_RE.match(stripped)
        if not match:
            continue
        key, val = match.group(1), match.group(2).strip()
        if not val:
            parsed[key] = current_list = []
        else:
            parsed[key] = _parse_yaml_value(val)
    return parsed


def read_session_flow_yaml(
    repo_top: Path | None, home: Path | None = None
) -> dict[str, object]:
    conv_home = resolve_convention_home(repo_top, home)
    if conv_home is None:
        return {}
    cfg_path = conv_home / "session-flow.yaml"
    if not cfg_path.is_file() or cfg_path.is_symlink():
        return {}
    try:
        lines = cfg_path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError):
        return {}
    return _parse_session_flow_yaml_lines(lines)
