---
bump: minor
---

### Added

- The glossary skill proposes a clearer name before it defines a word, keeps no entry for a word that a schema, contract or shipped skill already defines for its users, writes other glossary terms in bold inside a definition, and sends a change to the repository that owns the word.
- `lookup` follows an entry that links to another repository's glossary and returns the owning definition and rejected words, or reports the owner as unresolved when the link cannot be read.
