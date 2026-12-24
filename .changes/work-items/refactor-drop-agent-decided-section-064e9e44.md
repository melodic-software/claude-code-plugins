---
bump: major
---

### Removed

- **Breaking:** `/work-items:morning-brief` no longer has an Agent-decided section, and its script no
  longer accepts `--agent-decided-json`. Nothing applies the `agent-decided` label any more, so the
  section was always empty. The brief now has 10 sections, so the header's unreadable count reads
  `N of 10`. An `agent-decided-at` file left in the plugin data directory is unused and can be deleted.
