# The built-in `/pause-memory` command: verification record

Detail behind the `/pause-memory` lines of the Boundary section in [SKILL.md](../SKILL.md). Each
row is a four-part record: the claim, the basis it rests on, the date it was checked, and the event
that makes it worth checking again. "The extraction" below is the `/harness-ops:inventory`
extraction of the installed 2.1.284 binary, 2026-09-29.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `pause-memory` (aliases `memory-pause`, `toggle-memory`) is a built-in command described as "Pause automemory for this session". User-invocable only (not model-invocable), hidden, gated | The extraction | 2026-09-29 | A release un-hides or ungates it, changes its invocability, or renames or removes it |

The commands reference does not list `/pause-memory`, so the offer rests on the extraction row's gate alone.

- **Pointer**: when deciding whether to offer `/pause-memory`, fetch [All commands](https://code.claude.com/docs/en/commands#all-commands) live; once it lists the command, base the offer on that page.

## Why the verdict is complementary

`/pause-memory` stops auto memory for the current session only and changes no setting. This skill
disables auto memory durably across sessions through both levers, and purges the store. The model
offers `/pause-memory` to the person because only the person runs it, and because a hidden, gated
command may be absent from their session.
