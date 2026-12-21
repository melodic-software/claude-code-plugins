# Spoke heading-cite baselines

Per-plugin shrink-only baselines for
[`scripts/check-spoke-heading-cites.sh`](../check-spoke-heading-cites.sh).

Each `<plugin>.txt` file records pre-existing broken spoke citations to
`SKILL.md` headings and anchors for that plugin only.

## Why per-plugin files and non-blocking stale warnings

- **Per-plugin isolation:** Parallel PRs fixing broken citations in different
  plugins touch disjoint `<plugin>.txt` files, avoiding cross-plugin
  merge-queue conflicts.
- **Non-blocking stale warnings:** Default `--check` fails strictly (exit `1`)
  on any new broken citation or count increase, while emitting a non-blocking
  warning (exit `0`) when a baselined file now has fewer or zero broken
  citations. This prevents sibling PRs touching overlapping headings/spokes
  from breaking each other's CI strictly because a citation is already fixed.

## Format and commands

Row format: `<spoke-path> <count>`.

- Validate (fail on regressions, warn on stale entries):
  `bash scripts/check-spoke-heading-cites.sh --check`
- Validate strictly (also fail on stale entries):
  `bash scripts/check-spoke-heading-cites.sh --check --strict-stale`
- Tighten after fixing citations:
  `bash scripts/check-spoke-heading-cites.sh --tighten-baseline`

Never add new rows or raise counts. When a plugin's last baselined spoke
reaches `0` broken citations, `--tighten-baseline` deletes `<plugin>.txt`
automatically.
