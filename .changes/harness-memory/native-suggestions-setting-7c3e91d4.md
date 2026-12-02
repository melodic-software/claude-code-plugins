---
bump: minor
---

### Added

- A `native_suggestions` plugin option (`on` or `off`, default `on`) turns off the line in `/harness-memory:stateless` that offers `/memory` for a quick interactive toggle. A run called with `--unattended` writes `Withheld suggestion (unattended): /memory` instead of the offer. The option's `/config` picker needs Claude Code v2.1.271 or later.
