#!/usr/bin/env bash
# shellcheck disable=SC2154  # FAILED/CASE_NUM initialized by the sourced helper
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/set-labels.sh"
PLUGIN_ROOT="$(dirname "$S")"
while [[ "$PLUGIN_ROOT" != "/" && ! -f "$PLUGIN_ROOT/.claude-plugin/plugin.json" ]]; do
  PLUGIN_ROOT="$(dirname "$PLUGIN_ROOT")"
done
# shellcheck source=plugins/work-items/tools/work-item-tracker/lib/verb-test-helpers.sh
source "$PLUGIN_ROOT/tools/work-item-tracker/lib/verb-test-helpers.sh"

assert_help "$S"
assert_usage_error "$S"
assert_usage_error "$S" "github:o/r#1"
assert_usage_error "$S" "github:o/r#1" --add ""
assert_usage_error "$S" "local-markdown:o/r#1" --add "needs-human"

command -v jq >/dev/null 2>&1 || skip_suite "jq not on PATH"

STUB="$TMP_ROOT/bin"
LOG="$TMP_ROOT/gh.log"
BODY="$TMP_ROOT/body.json"
ISSUES_FIXTURE="$PLUGIN_ROOT/skills/morning-brief/fixtures/rest-open-issues.json"
[[ -f "$ISSUES_FIXTURE" ]] || {
  printf 'missing fixture: %s\n' "$ISSUES_FIXTURE" >&2
  exit 1
}
mkdir -p "$STUB"
cat >"$STUB/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_STUB_LOG"
case "$*" in
  *"issues/"*"/labels?per_page=100"*)
    names="${GH_STUB_CURRENT_NAMES:-agent-ready,area: ci}"
    jq -c --arg names "$names" '
      ([.[] | .labels[]][0]) as $tmpl
      | [($names | split(",")[] | select(length > 0)) as $n
         | $tmpl + {name: $n, url: ("https://api.github.com/repos/o/r/labels/" + ($n | @uri))}]
    ' "$GH_STUB_ISSUES_FIXTURE"
    exit 0
    ;;
  *"--method DELETE"*"/labels/"*)
    [[ -z "${GH_STUB_DEL_ERR:-}" ]] || { printf '%s\n' "$GH_STUB_DEL_ERR" >&2; exit 1; }
    exit 0
    ;;
  *"--method POST"*"/labels"*)
    cat >"$GH_STUB_BODY"
    [[ -z "${GH_STUB_ADD_ERR:-}" ]] || { printf '%s\n' "$GH_STUB_ADD_ERR" >&2; exit 1; }
    jq -c --slurpfile body "$GH_STUB_BODY" '
      ([.[] | .labels[]][0]) as $tmpl
      | [$body[0].labels[] as $n
         | $tmpl + {name: $n, url: ("https://api.github.com/repos/o/r/labels/" + ($n | @uri))}]
    ' "$GH_STUB_ISSUES_FIXTURE"
    exit 0
    ;;
esac
printf 'gh-stub: unhandled %s\n' "$*" >&2
exit 90
EOF
chmod +x "$STUB/gh"

run() {
  : >"$LOG"
  : >"$BODY"
  OUT="$(PATH="$STUB:$PATH" GH_STUB_LOG="$LOG" GH_STUB_BODY="$BODY" GH_STUB_ISSUES_FIXTURE="$ISSUES_FIXTURE" WIT_WRITE_SPACING_S=0 bash "$S" "$@" 2>"$TMP_ROOT/err")"
  RC=$?
  ERR="$(<"$TMP_ROOT/err")"
}

run "github:o/r#9" --add "needs-human" --remove "agent-ready,needs-spec"
assert_eq "add+remove → exit 0" "0" "$RC"
assert_eq "added reports needs-human" '["needs-human"]' "$(jq -c '.added' <<<"$OUT")"
assert_eq "removed reports only present labels" '["agent-ready"]' "$(jq -c '.removed' <<<"$OUT")"
assert_eq "final labels keep non-removed labels" '["area: ci","needs-human"]' "$(jq -c '.labels' <<<"$OUT")"
assert_contains "DELETE removes present label" "$(<"$LOG")" "--method DELETE repos/o/r/issues/9/labels/agent-ready"
assert_not_contains "DELETE skips absent label" "$(<"$LOG")" "needs-spec"
assert_eq "POST sends JSON labels array" '{"labels":["needs-human"]}' "$(jq -c . "$BODY")"
POST_LINE="$(grep -n -- '--method POST' "$LOG" | head -n 1 | cut -d: -f1)"
DEL_LINE="$(grep -n -- '--method DELETE' "$LOG" | head -n 1 | cut -d: -f1)"
assert_eq "POST runs before DELETE" "true" "$([[ -n "$POST_LINE" && -n "$DEL_LINE" && "$POST_LINE" -lt "$DEL_LINE" ]] && echo true || echo false)"

GH_STUB_CURRENT_NAMES='needs-human,area: ci' run "github:o/r#9" --add "needs-owner-decision" --remove "needs-human"
assert_eq "hold-to-hold transition → exit 0" "0" "$RC"
POST_LINE="$(grep -n -- '--method POST' "$LOG" | head -n 1 | cut -d: -f1)"
DEL_LINE="$(grep -n -- '--method DELETE' "$LOG" | head -n 1 | cut -d: -f1)"
assert_eq "hold-to-hold adds replacement before deleting prior hold" "true" "$([[ -n "$POST_LINE" && -n "$DEL_LINE" && "$POST_LINE" -lt "$DEL_LINE" ]] && echo true || echo false)"

GH_STUB_CURRENT_NAMES='needs-human,area: ci' GH_STUB_ADD_ERR="HTTP 500: Internal Server Error" run "github:o/r#9" --add "needs-owner-decision" --remove "needs-human"
assert_eq "failed POST during hold transition exits non-zero" "true" "$([[ "$RC" -ne 0 ]] && echo true || echo false)"
assert_eq "failed POST skips DELETE so existing hold stays intact" "" "$(grep -- '--method DELETE' "$LOG")"

GH_STUB_CURRENT_NAMES='needs-human,area: ci' run "github:o/r#9" --add "needs-human" --remove "agent-ready"
assert_eq "idempotent add when already present → exit 0" "0" "$RC"
assert_eq "no POST when already present" "" "$(grep -- '--method POST' "$LOG")"
assert_eq "added empty when already present" '[]' "$(jq -c '.added' <<<"$OUT")"

GH_STUB_DEL_ERR="HTTP 404: Not Found" run "github:o/r#9" --remove "agent-ready"
assert_eq "404 on DELETE is tolerated" "0" "$RC"
assert_eq "404 label not reported as removed" '[]' "$(jq -c '.removed' <<<"$OUT")"

GH_STUB_ADD_ERR="HTTP 401: Bad credentials" run "github:o/r#9" --add "needs-human"
assert_eq "auth error maps to exit 4" "4" "$RC"
assert_contains "auth error reports stderr" "$ERR" "401"

[[ $FAILED -eq 0 ]] || exit 1
