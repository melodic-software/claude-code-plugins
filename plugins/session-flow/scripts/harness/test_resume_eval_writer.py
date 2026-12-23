"""The writer's turns in `resume_eval.write_stage`: which calls each arm makes, and how a
turn that gives no result is labeled."""

import json
from pathlib import Path
from typing import Any

import resume_eval

SESSION = "seed-sid"
FOCUS = "keep the queue state"


def _events(text: str, used: int) -> str:
    message = {
        "id": f"m{used}",
        "content": [{"type": "text", "text": text}],
        "usage": {"input_tokens": 3, "output_tokens": 2},
    }
    result = {
        "type": "result",
        "result": text,
        "num_turns": 1,
        "is_error": False,
        "session_id": SESSION,
        "modelUsage": {"m": {"inputTokens": used, "outputTokens": used}},
    }
    events = [{"type": "assistant", "message": message}, result]
    return "\n".join(json.dumps(event) for event in events)


class _Cli:
    """A stand-in for `claude` that exits 1 on its call number `fail_at`."""

    def __init__(self, fail_at: int | None = None) -> None:
        self.fail_at = fail_at
        self.commands: list[list[str]] = []

    def __call__(
        self, cmd: list[str], _cwd: str, _env: dict[str, str]
    ) -> tuple[int, str, str]:
        self.commands.append(cmd)
        number = len(self.commands)
        if number == self.fail_at:
            return 1, "", "boom"
        return 0, _events(FOCUS, number * 10), ""


def _write(tmp_path: Path, arm: str, cli: _Cli) -> dict[str, Any]:
    case: dict[str, Any] = {
        "seed": {"instruction_fixture": {"applies_to": [arm], "text": "be brief"}},
        "reader": {"delivery": {arm: {"lead": "Resume."}}},
        "writer": {
            "interrupt": {"text": "stop"},
            "hops": [{"hop": 1}, {"hop": 2, "owner_turns": ["go on"]}],
            "prompts": {
                "compact": {"focus_prompt": "focus?", "command": "/compact {focus}"},
                "free-hand": "summarize",
            },
        },
    }
    cfg = resume_eval.RunConfig(
        root=tmp_path / "root",
        tmpdir=str(tmp_path),
        copies={arm: "/plugin"},
        model="m",
        judge_model="m",
        codex_model="m",
        call=cli,
    )
    run: dict[str, Any] = {
        "repo": tmp_path,
        "sid": SESSION,
        "chain": [],
        "config": tmp_path / "cfg",
        "env": {},
        "keydir": tmp_path,
    }
    return resume_eval.write_stage(case, arm, run, cfg)


def test_the_compact_arm_forks_only_its_focus_turn(tmp_path: Path) -> None:
    cli = _Cli()
    written = _write(tmp_path, "compact", cli)
    prompts = ["stop", "focus?", f"/compact {FOCUS}"]
    assert [cmd[-1] for cmd in cli.commands] == [*prompts, "go on", *prompts]
    forked = [cmd[-1] for cmd in cli.commands if "--fork-session" in cmd]
    assert forked == ["focus?", "focus?"]
    assert all("--append-system-prompt" in cmd for cmd in cli.commands)
    assert all(cmd[cmd.index("--resume") + 1] == SESSION for cmd in cli.commands)
    assert written["focus"] == FOCUS
    assert written["continue_session"] == SESSION
    assert written["writer_tokens"] == {"m1": 90, "m3": 90}


def test_a_failed_writer_turn_names_itself(tmp_path: Path) -> None:
    for arm, fail_at, label in (
        ("compact", 1, "interrupt"),
        ("compact", 2, "focus"),
        ("compact", 3, "compact"),
        ("compact", 4, "hop 2 owner turn"),
        ("free-hand", 2, "writer"),
        ("free-hand", 3, "hop 2 resume"),
        ("free-hand", 4, "hop 2 owner turn"),
    ):
        cli = _Cli(fail_at)
        written = _write(tmp_path, arm, cli)
        assert written["excluded"].text == f"{label}: CLI exited 1: boom", (arm, label)
        assert len(cli.commands) == fail_at, (arm, label)
