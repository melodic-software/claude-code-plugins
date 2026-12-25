#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_AWK="${SCRIPT_DIR%/*/*/*}/lib/review-findings-emit.awk"
for needed in declared-tier.jq unsearched-findings.jq finding-records.jq findings-file.awk; do
  [[ -r "$SCRIPT_DIR/$needed" ]] && continue
  echo "emit-findings.sh: cannot read $SCRIPT_DIR/$needed; reinstall the attribution plugin" >&2
  exit 2
done
[[ -r "$LIB_AWK" ]] || {
  echo "emit-findings.sh: cannot read $LIB_AWK; reinstall the attribution plugin" >&2
  exit 2
}
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

REPORT=""
OUT=""
BRANCH=""

usage() {
  cat <<'EOF'
emit-findings.sh — compose a findings file from the audit's report sidecar.

Usage:
  emit-findings.sh --report <sidecar.json> --out <path> [--branch <b>]

--report  the audit's JSON report sidecar: {findings: [...], counts: {...}}
--out     the CONVENTION-RESOLVED destination; if it exists, a -2/-3 suffix is
          appended (non-overwrite naming)
--branch  defaults to the current git branch
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --report)
      require_opt_value "emit-findings.sh" "$@"
      REPORT="$2"
      shift 2
      ;;
    --out)
      require_opt_value "emit-findings.sh" "$@"
      OUT="$2"
      shift 2
      ;;
    --branch)
      require_opt_value "emit-findings.sh" "$@"
      BRANCH="$2"
      shift 2
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "emit-findings.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[[ -n "$REPORT" && -n "$OUT" ]] || {
  echo "emit-findings.sh: --report and --out are both required" >&2
  usage >&2
  exit 2
}
[[ -f "$REPORT" ]] || {
  echo "emit-findings.sh: --report file not found: $REPORT" >&2
  exit 2
}
command -v jq >/dev/null 2>&1 || {
  echo "emit-findings.sh: jq is required to read the report sidecar" >&2
  exit 4
}

report_shape="$(jq -rs 'last
  | if type != "object" then "not-object"
  elif has("findings") | not then "no-findings"
  elif (.findings | type) != "array" then "not-list"
  else "ok" end' "$REPORT" 2>/dev/null)" || report_shape=not-object
case "${report_shape%$'\r'}" in
  ok) ;;
  no-findings)
    echo "emit-findings.sh: $REPORT has no findings key; not audit output" >&2
    exit 3
    ;;
  not-list)
    echo "emit-findings.sh: $REPORT has a findings key that is not a list; not audit output" >&2
    exit 3
    ;;
  *)
    echo "emit-findings.sh: $REPORT is not a JSON object; not audit output" >&2
    exit 3
    ;;
esac

if ! jq -e -f "$SCRIPT_DIR/unsearched-findings.jq" "$REPORT" >/dev/null 2>&1; then
  echo "emit-findings.sh: $REPORT has a not-found finding whose searched surfaces are not a non-empty array" >&2
  exit 3
fi

if [[ -z "$BRANCH" ]]; then
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || {
    echo "emit-findings.sh: no --branch and no current git branch" >&2
    exit 2
  }
fi

CORPUS_FILES="$(jq -r '.counts.files // ""' "$REPORT" 2>/dev/null)"

DATE_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [[ -e "$OUT" ]]; then
  n=2
  while [[ -e "${OUT%.md}-$n.md" ]]; do n=$((n + 1)); done
  OUT="${OUT%.md}-$n.md"
fi
if ! mkdir -p "$(dirname "$OUT")" 2>/dev/null; then
  echo "emit-findings.sh: cannot create the destination directory for $OUT" >&2
  exit 5
fi

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
REPO_ROOT_ALT=""
if [[ -n "$REPO_ROOT" ]]; then
  REPO_ROOT_ALT="$(cd "$REPO_ROOT" 2>/dev/null && pwd)" || REPO_ROOT_ALT=""
  [[ "$REPO_ROOT_ALT" == "$REPO_ROOT" ]] && REPO_ROOT_ALT=""
fi

RECORDS="$(jq -r -f "$SCRIPT_DIR/finding-records.jq" "$REPORT" 2>/dev/null)" || {
  echo "emit-findings.sh: could not read $REPORT as JSON" >&2
  exit 3
}

LC_ALL=C awk -F'\t' \
  -v branch="$BRANCH" -v date_utc="$DATE_UTC" -v corpus_files="$CORPUS_FILES" \
  -v repo_root="$REPO_ROOT" -v repo_root_alt="$REPO_ROOT_ALT" \
  -f "$LIB_AWK" -f "$SCRIPT_DIR/findings-file.awk" <<<"$RECORDS" >"$OUT" || {
  echo "emit-findings.sh: failed to write $OUT" >&2
  exit 5
}

if [[ ! -s "$OUT" ]]; then
  echo "emit-findings.sh: wrote nothing to $OUT" >&2
  exit 5
fi

echo "emit-findings.sh: wrote $OUT" >&2
