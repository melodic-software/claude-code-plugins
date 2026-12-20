# test-scope: plugins/session-flow/skills/go-with-recommendations/SKILL.md plugins/session-flow/README.md plugins/session-flow/output-styles/brain-fried.md
from __future__ import annotations

from pathlib import Path

PLUGIN_ROOT = Path(__file__).resolve().parents[2]
GWR_SKILL = PLUGIN_ROOT / "skills" / "go-with-recommendations" / "SKILL.md"
SESSION_FLOW_README = PLUGIN_ROOT / "README.md"
BRAIN_FRIED = PLUGIN_ROOT / "output-styles" / "brain-fried.md"


def _gwr_bare_accept_section() -> str:
    text = GWR_SKILL.read_text(encoding="utf-8")
    section = text.split("## What a bare accept never approves", 1)[1]
    section = section.split("\n## ", 1)[0]
    return " ".join(section.lower().split())


def test_bare_accept_keeps_hard_stops():
    section = _gwr_bare_accept_section()
    assert "secret exposure" in section
    assert "account compromise" in section
    assert "unapproved billable cost" in section
    assert "loosens or widens" in section
    assert "new allow rule" in section
    assert "removed deny or block rule" in section
    assert "mixed change" in section
    assert "r<n>" in section


def test_bare_accept_approves_purely_restricting_changes():
    section = _gwr_bare_accept_section()
    assert "purely restricting-only" in section
    assert "new deny or block rule" in section
    assert "removed allow rule" in section
    assert "narrower scope" in section


def test_bare_accept_approves_named_action_and_target_with_single_plain_retry():
    section = _gwr_bare_accept_section()
    assert "exact action and target" in section
    assert "retried once in its plain documented shape" in section
    assert "refused a second time" in section
    assert "reported verbatim" in section


def test_bare_accept_is_harness_agnostic_and_has_no_provenance():
    raw = GWR_SKILL.read_text(encoding="utf-8")
    section = raw.split("## What a bare accept never approves", 1)[1].split("\n## ", 1)[
        0
    ]
    assert "auto mode" not in section.lower()
    assert "#21977" not in section
    assert "#22470" not in section


def test_readme_matches_bare_accept_policy():
    text = SESSION_FLOW_README.read_text(encoding="utf-8")
    section = text.split("### go-with-recommendations", 1)[1].split("\n### ", 1)[0]
    flat = " ".join(section.lower().split())
    assert "purely restricting-only" in flat
    assert "secret exposure" in flat
    assert "account compromise" in flat
    assert "unapproved billable cost" in flat
    assert "loosened or widened" in flat


def test_brain_fried_declares_output_shape_precedence():
    text = BRAIN_FRIED.read_text(encoding="utf-8")
    flat = " ".join(text.lower().split())
    assert "the operator is cognitively depleted" in flat
    assert "offer at most two options and say which one you recommend" in flat
    assert "repository rule or skill defines a required output shape" in flat
    assert "wins over this style's layout and two-option cap" in flat
