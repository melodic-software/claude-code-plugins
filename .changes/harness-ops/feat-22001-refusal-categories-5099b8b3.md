---
bump: minor
---

### Added

- **`observability` reports refusals by category.** The scope report gains a "Refusals by category" table over every documented `stop_details.category` value (`cyber`, `cryptanalysis`, `bio`, `frontier_llm`, `reasoning_extraction`, `general_harms`, `null`), read from session transcripts, where the API's category arrives as sent; a value outside that list reads `uncategorized`. An OTEL query over Claude Code's `api_refusal` event also counts a categorized refusal sent without its category as `withheld` and counts server-side fallback hops apart; the report reads which categories that event carries from the [monitoring page](https://code.claude.com/docs/en/monitoring-usage#api-refusal-event).
