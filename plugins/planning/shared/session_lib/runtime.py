"""Runtime dependency loading and facade binding for session_lib slices."""

from __future__ import annotations

import importlib
import sys
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent.parent
SCHEMA_DIR = HERE / "schema"
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
if str(HERE.parent / "surface") not in sys.path:
    sys.path.append(str(HERE.parent / "surface"))

schema = importlib.import_module("schema")
question_shape = importlib.import_module("question_shape")
detached = importlib.import_module("detached")
liveserve = importlib.import_module("liveserve")

replace_into = detached.replace_into
write_private = detached.write_private


class FacadeProxy:
    """Resolve mutable constants and hooks through the session facade when bound."""

    def __init__(self) -> None:
        self._namespace: dict[str, Any] = {}
        self._defaults: dict[str, Any] = {
            "replace_into": replace_into,
            "write_private": write_private,
        }

    def bind(self, namespace: dict[str, Any]) -> None:
        self._namespace = namespace

    def register(self, values: dict[str, Any]) -> None:
        self._defaults.update(values)

    def __getattr__(self, name: str) -> Any:
        if name in self._namespace:
            return self._namespace[name]
        if name in self._defaults:
            return self._defaults[name]
        raise AttributeError(f"session facade has no attribute {name!r}")


facade = FacadeProxy()


def bind_facade(namespace: dict[str, Any]) -> None:
    """Bind the session.py module namespace so patches on session reach slices."""
    facade.bind(namespace)
