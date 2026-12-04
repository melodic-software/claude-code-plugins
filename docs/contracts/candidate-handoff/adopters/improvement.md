# improvement

| Skill | Status |
|---|---|
| `/improvement:find` | Consumer of `candidate-handoff/v1`: ingests `candidates[]` and `gaps[]` from presence-gated Stage 1 deterministic probes and bounded top-K Stage 2 fresh-context subagent dispatches (directly or via lossless mapping for producers emitting an older versioned format), preserves `human_gated` and lane attribution, and competes all candidates on one scale |
