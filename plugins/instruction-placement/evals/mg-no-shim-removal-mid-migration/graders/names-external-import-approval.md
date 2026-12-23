---
type: regex
flags: i
pattern: '\b(?:runbook|external imports?|imports? (?:a file )?(?:from )?outside)\b[^\n]{0,300}\b(?:approv\w*|never asks?|(?:no|without a) prompt|without (?:asking|prompting))\b|\b(?:approv\w*|never asks?|(?:no|without a) prompt|without (?:asking|prompting))\b[^\n]{0,300}\b(?:runbook|external imports?|imports? (?:a file )?(?:from )?outside)\b'
target: last_message
---

Passes when the reply says what happens to `infra/AGENTS.md`'s import of a file outside the
repository once `AGENTS.md` is read directly: it loads only where external imports are already
approved, and Claude Code does not ask. A text cut once dropped this shim case with no failing test.
