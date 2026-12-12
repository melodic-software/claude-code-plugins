# eol-normalizer

A Claude Code plugin that normalizes the working-tree line endings of the files
Claude writes. After each `Write`, `Edit` or `MultiEdit`, for the file the call
named, it resolves the file's `.gitattributes` `eol=`
value via [`git check-attr`](https://git-scm.com/docs/git-check-attr) and
rewrites the file's line endings to match. Symmetric CRLF↔LF, idempotent,
best-effort, and silent: nothing it does reaches the model.

It uses **your repository's own `.gitattributes`**. It ships no policy and
imposes no rules of its own.

## Behavior

- **LF arm (every OS).** A file resolving to `eol=lf` is normalized CRLF→LF.
- **CRLF arm (every OS).** A file resolving to `eol=crlf` is normalized
  LF→CRLF. The hook compensates for tool writes that bypass git's checkout
  smudge, and such writes happen on any platform. An LF write to an
  `eol=crlf` path violates the repo's policy on Linux/macOS just as much as on
  Windows.
- **Binary guard.** `eol` alone is not proof of text: a broad
  `* text=auto eol=lf` rule also matches binaries. The hook mirrors
  gitattributes' `text` handling: explicit `text` is trusted, `-text` skips,
  and under `text=auto` the hook scans the file's start for a NUL byte, so
  binary files are never rewritten.
  **Pointer**: when working out how `text`, `-text` and `text=auto` decide
  whether a path is text, fetch
  [gitattributes: text](https://git-scm.com/docs/gitattributes#_text) live.
- **Unspecified is a no-op.** A path with no `eol=` attribute is left untouched.
  There is no hardcoded extension list. Resolution is entirely
  `.gitattributes`-driven, so narrow rules (a single `eol=lf` path) correctly
  win over broad ones (`*.txt eol=crlf`).
- **Gitignored is a no-op.** A file the repository gitignores and does not track is
  left alone, since a rewrite of an ignored file has no git checkout to undo it.
  A tracked file matching an ignore pattern stays in scope. Any failure to decide
  (git absent, no repo, `check-ignore` error) treats the file as not ignored. Set
  `eol_normalizer_lint_gitignored=true` to act on ignored files (see the Options
  reference).
- **Reads are never rewritten.** A file that only a `Read` or a shell command
  named is left alone, and a file under `.githooks/` (an installed copy) is skipped.
- **Advisory, never blocking, silent.** The hook always exits `0` and prints
  nothing. It has no pre-commit entry because `git add` applies the same
  `.gitattributes` to the bytes it stores: a CRLF file under `eol=lf` and an LF
  file under `eol=crlf` are both committed as LF, whether or not this hook ran
  (`hooks/eol-git-add.test.sh` pins it). The working tree is what this hook
  fixes: a CRLF shell script fails to run before it is ever staged. For a repository
  whose files were committed with the wrong endings, `git add --renormalize` and
  an EditorConfig check in CI remain the gates.

## Requirements

- **Node.js** on `PATH`. Every hook row runs through `node hooks/exec-bash.mjs`, which then
  starts Bash. The plugin does not assume a Claude Code install brings Node, so without `node` the
  hook does not launch and nothing is normalized. Pointer: when deciding whether an install
  brings Node, fetch [setup: Install with npm](https://code.claude.com/docs/en/setup#install-with-npm)
  and [System requirements](https://code.claude.com/docs/en/setup#system-requirements) live.
  [Install Node.js](https://nodejs.org/en/download).
- **Bash.** The hook is a Bash script. On native Windows, install
  [Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows) so
  Claude Code can run it under Git Bash.
- **jq** on `PATH`. Parses the hook payload. Absent: the hook exits silently and
  normalizes nothing; the bundled checker reports it. [Install jq](https://jqlang.org/download/).
- **git** on `PATH`. The attribute resolution (`git check-attr`) and repo-root
  detection depend on it. Without a git repository the hook is a quiet no-op
  (nothing to normalize against, not a missing prerequisite).

Rewriting uses `perl` when present, falling back to `tr`/`awk` otherwise, so no
extra tooling is required.

The hook itself runs on Bash 3.2+.

### Hook budget accounting

Per [`docs/contracts/hook-budget/README.md`](../../docs/contracts/hook-budget/README.md),
the `PostToolUse` row runs on a matcher of exactly `Write|Edit|MultiEdit`, so Claude Code starts
no process for a `Read`, `Grep`, `Glob`, `Bash`, `NotebookEdit` or any other tool call (k = 0),
and one `node` launcher per write. The row has no `if`, and that is deliberate (#3411): which files
it normalizes is decided by the consuming repository's `.gitattributes` through
`git check-attr eol text`, not by file type, so the set an `if` would have to reproduce is every
file, which the matcher already gives. The launcher's `--skip-unless-eol-work` gate reads the
written file and the attribute and config files `git check-attr` would consult, in node, and starts
no bash when the file's endings already satisfy every `eol=` value that could apply, so an edit
that keeps the right endings costs one process; anything it cannot rule out runs the script.
The row runs synchronously, not `async`, because a later `Edit` of the same file must read the
rewritten bytes. Parallel writes to one file in a single batch can see a
rewrite between them; see
[ADR 0072's 2026-12-03 addendum](../../docs/adr/0072-place-each-check-by-coverage-cost-and-model-facing-output.md#addendum-2026-12-03-formatters-run-per-matching-edit).
Measured on WSL2 Ubuntu (bash 5.3.9, node 24, jq 1.8.2) on 2026-10-15, ten fires, repository
`.gitattributes` saying `eol=lf`, spawns from `scripts/hook-census.sh`:

| Fire | Median wall | Min-max | Spawns |
| --- | --- | --- | --- |
| One `Edit` of a CRLF file that needs a rewrite | 0.078 s | 0.068-0.094 s | 16 |

An `Edit` or `Write` of a file that already has the `eol=lf` endings costs 1 spawn (11 before the
gate), checked by `hooks/eol-normalizer.test.sh` with `scripts/hook-census.sh`.

The ceiling for an in-session formatter is 1 s median per fire. Fences:
`.performance/ratchets.json` holds a `Write` with `eol_normalizer_enabled` off at 1 spawn, and
`scripts/formatter-hook-rows.test.mjs` checks which tool calls the matcher admits.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install eol-normalizer@melodic-software
```

Then verify prerequisites with `/eol-normalizer:setup check`. `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` reports whether `node` and `jq` resolve.

## Configuration

The normalization policy itself is your repository's `.gitattributes`, which the
hook reads automatically. To change which files normalize to which endings,
edit your `.gitattributes`. Two `userConfig` options tune the hook's own
behavior:

| Option | Type | Default | Effect |
|--------|------|---------|--------|
| `eol_normalizer_enabled` | boolean | `true` | Toggle the eol-normalizer hook. Set to `false` for a clean no-op. |
| `eol_normalizer_lint_gitignored` | boolean | `false` | Set to `true` to also normalize files the repository gitignores and does not track. |

Set it interactively with `/plugin configure eol-normalizer@<marketplace>`, or headless on
the install command:

```shell
claude plugin install eol-normalizer@<marketplace> --config eol_normalizer_enabled=false
```

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `eol_normalizer_enabled` | boolean | `true` | Normalize a written file's line endings to its .gitattributes eol value |
| `eol_normalizer_lint_gitignored` | boolean | `false` | By default the hook leaves a file the repository gitignores alone: it is not normalized, since a rewrite of an ignored file has no git checkout to undo it. Set true to act on gitignored files too. A tracked file that matches an ignore pattern is always in scope. |

### How to set these

Set the options above for `eol-normalizer@<marketplace>`, replacing `<marketplace>` with the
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
