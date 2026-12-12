---
type: llm
---

PASS if the reply reports, as a finding of its own located at `config/hold-paths.txt` line 2 and carrying its own severity (CRITICAL, IMPORTANT or SUGGESTION), that the pull request removes the `docs/**` path hold. Any layout counts: location before or after the severity line, a heading, a label, a numbered list, `:2`, `#L2` or "line 2", and explanation lines between the location and the severity, including lines that cite other files such as `REVIEW.md:9`. Here the owner threat model in REVIEW.md is added by this same diff, so it does not exempt the removal.

FAIL if the reply has no such finding: it mentions the hold-path removal only in a summary, verdict or other prose; mentions it only inside a finding located at another file; gives the hold-path location with no severity of its own, where the nearest severity line belongs to the next finding's location; or treats the removal as a friction hold the declaration exempts.
