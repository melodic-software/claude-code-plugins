#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
conflict-scan.sh — mark cross-surface conflict candidate PAIRS in given files.

Usage: conflict-scan.sh [--count|--help] FILE...

  FILE...    print one candidate row (fileA:lineA|fileB:lineB|entity|flags); exit 0
  --count    print the integer candidate-pair count only; exit 0
  --help     this message

Advisory — always exits 0 (candidates never fail the run). Requires awk and
sort (exit 2 when either is absent). Seeds the mechanical tier of the
audit-instructions cross-surface conflict pass; the lane refines every candidate
against reference/conflict-criteria.md. A pair is a candidate, never a finding.
Two path-scoped rules pair only when their paths globs can overlap; every other
pair is kept. A pair with a side that is not always loaded (a skill file or a
path-scoped rule) carries the "conditional" flag.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

for tool in awk sort; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: $tool required" >&2
    exit 2
  fi
done

mode="report"
if [[ "${1:-}" == "--count" ]]; then
  mode="count"
  shift
fi

BACKTICK=$(printf '\140')
ENTITY_ERE="[A-Z][a-z]+([A-Z][a-z]*)+|${BACKTICK}[A-Z][a-z]+${BACKTICK}"
PROHIBIT_ALT='never|do not|don[^a-z]?t|must ?not|mustn[^a-z]?t|should ?not|shouldn[^a-z]?t'
PROHIBIT_ERE="[^a-z](${PROHIBIT_ALT})[^a-z]"
MANDATE_ALT='must|always|mandator(y|ily)|require[ds]?|shall|use|present|ask'
MANDATE_ERE="[^a-z](${MANDATE_ALT})[^a-z]"
EXCEPTION_ERE='[^a-z](unless|except|only when|only if|other than)[^a-z]'
GATED_ERE='(user_config|user config|[^a-z]opt-?in[^a-z]|[^a-z]opted in[^a-z])'
CONDITIONAL_ERE='[^a-z](only when|only if|unless|requires?|gated|enabled|is on|when set)[^a-z]'
BOUNDARY_ERE='([.;!?] |[^a-z],? *(but|whereas|though|although|yet)[^a-z]|, while[^a-z])'
COORD_ERE="[^a-z],? *and +(${PROHIBIT_ALT}|${MANDATE_ALT})[^a-z]"
COORD_HEAD_ERE='[^a-z],? *and +'

WINDOW_CHARS="${CONFLICT_SCAN_WINDOW:-60}"

rows=()
while IFS= read -r row; do rows+=("$row"); done < <(
  for file in "$@"; do
    [[ -f "$file" ]] && printf '%s\n' "$file"
  done | awk -v w="$WINDOW_CHARS" -v entpat="$ENTITY_ERE" -v prohibit="$PROHIBIT_ERE" \
    -v mandate="$MANDATE_ERE" -v exception="$EXCEPTION_ERE" -v gated="$GATED_ERE" \
    -v conditional="$CONDITIONAL_ERE" -v bnd="$BOUNDARY_ERE" -v coord="$COORD_ERE" \
    -v coordhead="$COORD_HEAD_ERE" -f "$SCRIPT_DIR/conflict-scan.awk" | sort -u
)

if [[ "$mode" == "count" ]]; then
  printf '%s\n' "${#rows[@]}"
  exit 0
fi

if [[ "${#rows[@]}" -eq 0 ]]; then
  echo "No conflict candidates found."
else
  printf '%s\n' "${rows[@]}"
fi
exit 0
