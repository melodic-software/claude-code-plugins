from __future__ import annotations

import contextlib
import contextvars
import ctypes
import functools
import sys
import types
from collections.abc import Callable, Iterator
from typing import Any

_active_facade: contextvars.ContextVar[dict[str, Any] | None] = contextvars.ContextVar(
    "disk_hygiene_active_facade", default=None
)
_bound_owners: dict[int, dict[str, tuple[types.ModuleType, Any, Any]]] = {}


class EngineFacadeProxy:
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
            current = namespace[name]
            bound = _bound_owners.get(id(namespace), {}).get(name)
            if bound is not None and current is bound[2]:
                owner, original, _ = bound
                live = getattr(owner, name, original)
                if live is not original:
                    return live
            return current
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
    engine.bind(namespace)
    if id(namespace) in _bound_owners:
        return
    skip = {"bind_facade", "activate_facade", "build_public_exports"}
    owners: dict[str, tuple[types.ModuleType, Any, Any]] = {}
    for name, value in list(namespace.items()):
        if name in skip or not isinstance(value, types.FunctionType):
            continue
        if value.__module__.startswith("hygiene_lib."):
            owner = sys.modules.get(value.__module__)
            wrapped = _bind_callable(value, namespace)
            namespace[name] = wrapped
            if owner is not None and getattr(owner, name, None) is value:
                owners[name] = (owner, value, wrapped)
    _bound_owners[id(namespace)] = owners
