---
bump: minor
---

### Added

- Deterministic HTML/Markdown leaderboard table parser (`skills/route/scripts/parse-board` and `skills/route/scripts/lib/board-parser.mjs`) with unit tests, run automatically by `fetch-boards` to emit `<page>.parsed.json` structured rows alongside each fetched page.

### Changed

- `board-reader` now reads the deterministic `.parsed.json` table output first and falls back to LLM parsing of raw page markup only on parse miss or schema changes.
