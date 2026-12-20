#!/usr/bin/env bash
# shellcheck disable=SC2154  # FAILED/CASE_NUM initialized by the sourced helper
set -uo pipefail

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
S="$DIR/set-labels.sh"
CREATE="$DIR/create-item.sh"
GET="$DIR/get-item.sh"
source "$DIR/../../lib/verb-test-helpers.sh"

assert_help "$S"
assert_usage_error "$S"
assert_usage_error "$S" "local-markdown:local/markdown#1"
assert_usage_error "$S" "github:o/r#1" --add "needs-human"

STORE="$(mktemp -d "$TMP_ROOT/store.XXXXXX")"
ITEM="$(WIT_STORAGE_DIR="$STORE" bash "$CREATE" --title "sample" --labels "agent-ready,area: ci" | jq -r '.id')"

OUT="$(WIT_STORAGE_DIR="$STORE" bash "$S" "$ITEM" --add "needs-human" --remove "agent-ready,needs-spec")"
assert_eq "set-labels add+remove → exit 0" "0" "$?"
assert_eq "added needs-human" '["needs-human"]' "$(jq -c '.added' <<<"$OUT")"
assert_eq "removed agent-ready only" '["agent-ready"]' "$(jq -c '.removed' <<<"$OUT")"
assert_eq "persisted labels match" '["area: ci","needs-human"]' "$(WIT_STORAGE_DIR="$STORE" bash "$GET" "$ITEM" | jq -c '.labels')"

WIT_STORAGE_DIR="$STORE" bash "$S" "local-markdown:local/markdown#999" --add "needs-human" >/dev/null 2>&1
assert_eq "missing item → exit 5" "5" "$?"

[[ $FAILED -eq 0 ]] || exit 1
