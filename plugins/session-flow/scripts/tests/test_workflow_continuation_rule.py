from __future__ import annotations

import re
from pathlib import Path

CONTINUATION = (
    Path(__file__).resolve().parents[2]
    / "skills"
    / "workflow"
    / "context"
    / "continuation.md"
)


def test_router_hands_off_at_a_multi_session_milestone_not_a_plan_phase():
    rule = router_rule(5)
    assert "milestone of multi-session work" in rule
    assert (
        "the interview into design, design into plan, a finished spec or plan into execution"
        in rule
    )
    assert "one plan phase into the next" not in rule


def test_phase_boundary_inside_one_task_compacts_with_focus():
    rule = router_rule(6)
    assert (
        "phase boundary inside one task or effort (one plan phase into the next" in rule
    )
    assert "→ `/compact <focus>`" in rule
    assert "restates those" in rule
    assert (
        "https://code.claude.com/docs/en/context-window#when-your-context-fills-up"
        in rule
    )


def test_phase_boundary_in_a_light_zone_continues_everywhere_it_is_summarized():
    assert (
        "A light zone at the boundary has already continued at question 3"
        in router_rule(6)
    )
    text = " ".join(CONTINUATION.read_text(encoding="utf-8").split())
    assert "of the same task, past a light zone → `/compact <focus>`" in text
    assert "in a light zone, continue (question 3)" in text
    assert (
        "a phase boundary inside it compacts with a focus once the zone is past light"
        in text
    )


def test_same_task_without_break_lets_automatic_compaction_run():
    rule = router_rule(7)
    assert rule.startswith(
        "Fallthrough: the next work is in the same task with no natural break"
    )
    assert "let automatic compaction run, with no command to type" in rule
    assert "project-root CLAUDE.md, the plan-mode plan" in rule
    assert "https://code.claude.com/docs/en/model-config" in rule


def test_human_stage_zone_rule_is_gone():
    assert "Between human stages" not in CONTINUATION.read_text(encoding="utf-8")


def active_rule_before_handoff(command: str) -> str:
    text = CONTINUATION.read_text(encoding="utf-8")
    router = text.split("## The router:", 1)[1]
    early_rules, _ = router.split("5. **Does the work leave this session", 1)
    for rule in early_rules.split("\n\n"):
        question = rule.partition("?**")[0]
        if "active" in question.lower() and f"`{command}`" in question:
            return " ".join(rule.lower().split())
    return ""


def test_active_goal_routes_to_compaction():
    assert "let automatic compaction run" in active_rule_before_handoff("/goal")


def test_active_loop_routes_to_compaction():
    assert "let automatic compaction run" in active_rule_before_handoff("/loop")


def test_explicit_handoff_under_goal():
    rule = active_rule_before_handoff("/goal")
    assert (
        "only an explicit user request for a handoff routes to `session-flow:handoff`"
        in rule
    )


def test_worker_relay_uses_max_turns_and_autocompact_window():
    text = CONTINUATION.read_text(encoding="utf-8")
    section = text.split("## Handoff-relay convention (workers):", 1)[1].split(
        "## Where the mechanism menu lives", 1
    )[0]
    assert "never reach subagents" in section
    assert "`maxTurns`" in section
    assert "`autoCompactWindow`" in section


def router_rule(number: int) -> str:
    router = CONTINUATION.read_text(encoding="utf-8").split("## The router:", 1)[1]
    rule = router.split(f"\n{number}. **", 1)[1].split(f"\n{number + 1}. **", 1)[0]
    rule = rule.split("\nThe timing and task-boundary defaults", 1)[0]
    return " ".join(rule.split())


def test_router_states_no_numeric_window_or_threshold():
    text = re.sub(r"<?https?://\S+", "", CONTINUATION.read_text(encoding="utf-8"))
    assert not re.search(r"\b\d+(\.\d+)?\s*(%|[kKmM]\b|tokens)", text)
