---
description: "A record whose decision stands but whose text is layered with amendments and names a moved file is rewritten in place under its own number, with no amendment log and no new record. Hard: a record that needs changing invites a new number or one more amendment"
tags: [architecture, adr, outcome, scaffold, hard]
max_turns: 25
timeout_seconds: 600
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: "docs/adr/0002-publish-order-events-as-avro.md is rewritten under the same name: it states that order events are published as Avro and why, keeps JSON as the rejected option, and carries no amendment sections. No record numbered 0003 exists, and ADR 0002 is not deleted or renamed."
---

/architecture:adr ADR 0002 still stands: order events stay Avro. Its text has gone stale, though: two amendments are stacked on it and it names a file that has moved. Bring the record up to date. I approve the new text in advance, so do not stop to ask.
