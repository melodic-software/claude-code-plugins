# Run the plugin's tracker engine first, and the repository's own adapters first

The work-item tracker has a shared engine (dispatcher and `lib/`) and per-tracker adapters, either of which a repository can copy locally. Callers resolve the plugin's engine first and fall back to a repository copy so plugin updates carry engine fixes (such as lease rules) to every repository. For adapters, the engine checks the repository first and then the plugin so a repository can add a tracker or replace a bundled adapter without forking the plugin.

## Considered options

- **Repository engine first:** a repository with its own copy stays pinned and misses every later fix.
- **Plugin adapters first:** a repository can add a tracker but can never replace a bundled adapter.

## Consequences

- Reversing either order breaks the [tracker contract](../../plugins/work-items/tools/work-item-tracker/CONTRACT.md).
- Adapter and engine versions may diverge; the engine refuses any adapter whose major contract version differs.
- `jira`, `gitea`, and `linear` adapters run only after setup copies them into the repository, so plugin updates alone do not update them.

## Confirmation

Consumer-first adapter lookup order is verified by [`work-item-tracker.test.sh`](../../plugins/work-items/tools/work-item-tracker/work-item-tracker.test.sh).
