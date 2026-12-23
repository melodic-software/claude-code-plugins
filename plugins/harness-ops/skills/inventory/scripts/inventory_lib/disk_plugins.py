"""Read-only disk scanning of config scopes, marketplaces, and installed plugins."""

from __future__ import annotations

import json
import re
from pathlib import Path, PureWindowsPath
from typing import Any

from inventory_lib.constants import PLUGIN_COMPONENTS

_CLI_TEMP_DIR_RE = re.compile(
    r"temp_(?:local|npm|github|git|subdir|archive|command|unknown)"
    r"_\d{10,}_[a-z0-9]{1,6}(?:_x|\.clone)?"
)


def load_object(path: Path) -> dict[str, Any]:
    """Load a JSON object, or {} when the file is missing, invalid, or another type."""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def scan_disk(root: Path) -> dict[str, Any]:
    """Scan a Claude Code config root for settings, marketplaces, and plugins."""
    out: dict[str, Any] = {"config_dir": str(root), "exists": root.is_dir()}

    settings = load_object(root / "settings.json")
    enabled = settings.get("enabledPlugins")
    if isinstance(enabled, dict):
        out["enabled_plugins"] = {
            "total_entries": len(enabled),
            "enabled": sorted(k for k, v in enabled.items() if v),
            "disabled": sorted(k for k, v in enabled.items() if not v),
        }
    else:
        out["enabled_plugins"] = {"total_entries": 0, "enabled": [], "disabled": []}
        out["enabled_plugins_note"] = "no enabledPlugins map in settings.json"

    known = load_object(root / "plugins" / "known_marketplaces.json")
    marketplaces: dict[str, Any] = {}
    for name, entry in known.items():
        meta = entry if isinstance(entry, dict) else {}
        loc = meta.get("installLocation")
        marketplaces[name] = {
            "install_location": loc,
            "last_updated": meta.get("lastUpdated"),
            "plugins": scan_marketplace(Path(loc))
            if isinstance(loc, str) and loc
            else {},
        }
    out["marketplaces"] = marketplaces

    out["installed_plugins"] = scan_installed(root)
    out["config_scope_components"] = scan_config_scope(root)
    return out


def _cache_marketplaces(cache: Path) -> list[Path]:
    """Return marketplace directories under the plugin cache, skipping CLI temps."""
    if not cache.is_dir():
        return []
    return sorted(
        p
        for p in cache.iterdir()
        if p.is_dir() and not _CLI_TEMP_DIR_RE.fullmatch(p.name)
    )


def _install_ranks(entry: Path) -> dict[str, int]:
    """Rank each version `installed_plugins.json` records: user scope 2, any other 1."""
    plugins = load_object(entry.parents[2] / "installed_plugins.json").get("plugins")
    records = (
        plugins.get(f"{entry.name}@{entry.parent.name}")
        if isinstance(plugins, dict)
        else None
    )
    ranks: dict[str, int] = {}
    for record in records if isinstance(records, list) else []:
        path = record.get("installPath") if isinstance(record, dict) else None
        if isinstance(path, str):
            version = PureWindowsPath(path).name
            rank = 2 if record.get("scope") == "user" else 1
            ranks[version] = max(rank, ranks.get(version, 0))
    return ranks


def _cached_plugin_root(entry: Path) -> Path | None:
    if not entry.is_dir():
        return None
    if (entry / ".claude-plugin").is_dir() or (entry / "skills").is_dir():
        return entry
    live = [
        d for d in entry.iterdir() if d.is_dir() and not (d / ".orphaned_at").exists()
    ]
    ranks = _install_ranks(entry) if len(live) > 1 else {}
    return max(
        live,
        key=lambda d: (ranks.get(d.name, 0), d.stat().st_mtime, d.name),
        default=None,
    )


def scan_installed(root: Path) -> dict[str, Any]:
    """Scan plugins installed under `<config_dir>/plugins/cache`."""
    out: dict[str, Any] = {}
    for marketplace in _cache_marketplaces(root / "plugins" / "cache"):
        plugins: dict[str, Any] = {}
        for entry in sorted(marketplace.iterdir()):
            cached = _cached_plugin_root(entry)
            if cached is not None:
                plugins[entry.name] = scan_plugin(cached)
        if plugins:
            out[marketplace.name] = plugins
    return out


def scan_marketplace(loc: Path) -> dict[str, Any]:
    """Scan a marketplace checkout's `plugins/` and `external_plugins/` catalogs."""
    found: dict[str, Any] = {}
    if not loc.is_dir():
        return found
    for parent in ("plugins", "external_plugins"):
        base = loc / parent
        if not base.is_dir():
            continue
        for entry in sorted(base.iterdir()):
            if entry.is_dir() and not entry.name.startswith("."):
                found[entry.name] = scan_plugin(entry) | {"catalog_section": parent}
    return found


def scan_plugin(root: Path) -> dict[str, Any]:
    """Read a plugin manifest and enumerate its shipped components."""
    manifest = load_object(root / ".claude-plugin" / "plugin.json")
    info: dict[str, Any] = {
        "version": manifest.get("version"),
        "has_manifest": bool(manifest),
        "components": {},
    }
    if isinstance(manifest.get("dependencies"), list):
        info["dependencies"] = manifest["dependencies"]

    for comp, spec in PLUGIN_COMPONENTS.items():
        names = _scan_component(root, spec, manifest)
        if names:
            info["components"][comp] = names
    return info


def _manifest_paths(manifest: dict[str, Any], key: str) -> list[str] | None:
    """Return component paths declared in a plugin manifest, or None."""
    if not key:
        return None
    node: Any = manifest
    for part in key.split("."):
        if not isinstance(node, dict) or part not in node:
            return None
        node = node[part]
    if isinstance(node, str):
        return [node]
    if isinstance(node, list):
        return [p for p in node if isinstance(p, str)]
    return None


def _scan_component(
    root: Path, spec: dict[str, str], manifest: dict[str, Any]
) -> list[str]:
    declared = _manifest_paths(manifest, spec.get("manifest", ""))
    kind = spec["kind"]

    if kind == "file":
        if declared:
            return [d for d in declared if (root / d).is_file()]
        target = root / spec["file"]
        return [spec["file"]] if target.is_file() else []

    targets = [root / d for d in declared] if declared else [root / spec["dir"]]

    out: list[str] = []
    for target in targets:
        if target.is_file():
            out.append(target.name)
            continue
        if not target.is_dir():
            continue
        for entry in sorted(target.iterdir()):
            if kind == "dir-of-dirs":
                if entry.is_dir() and (entry / "SKILL.md").is_file():
                    out.append(entry.name)
            elif entry.is_file() and not entry.name.startswith("."):
                out.append(entry.name)
    return sorted(set(out))


def scan_config_scope(root: Path) -> dict[str, Any]:
    """Scan a user or project `.claude` directory for loose components."""
    out: dict[str, Any] = {}
    skills = root / "skills"
    if skills.is_dir():
        out["skills"] = sorted(
            e.name
            for e in skills.iterdir()
            if e.is_dir() and (e / "SKILL.md").is_file()
        )
    for name in ("agents", "commands"):
        subdir = root / name
        if subdir.is_dir():
            out[name] = sorted(e.name for e in subdir.iterdir() if e.is_file())
    settings = load_object(root / "settings.json")
    if isinstance(settings.get("hooks"), dict):
        out["hooks_events"] = sorted(settings["hooks"].keys())
    mcp = load_object(root / ".mcp.json")
    if isinstance(mcp.get("mcpServers"), dict):
        out["mcp_servers"] = sorted(mcp["mcpServers"].keys())
    return out
