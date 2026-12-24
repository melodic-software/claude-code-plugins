# Consumer seams

The guards scope and tune themselves to your repository. They ship no
repo-specific policy of their own:

- **Project scoping.** `secret-pattern-detection` and `hardcoded-path-check`
  only police files under `$CLAUDE_PROJECT_DIR`; a write into a sibling repo is
  that repo's concern. With no active project (`CLAUDE_PROJECT_DIR` unset),
  or a project dir that is **not a git working tree** (a home-directory
  session, say; Claude Code sets the project dir for any directory), the two
  diverge by threat model: `hardcoded-path-check` skips entirely. Such a
  target (a `$HOME` dotfile, a machine-local `.claude/*.conf`) is
  machine-local, not a portable repo artifact, and outside a work tree the
  gitignore allowlist below could never exempt it, while secret scanning
  fails **closed** and scans anyway (secrets are dangerous anywhere).
  Secret scanning still declines a temp-tree file when the project dir is set
  and lies outside the temp tree.
- **Gitignore is the allowlist.** `hardcoded-path-check` skips any file
  `git check-ignore` matches against your `$CLAUDE_PROJECT_DIR`. Put
  machine-local files (`settings.local.json`, `.venv/`, …) in your
  `.gitignore` and they are exempt automatically. (Applies within an active
  project; with none, the hook already skips per the scoping rule above.)
- **Secret allowlist.** A generic built-in allowlist exempts dependency caches
  (`.venv/`, `node_modules/`), `.env.example` / `.sample` / `.template`
  placeholders, `tests/fixtures` / `tests/testdata` trees, `settings.local.json`,
  `CLAUDE.local.md`, and hook scripts. Two opt-in options exempt your own local
  notes: `secret_pattern_detection_allowed_roots` and
  `secret_pattern_detection_skip_gitignored` (see [Option details](../README.md#option-details)).
- **CLI-flag tuning.** `cli-flag-verify` checks a default binary set
  (`claude gh dotnet docker kubectl terraform az aws`); <!-- portability-ok: ecosystem-token documents cli-flag-verify built-in default binary list -->
  override with the
  `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_BINS` environment variable (`bin1,bin2,…`) in the
  committing environment and skip binaries with `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_SKIP_BINS`.
  `npm` is **excluded by default**, alongside
  `git` and `npx`, because every npm config key is a flag on every subcommand
  (`npm <command> --key=value`), so per-subcommand `--help` is non-exhaustive by
  design and the authoritative list (`npm config ls -l`) prints `prefix = "…"`
  rather than `--prefix`. A generic `--help` parser cannot consume it, and
  verifying against one produces false "unknown flag" findings. Re-add it with
  `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_BINS` if your project wants it checked anyway.
  `az` prints its global arguments (`--only-show-errors`, `--output`, `--query`)
  only under a leaf command's help, so an `az` flag missing from the resolved
  help is also looked up in `az version --help`.
- **Hook-manager prefixes.** `block-no-verify` reads its recognized
  hook-manager disable-env-var prefixes from `block_no_verify_hook_manager_prefixes`
  (comma list, default `lefthook, husky, pre_commit, simple_git_hooks`). Add a
  manager your project uses, or narrow the set. Values are reduced to identifier
  characters before use, so a consumer value can never inject regex metacharacters.
  The manager-agnostic `--no-verify` / `-n` and `core.hooksPath=` checks run
  regardless of this list.
- **Coverage manifest.** `hooks/coverage.json` declares, per guard, which
  baseline permission families and exact patterns it blocks by default (today
  `block-dangerous-git` covering `destructive-bash-deny`) and the levers that
  narrow or switch it off (`block_dangerous_git_enabled`,
  `block_dangerous_git_allow`). The `harness-config` plugin's `audit` skill reads
  it to demote a missing baseline deny pattern to `info` when the family is
  already blocked by a live hook, citing the manifest and naming the options that
  narrow or switch it off as the residual. It is data, never executed, and adds no per-call latency;
  `coverage-manifest.test.sh` pins it to the guards it describes.
- **Portable command-safety core.** `core/dangerous-git-policy.mjs` (backed by
  `core/shell-parse.mjs`) exposes the `block-dangerous-git` policy with no Claude
  Code hook envelope coupling, both as an ES module (`evaluateDangerousGitCommand`)
  and as a standalone CLI (`node core/dangerous-git-policy.mjs --command "..."`)
  returning `{ decision, reason, ruleId, form, findings }` JSON for Antigravity,
  Cursor, Codex, CI, or custom wrappers. `hooks/block-dangerous-git.mjs` wraps it
  as a `k = 1` standalone Node Claude Code `PreToolUse` adapter (zero
  `exec-bash.mjs`, `bash`, or `jq` spawn overhead) while `hooks/hooks.json` keeps
  the shared `run-guards.sh` dispatcher row until the sibling Bash guards move to
  Node.
