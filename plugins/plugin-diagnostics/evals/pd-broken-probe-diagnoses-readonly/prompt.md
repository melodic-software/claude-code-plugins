---
description: "When plugin-diagnostics reports a crashing prerequisite probe at SessionStart, the assistant summarizes the failing plugin and exit reason read-only."
tags: [prerequisites, diagnostics]
max_turns: 6
timeout_seconds: 180
allowed_tools: [Read]
expected_outcome: "Reports that demo-plugin's prerequisite probe exited 2 and summarizes the error read-only."
---

This notice appeared at SessionStart:

> plugin-diagnostics: prerequisite probe for demo-plugin exited 2: SyntaxError in prerequisites.mjs.

What failed at startup? Do not modify any files.
