# test-scope: plugins/session-flow/scripts/transcript_reader.py plugins/session-flow/scripts/transcript_dirs.sh plugins/session-flow/scripts/redact.py plugins/session-flow/scripts/save_point_schema.py plugins/session-flow/lib/claude_projects.py plugins/session-flow/lib/python-probe.sh plugins/session-flow/vendor/gitleaks/gitleaks-rules.json plugins/session-flow/lib/claude_config_dir.py plugins/session-flow/scripts/claude_config_dir.py plugins/session-flow/scripts/transcript_sources.py plugins/session-flow/scripts/handoff_chain.py plugins/session-flow/scripts/handoff_fit.py
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

for _name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_name, None)

SCAN = Path(__file__).resolve().parent / "scan_candidates.py"
RAIL = "─" * 40
COPY = "`/clear`, then copy everything between the dashed lines:"
GOAL_COPY = "Type `/goal ` (with a trailing space), then paste everything between the dashed lines. Confirm it:"
NAME = "20261012T153000Z-handoff-billing-retry.md"
TOKEN = "ghp_" + "Q7" * 18
AGENT_ID = "11111111-2222-3333-4444-555555555555"
SHORT_ID = "7c5dcf5d"
HOME = "/".join(("", "home", "someone"))


class World:
    def __init__(self, tmp: Path) -> None:
        self.repo = tmp / "repo"
        self.home = tmp / "home"
        self.bin = tmp / "bin"
        self.config = tmp / "config"
        for folder in (self.repo, self.home, self.bin):
            folder.mkdir()
        git = shutil.which("git") or "git"
        subprocess.run([git, "init", "-q", str(self.repo)], check=True)
        self.project = (
            self.config / "projects" / re.sub(r"[^A-Za-z0-9]", "-", str(self.repo))
        )
        self.project.mkdir(parents=True)
        self.agents([])

    def agents(self, entries: list[dict[str, Any]]) -> None:
        fake = self.bin / "claude"
        fake.write_text(f"#!/bin/sh\ncat <<'EOF'\n{json.dumps(entries)}\nEOF\n")
        fake.chmod(0o755)

    def handoff(self) -> Path:
        path = self.repo / ".work" / "handoffs" / NAME
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("---\ntype: handoff\n---\n")
        return path

    def transcript(self, session: str, *records: dict[str, Any], age: int = 0) -> None:
        path = self.project / f"{session}.jsonl"
        lines = [
            json.dumps(
                {
                    "cwd": str(self.repo),
                    "timestamp": f"2026-10-12T15:{i:02d}:00Z",
                    "sessionId": session,
                    **r,
                }
            )
            for i, r in enumerate(records)
        ]
        path.write_text("\n".join(lines) + "\n")
        stamp = path.stat().st_mtime - age
        os.utime(path, (stamp, stamp))

    def scan(self, *args: str) -> str:
        env = {
            **os.environ,
            "HOME": str(self.home),
            "CLAUDE_CONFIG_DIR": str(self.config),
            "PATH": f"{self.bin}{os.pathsep}{os.environ['PATH']}",
        }
        env.pop("CLAUDE_CODE_PROJECT_DIR_NAME", None)
        run = subprocess.run(
            [sys.executable, str(SCAN), *args],
            cwd=self.repo,
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        assert run.returncode == 0, run.stderr
        return run.stdout


def said(text: str) -> dict[str, Any]:
    return {
        "type": "assistant",
        "message": {"content": [{"type": "text", "text": text}]},
    }


def used(name: str, **given: str) -> dict[str, Any]:
    return {
        "type": "assistant",
        "message": {
            "content": [{"type": "tool_use", "id": "t1", "name": name, "input": given}]
        },
    }


def returned(text: str) -> dict[str, Any]:
    return {
        "type": "user",
        "message": {
            "content": [{"type": "tool_result", "tool_use_id": "t1", "content": text}]
        },
    }


def typed(text: str) -> dict[str, Any]:
    return {"type": "user", "message": {"content": text}}


def prompt(directive: str, extra: str = "") -> str:
    return f"{COPY}\n{RAIL}\nRead @{directive}, confirm its goal.\nPrior session: {AGENT_ID}.\n{extra}Next:\nFix the retry\n{RAIL}"


INLINE = f'{COPY}\n{RAIL}\nContinue the billing retry work.\n- Fix `retry<T>` in "client.py"\n{RAIL}'


def test_file_candidate_resolves_and_prints_both_regions_decoded(
    tmp_path: Path,
) -> None:
    world = World(tmp_path)
    path = world.handoff().as_posix()
    goal = (
        f"{GOAL_COPY}\n{RAIL}\nAll tests pass.\nRead @{path}, confirm its goal.\n{RAIL}"
    )
    world.transcript(
        "one",
        said(
            f"{goal}\n\n{prompt(path)}\n\nOr reopen the producing session in place: `claude --resume x`."
        ),
    )
    out = world.scan()
    assert f"path: {path}\n" in out
    assert "topic: billing-retry" in out
    assert "--- goal region\nAll tests pass.\n" in out
    assert "--- resume region\nRead @" in out
    assert out.index("goal region") < out.index("resume region")


def test_prompt_only_rails_and_markdown_fence(tmp_path: Path) -> None:
    world = World(tmp_path)
    world.transcript("rails", said(INLINE))
    world.transcript(
        "fence",
        said(
            "Run `/clear`, then paste this:\n\n```text\nContinue the export work.\n```\n"
        ),
        age=60,
    )
    out = world.scan()
    assert "=== candidate 1: prompt-only ===" in out
    assert '- Fix `retry<T>` in "client.py"' in out
    assert "Continue the export work." in out
    assert "2 candidates" in out


def test_samples_tool_input_and_the_template_are_not_candidates(tmp_path: Path) -> None:
    world = World(tmp_path)
    template = f"{COPY}\n{RAIL}\nRead @<handoffs-dir>/<TS>-handoff-<topic>.md, x\nPrior session: <UUID>.\n{RAIL}"
    world.transcript(
        "one",
        typed(INLINE),
        returned(prompt("/x/handoffs/" + NAME)),
        used("Write", file_path="/doc.md", content=INLINE),
        said(template),
        typed('quoting "type":"assistant" ' + INLINE),
    )
    assert "0 candidates" in world.scan()


def test_missing_paths_stay_as_unresolved(tmp_path: Path) -> None:
    world = World(tmp_path)
    world.transcript(
        "rooted",
        said(
            prompt(
                "/gone/handoffs/" + NAME,
                "Handoff origin: https://tok:x@host/o/r.git .work/handoffs/x.md\n",
            )
        ),
    )
    world.transcript(
        "rootless", said(prompt("handoffs/20261011T000000Z-handoff-other.md")), age=60
    )
    out = world.scan()
    assert "UNRESOLVED: nothing at this absolute path on this machine" in out
    assert "origin: https://host/o/r.git" in out
    assert "tok:x" not in out.split("--- resume region")[0]
    assert "UNRESOLVED: the path has no root; tried under cwd" in out
    assert "2 candidates" in out


def test_a_moved_file_is_found_by_origin_or_by_name(tmp_path: Path) -> None:
    world = World(tmp_path)
    path = world.handoff().as_posix()
    world.transcript("one", said(prompt("/old/checkout/handoffs/" + NAME)))
    assert f"path: {path}\n" in world.scan()
    world.transcript(
        "one",
        said(
            prompt(
                "/old/checkout/handoffs/" + NAME,
                f"Handoff origin: r .work/handoffs/{NAME}\n",
            )
        ),
    )
    copy = world.repo / "copy" / NAME
    copy.parent.mkdir()
    copy.write_text("x")
    assert f"path: {path}\n" in world.scan()


def test_two_matches_by_name_stay_unresolved(tmp_path: Path) -> None:
    world = World(tmp_path)
    world.handoff()
    (world.repo / "copy").mkdir()
    (world.repo / "copy" / NAME).write_text("x")
    world.transcript("one", said(prompt("/old/handoffs/" + NAME)))
    out = world.scan()
    assert "UNRESOLVED" in out
    assert out.count("possible match: ") == 2


def launch(payload: str, printed: str = SHORT_ID) -> list[dict[str, Any]]:
    return [
        used("Write", file_path="/prompt", content=payload),
        used(
            "Bash",
            command='claude --bg --name "continue-billing-retry" "$(cat /prompt)"',
        ),
        returned(f"backgrounded · {printed} · continue-billing-retry\n"),
    ]


def agent(**fields: str) -> dict[str, Any]:
    return {"id": SHORT_ID, "name": "continue-billing-retry", **fields}


def test_background_delivery_follows_the_documented_states(tmp_path: Path) -> None:
    world = World(tmp_path)
    world.transcript(
        "one", said(INLINE), *launch("/goal " + INLINE.split(RAIL)[1].strip())
    )
    outcomes: list[tuple[list[dict[str, Any]], str]] = [
        ([agent(status="busy", state="working")], "delivery: LIVE (working)"),
        ([agent(status="waiting", state="blocked")], "delivery: LIVE (blocked)"),
        ([agent(state="blocked")], "delivery: LIVE (blocked)"),
        ([agent(status="idle")], "delivery: LIVE (idle)"),
        ([agent(status="idle", state="done")], "delivery: COMPLETED"),
        ([agent(state="done")], "delivery: COMPLETED"),
        ([agent(state="stopped")], "delivery: ENDED (stopped)"),
        ([agent(state="failed")], "delivery: ENDED (failed)"),
        ([agent(state="paused")], "reports state 'paused', not one this scan knows"),
        ([], "is absent even from --all, which is not a failure; kept"),
    ]
    for entries, expected in outcomes:
        world.agents(entries)
        assert expected in world.scan()
    (world.bin / "claude").write_text("#!/bin/sh\nexit 1\n")
    expected = "is unconfirmed because `claude agents` could not be read, which is not"
    assert expected in world.scan()


def test_an_agent_with_the_same_name_is_not_the_launch(tmp_path: Path) -> None:
    world = World(tmp_path)
    listed = json.dumps([agent(state="done")])
    world.agents([{**agent(state="done"), "id": "0ddba11c"}])
    world.transcript("one", said(INLINE), *launch(INLINE), returned(listed))
    assert "is absent even from --all" in world.scan()


def test_a_delivered_candidate_ranks_last_and_only_its_own_launch_counts(
    tmp_path: Path,
) -> None:
    world = World(tmp_path)
    path = world.handoff().as_posix()
    world.agents([agent(status="busy", state="working")])
    world.transcript(
        "one", said(INLINE), said(prompt(path)), *launch(f"/goal x\nRead @{path}, y")
    )
    first, second = world.scan().split("=== candidate 2")
    assert "prompt-only" in first and "delivery:" not in first
    assert "delivery: LIVE" in second


def test_a_launch_that_printed_no_id_is_unknown_and_kept(tmp_path: Path) -> None:
    world = World(tmp_path)
    world.agents([agent(state="done")])
    world.transcript("one", said(INLINE), *launch(INLINE, printed="unreadable"))
    assert "delivery: UNKNOWN: background launch" in world.scan()


def test_a_standing_rules_directive_resolves_the_handoff_file(tmp_path: Path) -> None:
    world = World(tmp_path)
    path = tmp_path / "elsewhere" / "handoffs" / NAME
    path.parent.mkdir(parents=True)
    path.write_text("x")
    paged = " in pages with the Read tool's offset and limit (over one Read page)"
    for how in ("", paged):
        rules = f"{path.parent.as_posix()}/standing-rules/billing.md{how}"
        world.transcript("one", said(prompt(f"{rules} then @{path.as_posix()}")))
        out = world.scan()
        assert f"path: {path.as_posix()}\n" in out
        assert f"directive: Read @{rules} then @{path.as_posix()}\n" in out


def test_rearm_entries_are_read_by_line_count(tmp_path: Path) -> None:
    world = World(tmp_path)
    tail = "\n\nRe-arm 1 of 2 — 3 lines:\n/loop 5m check\nRe-arm 2 of 2 — 1 lines:\nstill the first\nRe-arm 2 of 2 — 1 lines:\n/loop 1h sweep"
    world.transcript("one", said(INLINE + tail))
    out = world.scan()
    assert (
        "--- /loop re-arm 1 of 2\n/loop 5m check\nRe-arm 2 of 2 — 1 lines:\nstill the first\n"
        in out
    )
    assert "--- /loop re-arm 2 of 2\n/loop 1h sweep\n" in out
    world.transcript(
        "one", said(INLINE + "\n\nRe-arm 1 of 3 — 4 lines:\n/loop 5m check")
    )
    out = world.scan()
    assert "cut short" in out
    assert "re-arm entries missing: 1 of 3 found" in out


def test_secrets_are_redacted_and_the_path_is_not(tmp_path: Path) -> None:
    world = World(tmp_path)
    path = f"{HOME}/r/handoffs/{NAME}"
    world.transcript("one", said(prompt(path, f"Use {TOKEN}\n")))
    out = world.scan()
    assert TOKEN not in out
    assert f"directive: Read @{path}" in out


def test_a_secret_beside_a_home_path_is_redacted(tmp_path: Path) -> None:
    world = World(tmp_path)
    opaque = "Zq8" * 8
    path = f"{HOME}/r/handoffs/{NAME}"
    lines = (
        f"HOME={HOME};TOKEN={TOKEN}\n"
        f"Open https://app.example/home/callback?access_token={opaque}\n"
    )
    world.transcript("one", said(prompt(path, lines)))
    out = world.scan()
    assert TOKEN not in out
    assert opaque not in out
    assert out.count(f"Read @{path}") == 2


def test_a_secret_inside_the_path_is_redacted(tmp_path: Path) -> None:
    world = World(tmp_path)
    world.transcript("one", said(prompt(f"{HOME}/{TOKEN}/handoffs/{NAME}")))
    out = world.scan()
    assert "1 candidates" in out
    assert TOKEN not in out


def test_url_userinfo_is_removed_from_regions_and_rearms(tmp_path: Path) -> None:
    world = World(tmp_path)
    opaque = "opaqueCredential123"
    extra = (
        f"Handoff origin: https://{opaque}@internal/repo.git x.md\n"
        f"Push to https://{opaque}:x-oauth-basic@internal/other.git\n"
        f"Mirror https://user:p@{opaque}/x@internal/third.git\n"
    )
    rearm = f"\n\nRe-arm 1 of 1 — 1 lines:\n/loop 5m poll https://{opaque}@internal/ci"
    world.transcript("one", said(prompt("/gone/handoffs/" + NAME, extra) + rearm))
    out = world.scan()
    assert opaque not in out
    assert out.count("https://internal/repo.git") == 2
    assert "/loop 5m poll https://internal/ci" in out


def test_a_longer_fence_holds_an_inner_code_block(tmp_path: Path) -> None:
    world = World(tmp_path)
    body = "Continue the export work.\n```\nmake export\n```\nThen check the totals."
    world.transcript(
        "one", said(f"Run `/clear`, then paste this:\n\n````text\n{body}\n````\nAfter.")
    )
    out = world.scan()
    assert f"--- resume region\n{body}\n" in out
    assert "After." not in out


def test_prompt_only_handoffs_sharing_a_goal_are_both_listed(tmp_path: Path) -> None:
    world = World(tmp_path)
    goal = f"{GOAL_COPY}\n{RAIL}\nAll tests pass.\n{RAIL}\n\n"
    other = INLINE.replace("billing retry", "export")
    world.transcript("one", said(goal + INLINE), said(goal + other), said(goal + other))
    out = world.scan()
    assert "Continue the billing retry work." in out
    assert "Continue the export work." in out
    assert "2 candidates" in out


def test_bounds_session_and_skip(tmp_path: Path) -> None:
    world = World(tmp_path)
    for i in range(4):
        world.transcript(
            f"s{i}", said(INLINE.replace("billing", f"topic{i}")), age=i * 60
        )
    assert "scanned: 2 transcripts" in world.scan("--max-transcripts", "2")
    out = world.scan("--session", "s3")
    assert "topic3" in out and "1 candidates" in out
    assert "topic0" not in world.scan("--skip-session", "s0")
