# go-format

A Claude Code plugin that formats Go files with
[goimports](https://pkg.go.dev/golang.org/x/tools/cmd/goimports) in two places: after each Claude Code
`Write` or `Edit` of a `.go` file, and again at git pre-commit for every author. Both run
`goimports -format-only`: `gofmt` formatting plus import grouping and ordering. No import is
added or removed, since that is a lint fix, not formatting. A file goimports cannot parse is the
only failure, and the pre-commit entry reports it.

Formatting and linting are separate concerns. The plugin ships a format adapter (goimports) and
no lint adapter, so its hooks run nothing for Go linting. A repository that lints Go records its
linter as `lint-cmd` in `docs/conventions/ecosystems/go.yaml` (`/toolchain:setup apply go`), and
`/toolchain:lint` or `/toolchain:check` runs it on request. The hooks never run a record's
command.

## Behavior

- **One rewrite per edit, silent.** `PostToolUse` handlers on `Write|Edit` run after a `Write` or
  `Edit` of a `.go` file and run the goimports adapter on it (`git-hooks/adapters.sh`, through
  the vendored `lib/git-hooks/resolve-tool.sh`). They print nothing and exit `0`: no
  finding and no notice goes to Claude or the user. A file that `Read` named is never rewritten,
  and a file `goimports` cannot parse is left as it is.
  - The two handlers' `if` fields, `Edit(//**/*.go)` and `Write(//**/*.go)`, keep Claude Code from
    starting a process for any other tool call, and start at most one for a matching edit. The
    `//**/` prefix matches the file at any path, inside or outside the working directory.
  - Parallel edits to one file in a single batch can now see a rewrite between them; see
    [ADR 0072's 2026-12-03 addendum](../../docs/adr/0072-place-each-check-by-coverage-cost-and-model-facing-output.md#addendum-2026-12-03-formatters-run-per-matching-edit).
  - **Pointer**: when deciding what an `if` pattern matches, fetch
    [hooks: filter by tool name and arguments with the `if` field](https://code.claude.com/docs/en/hooks-guide#filter-by-tool-name-and-arguments-with-the-if-field) live.
- **No consumer-config opt-in gate.** Unlike the sibling formatter plugin `python-format`, this
  plugin needs no repository configuration to run on a `.go` file.
  `goimports`' own docs describe it as "a replacement for your editor's gofmt-on-save hook" and it
  has no meaningful config-divergence axis when left unconfigured. Running it does not impose a
  style choice a repo hasn't made, the same reasoning that makes `gofmt` itself safe to run
  unconditionally.
- **Skips generated files.** A file whose leading comment/blank-line block carries Go's
  generated-code marker is left untouched, in the session and at commit. This includes files
  where a copyright/license header (a `//` or `/* */` block) precedes the marker, common for
  `addlicense`/`goheader` output. The plugin applies this guard itself. For the marker's exact
  form, see
  [go command: Generate Go files by processing source](https://pkg.go.dev/cmd/go#hdr-Generate_Go_files_by_processing_source).
- **Leaves gitignored files alone.** By default a `.go` file the repository gitignores is not
  rewritten in the session, since a rewrite of an ignored file has no git checkout to undo it. A
  tracked file that matches an ignore pattern stays in scope. Set `go_format_lint_gitignored=true`
  to act on gitignored files too. Files under `.githooks/` (installed copies) are always skipped.
- **Groups local imports using your module's own path.** When a `go` toolchain is on `PATH`, both
  places resolve the file's own module path (`go list -m`) and pass it as goimports' `-local`
  grouping prefix, so your package's own internal imports stay in their own group instead of being
  collapsed into the third-party group, without adding any new consumer config. Falls back to
  goimports' plain default grouping when `go` is absent or the file isn't in a resolvable module.
- **Opt-in end-of-turn check.** With `go_format_end_of_turn` set to `true`, a `Stop` row parses
  the Go files changed since the last commit (untracked files included) and rewrites nothing. It
  runs in the background (`asyncRewake`), so the turn ends without waiting for it; a file
  `goimports` cannot parse wakes Claude with the parse error. Off by default.

## Git pre-commit entry

The plugin ships one git-hook entry, `format` (`git-hooks/entries.json`), which rewrites. It
replaces the earlier `goimports-format` entry: `setup check` reports an installed
`goimports-format` copy as superseded, `apply install-git-hooks` retires it, and a decline of
`goimports-format` carries to `format`. There is no `lint` entry, because the plugin ships no
lint adapter. At commit the entry refuses a partly staged Go file untouched, runs the goimports
adapter over the staged `.go` files, re-stages what changed, and blocks the commit only when `goimports` itself
fails, which it does for a file it cannot parse. Each failure prints as
`<path>:<line>: <message>`; a file that does not parse blocks wherever the error sits. It reaches
every author, not only Claude, once `/go-format:setup apply install-git-hooks [scope=local|shared]`
registers it with the repository's hook manager (lefthook, husky or plain git hooks). Local scope
stays in this clone; shared scope commits the copy under `.githooks/go-format/`.
`/go-format:setup check` reports drift, and the SessionStart probe prints one line when the entry
is missing, stale or edited.

When `goimports` is missing, the entry follows the check-placement convention: an agent commit
fails with the install command, a person gets a one-line notice, and
`git -c checks.skipmissing=goimports commit ...` skips it with a printed line.

## Requirements

- **Bash.** The hook is a Bash script. On native Windows, install
  [Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows) so
  Claude Code can run it under Git Bash.
- **Node.js** on `PATH`. Every hook row launches through `node hooks/exec-bash.mjs`. Without
  node the hooks do not start and nothing is enforced.
- **jq** on `PATH`. The session hook reads the file path with it. Absent: the row does nothing.
  [Install jq](https://jqlang.org/download/).
- **goimports** on `PATH`. It is never downloaded on the fly; if it is not present, the session
  hook skips the file, and the SessionStart probe reports the gap. For how to install it, see
  [goimports: Overview](https://pkg.go.dev/golang.org/x/tools/cmd/goimports#pkg-overview).
- **`go` on `PATH` (optional).** Used only to resolve the `-local` grouping
  prefix (`go list -m`). Absent: `goimports` still formats and orders imports, just
  without the `-local` grouping (its plain default behavior).

A `SessionStart` probe reports a missing `goimports` wherever the plugin is enabled and
`go_format_enabled` is not `false`, including a repository with no `.go` files, and names
its bundled checker. It installs nothing.

### Hook budget accounting

Per [`docs/contracts/hook-budget/README.md`](../../docs/contracts/hook-budget/README.md),
the `PostToolUse` handlers are not always-on: a tool call that is not a `Write` or `Edit` of a
`.go` file fails their `if` and starts no process (k = 0). Measured on WSL2 Ubuntu (bash 5.3.9,
goimports 0.52.0, go 1.27.2, node 24) on 2026-10-15, when the formatter ran from a batch row, with
the row launched as `hooks.json` registered it, ten fires per case; spawns are from
`scripts/hook-census.sh`:

| Batch | Median wall | Min-max | Spawns |
| --- | --- | --- | --- |
| No `.go` in the payload | 0.042 s | 0.040-0.050 s | 1 (0 now: the `if` fails) |
| A `Read` of a `.go` file, nothing to rewrite | 0.052 s | 0.043-0.063 s | 6 (0 now: the `if` fails) |
| One `Edit` of a `.go` file that needs a rewrite | 0.129 s | 0.111-0.166 s | 24 |

Spawn counts after the switch to the shared resolver (`scripts/hook-census.sh`, 2026-11-17,
same host, goimports 0.52.0, go 1.27.4): one batch editing two files of one module costs 30
spawns, down from 34, because `go list -m` now runs once per directory instead of once per file.
The ceiling for an in-session formatter is 1 s median per fire. The pre-commit entry on one
staged `.go` file that needs a rewrite takes a median 0.078 s (0.068-0.083 s). Fences:
`.performance/ratchets.json` holds a `.go` edit with `go_format_enabled` off at 1 spawn, and the
Stop row with `go_format_end_of_turn` off (its default) at 1 spawn;
`scripts/formatter-hook-rows.test.mjs` checks which tool calls each handler's `if` admits.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install go-format@melodic-software
```

Then verify prerequisites with `/go-format:setup check`.

## Configuration

There are no rules to configure. `goimports` runs with no consumer
configuration to read. Three `userConfig` options tune the hooks themselves:

| Option | Default | Effect |
| -------- | --------- | -------- |
| `go_format_enabled` | `true` | Kill switch. Set `false` for a clean no-op. |
| `go_format_lint_gitignored` | `false` | Set `true` to also act on files the repository gitignores. |
| `go_format_end_of_turn` | `false` | Set `true` to parse the uncommitted Go files in the background when a turn ends; a file `goimports` cannot parse wakes Claude with the error. Nothing is rewritten. |

Set it interactively with `/plugin configure go-format@<marketplace>`, or headless on the
install command:

```shell
claude plugin install go-format@<marketplace> --config go_format_enabled=false
```

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `go_format_enabled` | boolean | `true` | After each batch of tool calls, format the Go files it wrote with goimports (formatting and import ordering only) |
| `go_format_lint_gitignored` | boolean | `false` | By default the hook leaves a file the repository gitignores alone: it is not rewritten, since a rewrite of an ignored file has no git checkout to undo it. Set true to act on gitignored files too. A tracked file that matches an ignore pattern is always in scope. |
| `go_format_end_of_turn` | boolean | `false` | At the end of each turn, run goimports in the background over the Go files changed since the last commit; a file it cannot parse wakes Claude with the error. The turn does not wait for it. Nothing is rewritten. Off by default. |

### How to set these

Set the options above for `go-format@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## License

MIT (SPDX-License-Identifier: MIT).
