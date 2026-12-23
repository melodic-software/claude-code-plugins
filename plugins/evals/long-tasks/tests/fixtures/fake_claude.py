#!/usr/bin/env python3
"""Stand-in for `claude` in the runner test: no model call.

A run prints a canned stream-json session (one foreground subagent) after laying
the task's reference solution over the working directory, named by the
LT_FAKE_SOLUTION environment variable;
LT_FAKE_HANG makes it hang after the init message. `-p /usage --resume` prints a JSON result, and
`-p /usage --model <family>` the init message on that family's version in LT_FAKE_VERSION.
"""

from __future__ import annotations

import json
import os
import shutil
import sys
import time
from pathlib import Path
from typing import Any


def emit(msg: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(msg) + "\n")
    sys.stdout.flush()


def main(argv: list[str]) -> int:
    if "/usage" in argv and "--model" in argv:
        family, version = argv[-1], os.environ.get("LT_FAKE_VERSION", "5-6")
        model = f"claude-{family}-{version}"
        emit({"type": "system", "subtype": "init", "model": model})
        return 0
    if "/usage" in argv:
        emit(
            {
                "type": "result",
                "subtype": "success",
                "result": "Current session: fake usage",
            }
        )
        return 0
    solution = os.environ.get("LT_FAKE_SOLUTION")
    if solution:
        for path in sorted(Path(solution).rglob("*")):
            if path.is_file():
                target = Path.cwd() / path.relative_to(solution)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(str(path), str(target))
    model = argv[argv.index("--model") + 1]
    emit(
        {
            "type": "system",
            "subtype": "init",
            "session_id": "fake-session",
            "model": model,
            "claude_code_version": "0.0.0-fake",
            "cwd": str(Path.cwd()),
            "tools": ["Agent", "Bash"],
            "plugins": [],
            "skills": [],
            "agents": ["general-purpose"],
            "mcp_servers": [],
            "permissionMode": "dontAsk",
            "slash_commands": [],
        }
    )
    if os.environ.get("LT_FAKE_HANG"):
        time.sleep(60)
    emit(
        {
            "type": "assistant",
            "parent_tool_use_id": None,
            "message": {
                "content": [
                    {
                        "type": "tool_use",
                        "id": "tu1",
                        "name": "Agent",
                        "input": {"prompt": "fix one"},
                    }
                ]
            },
        }
    )
    emit(
        {
            "type": "system",
            "subtype": "task_started",
            "task_id": "t1",
            "tool_use_id": "tu1",
            "task_type": "local_agent",
            "is_backgrounded": False,
            "spawn_depth": 1,
        }
    )
    emit(
        {
            "type": "system",
            "subtype": "task_notification",
            "task_id": "t1",
            "status": "completed",
            "task_type": "local_agent",
            "usage": {"total_tokens": 500, "tool_uses": 2, "duration_ms": 10},
        }
    )
    emit(
        {
            "type": "user",
            "parent_tool_use_id": None,
            "message": {
                "content": [
                    {"type": "tool_result", "tool_use_id": "tu1", "content": "done"}
                ]
            },
        }
    )
    emit(
        {
            "type": "rate_limit_event",
            "rate_limit_info": {"status": "allowed", "utilization": 0.25},
        }
    )
    emit(
        {
            "type": "result",
            "subtype": "success",
            "is_error": False,
            "session_id": "fake-session",
            "result": "fixed",
            "num_turns": 3,
            "duration_ms": 50,
            "duration_api_ms": 40,
            "total_cost_usd": 0.01,
            "terminal_reason": "completed",
            "modelUsage": {
                model: {
                    "inputTokens": 100,
                    "outputTokens": 40,
                    "thinkingTokens": 10,
                    "cacheReadInputTokens": 5,
                    "cacheCreationInputTokens": 1,
                    "costUSD": 0.01,
                }
            },
        }
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
