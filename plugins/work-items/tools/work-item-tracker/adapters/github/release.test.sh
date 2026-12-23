#!/usr/bin/env bash
# test-scope: plugins/work-items/tools/work-item-tracker/adapters/github/renew-lease.sh
# shellcheck disable=SC2154  # FAILED/CASE_NUM initialized by the sourced helper
set -uo pipefail
unset RUNNER_TEMP GITHUB_ACTIONS
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release.sh"
source "$(dirname "$S")/../../lib/verb-test-helpers.sh"

assert_help "$S"
assert_usage_error "$S" "github:o/r#1"
assert_usage_error "$S" "github:o/r#1" --lease-comment-id abc
assert_usage_error "$S" "github:o/r#1" --lease-comment-id 1 --holder

gh() {
  case "$*" in
    *"api user"*) printf 'alice\n' ;;
    *issues/comments/123*) printf '%s\n' "$GH_STUB_COMMENT" ;;
    *) printf 'gh-stub: unhandled: %s\n' "$*" >&2 && return 90 ;;
  esac
}
export -f gh
export GH_STUB_COMMENT
for verb in renew-lease release; do
  GH_STUB_COMMENT='{"body":"<!-- work-item-lease v1 {} -->","issue":"2"}'
  err="$(bash "$(dirname "$S")/$verb.sh" "github:o/r#1" --lease-comment-id 123 2>&1 >/dev/null)"
  assert_eq "$verb names the other issue of a cross-issue handle" \
    "7|$verb: comment 123 belongs to issue #2, not #1" "$?|$err"
  GH_STUB_COMMENT='{"body":"a plain comment","issue":"1"}'
  err="$(bash "$(dirname "$S")/$verb.sh" "github:o/r#1" --lease-comment-id 123 2>&1 >/dev/null)"
  assert_eq "$verb refuses a comment that is no lease" "7|$verb: comment 123 is not a work-item lease" "$?|$err"
done

GH_STUB_COMMENT="$(jq -cn --arg l '{"holder":"bob","superseded_at":"2026-01-01T00:00:00Z"}' \
  '{body: "<!-- work-item-lease v1 \($l) -->", issue: "1"}')"
out="$(bash "$S" "github:o/r#1" --lease-comment-id 123 2>&1)"
assert_eq "release of another holder's superseded lease is a no-op" \
  '0|{"schema_version":"1.0","id":"github:o/r#1","lease_comment_id":123,"released":false,"reason":"lease already superseded"}' "$?|$out"

[[ $FAILED -eq 0 ]] || exit 1
