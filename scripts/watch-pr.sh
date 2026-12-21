#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MONITOR_POLL="${WATCH_PR_MONITOR_POLL:-$REPO_ROOT/plugins/source-control/skills/pull-request/scripts/monitor-poll.sh}"

usage() {
  cat <<'EOF'
Usage: watch-pr.sh (<pr-number> | --pr <n>[,<n>...]) [monitor-poll.sh options...]

Low-token PR watcher wrapping plugins/source-control/skills/pull-request/scripts/monitor-poll.sh.
Defaults to --until-settled, --checkout <repo-root> (unless --repo or --checkout is given),
and an ETag --cache-dir under ${XDG_CACHE_HOME:-$HOME/.cache}/claude-code-plugins/monitor-poll.

Examples:
  scripts/watch-pr.sh 12345
  scripts/watch-pr.sh 12345 --no-events
  scripts/watch-pr.sh --pr 12345,12346 --interval 90
EOF
}

(($# > 0)) || {
  usage >&2
  exit 2
}

has_pr=0
has_mode=0
has_target=0
has_cache=0
args=()

while (($# > 0)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --pr)
      (($# >= 2)) || {
        printf 'watch-pr: --pr requires a value\n' >&2
        exit 2
      }
      has_pr=1
      args+=("$1" "$2")
      shift 2
      ;;
    --once | --until-settled | --verdict)
      has_mode=1
      args+=("$1")
      shift
      ;;
    --snapshot)
      (($# >= 2)) || {
        printf 'watch-pr: --snapshot requires a value\n' >&2
        exit 2
      }
      has_mode=1
      args+=("$1" "$2")
      shift 2
      ;;
    --checkout | --repo)
      (($# >= 2)) || {
        printf 'watch-pr: %s requires a value\n' "$1" >&2
        exit 2
      }
      has_target=1
      args+=("$1" "$2")
      shift 2
      ;;
    --cache-dir)
      (($# >= 2)) || {
        printf 'watch-pr: --cache-dir requires a value\n' >&2
        exit 2
      }
      has_cache=1
      args+=("$1" "$2")
      shift 2
      ;;
    --no-events | --include-skipped)
      args+=("$1")
      shift
      ;;
    --interval | --safety-interval | --baseline)
      (($# >= 2)) || {
        printf 'watch-pr: %s requires a value\n' "$1" >&2
        exit 2
      }
      args+=("$1" "$2")
      shift 2
      ;;
    -*)
      printf 'watch-pr: unknown option %q (use --help)\n' "$1" >&2
      exit 2
      ;;
    *)
      if ((has_pr == 0)) && [[ "$1" =~ ^[0-9]+(,[0-9]+)*$ ]]; then
        has_pr=1
        args+=(--pr "$1")
        shift
      else
        printf 'watch-pr: unexpected argument %q (use --help)\n' "$1" >&2
        exit 2
      fi
      ;;
  esac
done

((has_pr == 1)) || {
  printf 'watch-pr: a PR number is required (use --help)\n' >&2
  exit 2
}

((has_mode == 1)) || args+=(--until-settled)
((has_target == 1)) || args+=(--checkout "$REPO_ROOT")
if ((has_cache == 0)); then
  cache_base="${XDG_CACHE_HOME:-${HOME:-/tmp}/.cache}"
  args+=(--cache-dir "$cache_base/claude-code-plugins/monitor-poll")
fi

exec bash "$MONITOR_POLL" "${args[@]}"
