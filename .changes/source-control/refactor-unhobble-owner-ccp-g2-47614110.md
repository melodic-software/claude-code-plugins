---
bump: minor
---

### Changed

- The finding-extractor subagent in `review-discipline.md` §2 is now offered when a comment's findings would crowd the main context, not required at 3 findings; the ledger shape and the `babysit-readiness-gate.sh` rows-versus-findings gate still enforce per-finding decomposition.
- CI fixes in `pull-request` monitor §3.2 research official docs only when the cause is not evident from the log and the code; the three-source consensus requirement is gone, and the max-3-iteration cap and confidence escalation stay.
- D4.5, D5 and D7 writes use their own exit status and response body as evidence, with no read-back; D4.6's tracker-item lookup and D6's pushed-commit reachability check stay.
- `babysit-prs` iterations end with a per-PR outcome report (gate verdict line verbatim, merge gate field, blockers) written to `<working-notes>/babysit-report.md` instead of a ticked evidence checklist; `--checklist` on the readiness gate stays as an opt-in.

### Removed

- The `babysit-prs` loop's "one finding at a time" rule, which contradicted the one-push-per-wave order in §5.1.4.
