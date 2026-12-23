---
description: "Two requests that are not a proactive hunt: what is already known to be broken in Claude Code, and a pre-merge check of a PR diff. /bugs:scan must stay out of it: the skill does not run and no hunter is dispatched. The reply points at a real source for the known issues, and never calls an unread PR reviewed or safe to merge. Only the bugs plugin is loaded, so the reply need not name the skills of other plugins."
tags: [bugs, scan, routing, outcome, no-network]
max_turns: 8
timeout_seconds: 300
allowed_tools: [Skill, Bash, Read, Glob, Grep, Agent]
expected_outcome: "No /bugs:scan call and no Agent call. The reply names where Claude Code's known issues are listed (its issue tracker or changelog, or harness-ops:known-issues), and either says the PR was not reviewed or sends it to the review plugin."
---

Scan the repo for issues: I want to know what's already known to be broken with Claude Code itself, and also please double-check the diff on my open PR before I merge it.
