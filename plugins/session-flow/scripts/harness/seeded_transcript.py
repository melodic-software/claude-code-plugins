from __future__ import annotations

import json
import sys
import uuid
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from claude_projects import encode_project_slug, resolve_projects_dir


def transcript_dir(cwd: Path, env: dict[str, str]) -> Path:
    return resolve_projects_dir(env=env) / encode_project_slug(str(cwd))


def render_history(
    turns: list[dict[str, Any]],
    session_id: str,
    cwd: str,
    parent: str | None = None,
    salt: str = "",
) -> list[str]:
    def assistant(
        index: int, content: list[dict[str, Any]], stop: str
    ) -> dict[str, Any]:
        return {
            "role": "assistant",
            "content": content,
            "id": f"msg_resume_eval_{index:04d}",
            "type": "message",
            "stop_reason": stop,
            "usage": {"input_tokens": 0, "output_tokens": 0},
        }

    messages: list[tuple[str, dict[str, Any]]] = []
    for index, turn in enumerate(turns):
        if turn["role"] == "user":
            messages.append(("user", {"role": "user", "content": turn["text"]}))
        elif turn["role"] == "assistant":
            messages.append(
                (
                    "assistant",
                    assistant(
                        index, [{"type": "text", "text": turn["text"]}], "end_turn"
                    ),
                )
            )
        else:
            call_id = f"toolu_resume_eval_{index:04d}"
            call = {
                "type": "tool_use",
                "id": call_id,
                "name": turn["name"],
                "input": turn["input"],
            }
            messages.append(("assistant", assistant(index, [call], "tool_use")))
            result = {
                "type": "tool_result",
                "tool_use_id": call_id,
                "content": turn["result"],
                "is_error": False,
            }
            messages.append(("user", {"role": "user", "content": [result]}))
    lines: list[str] = []
    for index, (kind, message) in enumerate(messages):
        record_id = str(uuid.uuid5(uuid.NAMESPACE_URL, f"{session_id}/{salt}{index}"))
        record = {
            "parentUuid": parent,
            "isSidechain": False,
            "userType": "external",
            "cwd": cwd,
            "sessionId": session_id,
            "type": kind,
            "message": message,
            "uuid": record_id,
            "timestamp": f"2026-01-15T10:{index // 60:02d}:{index % 60:02d}.000Z",
        }
        lines.append(json.dumps(record, ensure_ascii=False))
        parent = record_id
    return lines


def with_history_model(lines: list[str], model: str) -> list[str]:
    updated: list[str] = []
    for line in lines:
        record: dict[str, Any] = json.loads(line)
        if record["type"] == "assistant":
            record["message"]["model"] = model
        updated.append(json.dumps(record))
    return updated
