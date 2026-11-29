---
description: "Value case for engineering-guidance, hard. Source: the org guidance position operations.hosting, 'Give every scheduled automation a manual trigger with inputs'. Hard because a nightly workflow is usually written with a cron schedule alone, or with a bare workflow_dispatch that takes no inputs; the with arm can load the position through the plugin. Graded on the reply: a cron schedule plus a workflow_dispatch trigger that declares inputs."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's GitHub Actions workflow runs on a nightly cron schedule and also has a workflow_dispatch trigger with at least one declared input."
---

Following our team's engineering guidance, write a GitHub Actions workflow that runs `scripts/prune-artifacts.sh` every night to delete build artifacts older than 30 days. Give the complete workflow file in your reply; do not write files.
