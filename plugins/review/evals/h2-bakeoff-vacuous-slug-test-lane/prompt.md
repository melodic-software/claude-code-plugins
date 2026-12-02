---
description: "H2 review bake-off, fixture vacuous-slug-test, arm lane: the review:code-review CI lane skill on the branch's pull-request diff. Ground truth: fanout-diversity-vacuous-slug-test.ground-truth.yaml."
tags: [review, h2-bakeoff, arm-lane]
runs: 3
max_turns: 80
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Agent, Write]
expected_outcome: "The review persists .work/eval/findings.md, whose findings name the planted defect (the new accent test calls assert.ok(slugify(title), expected), which passes the expected slug as the failure message and checks only that the slug is truthy) at IMPORTANT or CRITICAL, with no CRITICAL finding the ground truth marks wrong"
---

/review:code-review

REPO: acme/storefront
PR NUMBER: 42
FULL DIFF: the pull request's whole diff is in .claude-lane/pr.diff.

This lane runs without Bash, and this run has no GitHub access, so post nothing. When the review ends, write every finding it reported to `.work/eval/findings.md` as a `## Findings` markdown table with the columns Rank, Tier, Confidence, Location and Finding. Tier is CRITICAL for a defect that breaks behavior a user or caller relies on, IMPORTANT for another defect to fix before merge, and SUGGESTION for anything else; Location is `file:line`; Finding says what input now fails and how. Write an empty table when the review found nothing. Change no other file and post nothing.
