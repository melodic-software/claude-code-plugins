"""Shared storage, locking, and I/O primitives for the planning interview surface."""

from __future__ import annotations

import contextlib
import json
import os
import sys
import time
from collections.abc import Generator, Sequence
from pathlib import Path
from typing import IO, Any, NoReturn, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import interview_server as _server  # noqa: E402
import schema as _schema  # noqa: E402
from file_replace import replace_file  # noqa: E402

LOCK_NAME = "questions.json.lock"
LOCK_SECONDS = 10
START_SECONDS = 3
EXIT_REFUSED = 1
EXIT_MISSING_PREREQUISITE = 2
EXIT_SERVER_DID_NOT_START = 5
EXIT_LEDGER_DIFFERS = 6
FINISH_SECONDS = 1
REC_BUDGET = 200
ACTIVITY_CAP = 200
TEXT_CAP = 20000
CONTEXT_CAP = 4000

_server_mod: Any = _server
_schema_mod: Any = _schema

SCHEMA_VERSION: int = cast(int, _server_mod.SCHEMA_VERSION)
_load_json: Any = _server_mod.load_json
_save_json: Any = _server_mod.save_json
_schema_first_error: Any = _schema_mod.first_error
_schema_load: Any = _schema_mod.load

if os.name == "nt":
    import msvcrt

    def _lock(f: IO[bytes]) -> None:
        f.seek(0)
        msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)

    def _unlock(f: IO[bytes]) -> None:
        f.seek(0)
        msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
else:
    import fcntl

    def _lock(f: IO[bytes]) -> None:
        fcntl.flock(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)

    def _unlock(f: IO[bytes]) -> None:
        fcntl.flock(f.fileno(), fcntl.LOCK_UN)


def now() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def warn(msg: str) -> None:
    print(f"warning: {msg}", file=sys.stderr)


def exit_with(code: int, msg: str) -> NoReturn:
    """Print msg to stderr and exit with code, for the outcomes that are not a refusal."""
    print(msg, file=sys.stderr)
    sys.exit(code)


def load(d: Path) -> dict[str, Any]:
    doc: dict[str, Any] = cast(dict[str, Any], _load_json(d / "questions.json", {}))
    defaults: tuple[tuple[str, Any], ...] = (
        ("meta", {}),
        ("rev", 0),
        ("groups", []),
        ("questions", []),
        ("visuals", []),
    )
    for k, v in defaults:
        doc.setdefault(k, v)
    return doc


def plugin_version() -> str | None:
    try:
        manifest = HERE.parent / ".claude-plugin" / "plugin.json"
        raw: Any = json.loads(manifest.read_text(encoding="utf-8"))
        if isinstance(raw, dict):
            ver = cast(dict[str, Any], raw).get("version")
            return ver if isinstance(ver, str) else None
    except (OSError, ValueError):
        return None
    return None


def prepare(doc: dict[str, Any], touched: Sequence[dict[str, Any]] = ()) -> None:
    doc["schemaVersion"] = SCHEMA_VERSION
    version = None if doc.get("rev") else plugin_version()
    if version:
        doc["meta"]["pluginVersion"] = version
    doc["rev"] = int(doc.get("rev", 0)) + 1
    for q in touched:
        q["rev"] = doc["rev"]
    err: str | None = cast(
        str | None, _schema_first_error(doc, _schema_load("questions"))
    )
    if err:
        sys.exit(f"refused: questions.json would not match its schema: {err}")


def save(d: Path, doc: dict[str, Any], touched: Sequence[dict[str, Any]] = ()) -> None:
    prepare(doc, touched)
    _save_json(d / "questions.json", doc)


def find(doc: dict[str, Any], qid: str) -> dict[str, Any]:
    questions: list[dict[str, Any]] = cast(list[dict[str, Any]], doc["questions"])
    for q in questions:
        if q.get("id") == qid:
            return q
    sys.exit(f"unknown question: {qid}")


def read_input(
    path: str | Path,
    kind: str,
    as_json: bool = False,
    newline: str | None = None,
) -> Any:
    try:
        with Path(path).open(encoding="utf-8", newline=newline) as f:
            text = f.read()
        return json.loads(text) if as_json else text
    except (OSError, ValueError) as e:
        sys.exit(f"refused: cannot read {kind} {path}: {e}")


def write_text(path: str | Path, text: str) -> None:
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")


def replace_text(path: Path, text: str) -> None:
    """Replace a user's document in one step; OSError when path stays held open."""
    try:
        replace_file(path, text)
    except RuntimeError as e:
        raise OSError(str(e)) from e


def capped_text(text: str, cap: int) -> str:
    return text if len(text) <= cap else text[: cap - 1] + "…"


def log_activity(
    doc: dict[str, Any], text: str, ids: Sequence[str], **marks: Any
) -> None:
    kept: list[dict[str, Any]] = cast(list[dict[str, Any]], doc.get("activity") or [])
    seq = max((int(e.get("seq", 0)) for e in kept), default=0) + 1
    entry: dict[str, Any] = {"at": now(), "seq": seq, "text": text}
    if ids:
        entry["ids"] = list(ids)
    entry.update((k, v) for k, v in marks.items() if v)
    doc["activity"] = [*kept[1 - ACTIVITY_CAP :], entry]


def lock_seconds() -> float:
    try:
        return float(os.environ.get("ROUND_LOCK_TIMEOUT") or LOCK_SECONDS)
    except ValueError:
        return float(LOCK_SECONDS)


@contextlib.contextmanager
def sidecar_lock(
    d: Path, seconds: float | None = None, name: str = LOCK_NAME
) -> Generator[None, None, None]:
    """OS lock on questions.json.lock, a file never replaced, so os.replace on questions.json stays free.
    Held once per command: never nest it (a second lock from the same process would wait on itself)."""
    timeout = lock_seconds() if seconds is None else seconds
    path = d / name
    if path.is_symlink():
        sys.exit(f"refused: lock file {path} is a symlink")
    flags = (
        os.O_RDWR
        | os.O_CREAT
        | getattr(os, "O_NOFOLLOW", 0)
        | getattr(os, "O_BINARY", 0)
    )
    with os.fdopen(os.open(path, flags, 0o600), "a+b") as f:
        deadline = time.monotonic() + timeout
        while True:
            try:
                _lock(f)
                break
            except OSError:
                if time.monotonic() >= deadline:
                    sys.exit(
                        f"could not lock {path} within {timeout:g} s: another round.py holds it"
                    )
                time.sleep(0.05)
        try:
            yield
        finally:
            _unlock(f)


def ledger_lock(path: Path) -> contextlib.AbstractContextManager[None]:
    """The sidecar lock on `.<ledger name>.lock` beside a ledger, so two claims never interleave."""
    return sidecar_lock(path.parent, name=f".{path.name}.lock")
