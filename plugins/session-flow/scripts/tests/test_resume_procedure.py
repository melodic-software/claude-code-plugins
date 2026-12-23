# test-scope: plugins/session-flow/scripts/tests/fixtures/* plugins/session-flow/scripts/dialect.py plugins/session-flow/scripts/handoff_chain.py plugins/session-flow/scripts/claude_cli.py plugins/session-flow/scripts/handoff_fit.py plugins/session-flow/scripts/io_streams.py plugins/session-flow/scripts/plugin_paths.py plugins/session-flow/scripts/save_point.py plugins/session-flow/scripts/save_point_*.py plugins/session-flow/reference/resume.md plugins/session-flow/scripts/tests/fixtures/claude-auth-status.json plugins/session-flow/skills/handoff/reference/settle-in-flight.md
# test-scope: plugins/session-flow/scripts/save_point_amend.py plugins/session-flow/scripts/save_point_amend_ops.py plugins/session-flow/scripts/save_point_chain.py plugins/session-flow/scripts/save_point_cli.py plugins/session-flow/scripts/save_point_doc.py plugins/session-flow/scripts/save_point_emit.py plugins/session-flow/scripts/save_point_entries.py plugins/session-flow/scripts/save_point_fill.py plugins/session-flow/scripts/save_point_launch.py plugins/session-flow/scripts/save_point_new.py plugins/session-flow/scripts/save_point_rails.py plugins/session-flow/scripts/save_point_retire.py plugins/session-flow/scripts/save_point_schema.py plugins/session-flow/scripts/save_point_skeleton_3.py plugins/session-flow/scripts/save_point_skeleton_common.py plugins/session-flow/scripts/save_point_standing.py plugins/session-flow/scripts/save_point_validate.py plugins/session-flow/scripts/save_point_validate_carry.py plugins/session-flow/scripts/save_point_validate_checks.py plugins/session-flow/scripts/save_point_validate_shape3.py plugins/session-flow/scripts/tests/shape4_chain.py
"""The resume procedure and the recurring entries a handoff carries for it.

Expected values come from the design's Q47 and Q48 (one `[loop]`, `[cron]`, `[monitor]` or
`[off-thread]` entry per item under Environment to re-establish; a redacted command or prompt ends
with `restore: manual`), from the plan's Phase 7 (resume.md under 8,000 characters; the per-kind
fallback re-lists and prints only what is still missing, decision D6), and from Q47's fallback
directive clause for a session the prompt hook does not reach.
"""

from __future__ import annotations

from pathlib import Path

from test_save_point import make_repo, out
from test_save_point_shape4_writer import validate
from test_save_point_shape5_reminders import fails, hop5

RESUME_MD = Path(__file__).resolve().parents[2] / "reference" / "resume.md"
RESUME_MD_LIMIT = 8000
LOOP = "- [loop] every 10m · since 2026-11-24T10:00:00Z · prompt (1 lines):\n  check the deploy and report"
REDACTED_MONITOR = "- [monitor] deploy log · since 2026-11-24T10:00:00Z · command: `tail -f log --token <REDACTED:token>`"


def env_values(*entries: str) -> dict[str, str]:
    return {"environment": "\n".join(["Branch feat/x; no services.", *entries])}


def test_resume_md_size():
    size = len(RESUME_MD.read_text(encoding="utf-8"))
    assert size < RESUME_MD_LIMIT, (
        f"resume.md is {size} characters, the limit is {RESUME_MD_LIMIT}"
    )


def test_partial_rearm_relists():
    text = RESUME_MD.read_text(encoding="utf-8")
    fallback = text.split("## When a re-arm cannot run", 1)[1].split("\n## ", 1)[0]
    assert "list again" in fallback, (
        "after a failed or partial re-arm the kind is listed again"
    )
    assert "still missing" in fallback, "only what is still missing is printed"


def test_recurring_entries_validate(tmp_path):
    path = hop5(
        make_repo(tmp_path),
        tmp_path,
        values=env_values(LOOP, "- Off-thread work: none recorded."),
    )
    result = validate(path)
    assert result.returncode == 0, out(result)


def test_redacted_entry_requires_restore_manual(tmp_path):
    path = hop5(make_repo(tmp_path), tmp_path, values=env_values(REDACTED_MONITOR))
    result = validate(path)
    assert result.returncode == 1, out(result)
    assert any("restore: manual" in line for line in fails(result)), out(result)
    fixed = (
        REDACTED_MONITOR
        + " · restore: manual (held a secret; re-create from the deploy runbook)"
    )
    ok = hop5(make_repo(tmp_path / "ok"), tmp_path / "ok", values=env_values(fixed))
    assert validate(ok).returncode == 0, out(validate(ok))


def test_redacted_loop_prompt_line_requires_restore_manual(tmp_path):
    loop = "- [loop] every 10m · since 2026-11-24T10:00:00Z · prompt (1 lines):\n  call the API with <REDACTED:key>"
    path = hop5(make_repo(tmp_path), tmp_path, values=env_values(loop))
    assert any("restore: manual" in line for line in fails(validate(path)))


def test_indented_line_outside_a_recurring_entry_is_not_checked(tmp_path):
    block = "- TaskList: recreate with\n  TaskCreate(subject='token <REDACTED:token> rotation')"
    path = hop5(make_repo(tmp_path), tmp_path, values=env_values(LOOP, block))
    assert not any("restore: manual" in line for line in fails(validate(path))), (
        "only a [loop], [cron], [monitor] or [off-thread] entry needs restore: manual"
    )


def test_loop_entry_without_line_count_warns(tmp_path):
    loop = "- [loop] every 10m · since 2026-11-24T10:00:00Z · prompt: check the deploy"
    path = hop5(make_repo(tmp_path), tmp_path, values=env_values(loop))
    result = validate(path)
    assert result.returncode == 0, out(result)
    assert any(
        line.startswith("WARN: ") and "[loop]" in line
        for line in out(result).splitlines()
    )


def multi_hop_warns(result) -> list[str]:
    return [
        line
        for line in out(result).splitlines()
        if line.startswith("WARN: ") and "more than one hop" in line
    ]


def test_entry_older_than_the_previous_handoff_warns_multi_hop(tmp_path):
    repo = make_repo(tmp_path)
    first = hop5(repo, tmp_path)
    older = "- [monitor] deploy log · since 2026-08-31T09:00:00Z · command: `tail -f deploy.log`"
    newer = "- [monitor] build log · since 2026-09-01T12:00:00Z · command: `tail -f build.log`"
    second = hop5(repo, tmp_path, first, k=2, values=env_values(older, newer))
    result = validate(second)
    assert result.returncode == 0, out(result)
    warned = multi_hop_warns(result)
    assert len(warned) == 1 and "deploy log" in warned[0], (
        "the entry running since before the 2026-09-01T10:00:00Z predecessor warns; "
        f"the one since after it does not: {out(result)}"
    )


def test_first_hop_entry_never_warns_multi_hop(tmp_path):
    older = "- [monitor] deploy log · since 2026-08-31T09:00:00Z · command: `tail -f deploy.log`"
    path = hop5(make_repo(tmp_path), tmp_path, values=env_values(older))
    assert not multi_hop_warns(validate(path)), "a first hop has no predecessor"


def test_directive_carries_the_fallback_clause(tmp_path):
    path = hop5(make_repo(tmp_path), tmp_path)
    directive = next(
        line
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.startswith("Read @")
    )
    assert "raise its due Reminders" in directive, (
        "a session the hook misses still raises reminders"
    )
    assert "re-establish its Environment" in directive


SETTLE_MD = (
    Path(__file__).resolve().parents[2]
    / "skills"
    / "handoff"
    / "reference"
    / "settle-in-flight.md"
)
DISPATCHED_RUN = (
    "- [off-thread] workflow-run 46959581928 pr-run-plugin-evals.yml: completed success"
    " · kept because it covers PR 20657 (eval-compare pr=20657 head=abc1234)"
)


def section(text: str, heading: str) -> str:
    return text.split(heading, 1)[1].split("\n## ", 1)[0]


def test_handoff_lists_dispatched_runs_read_from_github():
    text = SETTLE_MD.read_text(encoding="utf-8")
    runs = section(text, "## Dispatched workflow runs")
    assert "gh run list --workflow <file> --user <login> --created" in runs, (
        "dispatched runs are read from GitHub, not from the transcript"
    )
    for field in ("run id", "PR or target", "state"):
        assert field in runs, f"each dispatched run names its {field}"
    assert "[off-thread] workflow-run" in runs, (
        "each run is an [off-thread] entry the resumed session reconciles"
    )


def test_dispatched_run_entry_validates(tmp_path):
    path = hop5(make_repo(tmp_path), tmp_path, values=env_values(DISPATCHED_RUN))
    result = validate(path)
    assert result.returncode == 0, out(result)


def test_resume_skips_an_eval_compare_already_recorded_or_in_flight():
    work = section(RESUME_MD.read_text(encoding="utf-8"), "## 5. Continue the work")
    assert "eval-pair" in work and "head" in work, (
        "the PR's eval-pair record at the current head is read before a compare dispatch"
    )
    assert "eval-compare pr=<n>" in work, "in-flight runs named for the PR are read"
    assert "skip the dispatch" in work
