---
bump: patch
---

### Fixed

- **`/discipline:do-your-research` drops the 0.32.1 restatement of the skipped-ledger rule.** The sentence saying a `tiered` or `full` run under `light` or `off` still builds its inventory and ledger, each item marked `verification: skipped (<level>)`, is removed from the skill; the rule itself still lives in the shared `context/fan-out.md`. With that sentence in place, `full` runs dispatched no subagent in the post-merge suite (`dyr-fanout-full-every-item` `agent-dispatched` 0/5); without it, they did in the compare (3/3).
