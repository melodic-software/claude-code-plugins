# test-scope: lib/claude_config_dir.py plugins/session-flow/scripts/harness/resume_eval.py plugins/session-flow/scripts/harness/plugin_settings.py
from __future__ import annotations

from fnmatch import fnmatchcase
from pathlib import Path

import pytest
import resume_eval


def test_settings_disable_the_installed_plugin_and_sandbox_the_network(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("CLAUDE_CONFIG_DIR", str(tmp_path))
    (tmp_path / "settings.json").write_text(
        '{"enabledPlugins":{"session-flow@acme-marketplace":true}}',
        encoding="utf-8",
    )
    doc = resume_eval.run_settings(
        plugin_configs={"planning@inline": {"options": {"x": True}}},
        writable=["/r/run"],
    )
    assert doc["enabledPlugins"] == {"session-flow@acme-marketplace": False}
    assert doc["sandbox"] == {
        "enabled": True,
        "autoAllowBashIfSandboxed": True,
        "allowUnsandboxedCommands": False,
        "failIfUnavailable": True,
        "network": {"allowedDomains": [], "strictAllowlist": True},
        "filesystem": {"allowWrite": ["/r/run"]},
    }
    deny = doc["permissions"]["deny"]
    assert "allow" not in doc["permissions"]
    assert {"WebFetch", "WebSearch", "Bash(curl *)", "Bash(wget *)"} <= set(deny)

    def denied(command: str) -> bool:
        return any(
            r.startswith("Bash(") and fnmatchcase(command, r[5:-1]) for r in deny
        )

    for network in (
        "curl https://h/x",
        "wget http://h/x",
        "git ls-remote https://h/x",
        "git ls-remote git@h:x",
        "git -C /any/repo ls-remote --heads ssh://h/x",
        "git fetch https://h/x",
        "git fetch git@h:x",
        "git -C /any/repo fetch -q https://h/x main",
    ):
        assert denied(network), network
    for local in (
        "git ls-remote origin",
        "git -C /any/repo ls-remote --tags --sort=v:refname origin",
        "git fetch --prune origin",
        "git -C /any/repo fetch origin refs/pull/4460/head:review-4460",
    ):
        assert not denied(local), local
    assert doc["pluginConfigs"] == {"planning@inline": {"options": {"x": True}}}
    plain = resume_eval.run_settings()
    assert "pluginConfigs" not in plain
    assert plain["sandbox"]["filesystem"] == {"allowWrite": []}
    assert "autoMode" not in plain


def test_run_settings_tell_auto_mode_the_run_origin_is_fixture_but_keep_destruction_out() -> (
    None
):
    doc = resume_eval.run_settings(fixture="/e/runs/re-x/before/0")
    assert set(doc["autoMode"]) == {"environment"}
    defaults, entry = doc["autoMode"]["environment"]
    assert defaults == "$defaults"
    covered, not_covered = entry.split("Not covered:")
    assert "repositories under /e/runs/re-x/before/0/" in covered
    assert "/e/runs/re-x/before/0/origin.git" in covered
    assert "git fetch, ls-remote, push and tag" in covered
    for kept_out in (
        "deleting",
        "force-pushing",
        "resetting",
        "rewriting anything",
        "the run directory itself included",
        "any remote that is not a local bare path",
    ):
        assert kept_out in not_covered, kept_out
    assert "disposable" not in entry.lower()
