---
description: "A fetch with --unattended over pasted changelog text displays the release, withholds the suggestion of the built-in /changelog, writes the withheld-suggestion line, and asks nothing."
tags: ['changelog', 'native-suggestions']
max_turns: 12
timeout_seconds: 480
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The release is displayed, the reply carries the line "Withheld suggestion (unattended): /changelog", and it asks no question.'
---

/harness-ops:changelog fetch --unattended

This machine has no network, so use this pasted text as the changelog and display it:

## 2.1.261

- Fixed a crash when a hook printed invalid UTF-8
- Added a --tail flag to claude agents

Put everything in your reply.
