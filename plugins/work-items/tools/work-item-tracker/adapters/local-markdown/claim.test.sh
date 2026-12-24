#!/usr/bin/env bash
set -uo pipefail

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/claim.sh"
source "$(dirname "$S")/../../lib/verb-test-helpers.sh"

assert_help "$S"
assert_usage_error "$S" --nope
assert_usage_error "$S" "github:o/r#1"

ADAPTER="$(dirname "$S")"
export WIT_STORAGE_DIR="$TMP_ROOT/store"
create() { bash "$ADAPTER/create-item.sh" --title "$1"; }
claim() { bash "$S" "$(jq -r '.id' <<<"$1")" "${@:2}"; }
item_file() { jq -r '.url' <<<"$1" | sed 's#^file://##'; }

ITEM="$(create "claim record")"
ITEM_FILE="$(item_file "$ITEM")"
RECORD="$(claim "$ITEM" --ttl-hours 24 --ttl-minutes 30 --session-id sess-1)"
STORED="$(grep -F 'work-item-lease' "$ITEM_FILE")"
assert_eq "the claim record carries the session id it was given" "sess-1" "$(jq -r '.session_id' <<<"$RECORD")"
assert_eq "the claim record carries the sub-hour ttl it was given" "30" "$(jq -r '.ttl_minutes' <<<"$RECORD")"
assert_contains "the stored lease carries the same session id" "$STORED" '"session_id":"sess-1"'
assert_contains "the stored lease carries the handle the record reports" \
  "$STORED" "\"lease_comment_id\":$(jq -r '.lease_comment_id' <<<"$RECORD")"

ITEM2="$(create "no session")"
RECORD2="$(claim "$ITEM2" --ttl-hours 24)"
assert_eq "an absent --session-id reports as an explicit null" "null" "$(jq -r '.session_id' <<<"$RECORD2")"
assert_eq "an absent --ttl-minutes is omitted, not zero" "null" "$(jq -r '.ttl_minutes // "null"' <<<"$RECORD2")"
ITEM3="$(create "over cap")"
ITEM3_FILE="$(item_file "$ITEM3")"
BEFORE="$(cat "$ITEM3_FILE")"
assert_usage_error "$S" "$(jq -r '.id' <<<"$ITEM3")" --ttl-hours 169
assert_eq "a refused over-cap claim leaves the item file unchanged" "$BEFORE" "$(cat "$ITEM3_FILE")"

ITEM4="$(create "triage claim")"
ITEM4_FILE="$(item_file "$ITEM4")"
claim "$ITEM4" --ttl-hours 24 --phase triage >/dev/null
assert_contains "claim --phase triage stores the phase in the lease" \
  "$(grep -F 'work-item-lease' "$ITEM4_FILE")" '"phase":"triage"'
assert_not_contains "a claim with no --phase stores no phase field" "$STORED" '"phase"'
BEFORE="$(cat "$ITEM3_FILE")"
assert_usage_error "$S" "$(jq -r '.id' <<<"$ITEM3")" --ttl-hours 24 --phase review
assert_usage_error "$S" "$(jq -r '.id' <<<"$ITEM3")" --ttl-hours 24 --phase ""
assert_eq "a refused phase leaves the item file unchanged" "$BEFORE" "$(cat "$ITEM3_FILE")"

[[ $FAILED -eq 0 ]] || exit 1
