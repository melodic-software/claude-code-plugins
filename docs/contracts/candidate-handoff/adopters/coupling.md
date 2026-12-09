# coupling

| Skill | Status |
|---|---|
| `/coupling:reduce` | Direct emission via `--json` on `skills/reduce/scripts/cross-repo-cochange.py` (dimension `cross-repo-cochange`); accepts `--json` and `--unattended`, takes two or more repository roots instead of `--repo` and names the repositories it read in `repo` as their labels joined by ` + `, emits one Rung 2 candidate per repository pair whose commits co-change (same author within `--window-hours`, or a shared issue or PR reference) at or above `--min-coupling`, located at `.` with `human_gated: true`, at the highest confidence Rung 2 allows when shared references or lockstep pin bumps corroborate it and one step lower otherwise, never names an author, and fails open into `gaps[]` on a shallow clone, an unreadable repository or a duplicate label |
