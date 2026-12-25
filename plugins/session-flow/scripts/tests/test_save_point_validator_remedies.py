# test-scope: plugins/session-flow/scripts/dialect.py plugins/session-flow/scripts/handoff_chain.py plugins/session-flow/scripts/claude_cli.py plugins/session-flow/scripts/handoff_fit.py plugins/session-flow/scripts/io_streams.py plugins/session-flow/scripts/plugin_paths.py plugins/session-flow/scripts/save_point*.py plugins/session-flow/scripts/tests/shape4_chain.py plugins/session-flow/scripts/tests/test_save_point.py plugins/session-flow/scripts/tests/fixtures/* plugins/session-flow/scripts/tests/fixtures/claude-auth-status.json lib/claude_config_dir.py lib/claude_projects.py

import json
import re
from pathlib import Path

from shape4_chain import s4_chain
from test_save_point import SHAPE3_VALUES, SID_A, SID_B, err, out, run


def _last_line(result) -> str:
    return out(result).strip().splitlines()[-1]


def _make_repo(tmp_path: Path) -> Path:
    repo = tmp_path / "repo"
    (repo / ".work").mkdir(parents=True)
    (repo / ".work" / ".gitignore").write_text("*\n", encoding="utf-8")
    return repo


def _new_shape4(
    repo: Path,
    tmp_path: Path,
    previous: Path | None = None,
    *,
    sid: str = SID_A,
    now: str = "2026-09-01T10:00:00Z",
) -> Path:
    projects = tmp_path / "projects"
    (projects / "proj").mkdir(parents=True, exist_ok=True)
    (projects / "proj" / f"{sid}.jsonl").write_text("{}\n", encoding="utf-8")
    args = [
        "new",
        "--topic",
        "widget",
        "--memory-dir",
        str(repo / ".work"),
        "--session-id",
        sid,
        "--projects-root",
        str(projects),
        "--now",
        now,
        "--shape",
        "4",
        *(("--previous", str(previous)) if previous else ("--no-previous",)),
    ]
    made = run(*args)
    assert made.returncode == 0, err(made)
    return Path(out(made).strip())


def _shape4_values(**overrides) -> dict:
    base = {k: v for k, v in SHAPE3_VALUES.items() if k != "reminders"}
    base["commands"] = "None. No command waits on the user."
    base.update(overrides)
    return base


def _fill(path: Path, tmp_path: Path, values: dict):
    slots = tmp_path / f"slots-{path.stem}.json"
    slots.write_text(json.dumps(values), encoding="utf-8")
    return run("fill", str(path), "--slots", str(slots))


def test_pass_and_warn_only_end_deliverable(tmp_path):
    repo = _make_repo(tmp_path)
    hop1 = s4_chain(repo, tmp_path, 1, moves=())[0]
    passed = run("validate", str(hop1))
    assert passed.returncode == 0, out(passed) + err(passed)
    assert _last_line(passed).endswith("(deliverable)"), out(passed)

    text = hop1.read_text(encoding="utf-8")
    hop1.write_text(
        text.replace(
            "## Observations\n\n",
            "## Observations\n\n- PR #42 is open on 2026-09-01.\n",
            1,
        ),
        encoding="utf-8",
    )
    warned = run("validate", str(hop1))
    assert warned.returncode == 0, out(warned) + err(warned)
    assert "WARN:" in out(warned)
    assert "GitHub state claim" in out(warned)
    assert _last_line(warned).startswith("validate: WARN")
    assert _last_line(warned).endswith("(deliverable)"), out(warned)


def test_over_cap_prints_cut_amount_remedy_and_is_deliverable_when_sole_fail(tmp_path):
    repo = _make_repo(tmp_path)
    hop1 = _new_shape4(repo, tmp_path)
    big_rules = "\n".join(
        f"- [R{i}] Rule {i}: keep every migration reversible and verified on staging."
        for i in range(1, 520)
    )
    values = _shape4_values(rules=big_rules)
    filled = _fill(hop1, tmp_path, values)
    assert filled.returncode == 0, out(filled) + err(filled)

    res = run("validate", str(hop1))
    assert res.returncode == 1, out(res) + err(res)
    over_lines = [ln for ln in out(res).splitlines() if "OVER-CAP:" in ln]
    assert len(over_lines) == 1, out(res)
    assert re.search(
        r"remedy: shrink Current rules by at least \d+ bytes", over_lines[0]
    )
    assert _last_line(res).endswith("(deliverable)"), out(res)

    hop1.write_text(
        hop1.read_text(encoding="utf-8").replace(
            "## Completion criteria\n",
            "## Completion criteria\n<!-- FILL: x -- y -->\n",
            1,
        ),
        encoding="utf-8",
    )
    both = run("validate", str(hop1))
    assert both.returncode == 1
    assert _last_line(both).endswith("(not deliverable)"), out(both)


def test_missing_archive_prints_remedy_and_is_not_deliverable(tmp_path):
    repo = _make_repo(tmp_path)
    hop1, hop2 = s4_chain(repo, tmp_path, 2)
    archives = list((hop1.parent / "archive").glob("*/h1-*.md"))
    assert len(archives) == 1
    archives[0].unlink()
    res = run("validate", str(hop2))
    assert res.returncode == 1, out(res) + err(res)
    archive_lines = [ln for ln in out(res).splitlines() if "archive: file " in ln]
    assert archive_lines, out(res)
    assert "remedy: write or restore " in archive_lines[0]
    assert "or record it as lost" in archive_lines[0]
    assert _last_line(res).endswith("(not deliverable)"), out(res)


def test_bad_retire_ref_prints_accepted_shapes_including_reminders(tmp_path):
    repo = _make_repo(tmp_path)
    hop1 = s4_chain(repo, tmp_path, 1)[0]
    hop2 = _new_shape4(repo, tmp_path, hop1, sid=SID_B, now="2026-09-02T10:00:00Z")
    res = _fill(
        hop2,
        tmp_path,
        {
            "brief": "Written at hop 2.",
            "criteria": "Why: test.\n- [ ] done",
            "remaining": "1. Finish.",
            "environment": "None.",
            "commands": "None. No command waits on the user.",
            "review": "- Read Current rules first.",
            "observations": "- Checked.",
            "skills": "None. Inline.",
            "next": "Finish.",
            "did": "tested",
            "left": "none",
            "rescan": "read lossless transcript.",
            "retire": [{"ref": "M3", "reason": "done"}],
        },
    )
    assert res.returncode == 1
    combined = out(res) + err(res)
    assert "retire ref 'M3' is not [R<n>]" in combined
    assert "remedy: wrap ids in brackets" in combined
    assert "[M<n>]" in combined


def test_empty_open_questions_defaults_to_none_with_warn_and_is_deliverable(tmp_path):
    repo = _make_repo(tmp_path)
    hop1 = _new_shape4(repo, tmp_path)
    values = _shape4_values(**{"open-questions": ""})
    filled = _fill(hop1, tmp_path, values)
    assert filled.returncode == 0, out(filled) + err(filled)
    assert "WARN: Open questions: defaulted to 'None.' with no reason" in out(filled)
    assert "validate: WARN" in out(filled)
    assert "(deliverable)" in out(filled)
    assert "## Open questions\n\nNone.\n" in hop1.read_text(encoding="utf-8")

    hop1.write_text(
        hop1.read_text(encoding="utf-8").replace(
            "## Open questions\n\nNone.\n", "## Open questions\n\n", 1
        ),
        encoding="utf-8",
    )
    res = run("validate", str(hop1))
    assert res.returncode == 0, out(res) + err(res)
    assert (
        "WARN: Open questions: empty; write 'None.' plus a half-line reason (WARN only, does not block delivery)"
        in out(res)
    )
    assert _last_line(res).endswith("(deliverable)"), out(res)


def test_over_cap_notes_multiple_sections_when_overage_exceeds_largest(tmp_path):
    repo = _make_repo(tmp_path)
    hop1 = _new_shape4(repo, tmp_path)
    big_rules = "\n".join(
        f"- [R{i}] Rule {i}: keep every migration reversible and verified on staging."
        for i in range(1, 320)
    )
    big_decisions = "\n".join(
        f"- [D{i}] Decision {i}: keep every schema version backward-compatible across rollouts."
        for i in range(1, 320)
    )
    values = _shape4_values(rules=big_rules, decisions=big_decisions)
    filled = _fill(hop1, tmp_path, values)
    assert filled.returncode == 0, out(filled) + err(filled)

    res = run("validate", str(hop1))
    assert res.returncode == 1, out(res) + err(res)
    over_lines = [ln for ln in out(res).splitlines() if "OVER-CAP:" in ln]
    assert len(over_lines) == 1, out(res)
    assert "and other binding sections by at least" in over_lines[0]
    assert "alone cannot clear the cap" in over_lines[0]
    assert _last_line(res).endswith("(deliverable)"), out(res)
