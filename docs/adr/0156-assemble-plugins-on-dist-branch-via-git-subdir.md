# Keep shared plugin code once on `main`, and publish complete plugins from an append-only `dist` branch

An installed plugin sees only its own directory, so it must carry any shared code it uses. Keeping generated copies on `main` meant over 1,500 duplicated files and touched every consuming plugin whenever shared code changed. Shared files now live once on `main`, and release automation assembles complete plugins onto an append-only `dist` branch that the marketplace pins through [`git-subdir` sources](https://code.claude.com/docs/en/plugins/marketplace-reference#git-subdir-plugin-source).

## Considered options

- **Generated copies on `main`, checked in CI**: the earlier approach, dropped for its churn and merge-conflict cost.
- **A shared dependency plugin**: Claude Code installs [declared dependencies](https://code.claude.com/docs/en/plugins/dependencies), but documents no way to locate another plugin's install path; reopen if it does.
- **Symlinks inside the marketplace**: Git for Windows disables symlinks by default, and Claude Code [skips symlinks targeting outside the marketplace](https://code.claude.com/docs/en/plugins/host-marketplace#share-files-within-a-marketplace-with-symlinks).
- **One release archive per plugin**: duplicates shared files across over 90 archives on every release without git object sharing.

## Consequences

- `dist` is never force-pushed because marketplace entries pin its commits; tests and local use assemble plugins first.
- Claude Code [cannot read `plugin.json`](https://code.claude.com/docs/en/plugins/marketplace-reference#display-fields) from `git-subdir` before install, so marketplace entries repeat display metadata.
- Shared-file edits need no [changelog fragment](0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md); releases auto-bump changed plugins (including rollbacks).
- Marketplace entries keep default `strict: true` (omitted), use no `renames`, `command` or `headersHelper`, and are not listed in `claude-community`; review checks this. An `archive` entry needs a `sha256` pin, which `scripts/validate-plugin-contracts.mjs` enforces.
