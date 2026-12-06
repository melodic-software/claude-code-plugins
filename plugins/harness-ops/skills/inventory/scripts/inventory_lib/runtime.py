"""Runtime reader context and facade hook resolution for inventory.py."""

from __future__ import annotations

import contextlib
from collections.abc import Callable, Generator
from pathlib import Path
from types import ModuleType
from typing import Any, TypeVar, cast

import parser_reader

_T = TypeVar("_T")

_facade: ModuleType | None = None
_parser: parser_reader.ParserReader | None = None


def bind_facade(module: ModuleType) -> None:
    """Register the public inventory.py module so patches on it stay visible."""
    global _facade
    _facade = module
    module.__dict__.setdefault("_PARSER", _parser)


def active_parser() -> parser_reader.ParserReader | None:
    """Return the active parser reader, honoring facade overrides."""
    if _facade is not None:
        return getattr(_facade, "_PARSER", _parser)
    return _parser


def resolve_hook(name: str, default: Callable[..., _T]) -> Callable[..., _T]:
    """Return a callable attribute from the facade when patched, else default."""
    if _facade is not None:
        candidate: Any = getattr(_facade, name, default)
        if callable(candidate):
            return cast(Callable[..., _T], candidate)
    return default


def script_path(fallback: Path) -> Path:
    """Return the resolved path of inventory.py when bound, else fallback."""
    if _facade is not None:
        facade_file = getattr(_facade, "__file__", None)
        if isinstance(facade_file, str):
            return Path(facade_file).resolve()
    return fallback.resolve()


@contextlib.contextmanager
def use_reader(
    reader: parser_reader.ParserReader | None,
) -> Generator[None, None, None]:
    """Answer binding lookups with `reader` inside the block, regex with None.

    The lru caches on the source text (`_chunk_starts`, `_chunk_imports`,
    `_export_index`) hold text facts both readers share. Anything a reader
    resolves is memoized on the reader itself, so a parser run never sees a
    regex answer and the reverse.
    """
    global _parser
    previous = active_parser()
    _parser = reader
    if _facade is not None:
        _facade.__dict__["_PARSER"] = reader
    try:
        yield
    finally:
        _parser = previous
        if _facade is not None:
            _facade.__dict__["_PARSER"] = previous
