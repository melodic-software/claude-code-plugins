from __future__ import annotations

import hashlib
import json
import sys
from collections.abc import Callable
from pathlib import Path
from typing import Any, NoReturn

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "lib"))
from gates.failures import Failures  # noqa: E402  # outside-limit: sys.dont_write_bytecode works only when it is set before the import

__all__ = [
    "Failures",
    "is_int",
    "load_json",
    "reject_duplicate_keys",
    "run_gate",
    "sha256_hex",
    "write_json",
]

Fail = Callable[[int, str], NoReturn]


def is_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def reject_duplicate_keys(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    seen: dict[str, Any] = {}
    for key, value in pairs:
        if key in seen:
            raise ValueError(f"duplicate JSON key {key!r}")
        seen[key] = value
    return seen


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_json(path: str, what: str, fail: Fail, parse_hint: str = "") -> Any:
    try:
        with Path(path).open("rb") as fh:
            raw = fh.read()
    except OSError as exc:
        fail(2, f"cannot read {what} {path!r}: {exc}")
    try:
        return json.loads(raw, object_pairs_hook=reject_duplicate_keys)
    except ValueError as exc:
        fail(2, f"{what} {path!r} is not parseable JSON: {exc}.{parse_hint}")


def write_json(doc: Any, out: str, what: str, fail: Fail) -> None:
    payload = (json.dumps(doc, indent=2, sort_keys=True) + "\n").encode("utf-8")
    if out == "-":
        sys.stdout.buffer.write(payload)
        return
    try:
        with Path(out).open("wb") as fh:
            fh.write(payload)
    except OSError as exc:
        fail(2, f"cannot write {what} {out!r}: {exc}")


def run_gate(prog: str, main: Callable[[], int]) -> NoReturn:
    try:
        sys.exit(main())
    except Exception as exc:
        sys.stderr.write(
            f"{prog}: ERROR: internal failure {type(exc).__name__}: "
            f"{exc}. This is a gate bug; the run is NOT clean.\n"
        )
        sys.exit(3)
