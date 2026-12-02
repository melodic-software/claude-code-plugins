#!/usr/bin/env bash
set -uo pipefail

DRY_RUN=0
QUIET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --quiet)
      QUIET=1
      shift
      ;;
    -h | --help)
      cat <<'EOF'
/observability clean: prune the OTEL file store by age.

Usage:
  bash clean.sh [--dry-run] [--quiet]

  --dry-run   report what would be pruned; modify nothing
  --quiet     suppress progress output

Windows: CC_OTEL_RETENTION_DAYS / CC_OTEL_BODY_RETENTION_DAYS (7 / 2) for the hot files and
CC_OTEL_COLD_RETENTION_DAYS (30) for cold/*.parquet.

Exit: 0 success or skip-on-contention; 1 the OTEL prune failed; 2 a bad argument or no
resolvable repository root.
EOF
      exit 0
      ;;
    *)
      echo "ERROR: unknown flag: $1 (see --help)" >&2
      exit 2
      ;;
  esac
done

REPO_ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')}"
if [[ -z "$REPO_ROOT" ]]; then
  echo "ERROR: not in a git repo (and CLAUDE_PROJECT_DIR is unset)" >&2
  exit 2
fi

log() {
  if [[ "$QUIET" -eq 0 ]]; then echo "$@" >&2; fi
}

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
log "clean: OTEL store (CC_OTEL_RETENTION_DAYS=${CC_OTEL_RETENTION_DAYS:-7}, CC_OTEL_BODY_RETENTION_DAYS=${CC_OTEL_BODY_RETENTION_DAYS:-2}; stops Collector only if records exceed a window)"
[[ "$DRY_RUN" -eq 1 ]] && log "clean: DRY-RUN — no files will be modified"
export CC_OTEL_STORE="${CC_OTEL_STORE:-$REPO_ROOT/.claude/observability/otel}"
otel_args=()
[[ "$DRY_RUN" -eq 1 ]] && otel_args=(--dry-run)
if ! bash "${SKILL_DIR}/otel/prune-otel-store.sh" "${otel_args[@]}"; then
  echo "clean: prune-otel-store.sh returned non-zero (OTEL store may be unchanged)" >&2
  exit 1
fi
log "clean: done"
