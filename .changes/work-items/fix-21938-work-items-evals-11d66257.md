---
bump: patch
---

### Fixed

- **The AI disclaimer default is stated where work-loop and attend-queue apply it.** Both skills now resolve `ai_disclaimer` through the repository layer, then the per-user value, defaulting to `false`, and attend-queue treats an answer it writes back as agent-written. work-loop names the `account-switch:` report line in its account-switch rule, and work names the fix-claim trust rule in its bug-path pointer.
- **Three eval cases grade the behavior the skills specify.** `wl-bot-reply-not-objection` supplies its label-provenance result, `wl-escalation-answer-not-objection` no longer fails a reply that names the escalation line only to negate it, and `wl-drain-complete-stops` asks for the standing-mode contrast it grades.
