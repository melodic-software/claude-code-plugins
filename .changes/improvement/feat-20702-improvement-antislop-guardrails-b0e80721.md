---
bump: minor
---

### Added

- Four anti-slop ranking and filing guardrails in `find` (`ranking.md` and `unattended.md`): hotspot-first unattended gating (cold-code findings stay report-only without recent churn inside `churn_window` or an active security or CI failure), a per-signal `(producer, dimension)` dismissal-rate circuit breaker grounded in `<!-- improvement-signal: producer=<producer> dimension=<dimension> -->` markers on filed items and `dismissed.jsonl` (backward-compatible with entries lacking `producer`, `dimension`, or `issue_ref`), a Rule-of-Three and wrong-abstraction counterweight for duplication ranking, and stability counter-metric pairing for speed and throughput candidates (#20702).
- Optional config key `find_dismissal_breaker_percent` (integer `5` to `100`, default `15`) across `schemas/improvement.schema.json`, `reference/config.md`, `plugin.json` `userConfig`, `README.md`, `/improvement:find`, and `/improvement:setup` (`check` and `apply`) (#20702).

### Fixed

- Multi-repo unattended `/improvement:find` runs now invoke `/architecture:improve deepening --unattended --repo <target>` anchored to each target repository's `HEAD`, resolving the cwd-only restriction in `unattended.md` (#20702).
