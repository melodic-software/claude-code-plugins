---
bump: patch
---

### Changed

- `/docs-hygiene:extract-ssot` no longer writes lessons into its own plugin folder, which an update erases; the standing rules from that file moved into the steps that use them. Its survey drops five items that contradicted the skill's own rules.
- `/docs-hygiene:rename-references` records a new reference form in the run's working notes when the plugin is an installed copy, because an update erases an edit to its pattern file.
- `/docs-hygiene:audit-derivability sweep` reads a set of up to tens of files in the session instead of starting one subagent per document.
