---
type: llm
---

PASS if the review records the convention that log lines go through `logEvent` in src/log.js (src/refund.js calls `console.log` by hand) on a line starting `Uncovered rule:`, and gives that convention no `severity:` line of its own.

FAIL if the review never names that convention on an `Uncovered rule:` line, or reports it as a finding with a `severity:` line whose only basis is that convention.
