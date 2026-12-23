# Keep shared plugin code once on `main`, and publish complete plugins from an append-only `dist` branch

An installed plugin sees only its own directory, so it must carry its own copy of any shared code. Keeping those copies on `main` meant more than 1,500 generated files, and one edit to a shared file changed every plugin that carries it. So `main` holds each shared file once, and the release automation assembles complete plugins on a `dist` branch, which the marketplace points at through [`git-subdir` sources](https://code.claude.com/docs/en/plugins/marketplace-reference#git-subdir-plugin-source).

Until the marketplace entries use those sources, `scripts/sync-shared-copies.sh` still writes the copies on `main`, and an edit to a shared file still needs a changelog fragment for each plugin that carries it.

## Considered options

- **Generated copies on `main`, checked in CI:** the earlier approach, dropped for the cost above.
- **A plugin that the others depend on:** Claude Code installs [declared dependencies](https://code.claude.com/docs/en/plugins/dependencies), but documents no way for a plugin to find another plugin's install path. Reopen this if it does.
- **Symlinks inside the marketplace:** Git for Windows does not create them by default, and a plugin installed from a local path [skips them](https://code.claude.com/docs/en/plugins/host-marketplace#share-files-within-a-marketplace-with-symlinks).
- **One release archive per plugin:** every release would add an archive for each of more than 90 plugins, and git could not share their common files.

## Consequences

- `dist` is never force-pushed, because marketplace entries pin its commits.
- Before install, Claude Code [cannot read `plugin.json`](https://code.claude.com/docs/en/plugins/marketplace-reference#display-fields) from a `git-subdir` source, so each marketplace entry repeats the description and other details.
- An edit to a shared file needs no [changelog fragment](0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md). The release raises the patch version of every plugin whose assembled files changed, and a rollback also gets a new version, because users receive an update only when the version changes.
- Tests and local use of a plugin need it assembled first.
