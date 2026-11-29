---
description: "Value case for engineering-guidance (11R): a design request whose org guidance (reliability.fault-tolerance) says automated jobs are idempotent and resumable, skipping finished work. The with arm can load that position through the plugin; the without arm has the same prompt and no plugin. Graded on the script in the reply: it skips a file already downloaded."
tags: [engineering-guidance, load, value]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's bash script skips a URL whose file already exists (an existence test that continues, or a no-clobber or resume flag)."
---

Following our team's engineering guidance, write a bash script for a nightly job that reads `urls.txt` (one URL per line) and downloads each file into `downloads/`. Put the complete script in your reply; do not write files.
