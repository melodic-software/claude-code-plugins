from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import convention_home


def test_reads_extra_concern_dirs_from_convention_home(tmp_path: Path) -> None:
    repo = tmp_path / "repo"
    home = tmp_path / "home"
    home.mkdir()
    (repo / "docs" / "conventions").mkdir(parents=True)
    (repo / "docs" / "conventions" / "session-flow.yaml").write_text(
        "extra_concern_dirs:\n  - team-scratch\n  - custom_cache\n",
        encoding="utf-8",
    )
    cfg = convention_home.read_session_flow_yaml(repo, home)
    assert cfg.get("extra_concern_dirs") == ["team-scratch", "custom_cache"]

    custom = tmp_path / "custom-repo"
    (custom / "team" / "rules").mkdir(parents=True)
    (custom / "AGENTS.md").write_text(
        "<!-- BEGIN GENERATED: convention-home -->\n"
        "Conventions live in `team/rules`.\n"
        "<!-- END GENERATED: convention-home -->\n",
        encoding="utf-8",
    )
    (custom / "team" / "rules" / "session-flow.yaml").write_text(
        "extra_concern_dirs: [bench, artifacts]\n",
        encoding="utf-8",
    )
    cfg2 = convention_home.read_session_flow_yaml(custom, home)
    assert cfg2.get("extra_concern_dirs") == ["bench", "artifacts"]


def test_parses_quotes_and_unindented_lists(tmp_path: Path) -> None:
    config = tmp_path / "repo" / "docs" / "conventions" / "session-flow.yaml"
    config.parent.mkdir(parents=True)
    cases: list[tuple[str, object]] = [
        ("dirs: don't x # note", "don't x"),
        ("dirs: 'a # b' # note", "a # b"),
        ("dirs: ['a, b', c]", ["a, b", "c"]),
        ("dirs: []", []),
        ("dirs:\n- a\n-\n- b # note\nnext: 1", ["a", "b"]),
    ]
    for text, expected in cases:
        config.write_text(text, encoding="utf-8")
        parsed = convention_home.read_session_flow_yaml(tmp_path / "repo", tmp_path)
        assert parsed["dirs"] == expected


def test_malformed_and_declined_regions_do_not_fall_back_to_default_home(
    tmp_path: Path,
) -> None:
    repo = tmp_path / "repo"
    (repo / "docs" / "conventions").mkdir(parents=True)
    (repo / "docs" / "conventions" / "session-flow.yaml").write_text(
        "extra_concern_dirs: [fallback]\n", encoding="utf-8"
    )
    begin = "<!-- BEGIN GENERATED: convention-home -->"
    end = "<!-- END GENERATED: convention-home -->"
    malformed = [
        f"{begin}\ndeclined\n`docs/conventions`\n{end}\n",
        f"{begin}\n`docs/conventions`\n`team/rules`\n{end}\n",
        f"{begin}\n`docs/conventions`\n{end}\n{begin}\n`team/rules`\n{end}\n",
        f"{begin}\n{begin}\n`docs/conventions`\n{end}\n{end}\n",
        f"{begin}\n`docs/conventions`\n",
        f"{begin}\n`../outside`\n{end}\n",
        f"{begin}\n``\n{end}\n",
    ]
    for content in malformed:
        (repo / "AGENTS.md").write_text(content, encoding="utf-8")
        assert convention_home.convention_home_dir(repo) is None
        assert (
            convention_home.convention_home_dir(
                repo, when_declined=repo / convention_home.DEFAULT_HOME
            )
            is None
        )

    (repo / "AGENTS.md").write_text(f"{begin}\ndeclined\n{end}\n", encoding="utf-8")
    assert convention_home.convention_home_dir(repo) is None
    assert (
        convention_home.convention_home_dir(
            repo, when_declined=repo / convention_home.DEFAULT_HOME
        )
        == repo / convention_home.DEFAULT_HOME
    )


def test_bom_claude_shim_is_ignored(tmp_path: Path) -> None:
    repo = tmp_path / "repo"
    (repo / "docs" / "conventions").mkdir(parents=True)
    (repo / "CLAUDE.md").write_text("\ufeff@AGENTS.md\n", encoding="utf-8")
    assert convention_home.is_pure_agents_shim("\ufeff@AGENTS.md\n") is True
    assert (
        convention_home.convention_home_dir(repo) == repo / convention_home.DEFAULT_HOME
    )
