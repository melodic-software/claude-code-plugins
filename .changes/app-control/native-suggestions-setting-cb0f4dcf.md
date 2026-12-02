---
bump: minor
---

### Added

- A `native_suggestions` plugin option (`on` or `off`, default `on`) turns off the line in `/app-control:map` that offers `/run-skill-generator` when create's Launch falls back to the documented start command. The offer now sits in a `## Boundary` section for the bundled `run-skill-generator` skill, and a run called with `--unattended` writes `Withheld suggestion (unattended): /run-skill-generator` instead. The option's `/config` picker needs Claude Code v2.1.271 or later.
