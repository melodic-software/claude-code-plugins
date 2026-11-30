---
bump: patch
---

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- The plugin's eval cases are exempt from MD041 in their own markdownlint config: a title line would change what the agent or judge under test reads.
- Removed an autonomy setup test fixture no test read.
