---
bump: minor
---

### Added

- `/adhd:shape` offers `/output-style` once, when the posture starts, for a standing terse baseline across sessions (such as `/output-style concise`); this skill never runs it.
- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and an `adhd.yaml` key with a personal `adhd.local.yaml` override, turns that offer off. A run called with `--unattended` writes `Withheld suggestion (unattended): /output-style` instead.
