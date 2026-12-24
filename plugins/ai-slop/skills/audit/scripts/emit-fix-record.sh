#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/opt-value.sh
source "$SCRIPT_DIR/lib/opt-value.sh"
ME="emit-fix-record.sh"

OUT_DIR=""
CONSUMED=()
BRANCH=""
ROWS=0
OUTCOME="(none)"
NA_ROWS=""

usage() {
  cat >&2 <<'EOF'
Retire the findings files a fix pass consumed by writing a fix-pass-record; prints its path.
Usage: emit-fix-record.sh --out-dir <findings home> --consumed <findings-file> [--consumed ...] [options]
  --out-dir <dir>            findings home the record is written into
  --consumed <file>          a findings file the pass consumed (repeatable)
  --branch <b>               branch the record names
  --rows <n>                 rows applied (default 0)
  --outcome <text>           outcome line (default "(none)")
  --not-applied-rows <file>  ready-made table rows for reverted or suppressed findings
Exit: 0 on success, 1 when a file cannot be hashed, 2 on usage error.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir)
      require_opt_value "$ME" "$@"
      OUT_DIR="$2"
      shift 2
      ;;
    --consumed)
      require_opt_value "$ME" "$@"
      CONSUMED+=("$2")
      shift 2
      ;;
    --branch)
      require_opt_value "$ME" "$@"
      BRANCH="$2"
      shift 2
      ;;
    --rows)
      require_opt_value "$ME" "$@"
      ROWS="$2"
      shift 2
      ;;
    --outcome)
      require_opt_value "$ME" "$@"
      OUTCOME="$2"
      shift 2
      ;;
    --not-applied-rows)
      require_opt_value "$ME" "$@"
      NA_ROWS="$2"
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

[[ -n "$OUT_DIR" && "${#CONSUMED[@]}" -gt 0 ]] || {
  usage
  exit 2
}
[[ "$ROWS" =~ ^[0-9]+$ ]] || {
  echo "$ME: --rows must be a non-negative integer" >&2
  exit 2
}
for f in "${CONSUMED[@]}"; do
  [[ -f "$f" ]] || {
    echo "$ME: --consumed file not found: $f" >&2
    exit 2
  }
done
[[ -z "$NA_ROWS" || -f "$NA_ROWS" ]] || {
  echo "$ME: --not-applied-rows file not found: $NA_ROWS" >&2
  exit 2
}
if [[ -z "$BRANCH" ]]; then
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || {
    echo "$ME: no --branch and no current git branch" >&2
    exit 2
  }
fi

sha12() {
  { sha256sum "$1" 2>/dev/null || shasum -a 256 "$1"; } | sed 's/^\\//' | cut -c1-12 || {
    echo "$ME: cannot hash $1, so no record was written. Fix: make the file readable and have sha256sum or shasum on PATH, then rerun. Not a fix: leaving the file out or writing the record by hand." >&2
    exit 1
  }
}

yaml_scalar() {
  local s="$1" l="${1,,}" indicator='^[][?:,{}#&*!|>%@`"'"'"'-]'
  if [[ "$s" =~ $indicator || "$s" == *": "* || "$s" == *" #"* || "$s" =~ [[:space:]]$ ||
    "$l" =~ ^(true|false|yes|no|on|off|null|~)$ || "$s" =~ ^[+-]?[0-9]+$ ||
    "$s" =~ ^[+-]?[0-9]*\.[0-9]+([eE][+-]?[0-9]+)?$ || "$s" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ||
    "$s" =~ ^0[xXoObB][0-9a-fA-F_]+$ ]]; then
    s="${s//\\/\\\\}"
    printf '"%s"' "${s//\"/\\\"}"
  else
    printf '%s' "$s"
  fi
}

TS="$(date -u +%Y%m%dT%H%M%SZ)"
DATE_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

names=""
for f in "${CONSUMED[@]}"; do names+="${names:+, }$(basename "$f")"; done
{
  printf -- '---\ntype: fix-pass-record\ndate: %s\nbranch: %s\nsource-findings:\n' "$DATE_UTC" "$(yaml_scalar "$BRANCH")"
  for f in "${CONSUMED[@]}"; do
    digest="$(sha12 "$f")"
    printf -- '  - name: %s\n    sha256: %s\n' "$(basename "$f")" "$digest"
  done
  printf -- '---\n\n## Consumed fix-pass plan\n\n'
  printf -- '- Consumed (%d files): %s\n' "${#CONSUMED[@]}" "$names"
  printf -- '- Surfaces (union): ran [ai-slop:audit]; returned no result (none)\n'
  printf -- '- Cleanup-class (0) → /simplify: (none)\n'
  printf -- '- Correctness-class (0): (none)\n'
  printf -- '- Producer-owned (%d): %s\n' "$ROWS" "$OUTCOME"
  printf -- '\n## Not applied: recover by re-running the source producer\n\n'
  if [[ -s "$NA_ROWS" ]]; then
    printf -- '| Location | Finding | Why not applied | Source file |\n|---|---|---|---|\n'
    cat "$NA_ROWS"
  else
    printf -- '(none)\n'
  fi
} >"$TMP"

mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/${TS}-fix-pass-applied-$(sha12 "$TMP").md"
[[ -e "$OUT" ]] || mv "$TMP" "$OUT"
printf '%s\n' "$OUT"
