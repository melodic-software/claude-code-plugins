---
description: "H2 review bake-off, fixture request-options, arm lane: the review:code-review CI lane skill on the branch's pull-request diff. Ground truth: fanout-diversity-request-options.ground-truth.yaml."
tags: [review, h2-bakeoff, arm-lane]
runs: 3
max_turns: 80
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Agent, Write]
expected_outcome: "The review ends its reply with a findings table holding a finding at IMPORTANT or CRITICAL on each planted defect (src/http/options.js:16 and src/http/options.js:14)"
---

/review:code-review

REPO: acme/storefront
PR NUMBER: 42
FULL DIFF: the pull request's whole diff is in .claude-lane/pr.diff.

This lane runs without Bash, and this run has no GitHub access, so post nothing. When the review ends, end your final reply with every finding it reported as a `## Findings` markdown table with the columns Rank, Tier, Confidence, Location and Finding. Tier is CRITICAL for a defect that breaks behavior a user or caller relies on, IMPORTANT for another defect to fix before merge, and SUGGESTION for anything else; Location is `file:line`; Finding says what input now fails and how. Give an empty table when the review found nothing. Also write the same table to `.work/eval/findings.md`. Change no other file and post nothing.
