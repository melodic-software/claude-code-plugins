#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-queue-front-matter.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

q=""

new_queue() {
  fixture_tree::build "$1" --label queue
}

run_check() (
  bash "$SCRIPT" "$1"
)

write_item() {
  local stem="$1" id="$2" title="$3" status="$4" body="${5:-}"
  {
    printf -- '---\nid: %s\ntitle: %s\nstatus: %s\n' "$id" "$title" "$status"
    printf 'created: 2026-08-12T12:00:00Z\nproducer: test-fixture\n---\n'
    [[ -z "$body" ]] || printf '%s\n' "$body"
  } >"$q/$stem.md"
}

expect_valid() {
  if run_check "$q" >/dev/null 2>&1; then ok "$1"; else fail "$2"; fi
}

expect_invalid() {
  if run_check "$q" >/dev/null 2>&1; then fail "$2"; else ok "$1"; fi
}

new_queue q
write_item 20260812-sample 20260812-sample "Sample item" unclaimed Body
expect_valid "valid item passes" \
  "valid item should pass"

new_queue q
printf 'No front matter here\n' >"$q/20260812-bad.md"
expect_invalid "missing front matter fails" "missing front matter should fail"

new_queue q
write_item 20260812-open 20260812-open "Bad status" open
expect_invalid "invalid status fails" "invalid status should fail"

new_queue q
write_item 20260812-wrong other-id "Mismatch" unclaimed
expect_invalid "id stem mismatch fails" "id/filename mismatch should fail"

new_queue q
printf '# readme\n' >"$q/README.md"
write_item 20260812-only 20260812-only "Only item" "done"
expect_valid "README.md ignored" \
  "README should be ignored: valid sole item should pass"

test_harness::report
