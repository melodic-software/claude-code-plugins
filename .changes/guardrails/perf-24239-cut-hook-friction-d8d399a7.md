---
bump: patch
---

### Fixed

- Preserve zsh parse mode (`HOOK_BPS_ZSH_FOR`) across `qt::read` heredoc stripping in `block-root-delete-target.sh` and `run_guards::show_command` so valid zsh commands following non-shell quoted heredocs are parsed as zsh instead of refused as bash-only. (#24239)
- Avoid false-positive `merge-guard` backtick refusals when a single-quoted backtick precedes a clean heredoc containing no backticks. (#24239)
- Scope Python stderr-redirection checks in `github-post-paths.jq` per Python heredoc statement and exclude provably disjoint top-level `cat >/>> <unreferenced-file> <<'EOF'` heredocs (with fail-closed glob checks on `gh` file options) from hardcoded-path scanning while keeping secret scanning unchanged. (#24239)
- Unwrap plain `timeout <duration>` prefixes before quiet read-only commands in `block-no-verify-scope.sh` so `timeout 50 grep ... ~/.gitconfig | head` does not falsely taint a separate interpreter statement. (#24239)
- Align `block-pr-poller` and `block-foreground-wait` descriptions in `hooks.json`, `plugin.json`, and `README.md` with their current rules. (#24239)
