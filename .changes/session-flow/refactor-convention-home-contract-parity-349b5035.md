---
bump: patch
---

### Fixed

- Align `convention_home.py` with the shared convention-home contract: fail
  closed on malformed regions (nested, unterminated, mixed, or multiple
  pointers across one or more regions) and invalid or empty pointers instead of
  falling back to `docs/conventions`, strip BOM on `@AGENTS.md` shims, and
  verify target directories resolve cleanly under the repository root.
