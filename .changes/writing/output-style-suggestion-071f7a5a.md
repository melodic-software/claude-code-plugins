---
bump: minor
---

### Added

- A bare `/writing:be-concise` now ends by suggesting `/output-style` for a standing terse baseline, leaving the style to the person; the skill never runs the command itself. A run called with `--unattended` writes `Withheld suggestion (unattended): /output-style` instead.
- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `writing.yaml` key, turns that suggestion off. The option's `/config` picker needs Claude Code v2.1.271 or later.
