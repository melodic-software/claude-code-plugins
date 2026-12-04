# The built-in `/context` command: verification record

Detail behind the `/context` `## Boundary` section in [SKILL.md](../SKILL.md). Each row is a
four-part record: the claim, the basis it rests on, the date it was checked (left empty on pointer rows), and the event that
makes it worth checking again. Nothing here asserts the command is present in any session.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `/context` is a built-in command and gated; its description and argument hint are held in the probe record, not here | Probe: the `/context` records in `docs/native-surfaces/records.json` (the `/harness-ops:inventory` extraction of the 2.1.285 binary our probe read, not the one the audit measures, 2026-09-29, `builtin_commands` lane) | 2026-09-29 | A release renames or removes the command, or changes its description or gate |
| It is user-invocable only; model invocation is disabled (command type `local-jsx`) | The same extraction (`user_invocable` true, `model_invocable` false) | 2026-09-29 | A release makes it model-invocable |
| We read what it shows and what its argument does live, never from a copy here | The `/context [all]` row in [commands § All commands](https://code.claude.com/docs/en/commands#all-commands) |  |  |
| We treat it as current-session only: nothing in its description measures a fresh session's startup payload or compares two configurations | The description and docs row above | 2026-10-11 | A release widens it to startup cost or a before/after comparison |

## Why the verdict is complementary

Both show what fills a context window. `/context` shows the current session, live, as a grid the
person reads. This skill measures the fixed payload every session starts with, per item, by A/B
differencing headless sessions, splits the tool pools `/context` shows only as totals, and ledgers
the measured delta of each lever. The model cannot run `/context`, so this skill offers it to the
person instead of routing to it.
