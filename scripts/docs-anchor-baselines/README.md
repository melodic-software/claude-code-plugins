# Docs-anchor baselines

Per-plugin shrink-only baselines for the docs-anchor check in
[`scripts/validate-plugin-contracts.mjs`](../validate-plugin-contracts.mjs).

Each `<plugin>.txt` file holds pre-existing skill and agent files in that plugin
that linked a docs page without a `#<section>` anchor
(`docs/review/skills-and-agents.md`). Non-plugin entries, if any, live in
`_global.txt`.

## Why per-plugin files

Splitting baselines one file per plugin guarantees that parallel PRs editing or
splitting skills in different plugins touch disjoint baseline files, preventing
git and GitHub merge-queue conflicts.

## Format and commands

Row format: `<repo-relative-path> <line-count>`.

- Default validation (`actual <= baseline`; lowered or cleared rows emit
  non-blocking `advisory:` lines without failing CI):
  `node scripts/validate-plugin-contracts.mjs`
- Strict stale audit (fails on stale rows or empty shard files):
  `node scripts/validate-plugin-contracts.mjs --strict-stale`
- Tighten after anchoring links or deleting files:
  `node scripts/validate-plugin-contracts.mjs --tighten-docs-anchor-baseline`

Never add new rows or raise counts to quiet an advisory: link the section
instead. When a plugin's last baselined file reaches `0`,
`--tighten-docs-anchor-baseline` deletes `<plugin>.txt` automatically.
