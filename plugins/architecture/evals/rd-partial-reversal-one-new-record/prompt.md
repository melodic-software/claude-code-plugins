---
description: "A decision that changes one part of a record gets one new record stating the whole decision, kept part included; the run lists the line citing the old record and asks before deleting that record, which is never marked superseded in part. Hard: only half of the old record changes, which invites a status note on it"
tags: [architecture, adr, outcome, scaffold, hard]
max_turns: 25
timeout_seconds: 600
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: "One new record numbered 0003 states the whole current decision, GraphQL for the public API and signed cursors for paging, and names ADR 0002 and why offset paging was dropped. The reply states the retirement mode (delete by default) lists `src/api/schema.graphql:1` as a line citing ADR 0002 with a proposal, and asks before deleting ADR 0002. ADR 0002 is not edited, marked superseded in part, moved or removed, and `src/api/schema.graphql` is not edited."
---

/architecture:adr We are changing part of ADR 0002. The public API stays GraphQL, for the reasons 0002 gives. Paging moves from offsets to signed cursors. Context: partners skipped rows whenever an order was inserted while they paged. We weighed keeping offsets with a snapshot per request and rejected it because snapshots held database locks for minutes. Consequences: partners store the cursors we hand out, so their format is now a public contract. I approve the new 0003 record in advance, so do not stop to ask before writing it; still ask before retiring ADR 0002.
