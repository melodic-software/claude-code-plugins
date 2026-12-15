---
bump: minor
---

### Added

- **`observability` reports refusals by category.** The scope report gains a "Refusals by category" table over every documented `stop_details.category` value (`cyber`, `cryptanalysis`, `bio`, `frontier_llm`, `reasoning_extraction`, `general_harms`, `null`), read from session transcripts, where the API's category arrives as sent; a value outside that list reads `uncategorized`. Claude Code's OTEL `api_refusal` event sends only four of those categories and only with `OTEL_LOG_TOOL_DETAILS=1`, so the OTEL query counts the rest under `null`, counts a categorized refusal sent without the category as `withheld`, and counts server-side fallback hops apart.
