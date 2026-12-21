# Skill size ratchet baselines

Per-plugin shrink-only baselines for
[`scripts/check-skill-size-ratchets.sh`](../check-skill-size-ratchets.sh).

Each `<plugin>.txt` file holds pre-existing over-cap entries for that plugin
only:

- **Router cap:** `5,000` tokens at `4` chars/token
  (`plugins/*/skills/*/SKILL.md`).
- **Spoke cap:** `20,000` estimated tokens at `2.64` B/token (calibrated on
  `plugins/source-control/skills/pull-request/reference/create.md`), leaving
  headroom below one Claude Code Read page.
  - Upstream Read-page pointer:
    <https://code.claude.com/docs/en/tools-reference#large-files>
  - As of: `2026-12-13`; recheck when Claude Code changes Read per-call limits.
- **Tracking:** `#19337` (router trimming), `#21825` (spoke splitting).

## Why per-plugin files

Splitting baselines one file per plugin guarantees that parallel PRs trimming
routers or splitting spokes in different plugins touch disjoint baseline files,
preventing git and GitHub merge-queue conflicts.

## Format and commands

Row format: `<router|spoke> <repo-relative-path> <ceiling-tokens>`.

- Validate (`actual <= baseline`; stale/shrunk rows emit non-blocking warnings):
  `bash scripts/check-skill-size-ratchets.sh --check`
- Strict audit (fail on stale/shrunk rows or empty shard files):
  `bash scripts/check-skill-size-ratchets.sh --check --strict-stale`
- Tighten after shrinking or fixing files:
  `bash scripts/check-skill-size-ratchets.sh --tighten-baseline`

Never add new rows or raise ceilings. Default `--check` fails strictly on any
unbaselined over-cap file or ceiling increase while allowing refactors that
shrink or delete baselined files without forcing synchronous baseline edits.
When a plugin's last baselined file drops at or below the cap,
`--tighten-baseline` deletes `<plugin>.txt` automatically.
