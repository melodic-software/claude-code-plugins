#!/usr/bin/env bash
# test-scope: plugins/work-items/lib/github-adapter.sh plugins/work-items/lib/gh.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADAPTER="$SCRIPT_DIR/github-adapter.sh"
# shellcheck source=lib/gh-seam-test-helpers.sh
source "$SCRIPT_DIR/gh-seam-test-helpers.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAILED=0

pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

BIN="$TMP/bin"
mkdir -p "$BIN"
LOG="$TMP/gh.log"

cat >"$BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$TEST_GH_LOG"
case "$1 ${2:-}" in
  "label list")
    printf '[{"name":"capability-tier: frontier"}]\n'
    ;;
  "issue list")
    printf '[{"number":7,"title":"t","body":"b","labels":[]}]\r\n'
    ;;
  "issue edit")
    printf 'edited\n'
    ;;
  "api user")
    printf 'octocat User\n'
    ;;
  "api --paginate")
    if [[ "$*" == *"--jq"* ]]; then
      printf 'octocat\n'
    else
      printf '[{"id":1,"body":"hi","user":{"login":"octocat"}}]\n'
    fi
    ;;
  "api --method")
    if [[ "$3" == "POST" ]]; then
      printf 'octocat\n'
    else
      printf '{"id":42}\n'
    fi
    ;;
  "api repos/o/r/issues/comments/42")
    printf '{"id":42,"body":"hello\\r\\nworld"}\n'
    ;;
  "api repos/o/r/collaborators/octocat/permission")
    printf 'write\n'
    ;;
  "repo view")
    printf 'o/r\n'
    ;;
  *)
    printf 'unexpected: %s\n' "$*" >&2
    exit 9
    ;;
esac
EOF
chmod +x "$BIN/gh"

run_adapter() {
  PATH="$BIN:$PATH" TEST_GH_LOG="$LOG" bash -c '
    set -uo pipefail
    source "$1"
    shift
    "$@"
  ' _ "$ADAPTER" "$@"
}

out="$(run_adapter wi_gh_list_repo_labels --repo o/r --limit 50)"
if [[ $? -eq 0 && "$out" == '[{"name":"capability-tier: frontier"}]' ]] && grep -Fq "label list -R o/r --limit 50 --json name" "$LOG"; then
  pass "wi_gh_list_repo_labels routes repo and limit through gh"
else
  fail "wi_gh_list_repo_labels: out=$out"
fi

out="$(run_adapter wi_gh_list_open_issues --repo o/r --limit 100)"
if [[ $? -eq 0 && "$out" != *$'\r'* && "$out" == *'"number":7'* ]]; then
  pass "wi_gh_list_open_issues returns CR-stripped issue JSON"
else
  fail "wi_gh_list_open_issues: out=$out"
fi

if out="$(run_adapter wi_gh_add_issue_label 7 "capability-tier: frontier" --repo o/r)" &&
  grep -Fq "issue edit 7 -R o/r --add-label capability-tier: frontier" "$LOG"; then
  pass "wi_gh_add_issue_label invokes gh issue edit with repo and label"
else
  fail "wi_gh_add_issue_label: out=$out"
fi

out="$(run_adapter wi_gh_viewer_identity)"
if [[ $? -eq 0 && "$out" == "octocat User" ]]; then
  pass "wi_gh_viewer_identity returns login and type"
else
  fail "wi_gh_viewer_identity: out=$out"
fi

out="$(run_adapter wi_gh_list_issue_comments o/r 7 --jq '.[] | .user.login')"
if [[ $? -eq 0 && "$out" == "octocat" ]]; then
  pass "wi_gh_list_issue_comments passes optional --jq"
else
  fail "wi_gh_list_issue_comments: out=$out"
fi

body_file="$TMP/body.md"
printf 'hello\nworld\n' >"$body_file"
out="$(run_adapter wi_gh_create_issue_comment o/r 7 "$body_file" --jq '.user.login')"
if [[ $? -eq 0 && "$out" == "octocat" ]] && grep -Fq "api --method POST repos/o/r/issues/7/comments -F body=@$body_file" "$LOG"; then
  pass "wi_gh_create_issue_comment posts body file"
else
  fail "wi_gh_create_issue_comment: out=$out"
fi

if out="$(run_adapter wi_gh_update_issue_comment o/r 42 --body "updated")" &&
  grep -Fq "api --method PATCH repos/o/r/issues/comments/42 -f body=updated" "$LOG"; then
  pass "wi_gh_update_issue_comment patches inline body"
else
  fail "wi_gh_update_issue_comment: out=$out"
fi

out="$(run_adapter wi_gh_get_issue_comment_body o/r 42)"
if [[ $? -eq 0 && "$out" == $'hello\nworld' ]]; then
  pass "wi_gh_get_issue_comment_body extracts CR-stripped comment body"
else
  fail "wi_gh_get_issue_comment_body: out=[$out]"
fi

out="$(run_adapter wi_gh_collaborator_permission o/r octocat)"
if [[ $? -eq 0 && "$out" == "write" ]]; then
  pass "wi_gh_collaborator_permission returns permission string"
else
  fail "wi_gh_collaborator_permission: out=$out"
fi

out="$(run_adapter wi_gh_run repo view)"
if [[ $? -eq 0 && "$out" == "o/r" ]]; then
  pass "wi_gh_run forwards arbitrary read commands through lib/gh.sh"
else
  fail "wi_gh_run: out=$out"
fi

out="$(run_under_gh_cool_down "$TMP/cool" bash -c 'source "$1"; wi_gh_list_repo_labels --repo o/r' _ "$ADAPTER" 2>/dev/null)"
rc=$?
if [[ $rc -eq 75 && -z "$out" && ! -e "$TMP/cool/gh-called" ]]; then
  pass "adapter respects lib/gh.sh rate-limit cool-down (exit 75, gh not invoked)"
else
  fail "cool-down check: rc=$rc out=$out"
fi

((FAILED == 0)) || exit 1
echo "all passed"
