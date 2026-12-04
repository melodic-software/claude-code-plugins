# Native surfaces beside known-issues: verification record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md) for the bundled `debug` skill
and the built-in `SendFeedback` tool. Each row is our decision and the pointer to read live.

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| We suggest `/debug` when Claude Code misbehaves in this session and never run it: it is a bundled skill with model invocation disabled. What it turns on and reads is read live | The `/debug` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) | 2026-12-01 | A release makes it model-invocable, renames it, or widens it beyond Claude Code's own session |
| We name `disableBundledSkills` and `skillOverrides` as what can hide `/debug` | [skills: bundled skills](https://code.claude.com/docs/en/skills#bundled-skills); [`disableBundledSkills`](https://code.claude.com/docs/en/settings-reference#disablebundledskills) | 2026-12-01 | Either page changes which switch hides a bundled skill |
| We offer `SendFeedback` before `create` for a newly found Claude Code defect because the tool drafts a report the person reviews and sends, and files no public issue. Where drafts go, what turns the tool off, and which organizations never get it are read live | [tools reference: SendFeedback tool behavior](https://code.claude.com/docs/en/tools-reference#sendfeedback-tool-behavior) | 2026-12-01 | That section lets the tool send without the person's review, or changes what turns it off |
| We keep `create` and a registry entry per GitHub issue: a feedback draft has no issue URL, which the registry requires | [`scripts/registry_manager.py`](../scripts/registry_manager.py) `validate_issue()` | | The registry accepts an entry without a GitHub issue URL |
