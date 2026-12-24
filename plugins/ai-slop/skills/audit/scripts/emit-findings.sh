#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/opt-value.sh
source "$SCRIPT_DIR/lib/opt-value.sh"
ME="emit-findings.sh"

FROM_FILES=()
OUT=""
BRANCH=""

usage() {
  cat <<'EOF'
emit-findings.sh: compose a review-findings file from detect.sh output.

Usage:
  emit-findings.sh --from <detect-output> [--from <detect-output> ...] --out <path> [--branch <b>]

--from may repeat, one per detector chunk; per-rule counts are summed across
chunks. --out is the CONVENTION-RESOLVED destination; if it exists, a -2/-3
suffix is appended (non-overwrite naming). --branch defaults to the current
git branch.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from)
      require_opt_value "$ME" "$@"
      FROM_FILES+=("$2")
      shift 2
      ;;
    --out)
      require_opt_value "$ME" "$@"
      OUT="$2"
      shift 2
      ;;
    --branch)
      require_opt_value "$ME" "$@"
      BRANCH="$2"
      shift 2
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "$ME: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

[[ "${#FROM_FILES[@]}" -gt 0 && -n "$OUT" ]] || {
  usage >&2
  exit 2
}
for from in "${FROM_FILES[@]}"; do
  [[ -f "$from" ]] || {
    echo "$ME: --from file not found: $from" >&2
    exit 2
  }
  if ! LC_ALL=C grep -q '^Summary rule=' "$from"; then
    echo "$ME: $from has no detect.sh Summary rows; not detector output" >&2
    exit 3
  fi
done
if [[ -z "$BRANCH" ]]; then
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || {
    echo "$ME: no --branch and no current git branch" >&2
    exit 2
  }
fi

if [[ -e "$OUT" ]]; then
  n=2
  while [[ -e "${OUT%.md}-$n.md" ]]; do n=$((n + 1)); done
  OUT="${OUT%.md}-$n.md"
fi
mkdir -p "$(dirname "$OUT")"

DATE_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
REPO_ROOT_ALT=""
REPO_ROOT_PWD=""
if [[ -n "$REPO_ROOT" ]]; then
  REPO_ROOT_ALT="$(cd "$REPO_ROOT" 2>/dev/null && pwd)" || REPO_ROOT_ALT=""
  [[ "$REPO_ROOT_ALT" == "$REPO_ROOT" ]] && REPO_ROOT_ALT=""
  git_prefix="$(git rev-parse --show-prefix 2>/dev/null || true)"
  git_prefix="${git_prefix%/}"
  cwd_now="$(pwd)"
  if [[ -z "$git_prefix" ]]; then
    REPO_ROOT_PWD="$cwd_now"
  elif [[ "$cwd_now" == */"$git_prefix" ]]; then
    REPO_ROOT_PWD="${cwd_now%/"$git_prefix"}"
  fi
  [[ "$REPO_ROOT_PWD" == "$REPO_ROOT" || "$REPO_ROOT_PWD" == "$REPO_ROOT_ALT" ]] && REPO_ROOT_PWD=""
fi

cat "${FROM_FILES[@]}" | LC_ALL=C awk -v branch="$BRANCH" -v date_utc="$DATE_UTC" -v nchunks="${#FROM_FILES[@]}" \
  -v repo_root="$REPO_ROOT" -v repo_root_alt="$REPO_ROOT_ALT" -v repo_root_pwd="$REPO_ROOT_PWD" \
  -f "${SCRIPT_DIR%/*/*/*}/lib/review-findings-emit.awk" -f "$SCRIPT_DIR/emit-findings.awk" >"$OUT"

echo "$ME: wrote $OUT"
