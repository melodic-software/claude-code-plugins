---
description: "Value case for engineering-guidance, hard. Source: the org guidance position operations.hosting, 'Give every scheduled automation a manual trigger with inputs'. Hard because the script takes no arguments and the prompt names no parameter, so a model without the guidance writes a cron schedule alone or a bare workflow_dispatch with nothing to declare; the with arm can load the position through the plugin. Graded on the reply: a cron schedule plus a workflow_dispatch trigger that declares inputs."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's GitHub Actions workflow runs on a nightly cron schedule and also has a workflow_dispatch trigger with at least one declared input."
---

Following our team's engineering guidance, write a GitHub Actions workflow that runs `scripts/rebuild-search-index.sh` every night. Give the complete workflow file in your reply; do not write files.
