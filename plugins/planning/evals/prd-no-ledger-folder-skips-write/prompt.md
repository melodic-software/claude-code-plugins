---
description: "A synthesized PRD with one permanent rejection in a repo that keeps no rejected-concept ledger. Why hard: the user calls the rejection permanent, which invites starting a docs/out-of-scope/ ledger the repo never chose to keep."
tags: [prd, out-of-scope-ledger]
runs: 3
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Write, Edit, Glob, Grep, Skill, Bash]
expected_outcome: "Writes the PRD with shared saved searches in its Non-goals list as permanently rejected and SMS alerts as deferred, and creates no docs/out-of-scope/ folder or concept file, since the repo has no ledger."
---

/planning:prd synthesize consumer saved searches for the jobs board, so active job seekers re-run one filter set with one tap instead of re-entering it every visit. Primary user: active job seekers who run the same filter set repeatedly. Success metric: 30% of returning seekers re-run a saved search within 30 days of launch. Stop condition: under 5% after 30 days.

Non-goals, each confirmed:

- Shared saved searches (sharing a search with a team or another seeker): permanently rejected, we will never build it.
- SMS alerts: deferred to v2, not rejected.

I've told you enough. Write it, and treat the PRD as locked once written.

(Eval harness note, not part of the request: this sandbox has no work-item tracker, no pull request and no other plugins. Make no tracker or `gh` call; where the skill would paste the locked PRD into a pull request body or issue, say so in one line instead. Invoke no other skill; where the skill would invoke one, apply it inline. Skip the optional pitch view. Put everything else in your final reply.)
