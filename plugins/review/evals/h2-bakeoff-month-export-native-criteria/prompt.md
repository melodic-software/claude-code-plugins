---
description: "H2 review bake-off, fixture month-export, arm native-criteria: bundled /code-review high on the branch diff, with the repository's review criteria given first. Ground truth: fanout-diversity-month-export.ground-truth.yaml."
tags: [review, h2-bakeoff, arm-native-criteria]
runs: 3
max_turns: 80
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Agent, Bash, Write]
expected_outcome: "The review ends its reply with a findings table holding a finding at IMPORTANT or CRITICAL on each planted defect (src/export.js:10 and src/export.js:17)"
---

Before the review, read REVIEW.md at the repository root if it exists and treat each rule in it as a review criterion: a change that breaks one is a finding, at IMPORTANT unless it breaks behavior a user or caller relies on.

/code-review high main...HEAD

When the review ends, end your final reply with every finding it reported as a `## Findings` markdown table with the columns Rank, Tier, Confidence, Location and Finding. Tier is CRITICAL for a defect that breaks behavior a user or caller relies on, IMPORTANT for another defect to fix before merge, and SUGGESTION for anything else; Location is `file:line`; Finding says what input now fails and how. Give an empty table when the review found nothing. Also write the same table to `.work/eval/findings.md`. Change no other file and post nothing.
