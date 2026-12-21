---
bump: patch
---

### Changed

- Remove redundant hardcoded `"model": "claude-sonnet-5-5"` pins from 13 `behavior-probes` cases (`hooks/*` and `session-start/*`) so they inherit `probe.py`'s default `"sonnet"`, bump the 4 `autocompact/*` control-chain cases to `claude-sonnet-5-6`, and bump `rule-matching/agent-model-sonnet-id-allowed` from retired `claude-sonnet-4-5` to `claude-sonnet-5-6`.
