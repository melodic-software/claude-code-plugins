# Assemble plugins on an append-only dist branch via git-subdir

Supersedes
[ADR 0154](0154-share-code-between-plugins-as-generated-copies-of-one-source.md)
and amends
[ADR 0048](0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md).

Checking generated copies of shared `lib/` files into every carrying plugin on
`main` inflates diffs across 90+ plugins, invalidates the merge queue on
shared-helper edits, and forces manual `.changes/` fragment storms whenever a
shared file changes.

Instead, `main` holds only canonical shared files (`lib/`), per-plugin source
files (`plugins/<name>/`), and a declarative bundle manifest
(`scripts/plugin-bundles.txt`). Release automation assembles self-contained
plugin trees onto an append-only `dist` branch and points
`.claude-plugin/marketplace.json` entries at `dist` via Claude Code's
`git-subdir` source. Local development and CI materialize the same assembled
layout on demand into gitignored `.dist/plugins/<name>/` using
`scripts/assemble-plugins.sh`.

## Invariants

These constraints follow Claude Code's documented `git-subdir` marketplace
behavior ([host a marketplace][host-marketplace],
[marketplace reference][marketplace-reference]):

- **Full HTTPS URL in `git-subdir`**: every entry pins
  `"url": "https://github.com/melodic-software/claude-code-plugins.git"`, never
  owner/repo shorthand (which attempts SSH first and fails inside `/plugin`
  sessions without an SSH key).
- **Append-only `dist` branch**: `dist` is never force-pushed (enforced both by
  a repository ruleset blocking non-fast-forward updates and by
  `dist-publisher.ts` refusing force flags), so pinned commit SHAs stay
  reachable and rollbacks do not break.
- **Pre-install metadata projection**: Claude Code cannot read `plugin.json`
  inside a `git-subdir` source before install, so `marketplace-projector.ts`
  projects `description`, `displayName` (when set), `author`, `homepage`,
  `repository`, `license`, `keywords`, `version`, `category`, and `tags` into
  every `marketplace.json` entry.
- **`plugin.json#version` precedence**: during `claude plugin update`,
  `plugin.json#version` takes precedence over commit `sha`, so rollbacks and
  shared-file updates always publish a new distinct version rather than moving
  `sha` alone.
- **Release-time auto-patch on changed assembled output** (amending ADR 0048):
  editing canonical `lib/` files requires no `.changes/` fragments on pull
  requests. At release time, `tree-digest.ts` computes deterministic per-plugin
  SHA-256 tree digests (excluding `plugin.json#version` and `CHANGELOG.md`)
  against prior `dist`. Explicit `.changes/` bumps win; plugins whose assembled
  output changed without an explicit fragment receive an automatic `+0.0.1`
  patch bump citing the changed canonical paths; unchanged plugins keep their
  prior `version` and `sha`.
- **Gitignored `.dist/` for local dev and CI**: `scripts/assemble-plugins.sh`
  copies plugin source and mapped canonical files into `.dist/plugins/<name>/`
  with executable bits preserved and zero symlinks, giving identical layout
  across Linux, macOS, and Windows for `claude --plugin-dir` and CI test suites.

## Considered options

- **Checked-in generated copies on `main` (ADR 0154)**: keeps `main`
  self-contained without a build step, but maintains 1,500+ generated files in
  git history and forces manual patch fragments across every carrying plugin on
  every `lib/` edit.
- **Symlinks inside the marketplace**: Git for Windows does not create symlinks
  by default, and local-path plugin installs skip them.
- **Per-plugin GitHub Release `.zip` archives**: multiplies release asset
  clutter across 96+ plugins per release and introduces archive-level SHA churn
  instead of git object deduplication.
- **GraphQL `createCommitOnBranch` for `dist`**: base64-encoding 96+ assembled
  plugins in a single GraphQL mutation exceeds payload limits; `dist` pushes
  directly via `git push` under `PLUGIN_RELEASE_APP` while the small
  `release/plugins` PR to `main` keeps the signed GraphQL commit flow.

## Consequences

- `main` carries zero generated shared-file copies once cutover completes, and
  pull requests editing `lib/` touch only canonical files.
- Local development and CI test lanes assemble `.dist/plugins/<name>/` before
  running plugin suites or `claude --plugin-dir`.
- Only `PLUGIN_RELEASE_APP` may advance `refs/heads/dist`, and non-fast-forward
  updates remain blocked permanently.

[host-marketplace]: https://code.claude.com/docs/en/plugins/host-marketplace
[marketplace-reference]: https://code.claude.com/docs/en/plugins/marketplace-reference
