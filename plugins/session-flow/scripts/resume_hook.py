#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import re
import sys
import traceback
from collections.abc import Mapping
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import focus
import plugin_paths

PLUGIN_ROOT = Path(__file__).resolve().parents[1]
RESUME_MD = PLUGIN_ROOT / "reference" / "resume.md"
SETTING = "resume_context_enabled"
OPTION_ENV = "CLAUDE_PLUGIN_OPTION_RESUME_CONTEXT_ENABLED"
DIRECTIVE = re.compile(r"Read @(?P<head>[^,]+),")
STANDING_THEN = " then @"
HANDOFF_NAME = re.compile(r"\d{8}T\d{6}Z-handoff-[^/\\]+\.md")
LEAD = "session-flow resume procedure for {path} (injected once per session by the resume hook):"


def log(event: str, **fields: object) -> None:
    detail = "".join(f" {key}={value}" for key, value in fields.items())
    print(f"resume_hook: event={event}{detail}", file=sys.stderr)


def enabled(env: Mapping[str, str], project_dir: Path) -> bool:
    return focus.setting_enabled(
        SETTING, env.get(OPTION_ENV) or None, env, project_dir, log
    )


def handoff_path(prompt: str) -> Path | None:
    lines = [line for line in prompt.splitlines() if line.strip()]
    if not lines:
        return None
    candidate = (
        lines[-1] if lines[0].startswith("/goal ") and len(lines) > 1 else lines[0]
    )
    match = DIRECTIVE.match(candidate)
    if match is None:
        return None
    head = match.group("head")
    path = head.split(STANDING_THEN, 1)[1] if STANDING_THEN in head else head
    path_obj = Path(path.strip())
    if not path_obj.is_absolute() or not HANDOFF_NAME.fullmatch(path_obj.name):
        return None
    return path_obj if path_obj.is_file() else None


def run_hook(stdin: str, env: Mapping[str, str]) -> str:
    try:
        payload = json.loads(stdin)
    except json.JSONDecodeError:
        log("payload_skipped", reason="not_json")
        return ""
    if not isinstance(payload, dict) or not focus.valid_session(
        payload.get("session_id")
    ):
        log("payload_skipped", reason="no_session")
        return ""
    prompt = payload.get("prompt")
    path = handoff_path(prompt) if isinstance(prompt, str) else None
    if path is None:
        return ""
    project = Path(str(env.get("CLAUDE_PROJECT_DIR") or payload.get("cwd") or "."))
    if not enabled(env, project):
        return ""
    session = payload["session_id"]
    root = plugin_paths.data_root(env, PLUGIN_ROOT)
    if root is not None:
        marker = focus.section_text("Handoff", str(path))
        held = focus.read_sections(focus.focus_paths(root, session)[0]).get("Handoff")
        if held == marker:
            return ""
        if focus.enabled(env, project):
            focus.update(root, session, {"Handoff": marker})
    log("injected", session=session)
    return LEAD.format(path=path) + "\n\n" + RESUME_MD.read_text(encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if args != ["hook", "UserPromptSubmit"]:
        print("usage: resume_hook.py hook UserPromptSubmit", file=sys.stderr)
        return 2
    try:
        sys.stdout.write(run_hook(sys.stdin.read(), os.environ))
    except Exception:
        log("hook_failed")
        traceback.print_exc(file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
