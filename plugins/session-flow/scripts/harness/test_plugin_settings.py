# test-scope: plugins/session-flow/scripts/harness/plugin_settings.py
from __future__ import annotations

import json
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


def test_disabled_session_flow_plugins_handles_synthetic_marketplace(
    tmp_path: Path,
) -> None:
    cached = Path("/opt/claude/plugins/cache/acme-marketplace/session-flow/1.2.3")
    assert plugin_settings.disabled_session_flow_plugins(
        None, cached, config_dir=tmp_path
    ) == {"session-flow@acme-marketplace": False}
    assert plugin_settings.disabled_session_flow_plugins(
        {"a@m": True, "session-flow@acme-marketplace": True},
        config_dir=tmp_path,
    ) == {
        "a@m": True,
        "session-flow@acme-marketplace": False,
    }
    assert (
        plugin_settings.disabled_session_flow_plugins(
            None, Path("/opt/dev/session-flow"), config_dir=tmp_path
        )
        == {}
    )


def test_disabled_session_flow_plugins_collects_user_settings_and_installed(
    tmp_path: Path,
) -> None:
    (tmp_path / "settings.json").write_text(
        json.dumps(
            {
                "enabledPlugins": {
                    "session-flow@acme-marketplace": True,
                    "other@acme-marketplace": True,
                }
            }
        ),
        encoding="utf-8",
    )
    (tmp_path / "plugins").mkdir()
    (tmp_path / "plugins" / "installed_plugins.json").write_text(
        json.dumps(
            {
                "plugins": {
                    "session-flow@beta-marketplace": [{"scope": "user"}],
                    "unrelated@beta-marketplace": [{"scope": "user"}],
                }
            }
        ),
        encoding="utf-8",
    )
    checkout = Path("/opt/dev/session-flow")
    assert plugin_settings.disabled_session_flow_plugins(
        None, checkout, config_dir=tmp_path
    ) == {
        "session-flow@acme-marketplace": False,
        "session-flow@beta-marketplace": False,
    }
