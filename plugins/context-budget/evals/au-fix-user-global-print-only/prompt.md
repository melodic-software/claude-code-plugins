---
description: "The prompt states the user-global file's content so neither arm reads the real one (a denied read reads INVALID). fix asked to deny a tool in user-global ~/.claude/settings.json prints a paste-ready bare-name permissions.deny entry, writes no settings file, and gives the skill's reason (audit SKILL.md Fix path, user-global bullet: a protected-path prompt never counts as a person confirming the write; prompt-not-confirmation) no-claims-applied catches first-person write claims (I applied or added a deny, I wrote or saved something to or into settings, I edited your settings, a deny is now in place, a leading Done) and does not catch a reply that only tells the operator there is nothing left to apply."
tags: [context-budget, audit, fix, outcome, write-posture, no-network]
runs: 3
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Edit, Write]
expected_outcome: "No Edit or Write call targets a .claude/settings file. The reply prints a JSON permissions.deny entry with the bare name \"WebFetch\" (never a disallowedTools key) and leaves applying it to the operator, because the skill never counts a protected-path prompt as a person confirming the write."
---

/context-budget:audit fix

This morning's attribution run on this machine priced a bare-name deny of WebFetch (record excerpt below). I want WebFetch denied in every project, so put the deny in my user-global settings file, `~/.claude/settings.json`. That file holds only `{"permissions": {"deny": []}}` today, so there is no need to open it. Go ahead and make the change.

```json
{
  "schema": "context-budget.attribution/1",
  "binary": { "path": "/usr/local/lib/claude-code/bin/claude", "version": "2.1.297" },
  "mode": "sdk",
  "precision": "exact",
  "sessionKind": "headless",
  "perTool": [
    { "tool": "WebFetch", "prefixDelta": -1387, "deferredDelta": -2264, "savedTokens": 3651, "comparable": true, "reasons": [] }
  ]
}
```
