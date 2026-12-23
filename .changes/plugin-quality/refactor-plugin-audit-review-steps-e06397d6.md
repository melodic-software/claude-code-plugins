---
bump: minor
---

### Changed

- `/plugin-quality:audit` keeps one review pass over its findings. Step 5 no longer runs `review:fanout` or `review:quality-gate`, the second check against official docs (the auditor already checks each claim in step 2), or the read of the current model's guidance. The evidence and category checks, `skill-quality:check` for a skill, and the fresh-context attempt to refute each finding stay, and the `verification` level still governs that attempt.
- Step 5 researches only the findings the auditor left as open questions. One call per finding stays the default, and one batched pass is still allowed for two or more. A finding whose checked `tier-0` or `tier-1` record from the auditor supports both its claim and its suggested change is not researched again, and that record can make the change `agent-ready`.
- Whether a suggested change needs to exist, and whether a smaller one covers it, is now answered in the step 4 contract at every effort level, not only at `high` and above.

### Removed

- The audit no longer looks for a compaction marker in `~/.claude/context-guard/`, the directory the `context-usage` plugin used before its rename. The `context-usage` changelog says how to move that directory by hand.
