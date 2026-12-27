#!/usr/bin/env bash
set -uo pipefail

ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
USER_HOME_DIR="${HOME:-}"
HOME_EXPLICIT=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root | --home)
      [[ $# -gt 1 ]] || {
        echo "workflow-availability: $1 needs a directory" >&2
        exit 2
      }
      if [[ "$1" == --root ]]; then
        ROOT="$2"
      else
        USER_HOME_DIR="$2"
        HOME_EXPLICIT=1
      fi
      shift
      ;;
    *)
      echo "workflow-availability: unknown argument '$1'" >&2
      exit 2
      ;;
  esac
  shift
done

off=0
if [[ "${CLAUDE_CODE_DISABLE_WORKFLOWS:-}" == 1 ]]; then
  printf 'env CLAUDE_CODE_DISABLE_WORKFLOWS\toff\tset to 1\n'
  off=1
else
  printf 'env CLAUDE_CODE_DISABLE_WORKFLOWS\tnot-set\t\n'
fi

if ((HOME_EXPLICIT)); then
  USER_CONFIG_DIR="$USER_HOME_DIR/.claude"
else
  USER_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-${USER_HOME_DIR:+$USER_HOME_DIR/.claude}}"
fi

for f in "${USER_CONFIG_DIR%/}/settings.json" "$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json"; do
  if [[ ! -f "$f" ]]; then
    printf 'settings disableWorkflows\tabsent\t%s\n' "$f"
  elif grep -qE '"disableWorkflows"[[:space:]]*:[[:space:]]*true' "$f"; then
    printf 'settings disableWorkflows\toff\t%s\n' "$f"
    off=1
  else
    printf 'settings disableWorkflows\tnot-set\t%s\n' "$f"
  fi
done

((off)) && printf 'verdict\toff\n' || printf 'verdict\tnot-off\n'
