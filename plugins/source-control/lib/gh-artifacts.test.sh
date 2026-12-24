#!/usr/bin/env bash
# test-scope: plugins/source-control/lib/fixtures/gh-issue-artifact-list.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"
command -v jq >/dev/null 2>&1 || skip_suite "jq not available"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=gh-artifacts.sh
source "$SCRIPT_DIR/gh-artifacts.sh"

rejects() {
  local label="$1"
  shift
  "$@" >/dev/null 2>&1
  assert_exit "$1 rejects $label (rc 2)" 2 "$?"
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
if [[ "${1:-} ${2:-} ${3:-}" == "issue artifact list" ]]; then
  fields=""
  while (($#)); do
    [[ "$1" == "--json" ]] && fields="$2"
    shift
  done
  src="${FAKE_ISSUE_ARTIFACTS_FILE:-}"
  if [[ -n "$src" && -n "$fields" ]]; then
    jq --arg f "$fields" '[.[] | with_entries(select(.key as $k | ($f | split(",") | index($k))))]' "$src"
  else
    printf '[]\n'
  fi
  exit "${FAKE_GH_LIST_EXIT:-0}"
fi
exit "${FAKE_GH_EXIT:-0}"
SH
chmod +x "$TEST_TMPDIR/bin/gh"
export GHX_BIN="$TEST_TMPDIR/bin/gh"
export FAKE_GH_CALLS="$CALLS"
CAPTURED_LIST="$SCRIPT_DIR/fixtures/gh-issue-artifact-list.json"

: >"$CALLS"
gh_pr_artifact_publish --pr 42 --name verification-evidence --type embedded_html --commit abc123 --body-file /tmp/e.md --repo o/r --attach /tmp/a.png
assert_eq "pr artifact publish builds expected command" \
  "pr-artifact publish 42 --name verification-evidence --body-file /tmp/e.md --type embedded_html --commit abc123 -R o/r --attach /tmp/a.png" \
  "$(cat "$CALLS")"

: >"$CALLS"
GH_ARTIFACTS_DISABLED=true gh_pr_artifact_publish --pr 42 --name verification-evidence --body-file /tmp/e.md
assert_eq "GH_ARTIFACTS_DISABLED=true skips PR artifact publish" "" "$(cat "$CALLS")"

: >"$CALLS"
FAKE_HAS_PR_ARTIFACT=0 gh_pr_artifact_publish --pr 42 --name verification-evidence --body-file /tmp/e.md 2>/dev/null
assert_eq "missing extension degrades gracefully without calling publish" "" "$(cat "$CALLS")"

: >"$CALLS"
gh_issue_artifact_publish --issue 10 --name mutation-report --type plan --body-file /tmp/m.md --repo o/r
assert_eq "issue artifact publish creates when absent" \
  $'issue artifact list 10 --json number,name -R o/r\nissue artifact create 10 --name mutation-report --body-file /tmp/m.md --type plan -R o/r' \
  "$(cat "$CALLS")"

: >"$CALLS"
FAKE_ISSUE_ARTIFACTS_FILE="$CAPTURED_LIST" \
  gh_issue_artifact_publish --issue 42 --name report.html --type embedded_html --body-file /tmp/m.md --repo o/r --attach /tmp/s.png
assert_eq "issue artifact publish edits matching artifact from captured list in place" \
  $'issue artifact list 42 --json number,name -R o/r\nissue artifact edit 42 2 --body-file /tmp/m.md -R o/r --attach /tmp/s.png' \
  "$(cat "$CALLS")"

: >"$CALLS"
FAKE_ISSUE_ARTIFACTS_FILE="$CAPTURED_LIST" \
  gh_issue_artifact_publish --issue 42 --name mutation-report --type plan --body-file /tmp/m.md --repo o/r
assert_eq "issue artifact publish creates when captured list has no matching name" \
  $'issue artifact list 42 --json number,name -R o/r\nissue artifact create 42 --name mutation-report --body-file /tmp/m.md --type plan -R o/r' \
  "$(cat "$CALLS")"

DUP_LIST="$TEST_TMPDIR/dup-list.json"
jq '. + [(.[] | select(.name == "plan.md")) | .number = 5]' "$CAPTURED_LIST" >"$DUP_LIST"
: >"$CALLS"
edit_stderr="$(FAKE_ISSUE_ARTIFACTS_FILE="$DUP_LIST" \
  gh_issue_artifact_publish --issue 42 --name plan.md --type plan --body-file /tmp/m.md --repo o/r 2>&1)"
assert_eq "issue artifact publish edits latest of duplicate-named captured artifacts" \
  $'issue artifact list 42 --json number,name -R o/r\nissue artifact edit 42 5 --body-file /tmp/m.md -R o/r' \
  "$(cat "$CALLS")"
assert_eq "editing existing artifact emits note when --type is ignored" \
  "gh-artifacts: note: editing existing issue artifact #5 (plan.md); preserving existing type (ignoring --type plan)" \
  "$edit_stderr"

: >"$CALLS"
GH_ARTIFACTS_DISABLED=true gh_issue_artifact_publish --issue 10 --name mutation-report --body-file /tmp/m.md
assert_eq "GH_ARTIFACTS_DISABLED=true skips issue artifact publish" "" "$(cat "$CALLS")"

: >"$CALLS"
FAKE_GH_EXIT=1 gh_pr_artifact_publish --pr 42 --name v --body-file /tmp/e.md 2>/dev/null
rc=$?
assert_eq "preview publish failure degrades gracefully (exit 0)" "0" "$rc"

rejects "missing operand without looping" \
  gh_pr_artifact_publish --pr
rejects "unsupported type plan" \
  gh_pr_artifact_publish --pr 42 --name v --type plan --body-file /tmp/e.md
rejects "trailing --attach without operand" \
  gh_pr_artifact_publish --pr 42 --name v --body-file /tmp/e.md --attach
rejects "missing operand without looping" \
  gh_issue_artifact_publish --issue
rejects "missing --name" \
  gh_issue_artifact_publish --issue 10 --body-file /tmp/m.md
rejects "invalid --type" \
  gh_issue_artifact_publish --issue 10 --name report --type bogus --body-file /tmp/m.md
rejects "unknown flag" \
  gh_issue_artifact_publish --issue 10 --name report --body-file /tmp/m.md --unknown

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]]
