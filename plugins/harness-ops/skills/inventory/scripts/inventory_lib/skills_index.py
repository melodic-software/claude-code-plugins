"""Disk-only `--skills-index` enumeration across caches, marketplaces, and scopes."""

from __future__ import annotations

from pathlib import Path
from typing import Any

from inventory_lib.disk_instructions import (
    _SETTINGS_PRECEDENCE,
    _enabled_plugin_maps,
    _settings_scopes,
)
from inventory_lib.disk_plugins import (
    _cache_marketplaces,
    _load_json,
    _manifest_paths,
)
from inventory_lib.js_object_walk import _frontmatter


def _skill_overrides(scopes: dict[str, Path]) -> dict[str, Any]:
    """Merge `skillOverrides` key-by-key, local over project over user."""
    merged: dict[str, Any] = {}
    for scope in reversed(_SETTINGS_PRECEDENCE):
        data = _load_json(scopes[scope])
        found = data.get("skillOverrides") if isinstance(data, dict) else None
        if isinstance(found, dict):
            merged.update(found)
    return merged


def _cached_plugin_root(entry: Path) -> Path | None:
    """Return the live cached plugin root, ignoring `.orphaned_at` versions."""
    if not entry.is_dir():
        return None
    if (entry / ".claude-plugin").is_dir() or (entry / "skills").is_dir():
        return entry
    live = [
        d for d in entry.iterdir() if d.is_dir() and not (d / ".orphaned_at").exists()
    ]
    return max(live, key=lambda d: (d.stat().st_mtime, d.name), default=None)


def _skill_files(root: Path, manifest: dict[str, Any]) -> list[Path]:
    """Return every `SKILL.md` file shipped by the plugin at `root`."""
    declared = _manifest_paths(manifest, "skills")
    found: dict[Path, Path] = {}
    for d in [root / "skills", *(root / p for p in declared or [])]:
        if (d / "SKILL.md").is_file():
            found.setdefault(d.resolve(), d / "SKILL.md")
        elif d.is_dir():
            for sub in sorted(d.iterdir()):
                if (sub / "SKILL.md").is_file():
                    found.setdefault(sub.resolve(), sub / "SKILL.md")
    if (
        declared is None
        and not (root / "skills").exists()
        and (root / "SKILL.md").is_file()
    ):
        found.setdefault(root.resolve(), root / "SKILL.md")
    return sorted(found.values())


def _index_record(
    plugin: str,
    skill_md: Path,
    state: str,
    source: str,
    root_skill: str | None = None,
) -> dict[str, Any]:
    try:
        text = skill_md.read_text(encoding="utf-8", errors="replace")
    except OSError:
        text = ""
    fm = _frontmatter(text)
    skill = root_skill or skill_md.parent.name
    return {
        "plugin": plugin,
        "skill": skill,
        "name": fm.get("name") or skill,
        "description": fm.get("description"),
        "when_to_use": fm.get("when_to_use"),
        "state": state,
        "source": source,
    }


def _plugin_state(
    pid: str,
    enabled: dict[str, dict[str, Any]],
    entry: dict[str, Any],
    manifest: dict[str, Any],
) -> str:
    """Resolve effective plugin state from settings overrides or defaultEnabled."""
    for scope in _SETTINGS_PRECEDENCE:
        if pid in enabled[scope]:
            return "enabled" if enabled[scope][pid] else "disabled"
    for declared in (entry, manifest):
        if isinstance(declared.get("defaultEnabled"), bool):
            return "enabled" if declared["defaultEnabled"] else "disabled"
    return "enabled"


def _plugin_records(
    pid: str,
    root: Path,
    source: str,
    enabled: dict[str, dict[str, Any]] | None,
    entry: dict[str, Any],
) -> list[dict[str, Any]]:
    manifest = _load_json(root / ".claude-plugin" / "plugin.json")
    manifest = manifest if isinstance(manifest, dict) else {}
    state = (
        "not-installed"
        if enabled is None
        else _plugin_state(pid, enabled, entry, manifest)
    )
    declared_name = manifest.get("name")
    plugin_name = (
        declared_name
        if isinstance(declared_name, str) and declared_name
        else pid.rsplit("@", 1)[0]
    )
    top = root.resolve()
    return [
        _index_record(
            pid,
            md,
            state,
            source,
            plugin_name if md.parent.resolve() == top else None,
        )
        for md in _skill_files(root, manifest)
    ]


def _marketplace_skill_records(
    root: Path,
    cache: Path,
    enabled: dict[str, dict[str, Any]],
) -> tuple[list[dict[str, Any]], set[tuple[str, str]]]:
    records: list[dict[str, Any]] = []
    catalogued: set[tuple[str, str]] = set()
    known = _load_json(root / "plugins" / "known_marketplaces.json")
    for market, meta in sorted((known if isinstance(known, dict) else {}).items()):
        loc = meta.get("installLocation") if isinstance(meta, dict) else None
        catalog = (
            _load_json(Path(loc) / ".claude-plugin" / "marketplace.json")
            if isinstance(loc, str)
            else None
        )
        entries = catalog.get("plugins") if isinstance(catalog, dict) else None
        for entry in entries if isinstance(entries, list) else []:
            name = entry.get("name") if isinstance(entry, dict) else None
            if not isinstance(name, str) or not name:
                continue
            catalogued.add((market, name))
            pid = f"{name}@{market}"
            cached = _cached_plugin_root(cache / market / name)
            if cached is not None:
                records.extend(_plugin_records(pid, cached, "cache", enabled, entry))
            elif isinstance(entry.get("source"), str) and isinstance(loc, str):
                records.extend(
                    _plugin_records(
                        pid, Path(loc) / entry["source"], "checkout", None, entry
                    )
                )
            else:
                description = entry.get("description")
                records.append(
                    {
                        "plugin": pid,
                        "skill": None,
                        "name": name,
                        "description": (
                            description if isinstance(description, str) else None
                        ),
                        "when_to_use": None,
                        "state": "not-installed",
                        "source": "marketplace-manifest",
                    }
                )
    return records, catalogued


def _uncataloged_cache_records(
    cache: Path,
    catalogued: set[tuple[str, str]],
    enabled: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    for market_dir in _cache_marketplaces(cache):
        for plugin_dir in sorted(p for p in market_dir.iterdir() if p.is_dir()):
            if (market_dir.name, plugin_dir.name) in catalogued:
                continue
            cached = _cached_plugin_root(plugin_dir)
            if cached is not None:
                pid = f"{plugin_dir.name}@{market_dir.name}"
                records.extend(_plugin_records(pid, cached, "cache", enabled, {}))
    return records


def _config_scope_skill_records(
    root: Path, project_root: Path, scopes: dict[str, Path]
) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    overrides = _skill_overrides(scopes)
    for plugin, base in (
        ("user", root / "skills"),
        ("project", project_root / ".claude" / "skills"),
    ):
        if not base.is_dir():
            continue
        for sub in sorted(base.iterdir()):
            if not (sub / "SKILL.md").is_file():
                continue
            rec = _index_record(plugin, sub / "SKILL.md", "enabled", "config-scope")
            if "off" in (overrides.get(rec["name"]), overrides.get(rec["skill"])):
                rec["state"] = "disabled"
            records.append(rec)
    return records


def skills_index(root: Path, project_root: Path) -> list[dict[str, Any]]:
    """Build one record per skill from caches, marketplaces, and config scopes."""
    scopes = _settings_scopes(root, project_root)
    enabled, _ = _enabled_plugin_maps(scopes)
    cache = root / "plugins" / "cache"
    records, catalogued = _marketplace_skill_records(root, cache, enabled)
    records.extend(_uncataloged_cache_records(cache, catalogued, enabled))
    records.extend(_config_scope_skill_records(root, project_root, scopes))
    return records
