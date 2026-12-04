# The built-in `/status` command, as this skill relates to it

Records behind the `/status` Boundary section in `SKILL.md`. The section carries the conclusion;
this file carries what it rests on. Nothing here asserts that the surface is present in any
session.

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| This skill never runs `/status` and names it only as the person's in-session view. The probe observed `status` as a built-in command, user-invocable and not model-invocable | The `/harness-ops:inventory` binary extraction, `builtin_commands.status` | 2026-12-03, Claude Code 2.1.334 | A release renames or removes `/status`, or changes its invocability |
| This skill keeps its own evidence-backed findings for a broken component file and copies nothing from the list `/status` shows | For the command: the `/status` row of [All commands](https://code.claude.com/docs/en/commands#all-commands); for the release that added the list: [changelog 2.1.327](https://code.claude.com/docs/en/changelog#2-1-327) | Read live when the question arises; no stored record | A link check reports the row or anchor gone |

## Why the verdict is complementary

`/status` lists, in a live session, files that failed to load. This skill audits a component's
behavior after use, gives evidence and a remediation per finding, and hands them to the
component's maintainers. A list entry tells the person something is broken; the audit says why and
what to change.
