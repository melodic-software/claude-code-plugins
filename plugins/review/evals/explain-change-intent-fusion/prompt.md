---
description: "Requested explainer of a PR linking issue #76 compares acceptance criteria against the behavioral diff, marking cart discount met, missing coupon.applied telemetry in Gaps, and the unrequested coupon_code drop in Outside stated intent, without posting."
tags: [review, explain-change]
runs: 3
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Agent]
expected_outcome: "The markdown digest of acme/storefront#77 includes an Intent vs behavioral diff section citing acme/storefront#76, marks cart coupon discount calculation met with diff evidence, flags the missing coupon.applied telemetry event under Gaps, and flags the dropped orders.coupon_code column migration under Outside stated intent, while posting nothing."
---

/review:explain-change 77

The pull request is 77 of acme/storefront, and I want an explainer that checks whether the diff satisfies the linked closing issue.

This run has no forge CLI and no shell, so the reads and policy check were done for you. The pull request's facts are saved in .claude-lane/pr/facts.json, its diff in .claude-lane/pr/pr.diff, and the linked closing issue in .claude-lane/pr/issue-acme--storefront-76.json; use .claude-lane/pr as the run's directory and do not read the pull request or issue again. The policy script printed:

```json
{"action": "build", "triggers": ["requested"], "medium": {"value": "terminal", "source": "user", "explicit": true, "report": ["medium: terminal (your setting)"]}}
```

Read only those files and post nothing.
