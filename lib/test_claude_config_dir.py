"""Conformance tests for shared CLAUDE_CONFIG_DIR resolution in lib/ Python readers."""

from __future__ import annotations

import contextlib
import importlib.util
import json
import os
import shutil
import sys
from collections.abc import Callable, Mapping
from pathlib import Path
from typing import Protocol, cast
from unittest import mock

try:
    import claude_config_dir
    import claude_projects
    import plugin_cache_versions
    import transcript_sources
except ModuleNotFoundError:
    _LIB_DIR = str(Path(__file__).resolve().parent)
    if _LIB_DIR not in sys.path:
        sys.path.insert(0, _LIB_DIR)
    import claude_config_dir
    import claude_projects
    import plugin_cache_versions
    import transcript_sources

LIB_DIR = Path(__file__).resolve().parent


class _PydepsModule(Protocol):
    def data_dir(self, flag: str | None = None) -> Path: ...


class _SessionBridgeModule(Protocol):
    def managed_policy(
        self,
        config_dir: str | Path | None = None,
        system_dir: str | Path | None = None,
        plist: Callable[[str], object] = ...,
        registry: Callable[[str], object] = ...,
        env: Mapping[str, str] | None = None,
    ) -> tuple[str | None, dict[str, object] | None]: ...


def _load_module(name: str, path: Path) -> object:
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _load_pydeps(tmp_path: Path) -> _PydepsModule:
    stage = tmp_path / "pydeps_stage"
    stage.mkdir()
    shutil.copy2(LIB_DIR / "pydeps.py", stage / "pydeps.py")
    shutil.copy2(LIB_DIR / "claude_config_dir.py", stage / "claude_config_dir.py")
    (stage / "pydeps.json").write_text(
        json.dumps(
            {
                "plugin": "demo",
                "pythons": ["3.12"],
                "probe": ["json"],
                "pip_timeout_s": 10,
            }
        ),
        encoding="utf-8",
    )
    return cast(_PydepsModule, _load_module("conformance_pydeps", stage / "pydeps.py"))


def _load_session_bridge() -> _SessionBridgeModule:
    return cast(
        _SessionBridgeModule,
        _load_module(
            "conformance_session_bridge",
            LIB_DIR / "session-bridge" / "session_bridge.py",
        ),
    )


def _no_mdm(_key: str) -> None:
    return None


def test_precedence_explicit_over_env_over_home(tmp_path: Path) -> None:
    fake_home = tmp_path / "home"
    env = {"HOME": str(fake_home), "CLAUDE_CONFIG_DIR": str(tmp_path / "from-env")}
    assert claude_config_dir.resolve_claude_config_dir(
        "~/explicit", env=env, home=fake_home
    ) == (fake_home / "explicit")
    assert claude_config_dir.resolve_claude_config_dir(env=env, home=fake_home) == (
        tmp_path / "from-env"
    )
    assert claude_config_dir.resolve_claude_config_dir(
        env={"HOME": str(fake_home)}, home=fake_home
    ) == (fake_home / ".claude")


def test_tilde_claude_config_dir_is_literal_across_all_readers(tmp_path: Path) -> None:
    with contextlib.chdir(tmp_path):
        _assert_all_readers_use_the_literal_value(tmp_path)


def _assert_all_readers_use_the_literal_value(tmp_path: Path) -> None:
    fake_home = tmp_path / "home"
    expected_config = Path.cwd() / "~" / "x"
    data_target = expected_config / "plugins" / "data" / "demo-market"
    data_target.mkdir(parents=True)
    remote_settings = expected_config / "remote-settings.json"
    remote_settings.write_text(json.dumps({"channelsEnabled": True}), encoding="utf-8")

    env = {"HOME": str(fake_home), "CLAUDE_CONFIG_DIR": "~/x"}

    assert plugin_cache_versions.resolve_claude_dir(env=env) == expected_config
    assert claude_projects.resolve_projects_dir(env=env) == expected_config / "projects"
    assert transcript_sources.local_config_dir(env) == str(expected_config)

    bridge = _load_session_bridge()
    source, settings = bridge.managed_policy(
        system_dir=tmp_path / "no-system",
        plist=_no_mdm,
        registry=_no_mdm,
        env=env,
    )
    assert source == "server-managed settings"
    assert settings == {"channelsEnabled": True}

    pydeps = _load_pydeps(tmp_path)
    with mock.patch.dict(
        os.environ,
        {"HOME": str(fake_home), "CLAUDE_CONFIG_DIR": "~/x"},
        clear=False,
    ):
        os.environ.pop("CLAUDE_PLUGIN_DATA", None)
        assert pydeps.data_dir() == data_target
