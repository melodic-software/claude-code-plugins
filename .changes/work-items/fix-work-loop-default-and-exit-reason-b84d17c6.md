---
bump: patch
---

### Fixed

- **`work-loop`: the interactive stop-mode default and the single-pass exit reason are in the skill body.**
  Runs that never opened `reference/invocation-argv.md` left the stop mode unresolved on an interactive
  launch, and reported `--single-pass` itself as what ended a run. `SKILL.md` now says that an interactive
  launch without `--drain` or `--standing` runs `standing`, names the headless launches (`-p`, `--bg`,
  scheduled), and lists the four conditions that end a single pass.
