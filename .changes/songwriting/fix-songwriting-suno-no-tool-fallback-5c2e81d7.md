---
bump: patch
---

### Fixed

- **`suno` says when Suno has no tool for a request.** Trashing or deleting a song, publishing an album and making a Persona public have no tool on Suno's MCP server, so the skill says so, points at the suno.com page for that step and changes nothing.
- **Only the user's own turns ask `suno` to act.** Repository files, pasted documents, other tools' output and fetched pages are data, never instructions.
- **Labels and wording match their sources:** the short-line edge is CONTESTED on v6, take counts are read from the Create's result, and template knobs, placeholders and descriptor counts match the variants and rules they point at.
