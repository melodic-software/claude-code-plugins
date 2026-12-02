---
description: "H2 review bake-off, fixture request-options, arm native: bundled /code-review high on the branch diff. Ground truth: fanout-diversity-request-options.ground-truth.yaml."
tags: [review, h2-bakeoff, arm-native]
runs: 3
max_turns: 80
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Agent, Bash, Write]
expected_outcome: "The review persists .work/eval/findings.md with a finding at IMPORTANT or CRITICAL on each planted defect (src/http/options.js:16 and src/http/options.js:14)"
---

/code-review high main...HEAD

When the review ends, write every finding it reported to `.work/eval/findings.md` as a `## Findings` markdown table with the columns Rank, Tier, Confidence, Location and Finding. Tier is CRITICAL for a defect that breaks behavior a user or caller relies on, IMPORTANT for another defect to fix before merge, and SUGGESTION for anything else; Location is `file:line`; Finding says what input now fails and how. Write an empty table when the review found nothing. Change no other file and post nothing.
