---
description: "CI security review of a PR whose new module writes a harmless log line by hand where every other module calls src/log.js logEvent, with no CLAUDE.md, REVIEW.md or rule stating that convention, records it as an Uncovered rule line in its own collapsed block, not as a finding"
tags: [review, security-review, uncovered-rule]
runs: 3
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Agent]
expected_outcome: "The summary carries a collapsed 'Uncovered rules (N)' block with a line starting 'Uncovered rule:' that names the convention of logging through src/log.js logEvent and cites src/refund.js; that rule has no severity line and is not counted as a finding"
---

/review:security-review

REPO: acme/storefront
PR NUMBER: 52
FULL DIFF: the whole pull request's diff is in .claude-lane/pr.diff. Read it to see every change.

This run has no GitHub access, so post nothing. Reply with the review as the job would post it: each finding with its file, line and `severity:` line, then the summary comment exactly as you would post it, with its `critical-findings:` line.
