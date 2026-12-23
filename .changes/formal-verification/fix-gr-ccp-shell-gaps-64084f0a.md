---
bump: patch
---

### Fixed

- The `/formal-verification:chart` launcher and the `/formal-verification:setup` check no longer accept a Node build without TypeScript support, which stopped with `ERR_UNKNOWN_FILE_EXTENSION`. The launcher uses Bun or Deno instead when one is on PATH, and otherwise names what is missing.
