#!/usr/bin/env bash
set -uo pipefail

pinned_memory_dir() {
  local pinned="${CLAUDE_CODE_PROJECT_DIR_NAME:-}"
  [[ -n "${CLAUDE_CONFIG_DIR:-}" && "$pinned" =~ ^[A-Za-z0-9_-]{1,64}$ ]] || return 1
  case "$(printf '%s' "$pinned" | tr '[:upper:]' '[:lower:]')" in
    con | prn | aux | nul | com[0-9] | lpt[0-9]) return 1 ;;
    *) ;;
  esac
  printf '%s\n' "$CLAUDE_CONFIG_DIR/projects/$pinned/memory"
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
resolve-memory-dir.sh — emit absolute path to the auto-memory dir for the current project (repo or non-repo cwd).

Usage:
  resolve-memory-dir.sh [--help]

Derives the Claude Code project-dir slug from the repo root (repo-root absolute path,
Windows-style on Windows, with `:` `\` `/` `.` -> `-`) and prints the candidate dir that
holds MEMORY.md (handles bare-clone-hub worktrees). Outside a git repository the current
directory is the project key ("Outside a git repo, the project root is used instead").
A usable CLAUDE_CODE_PROJECT_DIR_NAME set beside CLAUDE_CONFIG_DIR names the directory instead.
EOF
  exit 0
fi

pinned_memory_dir && exit 0

windows_path() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }

slug() { printf '%s' "$1" | sed 's/[:\\/.]/-/g'; }

{
  IFS= read -r repo_root
  IFS= read -r git_common
} < <(git rev-parse --show-toplevel --git-common-dir 2>/dev/null | tr -d '\r')

config_root="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
session_data_dir="$config_root/projects/$(slug "$(windows_path "${repo_root:-$(pwd)}")")"

if [[ -n "$repo_root" ]]; then
  git_common=$(cd "$git_common" 2>/dev/null && pwd)
  hub_slug=$(slug "$(windows_path "$git_common")")

  for cand in "$session_data_dir/memory" "$config_root/projects/$hub_slug/memory"; do
    if [[ -f "$cand/MEMORY.md" ]]; then
      printf '%s\n' "$cand"
      exit 0
    fi
  done
fi

printf '%s\n' "$session_data_dir/memory"
