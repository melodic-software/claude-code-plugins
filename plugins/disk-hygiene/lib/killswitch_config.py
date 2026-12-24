from __future__ import annotations

import errno
import json
import os
import stat
import sys
from dataclasses import dataclass
from pathlib import Path

PLUGIN_NAME = "disk-hygiene"
OPTION_KEY = "disk_hygiene_enabled"


def default_settings_path() -> Path:
    config_dir = os.environ.get("CLAUDE_CONFIG_DIR")
    base = Path(config_dir) if config_dir else Path.home() / ".claude"
    return base / "settings.json"


def managed_settings_path() -> Path | None:
    # Paths: https://code.claude.com/docs/en/managed-settings#deploy-a-managed-settings-file
    if sys.platform == "darwin":
        return Path("/Library/Application Support/ClaudeCode/managed-settings.json")
    if sys.platform == "win32":
        return Path(r"C:\Program Files\ClaudeCode\managed-settings.json")
    if sys.platform.startswith("linux"):
        return Path("/etc/claude-code/managed-settings.json")
    return None


def _matches_plugin(key: str, plugin_id: str | None = None) -> bool:
    if plugin_id is not None:
        return key == plugin_id
    return key == PLUGIN_NAME or key.startswith(f"{PLUGIN_NAME}@")


def _interpret(value: object) -> bool | None:
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        return {"true": True, "false": False}.get(value.strip().lower())
    return None


@dataclass(frozen=True)
class _ProbeReport:
    effective: bool
    source: str
    degraded: bool
    detail: str
    settings_path: Path
    entries: list[dict[str, object]]


def _report(spec: _ProbeReport) -> dict[str, object]:
    return {
        "effective": spec.effective,
        "source": spec.source,
        "degraded": spec.degraded,
        "detail": spec.detail,
        "settings_path": str(spec.settings_path),
        "entries": spec.entries,
    }


_NOT_CONFIGURED_THERE = (
    "the toggle is not configured there and the plugin default (enabled) "
    "applies. Managed settings or a --settings flag could still carry a value "
    "this probe cannot see."
)
_ASSUMED_DEFAULT = (
    "assuming the default (enabled). This is an assumption, not the configured value."
)


def _unconfigured(
    cause: str, settings_path: Path, entries: list[dict[str, object]]
) -> dict[str, object]:
    return _report(
        _ProbeReport(
            effective=True,
            source="default",
            degraded=False,
            detail=f"{cause}; {_NOT_CONFIGURED_THERE}",
            settings_path=settings_path,
            entries=entries,
        )
    )


def _indeterminate(
    cause: str, settings_path: Path, entries: list[dict[str, object]]
) -> dict[str, object]:
    return _report(
        _ProbeReport(
            effective=True,
            source="indeterminate",
            degraded=True,
            detail=f"{cause}; {_ASSUMED_DEFAULT}",
            settings_path=settings_path,
            entries=entries,
        )
    )


def probe(settings_path: Path, plugin_id: str | None = None) -> dict[str, object]:
    try:
        settings_stat = settings_path.stat()
    except FileNotFoundError:
        return _unconfigured(f"No settings file at {settings_path}", settings_path, [])
    except OSError as exc:
        return _indeterminate(
            f"Could not inspect {settings_path} ({exc})", settings_path, []
        )
    if not stat.S_ISREG(settings_stat.st_mode):
        return _indeterminate(
            f"{settings_path} exists but is not a regular file", settings_path, []
        )
    try:
        text = settings_path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _unreadable(settings_path, exc)
    return _report_from_text(text, settings_path, plugin_id)


def _unreadable(settings_path: Path, exc: Exception) -> dict[str, object]:
    return _indeterminate(
        f"Could not read the configured toggle from {settings_path} ({exc})",
        settings_path,
        [],
    )


def _report_from_text(
    text: str, settings_path: Path, plugin_id: str | None
) -> dict[str, object]:
    try:
        settings = json.loads(text)
        if not isinstance(settings, dict):
            raise ValueError("settings root is not a JSON object")
    except ValueError as exc:
        return _unreadable(settings_path, exc)

    plugin_configs = settings.get("pluginConfigs")
    entries: list[dict[str, object]] = []
    if isinstance(plugin_configs, dict):
        for key in sorted(plugin_configs):
            if not _matches_plugin(key, plugin_id):
                continue
            entry = plugin_configs[key]
            options = entry.get("options") if isinstance(entry, dict) else None
            if not isinstance(options, dict) or OPTION_KEY not in options:
                continue
            entries.append({"key": key, "value": options[OPTION_KEY]})

    if not entries:
        return _unconfigured(
            f"{settings_path} carries no {PLUGIN_NAME} {OPTION_KEY} entry",
            settings_path,
            entries,
        )

    interpreted = {entry["key"]: _interpret(entry["value"]) for entry in entries}
    values = set(interpreted.values())
    if None in values:
        configured = {entry["key"]: entry["value"] for entry in entries}
        return _indeterminate(
            "A configured value is not a recognizable boolean "
            f"({json.dumps(configured)})",
            settings_path,
            entries,
        )
    if len(values) > 1:
        return _indeterminate(
            "Multiple disk-hygiene entries disagree on the toggle "
            f"({json.dumps(interpreted)})",
            settings_path,
            entries,
        )
    effective = values.pop()
    if effective is None:
        raise RuntimeError("expected a resolved boolean toggle value")
    return _report(
        _ProbeReport(
            effective=effective,
            source="configured",
            degraded=False,
            detail=f"{OPTION_KEY} is configured {str(effective).lower()} in {settings_path}.",
            settings_path=settings_path,
            entries=entries,
        )
    )


_MANAGED_DROPIN_DIRNAME = "managed-settings.d"


def _managed_settings_files(managed_settings_path: Path) -> list[Path]:
    # Merge order: https://code.claude.com/docs/en/managed-settings#split-a-file-based-policy-across-teams
    files: list[Path] = []
    try:
        if managed_settings_path.is_file():
            files.append(managed_settings_path)
    except OSError:
        pass
    dropin = managed_settings_path.parent / _MANAGED_DROPIN_DIRNAME
    try:
        if dropin.is_dir():
            files.extend(
                sorted(
                    child
                    for child in dropin.iterdir()
                    if child.suffix == ".json" and child.is_file()
                )
            )
    except OSError:
        pass
    return files


def _is_trusted_managed_file(path: Path, file_stat: os.stat_result) -> bool:
    if not sys.platform.startswith("linux"):
        return True
    if (
        not stat.S_ISREG(file_stat.st_mode)
        or file_stat.st_uid != 0
        or file_stat.st_mode & (stat.S_IWGRP | stat.S_IWOTH)
    ):
        return False
    effective_ids = os.access in os.supports_effective_ids
    return os.geteuid() == 0 or not os.access(
        path, os.W_OK, effective_ids=effective_ids
    )


def _read_managed_file(
    path: Path, plugin_id: str | None
) -> tuple[dict[str, object], bool]:
    linux = sys.platform.startswith("linux")
    flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
    symlinked = False
    try:
        fd = os.open(path, flags | (getattr(os, "O_NOFOLLOW", 0) if linux else 0))
    except OSError as exc:
        if not linux or exc.errno != errno.ELOOP:
            return _unreadable(path, exc), False
        symlinked = True
        try:
            fd = os.open(path, flags)
        except OSError as exc2:
            return _unreadable(path, exc2), False
    with os.fdopen(fd, "rb") as handle:
        file_stat = os.fstat(handle.fileno())
        if not stat.S_ISREG(file_stat.st_mode):
            return _indeterminate(
                f"{path} exists but is not a regular file", path, []
            ), False
        try:
            text = handle.read().decode("utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            return _unreadable(path, exc), False
    trusted = not symlinked and _is_trusted_managed_file(path, file_stat)
    return _report_from_text(text, path, plugin_id), trusted


def _managed_effective_report(
    managed_settings_path: Path, plugin_id: str | None
) -> dict[str, object] | None:
    winning: dict[str, object] | None = None
    for path in _managed_settings_files(managed_settings_path):
        report, trusted = _read_managed_file(path, plugin_id)
        if report["source"] != "configured":
            continue
        effective = bool(report["effective"])
        if effective and not trusted:
            continue
        winning = report
    return winning


def probe_effective(
    settings_path: Path | None,
    managed_settings_path: Path | None = None,
    plugin_id: str | None = None,
) -> dict[str, object]:
    if managed_settings_path is not None:
        managed_report = _managed_effective_report(managed_settings_path, plugin_id)
        if managed_report is not None:
            return managed_report
    if settings_path is None:
        return _unconfigured("No trusted user settings path resolved", Path(), [])
    return probe(settings_path, plugin_id)


def resolve_effective(
    settings_path: Path | None,
    managed_settings_path: Path | None = None,
    plugin_id: str | None = None,
) -> bool:
    return bool(
        probe_effective(settings_path, managed_settings_path, plugin_id)["effective"]
    )
