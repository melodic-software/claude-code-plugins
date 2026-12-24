#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/fetch-all-pr-comments.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

mkdir -p "$TEST_TMPDIR"/{bin,full,empty,partial}
cat >"$TEST_TMPDIR/full/general.json" <<'JSON'
[
  {
    "id": 1001,
    "user": {"login": "alice"},
    "body": "Looks good overall",
    "created_at": "2026-05-20T10:00:00Z"
  }
]
JSON

cat >"$TEST_TMPDIR/full/reviews.json" <<'JSON'
[
  {
    "id": 2001,
    "user": {"login": "bob"},
    "body": "Request changes on auth flow",
    "submitted_at": "2026-05-20T11:00:00Z"
  },
  {
    "id": 2002,
    "user": {"login": "charlie"},
    "body": "",
    "submitted_at": "2026-05-20T11:30:00Z"
  }
]
JSON

cat >"$TEST_TMPDIR/full/inline.json" <<'JSON'
[
  {
    "id": 3001,
    "user": {"login": "codex[bot]"},
    "body": "Missing null check here",
    "path": "src/Auth.cs",
    "line": 42,
    "original_line": null,
    "in_reply_to_id": null,
    "created_at": "2026-05-20T09:30:00Z"
  },
  {
    "id": 3002,
    "user": {"login": "kyle-sexton"},
    "body": "Stale count reference",
    "path": "src/Counter.cs",
    "line": null,
    "original_line": 15,
    "in_reply_to_id": 3001,
    "created_at": "2026-05-20T12:00:00Z"
  }
]
JSON

PR_NUM=42

printf '[]' | tee "$TEST_TMPDIR"/empty/{general,reviews,inline}.json "$TEST_TMPDIR"/partial/{reviews,inline}.json >/dev/null
cp "$TEST_TMPDIR/full/general.json" "$TEST_TMPDIR/partial/general.json"

export FAKE_VIEW=testowner/testrepo FAKE_REPO=testowner/testrepo
export FAKE_COMMENTS="$TEST_TMPDIR/full" FAKE_CALLS="$TEST_TMPDIR/calls"
cat >"$TEST_TMPDIR/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_CALLS"
case "$*" in
  "repo view --json nameWithOwner"*) printf '%s' "$FAKE_VIEW" ;;
  "repo set-default"*) echo "No default remote repository has been set." >&2 ;;
  "api "*" repos/$FAKE_REPO/issues/42/comments"*) cat "$FAKE_COMMENTS/general.json" ;;
  "api "*" repos/$FAKE_REPO/pulls/42/reviews"*) cat "$FAKE_COMMENTS/reviews.json" ;;
  "api "*" repos/$FAKE_REPO/pulls/42/comments"*) cat "$FAKE_COMMENTS/inline.json" ;;
  *)
    printf 'gh stub: unhandled: %s\n' "$*" >&2
    exit 1
    ;;
esac
STUB
chmod +x "$TEST_TMPDIR/bin/gh"

fetch() {
  out=$(PATH="$TEST_TMPDIR/bin:$PATH" bash "$SCRIPT" "$@" 2>"$TEST_TMPDIR/err")
  rc=$?
  err=$(<"$TEST_TMPDIR/err")
}
field() { jq -r "$1" <<<"$out"; }

fetch
assert_eq "missing PR number exits 1" "1" "$rc"

fetch "$PR_NUM"
assert_eq "success exit 0" "0" "$rc"
assert_eq "one gh repo view call names the repository" "1" "$(grep -c '^repo view' "$FAKE_CALLS")"
assert_eq "3 surface types present" "3" "$(field '[.[].type] | unique | length')"
assert_eq "general comments present" "1" "$(field 'map(select(.type == "general")) | length')"
assert_eq "review comments present (empty filtered)" "1" "$(field 'map(select(.type == "review")) | length')"
assert_eq "inline comments present" "2" "$(field 'map(select(.type == "inline")) | length')"
assert_eq "first is earliest" "2026-05-20T09:30:00Z" "$(field '.[0].created_at')"
assert_eq "last is latest" "2026-05-20T12:00:00Z" "$(field '.[-1].created_at')"
assert_eq "all objects have required fields" "0" \
  "$(field 'map(select(.id == null or .type == null or .author == null or .body == null or .created_at == null)) | length')"
assert_eq "inline comments have path" "2" "$(field 'map(select(.type == "inline" and .path != null)) | length')"
assert_eq "original_line fallback" "15" "$(field '.[] | select(.id == 3002).line')"
assert_eq "top-level inline comment has null in_reply_to_id" "null" "$(field '.[] | select(.id == 3001).in_reply_to_id')"
assert_eq "threaded inline reply reports parent id" "3001" "$(field '.[] | select(.id == 3002).in_reply_to_id')"
assert_eq "general comment has null in_reply_to_id" "null" "$(field '.[] | select(.id == 1001).in_reply_to_id')"
assert_eq "review comment has null in_reply_to_id" "null" "$(field '.[] | select(.id == 2001).in_reply_to_id')"

FAKE_COMMENTS="$TEST_TMPDIR/absent" fetch "$PR_NUM"
assert_eq "gh api failure exits 2" "2" "$rc"

FAKE_COMMENTS="$TEST_TMPDIR/empty" fetch "$PR_NUM"
assert_eq "empty PR exits 0" "0" "$rc"
assert_eq "empty PR returns empty array" "0" "$(field length)"

FAKE_VIEW='' fetch "$PR_NUM"
assert_eq "unresolvable owner/repo exits 2" "2" "$rc"
assert_contains "unresolvable owner/repo names the env-var override" "$err" "FETCH_COMMENTS_OWNER"

FETCH_COMMENTS_OWNER=o FETCH_COMMENTS_REPO=r FAKE_VIEW='' FAKE_REPO=o/r fetch "$PR_NUM"
assert_eq "env-var override resolves owner/repo (exit 0)" "0" "$rc"
FETCH_COMMENTS_OWNER=o FAKE_REPO=o/testrepo fetch "$PR_NUM"
assert_eq "FETCH_COMMENTS_OWNER alone keeps the name gh repo view reports" "0" "$rc"

help_out=$(bash "$SCRIPT" --help 2>&1)

assert_contains "--help reaches the end of the header (Exit codes block)" \
  "$help_out" "prerequisite missing (gh, jq)"

REAL_JQ=$(command -v jq)
JQ_MERGE_FAIL="$TEST_TMPDIR/bin-jq-merge-fail"
mkdir -p "$JQ_MERGE_FAIL"
cat >"$JQ_MERGE_FAIL/jq" <<STUB
#!/usr/bin/env bash
for arg in "\$@"; do
  if [[ "\$arg" == "-s" ]]; then
    printf 'jq: merge stub failure\n' >&2
    exit 5
  fi
done
exec '$REAL_JQ' "\$@"
STUB
chmod +x "$JQ_MERGE_FAIL/jq"

PATH="$JQ_MERGE_FAIL:$PATH" fetch "$PR_NUM"
assert_eq "jq merge failure exits 2" "2" "$rc"
assert_contains "jq merge failure names the merge" "$err" "jq merge failed"

FAKE_COMMENTS="$TEST_TMPDIR/partial" fetch "$PR_NUM"
assert_eq "subset merge (INLINE empty) exits 0" "0" "$rc"
assert_eq "subset merge emits the general comment" "1" "$(field length)"
assert_eq "subset merge type is general" "general" "$(field '.[0].type')"

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GH_REPO FETCH_COMMENTS_OWNER FETCH_COMMENTS_REPO
export GIT_CEILING_DIRECTORIES="$TEST_TMPDIR"
CHECKOUT="$TEST_TMPDIR/checkout" FORK="$TEST_TMPDIR/fork" NOREMOTE="$TEST_TMPDIR/noremote"
OUTSIDE="$TEST_TMPDIR/outside"
git init -q "$CHECKOUT"
git -C "$CHECKOUT" remote add origin https://github.com/acme/app.git
git init -q "$FORK"
git -C "$FORK" remote add origin https://github.com/me/app.git
git init -q "$NOREMOTE"
mkdir -p "$OUTSIDE"

run_outside() {
  (
    cd "$OUTSIDE" || exit 2
    FAKE_VIEW='' FAKE_REPO=acme/app fetch "$@"
    printf '%s %s' "$rc" "$(field length)"
  )
}

assert_eq "--dir from outside every checkout reads the checkout's repository" "0 4" \
  "$(run_outside "$PR_NUM" --dir "$CHECKOUT")"
assert_eq "without --dir, a shell outside every checkout still resolves with gh repo view" "2 " \
  "$(run_outside "$PR_NUM")"
assert_eq "FETCH_COMMENTS_OWNER + FETCH_COMMENTS_REPO win over --dir" "0 4" \
  "$(FETCH_COMMENTS_OWNER=acme FETCH_COMMENTS_REPO=app run_outside "$PR_NUM" --dir "$FORK")"
assert_eq "FETCH_COMMENTS_OWNER alone overrides only the owner --dir resolves" "0 4" \
  "$(FETCH_COMMENTS_OWNER=acme run_outside "$PR_NUM" --dir "$FORK")"
assert_eq "GH_REPO names the base repository for a fork checkout" "0 4" \
  "$(GH_REPO=acme/app run_outside "$PR_NUM" --dir "$FORK")"
assert_eq "a --dir checkout with no GitHub remote exits 2" "2 " "$(run_outside "$PR_NUM" --dir "$NOREMOTE")"
assert_eq "--dir without a value is a usage error" "1 " "$(run_outside "$PR_NUM" --dir)"
assert_eq "an empty --dir is a usage error" "1 " "$(run_outside "$PR_NUM" --dir '')"
assert_eq "--dir naming no directory is a usage error" "1 " "$(run_outside "$PR_NUM" --dir "$TEST_TMPDIR/missing")"
assert_eq "--dir given twice is a usage error" "1 " \
  "$(run_outside "$PR_NUM" --dir "$CHECKOUT" --dir "$FORK")"

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
