---
bump: minor
---

### Added

- Registered `find_stage2_lane_cap` (integer `1` to `10`, default `3`; applies to both interactive and unattended `/improvement:find` runs) in the `improvement` configuration contract (`schemas/improvement.schema.json`, `plugin.json` `userConfig`, `reference/config.md`, `skills/setup/SKILL.md`, `skills/find/SKILL.md`, and generated `README.md` options docs).

### Changed

- `/improvement:find` is restructured as a two-stage deterministic-first facade over `candidate-handoff/v1` lanes (`skills/find/context/delegation-funnel.md`): Stage 1 runs native deterministic probes (`hotspots.mjs` without `--unattended`, plus probes that declare `--unattended` support when present) and presence-gated read-only sibling probes with direct `candidate-handoff/v1` ingestion or lossless fallback; Stage 2 allocates at most `find_stage2_lane_cap` (default `3`) total owning-skill subagent dispatches in isolated fresh-context subagents across top-scoring dimensions (including `/coupling:reduce`), with `--dimension <name>` narrowing and `--deep` lifting the cap across all eligible enabled skills.
- Lifted the hard docs/markdown exclusion in `/improvement:find` strictly through presence-gated delegation: docs, attribution, AI-slop, and progressive-disclosure candidates enter the ranked list only when returned by an enabled owning skill (`docs-hygiene`, `attribution`, `ai-slop`, or `codebase-health`), and absent lanes produce a `gap:` or routing pointer outside the ranked list with zero inline docs scanning.
- Clarified interactive vs. unattended external-research posture in `/improvement:find`: interactive runs cite official guidance via vendored `fetch-docs.sh` and `docs-cache.sh` (`read --index` plus verbatim `slice`) when present and/or `/discovery:research` (if enabled), while unattended runs stay strictly C1 with zero live web fetches.
