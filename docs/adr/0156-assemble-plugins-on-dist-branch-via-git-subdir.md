# Keep shared plugin code once on `main`, and publish complete plugins from an append-only `dist` branch

Installed plugins see only their own directory and must carry shared code. Committing generated
copies on `main` duplicated over 1,500 files and touched every consumer on shared edits. Shared
files now live once on `main`, and release automation assembles complete plugins onto an
append-only `dist` branch pinned via [`git-subdir` sources](https://code.claude.com/docs/en/plugins/marketplace-reference#git-subdir-plugin-source).

## Considered options

- **Committed generated copies on `main`:** dropped for churn and merge-conflict cost.
- **Shared dependency plugin:** Claude Code [dependencies](https://code.claude.com/docs/en/plugins/dependencies)
  expose no install-path lookup; reopen if added.
- **Symlinks:** disabled by default on Windows and [skipped outside marketplace](https://code.claude.com/docs/en/plugins/host-marketplace#share-files-within-a-marketplace-with-symlinks).
- **Per-plugin release archives:** duplicate shared files across 90+ archives without git object sharing.

## Consequences

- `dist` is never force-pushed; tests and local runs assemble plugins first.
- Marketplace entries repeat display metadata (`git-subdir` [cannot read `plugin.json`](https://code.claude.com/docs/en/plugins/marketplace-reference#display-fields) pre-install), keep default `strict: true` (omitted), use no `renames`, `command`, or `headersHelper`, and are not listed in `claude-community` (review checks this); `archive` entries require `sha256` pins.
- Shared-file edits need no [changelog fragment](0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md); releases auto-bump affected plugins.

## Confirmation

Enforced by [`assemble-plugins.test.sh`](../../scripts/assemble-plugins.test.sh) and
[`validate-plugin-contracts.mjs`](../../scripts/validate-plugin-contracts.mjs).
