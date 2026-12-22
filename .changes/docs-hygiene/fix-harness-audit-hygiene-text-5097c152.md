---
bump: patch
---

### Changed

- `/docs-hygiene:extract-ssot` no longer writes lessons into its own plugin folder, which an update erases; the standing rules from that file moved into the steps that use them. Its survey drops five items that contradicted the skill's own rules.
- `/docs-hygiene:rename-references` no longer edits its own pattern file.
- `/docs-hygiene:audit-derivability` judges a small set of docs in the session instead of one subagent per doc.
