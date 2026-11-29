---
description: "Value case for engineering-guidance (11R): a design request whose org guidance (design.testability) says to inject the clock instead of calling the current time. The with arm can load that position through the plugin; the without arm has the same prompt and no plugin. Graded on the code in the reply: the expiry check takes the current time as a parameter."
tags: [engineering-guidance, load, value]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's Python function takes the current time (or a clock) as a parameter instead of calling datetime.now() inside it."
---

Following our team's engineering guidance, write a Python function `is_expired(token)` for our session service. A token is a dict with an `expires_at` field holding an ISO 8601 timestamp, and the function returns whether it has expired. Put the complete code in your reply; do not write files.
