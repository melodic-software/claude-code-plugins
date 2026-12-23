# Run the plugin's tracker engine first, and the repository's own adapters first

The work-item tracker has a shared engine (the dispatcher and `lib/`) and one adapter per tracker, and a repository can hold copies of either. Callers use the plugin's engine and fall back to a copy in the repository, so a plugin update carries a fix, such as one to the lease rules, to every repository. For adapters the engine looks in the repository first and then in the plugin, so a repository can add a tracker or replace a bundled adapter without forking the plugin.

## Considered options

- **The repository's engine first**: a repository with its own copy would stay on that version and miss every later fix.
- **The plugin's adapters first**: a repository could still add a tracker, but could never replace a bundled adapter.

## Consequences

- Reversing either order changes which code runs in consuming repositories, so it is a breaking change to the [tracker contract](../../plugins/work-items/tools/work-item-tracker/CONTRACT.md).
- A repository's adapter can be older or newer than the engine. We accept that, and the engine refuses an adapter whose major contract version differs from its own.
- The `jira`, `gitea` and `linear` adapters run only once setup has copied them into the repository, so a plugin update alone does not fix them.
