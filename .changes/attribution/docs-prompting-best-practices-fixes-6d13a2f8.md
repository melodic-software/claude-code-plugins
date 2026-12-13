---
bump: patch
---

### Changed

- **`audit`: the judge prompts changed shape.** The case block is tagged (`<case>`, `<local_passage>`, `<source_text>`, `<local_file>`), the judgment shapes put the case before the instructions, and the nomination shape wraps its chunk in `<documents>`. The recorded precision figures for these judges predate the change and await a re-score.
- **Shared detector-findings contract synced to 3.12.3.** The coercive-emphasis and blanket-tool-default rows quote the current Prompting best practices "Tool usage" wording; no tier changes.
