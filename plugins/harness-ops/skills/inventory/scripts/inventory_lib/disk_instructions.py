"""Instruction-file discovery and the settings scopes the disk scan reads."""

from __future__ import annotations

import hashlib
import platform
import re
import shutil
import subprocess
from pathlib import Path
from typing import Any

from inventory_lib.disk_plugins import _load_json

_INSTRUCTION_GLOBS = (
    ":(glob)**/CLAUDE.md",
    ":(glob)**/CLAUDE.local.md",
    ":(glob)**/AGENTS.md",
    ":(glob)**/.claude/rules/**/*.md",
)
_CLAUDE_MD_SET = ("CLAUDE.md", ".claude/CLAUDE.md", "CLAUDE.local.md")
_SCOPE_ORDER = {"managed": 0, "user": 1, "project": 2, "local": 3}
_MANAGED_DIRS = {
    "Darwin": "/Library/Application Support/ClaudeCode",
    "Linux": "/etc/claude-code",
    "Windows": r"C:\Program Files\ClaudeCode",
}
_SETTINGS_PRECEDENCE = ("local", "project", "user")
_FRONTMATTER_BYTES_RE = re.compile(rb"---\r?\n(.*?)\r?\n---", re.DOTALL)
_PATHS_KEY_RE = re.compile(rb"^paths\s*:", re.MULTILINE)
_RULE_PATH_RE = re.compile(r"(^|/)\.claude/rules/.+\.md$")


def managed_policy_dir() -> Path | None:
    """Return the OS managed-policy directory for Claude Code."""
    found = _MANAGED_DIRS.get(platform.system())
    return Path(found) if found else None


def git_toplevel(path: Path) -> Path:
    """Return the git repository root for `path`, or `path` outside git."""
    git_exe = shutil.which("git")
    if not git_exe:
        return path
    try:
        out = subprocess.run(  # noqa: S603  # trusted git executable resolved via shutil.which
            [git_exe, "-C", str(path), "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return path
    return Path(out) if out else path


def _decode_utf8(raw: bytes) -> str | None:
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return None


def _repo_instruction_paths(root: Path) -> list[str]:
    """Return repo-relative instruction file paths, skipping ignored trees."""
    git_exe = shutil.which("git")
    git = [git_exe or "git", "-C", str(root), "ls-files", "-z", "--exclude-standard"]
    try:
        if not git_exe:
            raise OSError("git not found")
        out = subprocess.run(  # noqa: S603  # trusted git executable resolved via shutil.which
            [*git, "--cached", "--others", "--", *_INSTRUCTION_GLOBS],
            capture_output=True,
            check=True,
        ).stdout
        out += subprocess.run(  # noqa: S603  # trusted git executable resolved via shutil.which
            [*git, "--others", "--ignored", "--", ":(glob)**/CLAUDE.local.md"],
            capture_output=True,
            check=True,
        ).stdout
    except (OSError, subprocess.CalledProcessError):
        found = [*_CLAUDE_MD_SET, "AGENTS.md", ".claude/AGENTS.md"]
        rules = root / ".claude" / "rules"
        if rules.is_dir():
            found.extend(p.relative_to(root).as_posix() for p in rules.rglob("*.md"))
        return sorted(p for p in found if (root / p).is_file())
    paths = {decoded for raw in out.split(b"\0") if (decoded := _decode_utf8(raw))}
    paths.discard("")
    return sorted(paths)


def _path_scoped(data: bytes) -> bool:
    m = _FRONTMATTER_BYTES_RE.match(data)
    return bool(m and _PATHS_KEY_RE.search(m.group(1)))


def _instruction_dir(rel: str) -> str:
    """Return the logical directory an instruction file applies to."""
    parent = rel.rpartition("/")[0]
    if parent == ".claude" or parent.endswith("/.claude"):
        parent = parent.rpartition("/")[0]
    return parent


def _classify(rel: str, present: set[str]) -> tuple[str, str, str] | None:
    name = rel.rpartition("/")[2]
    if _RULE_PATH_RE.search(rel):
        if not rel.startswith(".claude/rules/"):
            return "project", "rule", "on-demand"
        return "project", "rule", ""
    if name not in ("CLAUDE.md", "CLAUDE.local.md", "AGENTS.md"):
        return None
    folder = _instruction_dir(rel)
    root = folder == ""
    if name == "CLAUDE.local.md":
        return "local", "claude-local-md", "launch" if root else "on-demand"
    if name == "CLAUDE.md":
        return "project", "claude-md", "launch" if root else "on-demand"
    parts = folder.split("/") if folder else []
    prefixes = ["/".join(parts[:i]) + "/" if i else "" for i in range(len(parts) + 1)]
    if any(pre + p in present for pre in prefixes for p in _CLAUDE_MD_SET):
        return "project", "agents-md", "not-by-default"
    return "project", "agents-md", "launch" if root else "on-demand"


def _instruction_entry(
    path: Path, shown: str, scope: str, kind: str, loads: str
) -> dict[str, Any] | None:
    try:
        data = path.read_bytes()
    except OSError:
        return None
    if kind == "rule" and not loads:
        loads = "path-scoped" if _path_scoped(data) else "launch"
    return {
        "path": shown,
        "scope": scope,
        "kind": kind,
        "loads": loads,
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
    }


def instruction_files(
    project_root: Path, config_root: Path, home: Path, managed_dir: Path | None
) -> list[dict[str, Any]]:
    """List every managed, user, and project instruction file with symbolic paths."""
    try:
        user_prefix = "~/" + config_root.relative_to(home).as_posix() + "/"
    except ValueError:
        user_prefix = "$CLAUDE_CONFIG_DIR/"
    entries: list[dict[str, Any] | None] = []
    if managed_dir and (managed_dir / "CLAUDE.md").is_file():
        entries.append(
            _instruction_entry(
                managed_dir / "CLAUDE.md",
                "$MANAGED_POLICY_DIR/CLAUDE.md",
                "managed",
                "claude-md",
                "launch",
            )
        )
    user = [config_root / "CLAUDE.md"]
    if (config_root / "rules").is_dir():
        user.extend(sorted((config_root / "rules").rglob("*.md")))
    for path in user:
        if path.is_file():
            rel = path.relative_to(config_root).as_posix()
            kind = "claude-md" if rel == "CLAUDE.md" else "rule"
            entries.append(
                _instruction_entry(
                    path,
                    user_prefix + rel,
                    "user",
                    kind,
                    "launch" if kind != "rule" else "",
                )
            )
    rels = _repo_instruction_paths(project_root)
    present = set(rels)
    for rel in rels:
        classified = _classify(rel, present)
        if classified:
            entries.append(_instruction_entry(project_root / rel, rel, *classified))
    found = [e for e in entries if e is not None]
    return sorted(found, key=lambda e: (_SCOPE_ORDER[e["scope"]], e["path"]))


def _settings_scopes(root: Path, project_root: Path) -> dict[str, Path]:
    """Return user, project, and local settings file paths."""
    return {
        "user": root / "settings.json",
        "project": project_root / ".claude" / "settings.json",
        "local": project_root / ".claude" / "settings.local.json",
    }


def _enabled_plugin_maps(
    scopes: dict[str, Path],
) -> tuple[dict[str, dict[str, Any]], dict[str, list[str]]]:
    enabled: dict[str, dict[str, Any]] = {}
    rejected: dict[str, list[str]] = {}
    for scope, path in scopes.items():
        data = _load_json(path)
        found = data.get("enabledPlugins") if isinstance(data, dict) else None
        found = found if isinstance(found, dict) else {}
        bad = sorted(k for k, v in found.items() if not isinstance(v, bool))
        if bad:
            rejected[scope] = bad
            found = {}
        enabled[scope] = found
    return enabled, rejected
