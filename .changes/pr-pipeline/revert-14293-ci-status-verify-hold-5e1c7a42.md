---
bump: patch
---

### Fixed

- Backed out CI Status's pr-verify hold (#20019). Its report-status re-post path piped `gh api` into `merge-holds.mjs verify-state`, which read stdin with `readFileSync(0)` and failed with `EAGAIN` on the runner before the delayed response arrived, so the Report Verdict Status job failed on every already-judged head. CI Status, pr-verify, lift-verify-fail and rerun-ci-status return to their state before #20019.
