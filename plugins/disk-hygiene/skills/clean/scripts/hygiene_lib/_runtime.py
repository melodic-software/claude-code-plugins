"""Runtime facade binding so monkeypatches on ``hygiene`` reach slice modules."""

from __future__ import annotations

import contextlib
import contextvars
import ctypes
import functools
import types
from collections.abc import Callable, Iterator
from typing import Any

_active_facade: contextvars.ContextVar[dict[str, Any] | None] = contextvars.ContextVar(
    "disk_hygiene_active_facade", default=None
)


class EngineFacadeProxy:
    """Resolve engine symbols through the active ``hygiene`` facade when present."""

    def __init__(self) -> None:
        self._namespace: dict[str, Any] = {}

    def bind(self, namespace: dict[str, Any]) -> None:
        self._namespace = namespace

    def _current(self) -> dict[str, Any]:
        scoped = _active_facade.get()
        return scoped if scoped is not None else self._namespace

    def get(self, name: str, fallback: Any = None) -> Any:
        try:
            return self.__getattr__(name)
        except AttributeError:
            return fallback

    def __getattr__(self, name: str) -> Any:
        namespace = self._current()
        if name in namespace:
            return namespace[name]
        if name == "ctypes":
            return ctypes
        raise AttributeError(f"engine facade has no attribute {name!r}")


engine = EngineFacadeProxy()


def current_facade() -> dict[str, Any]:
    return engine._current()


@contextlib.contextmanager
def activate_facade(namespace: dict[str, Any]) -> Iterator[None]:
    token = _active_facade.set(namespace)
    try:
        yield
    finally:
        _active_facade.reset(token)


def _bind_callable(
    func: Callable[..., Any], namespace: dict[str, Any]
) -> Callable[..., Any]:
    @functools.wraps(func)
    def wrapped(*args: Any, **kwargs: Any) -> Any:
        if _active_facade.get() is namespace:
            return func(*args, **kwargs)
        with activate_facade(namespace):
            return func(*args, **kwargs)

    return wrapped


def bind_facade(namespace: dict[str, Any]) -> None:
    """Bind ``namespace`` and scope every exported function to its owning module."""
    engine.bind(namespace)
    skip = {"bind_facade", "activate_facade", "build_public_exports"}
    for name, value in list(namespace.items()):
        if name in skip or not isinstance(value, types.FunctionType):
            continue
        if value.__module__.startswith("hygiene_lib."):
            namespace[name] = _bind_callable(value, namespace)
