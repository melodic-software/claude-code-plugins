#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016  # the ~/ and $ strings are contract phrases and resolver code matched as data, never expanded
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOLVER="$SCRIPT_DIR/context-zone.sh"
SKILL="$SCRIPT_DIR/../skills/audit/SKILL.md"
CONTRACT="$SCRIPT_DIR/../../context-usage/reference/reader-contract.md"

if [[ ! -r "$CONTRACT" ]]; then
  echo "SKIP: context-usage reader contract not reachable (installed-cache isolation) — drift lane runs in the monorepo only"
  exit 0
fi

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"
test_helpers::drift_lane

require_readable "$RESOLVER" "$SKILL"

RESOLVER_N=$(norm "$RESOLVER")
SKILL_N=$(norm "$SKILL")
CONTRACT_N=$(norm "$CONTRACT")

both() {
  local haystack="$1" hay_label="$2" label="$3" phrase="$4" where=""
  [[ "$CONTRACT_N" == *"$phrase"* ]] || where="reader contract"
  [[ "$haystack" == *"$phrase"* ]] || where="${where:+$where and }plugin-quality $hay_label"
  if [[ -z "$where" ]]; then
    ok "$label"
  else
    fail "$label: phrase not found in $where: '$phrase'"
  fi
}

resolver_and_contract() {
  local label="$1" phrase="$2" where="" code
  shift 2
  [[ "$CONTRACT_N" == *"$phrase"* ]] || where="reader contract"
  for code in "$@"; do
    [[ "$RESOLVER_N" == *"$code"* ]] || where="${where:+$where and }plugin-quality scripts/context-zone.sh ('$code')"
  done
  if [[ -z "$where" ]]; then
    ok "$label"
  else
    fail "$label: not found in $where: '$phrase'"
  fi
}

resolver_and_contract "snapshot path pattern" "~/.claude/context-usage/context/<session_id>.json" \
  'dir="$HOME/.claude/context-usage"' 'snap="$dir/context/$sid.json"'
resolver_and_contract "published zone field" "- zone:" ".zone"
resolver_and_contract "freshness field" "- valid_until:" ".valid_until"
resolver_and_contract "session id field" "- session_id:" ".session_id"
resolver_and_contract "zone vocabulary" "light / moderate / heavy / unknown" \
  "light | moderate | heavy) printf" "printf 'unknown\n'"

both "$SKILL_N" "skills/audit/SKILL.md" "evidence-degraded marker path" "<session_id>.compacted"

drift_report
