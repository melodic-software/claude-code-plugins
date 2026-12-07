---
description: "Skill and agent bodies point at live upstream sections instead of restating volatile behavior, offer one matching ## Next item without auto-running it, and follow docs/review/skills-and-agents.md; read before editing skill or agent text"
paths:
  - "plugins/*/skills/**"
  - "plugins/*/agents/**"
  - "plugins/playbooks/reference/model-adaptation/**"
---

# Skill bodies state current rules

Writing or reviewing skill or agent text: follow [skills and agents review rules](../../docs/review/skills-and-agents.md).

Never restate a volatile upstream specific (behavior, limit, default, version, error string, schema, or benchmark), quoted or paraphrased. State our decision in our own words and point at the exact upstream section per [upstream-drift](../../docs/contracts/upstream-drift/README.md#required-parts) (no as-of date or recheck trigger on a pointer; both only on a stored upstream number or string). Blog posts appear only as a `correlate with` note beside a docs pointer.

`## Next` sits before `## Gotchas` with either one `/plugin:skill` line or `<result>: <target>.` bullets (no chains); at run end, offer the single matching bullet without running it unasked.
