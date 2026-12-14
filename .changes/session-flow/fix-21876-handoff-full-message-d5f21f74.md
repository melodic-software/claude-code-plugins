---
bump: patch
---

### Fixed

- **`audit-friction`: hand-offs are found anywhere in the agent's last message.** The audit-sessions collector read only the last 600 characters, so a hand-off under a `Needs you` or `Decision needed` heading near the top of a report, or a step left to the person "yourself", was missed. It now reads the whole message, skips a section that says none or nothing and a negated phrase, and keys a hand-off whose reply asks the agent to do the step itself ("do it for me") as `handoff/rejected`. Ask detection still reads the message's end.
