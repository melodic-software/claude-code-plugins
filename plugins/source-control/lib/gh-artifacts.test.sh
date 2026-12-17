#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=gh-artifacts.sh
source "$SCRIPT_DIR/gh-artifacts.sh"

PASS=0
FAIL=0
assert_eq() {
  local label="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    ((++PASS))
  else
    printf 'FAIL: %s\n  want: %s\n   got: %s\n' "$label" "$want" "$got" >&2
    ((++FAIL))
  fi
}

mkdir -p "$TEST_TMPDIR/bin"
CALLS="$TEST_TMPDIR/calls.log"
cat >"$TEST_TMPDIR/bin/gh" <<'SH'
#!/usr/bin/env bash
if [[ "$1 $2" == "extension list" ]]; then
  if [[ "${FAKE_HAS_PR_ARTIFACT:-1}" == "1" ]]; then
    printf 'gh pr-artifact\tgithub/gh-pr-artifact\tv0.5.1\n'
  fi
  exit 0
fi
printf '%s\n' "$*" >>"$FAKE_GH_CALLS"
exit "${FAKE_GH_EXIT:-0}"
SH
chmod +x "$TEST_TMPDIR/bin/gh"
export GHX_BIN="$TEST_TMPDIR/bin/gh"
export FAKE_GH_CALLS="$CALLS"

assert_eq "default mode is additive" "additive" "$(gh_artifacts_mode)"
assert_eq "artifact-only mode honored" "artifact-only" "$(GH_ARTIFACTS_MODE=artifact-only gh_artifacts_mode)"
assert_eq "invalid mode falls back to additive" "additive" "$(GH_ARTIFACTS_MODE=bogus gh_artifacts_mode)"

: >"$CALLS"
gh_pr_artifact_publish --pr 42 --name verification-evidence --commit abc123 --body-file /tmp/e.md --repo o/r --attach /tmp/a.png
assert_eq "pr artifact publish builds expected command" \
  "pr-artifact publish 42 --name verification-evidence --body-file /tmp/e.md --commit abc123 -R o/r --attach /tmp/a.png" \
  "$(cat "$CALLS")"

: >"$CALLS"
GH_ARTIFACTS_DISABLED=true gh_pr_artifact_publish --pr 42 --name verification-evidence --body-file /tmp/e.md
assert_eq "GH_ARTIFACTS_DISABLED=true skips PR artifact publish" "" "$(cat "$CALLS")"

: >"$CALLS"
FAKE_HAS_PR_ARTIFACT=0 gh_pr_artifact_publish --pr 42 --name verification-evidence --body-file /tmp/e.md 2>/dev/null
assert_eq "missing extension degrades gracefully without calling publish" "" "$(cat "$CALLS")"

: >"$CALLS"
gh_issue_artifact_publish --issue 10 --name mutation-report --body-file /tmp/m.md --repo o/r
assert_eq "issue artifact publish builds expected command" \
  "issue artifact create 10 --name mutation-report --body-file /tmp/m.md -R o/r" \
  "$(cat "$CALLS")"

: >"$CALLS"
FAKE_GH_EXIT=1 gh_pr_artifact_publish --pr 42 --name v --body-file /tmp/e.md 2>/dev/null
rc=$?
assert_eq "preview publish failure degrades gracefully (exit 0)" "0" "$rc"

printf 'gh-artifacts.test.sh: %d passed, %d failed\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]]
