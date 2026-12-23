---
bump: patch
---

### Changed

- Share one key check, one egress-floor rule and one HTTP retry rule across the voice scripts, and load `asyncio` only for OpenAI Realtime calls. Options and output are unchanged.
