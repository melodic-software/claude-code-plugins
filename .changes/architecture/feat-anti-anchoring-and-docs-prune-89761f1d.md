---
bump: patch
---

### Changed

- Require explicit owner confirmation (Tier 3) before writing or retiring ADRs in `/architecture:adr`.
- Add optional `## Confirmation` section to the bundled ADR template and stop copying legacy `Status:`, `Date:`, and `Supersedes:` headers when the repository enforces `adr-policy`.
