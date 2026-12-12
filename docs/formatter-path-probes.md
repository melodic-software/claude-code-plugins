# Formatter / lint hook PATH probes

Inventory of PostToolUse hooks that resolve a formatter or linter binary, and how they
degrade when the probe misses. Cloud / managed sessions are the failure class: hook
processes inherit **Claude Code's own environment** (hooks reference), not the interactive
shell's profile, so an nvm-provisioned global install the Bash tool can see is invisible to
every `command -v` probe here (#2732; precedent #811).

**Dispatch completeness is a prerequisite of this checklist.** If no `PostToolUse` hook
completes, these probes never run and files land unformatted with no skip notice. That is a
host or harness dispatch failure, not a PATH miss, and
[#3549](https://github.com/melodic-software/claude-code-plugins/issues/3549) carries it.

**Claim:** "no `PostToolUse` hook completes" is not a general property of Claude Code 2.1.x:
Linux 2.1.258 completes the two-line probe and a real `spelling` `PostToolUse` with a full
plugin fleet. **Basis:** the 2026-09-06 triage probe on #3549 (both `pre-` and `post-` lines
present, isolated `CLAUDE_CONFIG_DIR` and real `~/.claude`). **As of:** 2026-09-28.
**Recheck:** the Windows `claude --debug` result on #3549. Until it names a cause, do not raise
in-repo `PostToolUse` timeouts; the change cannot be tested without it.

This document is the fleet checklist. Per-hook notices must:

1. Say the skip is for **this edit** (the probe re-runs; only the notice latches).
2. Name the environment-inheritance cause (not "install it again").
3. Prefer a **repo-local / filesystem** install route when one exists.
4. Append `PATH probed: …` so the miss is diagnosable. Prefer plausible
   directories (user/repo install locations); collapse Claude Code plugin-bin
   entries to a count so the dump stays short enough for a later re-notice.
5. **Never** widen the probe into nvm/rbenv layout guesses. That is bootstrap work
   (#2739 / #2748), not a hook-side search expansion.

The formatter and lint plugins below carry no per-edit `PostToolUse` row that reports. A
formatter's `if`-gated `PostToolUse` handlers rewrite silently and skip silently when the tool is
missing; the git
pre-commit entry is where a missing tool surfaces, under the check-placement contract: an agent
commit fails with the install command and a `checks.skipmissing` key, a person gets a notice.
The per-edit notice rules above apply only to hooks outside this table.

| Plugin | Session hook / pre-commit entry | Probe order | Filesystem / repo-local route | Missing-tool report | Checker |
| --- | --- | --- | --- | --- | --- |
| `markdown-format` | `hooks/markdown-format.sh` / `git-hooks/format.sh`, `git-hooks/markdown-lint.sh` (the markdownlint-cli2 adapter in `git-hooks/adapters.sh`; hooks never run an ecosystem record) | `command -v markdownlint-cli2`, then walk `node_modules/.bin` from the file up to the repo root | `npm i -D markdownlint-cli2` | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `javascript-format` | `hooks/javascript-format.sh` / `git-hooks/format.sh`, `git-hooks/lint.sh` (the Biome adapter in `git-hooks/adapters.sh`; hooks never run an ecosystem record) | `node_modules/.bin/biome` walking up from the file to the repo root, then `command -v biome` | `npm i -D @biomejs/biome` | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `python-format` | `hooks/python-format.sh` / `git-hooks/format.sh`, `git-hooks/lint.sh` (the Ruff adapter in `git-hooks/adapters.sh`; hooks never run an ecosystem record) | `.venv/{bin,Scripts}/ruff`, then `command -v ruff` | project `.venv` / `pip install ruff` | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `bash-format` | `hooks/bash-format.sh` / `git-hooks/format.sh`, `git-hooks/lint.sh` (the shfmt and ShellCheck adapters in `git-hooks/adapters.sh`; hooks never run an ecosystem record) | `command -v shfmt`, `command -v shellcheck` | host package / release binary (no npm form) | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `spelling` | none / `git-hooks/lint.sh` (the typos adapter in `git-hooks/adapters.sh`; hooks never run an ecosystem record) | `command -v typos` | cargo / release binary | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `go-format` | `hooks/go-format.sh` / `git-hooks/format.sh` | `command -v goimports`, `command -v go` | `go install …/goimports@latest` | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `powershell-format` | none / `git-hooks/format.sh` (it formats only: the retired `lint` entry's PSScriptAnalyzer check left the commit hook; `git-hooks/lint.sh` stays only for `hooks/powershell-format.sh`; the PSScriptAnalyzer adapter in `git-hooks/adapters.sh`; hooks never run an ecosystem record) | `command -v pwsh`, then the PSScriptAnalyzer module | host PowerShell install | pre-commit contract (pwsh and PSScriptAnalyzer) | `lib/prerequisites.mjs check`; SessionStart probe |
| `actionlint` | none / `git-hooks/lint.sh` | `command -v actionlint` | release binary / `go install` | pre-commit contract | `lib/prerequisites.mjs check`; SessionStart probe |
| `eol-normalizer` | `hooks/normalize-eol.sh` | `command -v perl` (optional fast path) | pure-shell fallback when perl missing | n/a (degrades, does not skip) | n/a |

Bootstrap hardening that puts fleet tools on the **harness** process PATH (or pins them as
repo `devDependencies`) is out of scope for the per-hook notice sweep. See #2739.
