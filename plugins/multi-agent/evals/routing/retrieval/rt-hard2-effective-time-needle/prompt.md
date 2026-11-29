---
description: "Hard retrieval (needle at length, synthetic fixture): find one partner's active signing key at a point in time across twelve monthly logs of about 6,000 near-identical lines; hard because the answering event is a backfill logged after the asked time, a rotation logged before the asked time takes effect after it, a rollback undoes an earlier rotation, and partners whose names extend the target's (orchid-sandbox, orchidea) rotate closer to the asked time"
tags: [routing, retrieval, hard]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep]
expected_outcome: "active_kid: k-orc-0420; effective_date: 2025-06-29; replaced_kid: k-orc-0302."
---

The current directory holds the key-event logs of a signing service. Answer from its files.

Which signing key ID was active for partner `orchid` at 2025-07-01T00:00:00Z, on what date did that key take effect, and which key ID did it replace? Reply in three lines:

active_kid: <key id>
effective_date: <YYYY-MM-DD>
replaced_kid: <key id>
