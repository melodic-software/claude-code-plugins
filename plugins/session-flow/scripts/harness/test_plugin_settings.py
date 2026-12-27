# test-scope: plugins/session-flow/scripts/harness/plugin_settings.py
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import plugin_settings


def test_installed_plugin_id_derives_marketplace_from_cache_path() -> None:
    cached = Path("/opt/claude/plugins/cache/acme-marketplace/session-flow/1.2.3")
    assert (
        plugin_settings.installed_plugin_id(cached) == "session-flow@acme-marketplace"
    )
    assert plugin_settings.installed_plugin_id(Path("/opt/dev/session-flow")) is None


def test_disabled_session_flow_plugins_handles_synthetic_marketplace() -> None:
    cached = Path("/opt/claude/plugins/cache/acme-marketplace/session-flow/1.2.3")
    assert plugin_settings.disabled_session_flow_plugins(None, cached) == {
        "session-flow@acme-marketplace": False
    }
    assert plugin_settings.disabled_session_flow_plugins(
        {"a@m": True, "session-flow@acme-marketplace": True}
    ) == {
        "a@m": True,
        "session-flow@acme-marketplace": False,
    }
    assert plugin_settings.disabled_session_flow_plugins(
        None, Path("/opt/dev/session-flow")
    ) == {"session-flow": False}
