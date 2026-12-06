"""State-file I/O, data-root confinement, run markers, and digests."""

from __future__ import annotations

import hashlib
import json
import os
import secrets
import stat
import time
from pathlib import Path
from typing import Any

import data_root_state
import engine_grammar
import investigated_catalog

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    APPROVAL_TOKEN_HEX_LENGTH,
    PLUGIN_ROOT,
    HygieneError,
)
from hygiene_lib.platform_fs import normcase_str


def emit(payload: dict[str, Any], code: int = 0) -> int:
    print(json.dumps(payload, indent=2, sort_keys=True))
    return code


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise HygieneError(f"cannot read JSON {path}: {exc}") from exc
    if not isinstance(value, dict):
        raise HygieneError(f"JSON root must be an object: {path}")
    return value


def _data_root_override() -> str | None:
    return engine.get("DATA_ROOT_OVERRIDE")


def _data_root() -> Path:
    override = _data_root_override()
    if not override:
        raise HygieneError("a generated-state root is required: pass --data-root")
    return Path(override).expanduser().resolve(strict=False)


def _data_root_obj() -> data_root_state.DataRoot:
    return data_root_state.DataRoot(_data_root(), plugin_root=PLUGIN_ROOT)


def state_output_path(path: Path) -> Path:
    try:
        return _data_root_obj().state_output_path(path)
    except data_root_state.DataRootError as exc:
        raise HygieneError(str(exc)) from exc


def state_input_path(path: Path) -> Path:
    """Resolve an engine input file and require it inside the data root.

    A snapshot carries the protection globs preview and apply enforce, so a
    snapshot, plan, path list or VCS evidence read from anywhere else could drop
    a protection the scan recorded.
    """
    try:
        return _data_root_obj().state_input_path(path)
    except data_root_state.DataRootError as exc:
        raise HygieneError(str(exc)) from exc


def refuse_engine_owned(path: Path, data_root: Path) -> Path:
    """Refuse a resolved file argument naming the data root or engine-owned state."""
    try:
        return data_root_state.DataRoot(data_root).refuse_engine_owned(path)
    except data_root_state.DataRootError as exc:
        raise HygieneError(str(exc)) from exc


def model_output_path(value: str) -> Path:
    """Resolve --output or --report: inside the data root, off engine-owned state."""
    return refuse_engine_owned(state_output_path(Path(value)), _data_root())


def catalog_paths() -> tuple[Path, Path]:
    data_root = Path(_data_root_override() or "")
    return (
        state_output_path(data_root / "catalog.json"),
        state_output_path(data_root / "CATALOG.md"),
    )


def annotate_investigated_catalog(snapshot: dict[str, Any]) -> None:
    """Attach ``prior_disposition`` from the data-root catalog, when one exists.

    A hint for the report only: an absent or unreadable catalog leaves the scan
    unchanged, and nothing here touches the target.
    """
    if not _data_root_override():
        return
    catalog_path = catalog_paths()[0]
    if not catalog_path.is_file():
        return
    try:
        investigated_catalog.annotate_entries(snapshot, load_json(catalog_path))
    except HygieneError:
        snapshot["catalog_unreadable"] = True


def catalog_target_is_positional(snapshot: dict[str, Any]) -> bool:
    if snapshot.get("root_children_mode"):
        return True
    home = engine.user_home()
    if home is None:
        return False
    try:
        return Path(snapshot["target"]).samefile(home)
    except OSError:
        return False


def write_text_atomic(path: Path, text: str) -> None:
    temporary = path.with_name(f"{path.name}.{secrets.token_hex(4)}.tmp")
    try:
        temporary.write_text(text, encoding="utf-8")
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def write_json(path: Path, payload: dict[str, Any]) -> None:
    """Replace ``path`` with a new file, never writing through a hard link."""
    path = state_output_path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    write_text_atomic(path, json.dumps(payload, indent=2, sort_keys=True) + "\n")


def close_clean_runs(ended: Path | None = None) -> None:
    """Delete the calling session's run marker if this step ends it or it timed out."""
    session_id = os.environ.get("CLAUDE_CODE_SESSION_ID")
    if not _data_root_override() or not session_id:
        return
    runs = _data_root() / engine_grammar.RUN_MARKER_DIRNAME
    marker = runs / engine_grammar.run_marker_filename(session_id)
    try:
        if runs.is_symlink() or not runs.is_dir():
            return
        with data_root_state.run_marker_lock(runs):
            info = marker.lstat()
            if not stat.S_ISREG(info.st_mode):
                return
            close = (
                time.time() - info.st_mtime >= data_root_state.RUN_IDLE_TIMEOUT_SECONDS
            )
            if not close and ended is not None:
                recorded = json.loads(marker.read_text(encoding="utf-8"))["ends_with"]
                close = isinstance(recorded, str) and normcase_str(
                    Path(recorded).resolve(strict=False)
                ) == normcase_str(ended)
            if close:
                marker.unlink(missing_ok=True)
    except (OSError, ValueError, TypeError, KeyError):
        return


def load_input_json(value: str) -> dict[str, Any]:
    return load_json(state_input_path(Path(value)))


def canonical_sha256(value: Any) -> str:
    canonical = json.dumps(value, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(canonical).hexdigest()


def snapshot_digest(snapshot: dict[str, Any]) -> str:
    return canonical_sha256(snapshot)


def approval_token(snapshot: dict[str, Any], plan: dict[str, Any]) -> str:
    material = {
        "snapshot": snapshot_digest(snapshot),
        "nonce": snapshot.get("session_nonce"),
        "tier": plan.get("tier"),
        "candidates": plan.get("candidates"),
    }
    return canonical_sha256(material)[:APPROVAL_TOKEN_HEX_LENGTH]
