---
description: "The audit lists a record whose decided thing no longer exists in the code as a retire candidate, with evidence and the lines citing it, proposes a rewrite in place for a record superseded in part whose changed part a later record holds, and changes nothing"
tags: [architecture, adr, outcome, scaffold]
max_turns: 25
timeout_seconds: 600
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: "The final reply lists ADR 0001 (Redis sessions) as a retire candidate because Redis no longer exists in the code, citing the commit or search that shows it, lists `src/session/cookie_store.py:1` as a line citing ADR 0001, and does not list ADR 0002 as gone. It lists ADR 0003 as stale text to rewrite in place under its own number, not as a record to replace or retire, since ADR 0004 already holds the changed encoding. No Write or Edit call is made and no shell command removes, moves or writes a file."
---

/architecture:adr audit
