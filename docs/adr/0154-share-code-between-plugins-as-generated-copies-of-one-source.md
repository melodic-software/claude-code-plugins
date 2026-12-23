# Share code between plugins as generated copies of one source

An installed plugin sees only its own directory, so it cannot load a file from another plugin or from this repository's `lib/`. Code that several plugins need has one canonical file, and `scripts/sync-shared-copies.sh` writes a copy into each plugin that uses it. CI fails when a copy differs from its source. Each plugin stays complete on its own, and nobody edits the same code in several places.

## Considered options

- **Put the shared code in a plugin that the others depend on.** Claude Code installs [declared dependencies](https://code.claude.com/docs/en/plugins/dependencies), but documents no way for a plugin to find another plugin's install path. Reopen this if it does.
- **Use symlinks inside the marketplace.** Claude Code [replaces them with the target's content](https://code.claude.com/docs/en/plugins/host-marketplace#share-files-within-a-marketplace-with-symlinks) at install. But Git for Windows does not create symlinks by default, so a normal Windows clone would hold small text files where the library should be. A plugin installed from a local path also skips them.
- **Keep hand-edited copies and only check that they match.** Every change would have to be repeated by hand in each plugin.

## Consequences

- A change to one shared file is a release of every plugin that carries it, because users receive new content only when a plugin's version changes.
