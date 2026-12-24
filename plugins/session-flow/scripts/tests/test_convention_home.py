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
