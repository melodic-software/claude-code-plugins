---
bump: patch
---

### Fixed

- Preserve zsh parse mode (`HOOK_BPS_ZSH_FOR`) across `qt::read` heredoc stripping in `block-root-delete-target.sh` and `run_guards::show_command` so valid zsh commands following non-shell quoted heredocs are parsed as zsh instead of refused as bash-only. (#24239)
- Avoid false-positive `merge-guard` backtick refusals when a single-quoted backtick precedes a clean heredoc containing no backticks. (#24239)
- Strip exact `--body-file` paths inside `Path(...)` calls and exclude provably disjoint top-level `cat >/>> <unreferenced-file> <<'EOF'` heredocs from hardcoded-path scanning in `block-github-post-content` while keeping secret scanning unchanged. (#24239)
- Unwrap plain `timeout <duration>` prefixes before quiet read-only commands in `block-no-verify-scope.sh` so `timeout 50 grep ... ~/.gitconfig | head` does not falsely taint a separate interpreter statement. (#24239)
- Align `block-pr-poller` descriptions in `hooks.json`, `plugin.json`, and `README.md` with its current `gh run watch` (`-i 20`) and `gh pr checks --watch` (`-i 10`) rules. (#24239)
