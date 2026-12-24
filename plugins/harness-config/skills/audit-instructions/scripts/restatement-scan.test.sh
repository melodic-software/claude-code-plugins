#!/usr/bin/env bash
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/restatement-scan.py"

host_path() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }
slashes() { printf '%s' "${1//\\//}"; }
FIXTURES="$(host_path "$(cd "$SCRIPT_DIR/../evals/fixtures" && pwd)")"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

if ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP: python3 not installed" >&2
  exit 0
fi

scan() { python3 "$SCRIPT" "$@"; }

rc=0
OUT=$(scan --help) || rc=$?
assert_exit "--help exits 0" 0 "$rc"
assert_contains "--help names both families" "$OUT" "I29"

rc=0
OUT=$(scan --count) || rc=$?
assert_exit "no files --count exits 0" 0 "$rc"
assert_eq "no files --count is 0" "0" "$OUT"

DESC="$FIXTURES/description-restatement.md"
rc=0
OUT=$(scan "$DESC") || rc=$?
assert_exit "description-restatement scan exits 0" 0 "$rc"
assert_contains "Purpose that restates the description is I29-a" "$(slashes "$OUT")" "$DESC:7:I29-a"
assert_not_contains "Usage with unique content is not flagged" "$OUT" ":11:I29"
assert_eq "exactly one candidate on the description fixture" "1" "$(scan --count "$DESC")"

SIB="$FIXTURES/sibling-restatement.md"
OUT=$(scan "$SIB")
assert_contains "NOT-do that restates Cross-references is I29-b" "$(slashes "$OUT")" "$SIB:13:I29-b"
assert_not_contains "Cross-references itself is never a finding" "$OUT" ":5:I29"
assert_eq "exactly one candidate on the sibling fixture" "1" "$(scan --count "$SIB")"

PART="$FIXTURES/partial-overlap.md"
assert_eq "a Purpose that echoes then adds load-bearing content is silent" \
  "0" "$(scan --count "$PART")"

INLINE="$FIXTURES/inline-fence-not-section.md"
assert_eq "a bolded What-is-NOT sub-block inside Purpose is silent" \
  "0" "$(scan --count "$INLINE")"

SHORT="$TEST_TMPDIR/short.md"
cat >"$SHORT" <<'EOF'
---
description: "List open PRs. Use when: 'list prs'."
---

## Purpose

List open PRs.
EOF
assert_eq "a three-word Purpose used as orientation is silent" \
  "0" "$(scan --count "$SHORT")"

FM="$TEST_TMPDIR/frontmatter-only.md"
cat >"$FM" <<'EOF'
---
description: "Classify markdown noise. Use when: 'audit noise'."
---
EOF
assert_eq "frontmatter-only file produces no row" "0" "$(scan --count "$FM")"

rc=0
OUT=$(scan "$TEST_TMPDIR/no-such.md") || rc=$?
assert_exit "missing file exits 0" 0 "$rc"
assert_eq "missing file --count is 0" "0" "$(scan --count "$TEST_TMPDIR/no-such.md")"

assert_eq "--body-only does not change the description fixture count" \
  "1" "$(scan --count --body-only "$DESC")"

NESTED="$TEST_TMPDIR/nested-fence.md"
awk '{ print } /^Sweep source/ { print "\n````text\n```\nRotate the signing keys before each release.\n````" }' "$DESC" >"$NESTED"
assert_eq "code after a shorter fence inside a longer one is not read as prose" "1" "$(scan --count "$NESTED")"

INLINE_CODE="$TEST_TMPDIR/inline-code.md"
awk '{ print } /^Sweep source/ { print "\n```x``` marks code.\nRotate the signing keys before each release." }' "$DESC" >"$INLINE_CODE"
assert_eq "prose after a line that opens with inline code in triple backticks is read" "0" "$(scan --count "$INLINE_CODE")"

printf 'x\351\n' >"$TEST_TMPDIR/latin1.md"
assert_eq "a file that is not UTF-8 does not end the scan" \
  "$(scan --count "$DESC")" "$(scan --count "$TEST_TMPDIR/latin1.md" "$DESC")"

if ((FAILED > 0)); then
  printf '%s\n' "FAILED: $FAILED/$CASE_NUM" >&2
  exit 1
fi
printf '%s\n' "All $CASE_NUM checks passed"
exit 0
