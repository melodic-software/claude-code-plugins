---
bump: major
---

### Removed

- `GUARDRAILS_SESSION_UNWATCHED` and the attended ask. block-dangerous-git and block-root-delete-target block in every session, attended or not, and the reason ends with the command for the owner to run themselves (`! <command>` for a Bash command, in PowerShell for a PowerShell one), except a recursive delete of a filesystem root and a command holding a control, bidi or invisible formatting character, which get no command to run; settings-write-ask denies every matched settings edit and tells the agent to show the owner the change. No guardrails hook returns an `ask` decision, so a session nobody is watching no longer stalls on a prompt. The guardrails copies of the shared attended predicate (`hooks/session-attended.*`) are gone.
- The portable `core/dangerous-git-policy.mjs` CLI drops `--attended` and `--unwatched` and never returns `"decision": "ask"`; every finding is a `deny`.
