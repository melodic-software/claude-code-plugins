---
bump: minor
---

### Added

- `/speech:setup check` and the narrate prerequisite check report the openai backend's configured model as OpenAI's `/v1/models/<id>` reports it, when `OPENAI_API_KEY` is set: PASS when served with no shutdown date, WARN naming the date when one is set (or when OpenAI cannot be reached), and FAIL when OpenAI no longer serves it or its `shutdown_date` has passed, each pointing at OpenAI's deprecations page. Without a key the row is INFO and nothing is sent.
