from __future__ import annotations

from pathlib import Path

SCOPE_PRECEDENCE = ("local", "project", "user")


def install_applies(install: dict[str, object], project_dir: Path | None) -> bool:
    if install.get("scope") not in ("project", "local"):
        return True
    recorded = install.get("projectPath")
    if not project_dir or not isinstance(recorded, str) or not recorded:
        return False
    return Path(recorded).resolve() == project_dir.resolve()


def scope_rank(install: dict[str, object]) -> int:
    scope = install.get("scope")
    if isinstance(scope, str) and scope in SCOPE_PRECEDENCE:
        return SCOPE_PRECEDENCE.index(scope)
    return len(SCOPE_PRECEDENCE)
