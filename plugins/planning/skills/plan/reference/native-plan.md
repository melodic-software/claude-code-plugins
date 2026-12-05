# The built-in `/plan` command: verification record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is a four-part
record: the claim, the basis it rests on, the date it was checked, and the event that makes it
worth checking again.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `plan` is a built-in command described as "Turn on plan mode or view the plan", argument `[open\|<description>]`, no alias | A literal string search of the installed 2.1.337 binary for the `plan` command's description and argument hint (the probe `/harness-ops:inventory` runs, read by hand) | 2026-12-05 | A release renames or removes `plan`, or changes its description or argument |
| The commands reference documents only the `/plan [description]` form, not `open`; this skill offers `/plan` only to enter plan mode | The `/plan` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |  |  |
| It is user-invocable and not model-invocable, and it is not gated behind a setting | The `/harness-ops:inventory` extraction of the installed 2.1.284 binary (`builtin_commands.plan`): `user_invocable: true`, `model_invocable: false`, `gated: false` | 2026-09-29 | A release changes its invocability or adds a gate |
| `/plan` enters plan mode from the prompt and can take a task description; what the description does is read live | The `/plan` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |  |  |

## Why the verdict is complementary

`/plan` switches the session into plan mode, a read-only permission mode, or shows the session
plan. It runs no stress-test, assesses no blast radius, and persists no PLAN.md for a cleared
session. This skill is the planning discipline and works inside or outside plan mode, so the skill
offers `/plan` for safe exploration while it plans rather than replacing it.
