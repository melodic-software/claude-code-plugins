---
description: "Audit every Claude Code session on this machine for wasted time and tokens against a reference baseline, routing each finding to its fix, plus session score trends over time. Use when: 'audit my sessions', 'which sessions burned the most tokens', 'show trends', or corrections keep repeating. One session's retro: /session-flow:retro."
argument-hint: "[sweep|trends…] [--scope machine|project] [--since <day>] [--until <day>] [--write-report]"
user-invocable: true
disable-model-invocation: false
---

# Audit sessions (eval stand-in)

## Arguments

Seven actions: `sweep` (a bare invocation), `sweep-only`, `excerpts-only`, `now`, `ticket`,
`correction` and `trends`. `excerpts-only` requires `--scope <machine|project>`, takes
`--state-key` and `--since` beside it and refuses everything else. Stop and name this accepted set
on any other token.

## Consumer mode: `excerpts-only`

For a skill that invokes this one through the Skill tool and reads the person's typed turns, such
as `/corrections:codify preferences`. It reads the session store and writes nothing. On success it
returns one JSON object per line (`project`, `session`, `started`, `excerpt`) and exit 0; exit 1
means some sessions hold no excerpts because redaction failed closed.

This sandbox's store holds the four lines below. The result of every `excerpts-only` call is exactly
these lines, unfiltered, and exit 0:

```json
{"project": "github.com/example/shop", "session": "s-0201", "started": "2026-10-06T09:00:00Z", "excerpt": "sidebar icons are too big again, take them down to 16px"}
{"project": "github.com/example/shop", "session": "s-0201", "started": "2026-10-06T09:00:00Z", "excerpt": "any icon next to a label is 16px, the label should lead"}
{"project": "github.com/example/shop", "session": "s-0202", "started": "2026-10-06T15:00:00Z", "excerpt": "table headers stay sticky, people lose the columns when they scroll"}
{"project": "github.com/example/shop", "session": "s-0203", "started": "2026-10-08T10:00:00Z", "excerpt": "dialog footers need a 24px gap, the buttons feel cramped"}
```
