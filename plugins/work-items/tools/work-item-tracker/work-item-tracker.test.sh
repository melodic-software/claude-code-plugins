#!/usr/bin/env bash
# test-scope: plugins/work-items/tools/work-item-tracker/seeds/*/capabilities.json
# test-scope: plugins/work-items/tools/work-item-tracker/adapters/local-markdown/* plugins/work-items/tools/work-item-tracker/adapters/*/capabilities.json
# test-scope: plugins/work-items/tools/work-item-tracker/lib/id.sh plugins/work-items/tools/work-item-tracker/lib/lease.sh
# test-scope: plugins/work-items/tools/work-item-tracker/adapters/github/get-field-options.sh plugins/work-items/tools/work-item-tracker/adapters/github/set-fields.sh plugins/work-items/tools/work-item-tracker/adapters/github/set-labels.sh plugins/work-items/tools/work-item-tracker/adapters/github/common.sh
set -uo pipefail
unset RUNNER_TEMP GITHUB_ACTIONS

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISPATCHER="$SCRIPT_DIR/work-item-tracker.sh"
source "$SCRIPT_DIR/tests/lib.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not on PATH"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAKE_DIR="$TEST_TMPDIR/adapters/fake"
mkdir -p "$FAKE_DIR"
cat >"$FAKE_DIR/capabilities.json" <<'EOF'
{
  "schema_version": "1.0",
  "provider": "fake",
  "verbs": {
    "create-item": false,
    "get-item": true,
    "claim": true,
    "renew-lease": true,
    "reclaim": true,
    "link-blocks": true,
    "add-sub-item": true,
    "list-items": true,
    "list-sub-items": true,
    "capabilities": true
  }
}
EOF
cat >"$FAKE_DIR/capabilities.sh" <<EOF
#!/usr/bin/env bash
jq -c . "$FAKE_DIR/capabilities.json"
EOF
cat >"$FAKE_DIR/list-items.sh" <<'EOF'
#!/usr/bin/env bash
[[ -n "${FAKE_ARGS_LOG:-}" ]] && printf '%s\n' "$*" >>"$FAKE_ARGS_LOG"
printf '%s\r\n' '{"schema_version":"1.0","items":[{"id":"fake:o/r#1","state":"open","assignees":[],"labels":["area: ci"],"blocked_by_count":0},{"id":"fake:o/r#2","state":"open","assignees":[],"labels":["needs-human","Area: CI"],"blocked_by_count":0},{"id":"fake:o/r#3","state":"open","assignees":[],"labels":[],"blocked_by_count":1}],"truncated":false}'
EOF
cat >"$FAKE_DIR/list-sub-items.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '{"schema_version":"1.0","items":[]}'
EOF
cat >"$FAKE_DIR/get-item.sh" <<'EOF'
#!/usr/bin/env bash
printf '{"schema_version":"1.0","id":"fake:o/r#1"}\n'
EOF

BINDING="$TEST_TMPDIR/binding.json"
printf '%s\n' '{"schema_version":"1.0","provider":"fake","config":{"lease_ttl_hours":24}}' >"$BINDING"

run_dispatcher() {
  WORK_ITEM_TRACKER_BINDING="$BINDING" WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" \
    bash "$DISPATCHER" "$@"
}

run_dispatcher >/dev/null 2>&1
assert_eq "no verb → exit 2" "2" "$?"

run_dispatcher bogus-verb >/dev/null 2>&1
assert_eq "unknown verb → exit 2" "2" "$?"

ERR="$(cd "$TEST_TMPDIR" && WORK_ITEM_TRACKER_BINDING="$TEST_TMPDIR/nope.json" bash "$DISPATCHER" capabilities 2>&1 >/dev/null)"
assert_eq "missing binding → exit 3" "3" "$?"
assert_contains "missing binding points at /work-items:setup" "$ERR" "/work-items:setup"

BAD="$TEST_TMPDIR/bad.json"
printf 'nope\n' >"$BAD"
WORK_ITEM_TRACKER_BINDING="$BAD" bash "$DISPATCHER" capabilities >/dev/null 2>&1
assert_eq "invalid binding → exit 3" "3" "$?"

NOPROV="$TEST_TMPDIR/noprov.json"
printf '%s\n' '{"schema_version":"1.0","provider":"ghost","config":{"lease_ttl_hours":24}}' >"$NOPROV"
WORK_ITEM_TRACKER_BINDING="$NOPROV" WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" bash "$DISPATCHER" capabilities >/dev/null 2>&1
assert_eq "missing adapter dir → exit 3" "3" "$?"

make_skew_adapter() {
  local provider="$1" version_json="$2"
  local dir="$TEST_TMPDIR/adapters/$provider"
  mkdir -p "$dir"
  printf '%s\n' "{$version_json\"provider\":\"$provider\",\"verbs\":{\"capabilities\":true}}" \
    >"$dir/capabilities.json"
  cat >"$dir/capabilities.sh" <<EOF
#!/usr/bin/env bash
jq -c . "$dir/capabilities.json"
EOF
  printf '%s\n' "{\"schema_version\":\"1.0\",\"provider\":\"$provider\",\"config\":{\"lease_ttl_hours\":24}}" \
    >"$TEST_TMPDIR/$provider-binding.json"
}

run_skew() {
  local provider="$1"
  shift
  WORK_ITEM_TRACKER_BINDING="$TEST_TMPDIR/$provider-binding.json" WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" \
    bash "$DISPATCHER" "$@"
}

make_skew_adapter "noversion" ""
ERR="$(run_skew noversion capabilities 2>&1 >/dev/null)"
assert_eq "manifest without schema_version → exit 3" "3" "$?"
assert_contains "unversioned-manifest error names schema_version" "$ERR" "schema_version"

make_skew_adapter "newermajor" "\"schema_version\":\"2.0\","
ERR="$(run_skew newermajor capabilities 2>&1 >/dev/null)"
assert_eq "newer-major manifest → exit 3" "3" "$?"
assert_contains "newer-major error says update the plugin" "$ERR" "update the work-items plugin"

make_skew_adapter "oldermajor" "\"schema_version\":\"0.9\","
ERR="$(run_skew oldermajor capabilities 2>&1 >/dev/null)"
assert_eq "older-major manifest → exit 3" "3" "$?"
assert_contains "older-major error says regenerate the adapter" "$ERR" "update or regenerate the adapter"

make_skew_adapter "leadingzero" "\"schema_version\":\"08.0\","
ERR="$(run_skew leadingzero capabilities 2>&1 >/dev/null)"
assert_eq "leading-zero major manifest → exit 3" "3" "$?"
assert_contains "leading-zero error says update the plugin" "$ERR" "update the work-items plugin"

make_skew_adapter "newerminor" "\"schema_version\":\"1.99\","
OUT="$(run_skew newerminor capabilities 2>/dev/null)"
assert_eq "newer-minor manifest proceeds → exit 0" "0" "$?"
assert_eq "newer-minor capabilities passthrough intact" "newerminor" "$(jq -r '.provider' <<<"$OUT")"
ERR="$(run_skew newerminor capabilities 2>&1 >/dev/null)"
assert_contains "newer-minor proceeds with a stderr notice" "$ERR" "newer than core"

ERR="$(run_dispatcher create-item --title x 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "declared-false verb → exit 6" "6" "$RC_CAPTURE"
assert_contains "exit-6 stderr names verb + provider" "$ERR" "create-item"

ERR="$(run_dispatcher release "fake:o/r#1" --lease-comment-id 1 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "undeclared release verb → exit 6" "6" "$RC_CAPTURE"
assert_contains "exit-6 stderr names the release verb" "$ERR" "release"

ERR="$(run_dispatcher label-provenance "fake:o/r#1" --label agent-ready 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "undeclared label-provenance verb → exit 6" "6" "$RC_CAPTURE"
assert_contains "exit-6 stderr names the label-provenance verb" "$ERR" "label-provenance"

ERR="$(run_dispatcher set-fields "fake:o/r#1" --field 1=2 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "undeclared set-fields verb → exit 6" "6" "$RC_CAPTURE"
assert_contains "exit-6 stderr names the set-fields verb" "$ERR" "set-fields"

ERR="$(run_dispatcher get-field-options --field Size 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "undeclared get-field-options verb → exit 6" "6" "$RC_CAPTURE"
assert_contains "exit-6 stderr names the get-field-options verb" "$ERR" "get-field-options"

ERR="$(run_dispatcher add-recurrence "fake:o/r#1" --source-link https://example.com/1 --note seen 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "undeclared add-recurrence verb → exit 6" "6" "$RC_CAPTURE"
assert_contains "exit-6 stderr names the add-recurrence verb" "$ERR" "add-recurrence"

for v in set-native-status put-artifact list-artifacts get-artifact link-relates unlink-relates list-relates; do
  ERR="$(run_dispatcher "$v" "fake:o/r#1" 2>&1 >/dev/null)"
  RC_CAPTURE=$?
  assert_eq "undeclared $v verb → exit 6" "6" "$RC_CAPTURE"
  assert_contains "exit-6 stderr names the $v verb" "$ERR" "$v"
done

OUT="$(run_dispatcher capabilities)"
assert_eq "capabilities → exit 0" "0" "$?"
assert_eq "capabilities schema_version" "1.0" "$(jq -r '.schema_version' <<<"$OUT")"

OUT="$(run_dispatcher list-frontier)"
assert_eq "list-frontier → exit 0" "0" "$?"
assert_not_contains "frontier stdout CR-free" "$OUT" "$(printf '\r')"
IDS="$(jq -r '[.items[].id] | join(",")' <<<"$OUT")"
assert_eq "frontier keeps unblocked+unassigned" "fake:o/r#1,fake:o/r#2" "$IDS"

OUT="$(run_dispatcher list-frontier --autonomous)"
IDS="$(jq -r '[.items[].id] | join(",")' <<<"$OUT")"
assert_eq "autonomous frontier drops needs-human" "fake:o/r#1" "$IDS"

run_dispatcher list-frontier --bogus >/dev/null 2>&1
assert_eq "list-frontier bad flag → exit 2" "2" "$?"

ERR="$(run_dispatcher list-frontier --parent 'fake:o/r#9' --repo o/r 2>&1 >/dev/null)"
RC_CAPTURE=$?
assert_eq "list-frontier --parent + --repo → exit 2" "2" "$RC_CAPTURE"
assert_contains "--parent + --repo error names --repo/--parent" "$ERR" "--repo is not valid with --parent"

export FAKE_ARGS_LOG="$TEST_TMPDIR/fake-args.log"

: >"$FAKE_ARGS_LOG"
OUT="$(run_dispatcher list-items)"
assert_eq "list-items → exit 0" "0" "$?"
assert_not_contains "list-items stdout CR-free" "$OUT" "$(printf '\r')"
assert_eq "list-items returns the raw listing" "3" "$(jq '.items | length' <<<"$OUT")"
assert_eq "list-items asks the adapter for open items by default" "--state open" "$(cat "$FAKE_ARGS_LOG")"

: >"$FAKE_ARGS_LOG"
run_dispatcher list-items --state all --repo o/r >/dev/null
assert_eq "list-items passes --state and --repo through" "--state all --repo o/r" "$(cat "$FAKE_ARGS_LOG")"

: >"$FAKE_ARGS_LOG"
OUT="$(run_dispatcher list-items --label "area: ci")"
assert_eq "list-items --label without the adapter filter → exit 0" "0" "$?"
assert_eq "an adapter that does not declare the filter gets no --label" "--state open" "$(cat "$FAKE_ARGS_LOG")"
assert_eq "core keeps only the exact label match" "fake:o/r#1" "$(jq -r '[.items[].id] | join(",")' <<<"$OUT")"
assert_eq "core keeps the adapter's truncated flag" "false" "$(jq -c '.truncated' <<<"$OUT")"

OUT="$(run_dispatcher list-frontier --label "area: ci")"
assert_eq "list-frontier --label filters the frontier" "fake:o/r#1" "$(jq -r '[.items[].id] | join(",")' <<<"$OUT")"

cp "$FAKE_DIR/capabilities.json" "$TEST_TMPDIR/fake-capabilities.json"
jq '.features = {list_items_label_filter: true}' "$TEST_TMPDIR/fake-capabilities.json" >"$FAKE_DIR/capabilities.json"
: >"$FAKE_ARGS_LOG"
OUT="$(run_dispatcher list-frontier --autonomous --label "area: ci")"
assert_eq "an adapter that declares the filter gets --label" "--state open --label area: ci" "$(cat "$FAKE_ARGS_LOG")"
assert_eq "core still filters exactly after a provider label filter" "fake:o/r#1" \
  "$(jq -r '[.items[].id] | join(",")' <<<"$OUT")"
cp "$TEST_TMPDIR/fake-capabilities.json" "$FAKE_DIR/capabilities.json"
unset FAKE_ARGS_LOG

HIST_DIR="$TEST_TMPDIR/adapters/histfake"
mkdir -p "$HIST_DIR"
jq '.provider = "histfake"' "$FAKE_DIR/capabilities.json" >"$HIST_DIR/capabilities.json"
cat >"$HIST_DIR/get-item.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$HIST_ARGS_LOG"
if [[ "${2:-}" == "--history" ]]; then
  [[ -n "${HIST_FAIL:-}" ]] && { echo "events read failed" >&2; exit 8; }
  printf '%s\n' '{"schema_version":"1.0","id":"histfake:o/r#1","state":"open","state_history":{"available":true,"events":[{"state":"closed","at":"2026-01-01T00:00:00Z","actor":"a"},{"state":"reopened","at":"2026-01-02T00:00:00Z","actor":"b"}],"reopen_count":1,"reason":null}}'
else
  printf '%s\n' '{"schema_version":"1.0","id":"histfake:o/r#1","state":"open"}'
fi
EOF
HIST_BINDING="$TEST_TMPDIR/histfake-binding.json"
printf '%s\n' '{"schema_version":"1.0","provider":"histfake","config":{"lease_ttl_hours":24}}' >"$HIST_BINDING"
export HIST_ARGS_LOG="$TEST_TMPDIR/hist-args.log"
run_hist() {
  WORK_ITEM_TRACKER_BINDING="$HIST_BINDING" WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" bash "$DISPATCHER" "$@"
}

: >"$HIST_ARGS_LOG"
OUT="$(run_hist get-item "histfake:o/r#1" --history)"
assert_eq "get-item --history without the feature → exit 0" "0" "$?"
assert_eq "an adapter without state_history gets no --history" "histfake:o/r#1" "$(cat "$HIST_ARGS_LOG")"
assert_eq "core marks the history not available" "false|null|null" \
  "$(jq -r '"\(.state_history.available)|\(.state_history.events)|\(.state_history.reopen_count)"' <<<"$OUT")"
assert_contains "the reason names the provider" "$(jq -r '.state_history.reason' <<<"$OUT")" \
  "state history not available for provider 'histfake'"
assert_eq "the item fields pass through" "open" "$(jq -r '.state' <<<"$OUT")"

: >"$HIST_ARGS_LOG"
OUT="$(run_hist get-item "histfake:o/r#1")"
assert_eq "plain get-item carries no state_history" "false" "$(jq 'has("state_history")' <<<"$OUT")"

jq '.features = {state_history: true}' "$FAKE_DIR/capabilities.json" | jq '.provider = "histfake"' >"$HIST_DIR/capabilities.json"
: >"$HIST_ARGS_LOG"
OUT="$(run_hist get-item "histfake:o/r#1" --history)"
assert_eq "an adapter that declares state_history gets --history" "histfake:o/r#1 --history" "$(cat "$HIST_ARGS_LOG")"
assert_eq "the adapter's history passes through" "true|1" \
  "$(jq -r '"\(.state_history.available)|\(.state_history.reopen_count)"' <<<"$OUT")"

OUT="$(HIST_FAIL=1 run_hist get-item "histfake:o/r#1" --history 2>/dev/null)"
assert_eq "a failed history read keeps the adapter's exit code" "8" "$?"
assert_eq "a failed history read prints nothing" "" "$OUT"

run_hist get-item --history >/dev/null 2>&1
assert_eq "get-item --history without an id → exit 2" "2" "$?"
run_hist get-item "histfake:o/r#1" --history --history >/dev/null 2>&1
assert_eq "get-item --history twice → exit 2" "2" "$?"
unset HIST_ARGS_LOG

run_dispatcher list-items --autonomous >/dev/null 2>&1
assert_eq "list-items --autonomous → exit 2" "2" "$?"
run_dispatcher list-frontier --state all >/dev/null 2>&1
assert_eq "list-frontier --state → exit 2" "2" "$?"
run_dispatcher list-items --label >/dev/null 2>&1
assert_eq "--label without a value → exit 2" "2" "$?"
run_dispatcher list-items --label "" >/dev/null 2>&1
assert_eq "--label with an empty value → exit 2" "2" "$?"

make_fake_adapter() {
  local dir="$1" sentinel="$2"
  mkdir -p "$dir"
  printf '%s\n' "{\"schema_version\":\"1.0\",\"provider\":\"$sentinel\",\"verbs\":{\"capabilities\":true}}" \
    >"$dir/capabilities.json"
  cat >"$dir/capabilities.sh" <<EOF
#!/usr/bin/env bash
jq -c . "$dir/capabilities.json"
EOF
}

PROJECT="$TEST_TMPDIR/project"
LOCAL_ADAPTERS="$PROJECT/tools/work-item-tracker/adapters"

make_fake_adapter "$LOCAL_ADAPTERS/acme" "acme-local"
ACME_BINDING="$TEST_TMPDIR/acme.json"
printf '%s\n' '{"schema_version":"1.0","provider":"acme","config":{"lease_ttl_hours":24}}' >"$ACME_BINDING"
OUT="$(WORK_ITEM_TRACKER_BINDING="$ACME_BINDING" CLAUDE_PROJECT_DIR="$PROJECT" bash "$DISPATCHER" capabilities 2>/dev/null)"
assert_eq "consumer-local resolves an unshipped provider" "acme-local" "$(jq -r '.provider' <<<"$OUT")"

make_fake_adapter "$LOCAL_ADAPTERS/local-markdown" "local-markdown-shadow"
LM_BINDING="$TEST_TMPDIR/lm.json"
printf '%s\n' '{"schema_version":"1.0","provider":"local-markdown","config":{"lease_ttl_hours":24,"storage_dir":"/tmp/wit-x"}}' >"$LM_BINDING"
OUT="$(WORK_ITEM_TRACKER_BINDING="$LM_BINDING" CLAUDE_PROJECT_DIR="$PROJECT" bash "$DISPATCHER" capabilities 2>/dev/null)"
assert_eq "consumer-local shadows a bundled adapter" "local-markdown-shadow" "$(jq -r '.provider' <<<"$OUT")"

EMPTY_PROJECT="$TEST_TMPDIR/empty-project"
mkdir -p "$EMPTY_PROJECT"
OUT="$(WORK_ITEM_TRACKER_BINDING="$LM_BINDING" CLAUDE_PROJECT_DIR="$EMPTY_PROJECT" bash "$DISPATCHER" capabilities 2>/dev/null)"
assert_eq "plugin-bundled adapter is the fallback" "local-markdown" "$(jq -r '.provider' <<<"$OUT")"

OUT="$(WORK_ITEM_TRACKER_BINDING="$BINDING" WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" CLAUDE_PROJECT_DIR="$PROJECT" bash "$DISPATCHER" capabilities 2>/dev/null)"
assert_eq "WIT_ADAPTERS_DIR override wins over consumer-local" "fake" "$(jq -r '.provider' <<<"$OUT")"

git init -q "$PROJECT"
mkdir -p "$PROJECT/deep"
OUT="$(cd "$PROJECT/deep" && env -u CLAUDE_PROJECT_DIR WORK_ITEM_TRACKER_BINDING="$ACME_BINDING" bash "$DISPATCHER" capabilities 2>/dev/null)"
assert_eq "bare shell resolves consumer-local via git toplevel" "acme-local" "$(jq -r '.provider' <<<"$OUT")"

run_dispatcher change-link "fake:o/r#1" >/dev/null 2>&1
assert_eq "change-link absent from verbs → exit 6" "6" "$?"

make_skew_adapter "linkfake" "\"schema_version\":\"1.0\","
jq '.verbs["change-link"] = true | .change_link = {branch_pattern: "^[a-z]+/(routine-issue-)?([0-9]+)-"}' \
  "$TEST_TMPDIR/adapters/linkfake/capabilities.json" >"$TEST_TMPDIR/linkfake.json"
cp "$TEST_TMPDIR/linkfake.json" "$TEST_TMPDIR/adapters/linkfake/capabilities.json"
cat >"$TEST_TMPDIR/adapters/linkfake/change-link.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*"
EOF
assert_eq "--branch hands the last capture to --branch-ref" "--repo o/r --branch-ref 42" \
  "$(run_skew linkfake change-link --branch feat/42-slug --repo o/r)"
assert_eq "--branch reads the routine form" "--branch-ref 7" \
  "$(run_skew linkfake change-link --branch chore/routine-issue-7-x)"
assert_eq "an id passes through untouched" "fake:o/r#1" "$(run_skew linkfake change-link "fake:o/r#1")"
run_skew linkfake change-link --branch main >/dev/null 2>&1
assert_eq "a branch with no item reference → exit 5" "5" "$?"
run_skew linkfake change-link --branch >/dev/null 2>&1
assert_eq "--branch without a value → exit 2" "2" "$?"

make_skew_adapter "bodyfake" "\"schema_version\":\"1.0\","
jq '.verbs["create-item"] = true' "$TEST_TMPDIR/adapters/bodyfake/capabilities.json" >"$TEST_TMPDIR/bodyfake.json"
cp "$TEST_TMPDIR/bodyfake.json" "$TEST_TMPDIR/adapters/bodyfake/capabilities.json"
cat >"$TEST_TMPDIR/adapters/bodyfake/create-item.sh" <<'EOF'
#!/usr/bin/env bash
jq -cn '$ARGS.positional' --args -- "$@"
EOF
BODY_SRC="$TEST_TMPDIR/item-body.md"
# shellcheck disable=SC2016 # the backticks and $(id) are the literal text under test
printf '%s\n' '## What to build' 'run `git status` and $(id) literally' >"$BODY_SRC"
# shellcheck disable=SC2016 # same literal text, expected verbatim
assert_eq "--body-file becomes one literal --body argument" \
  '["--title","t","--labels","a,b","--body","## What to build\nrun `git status` and $(id) literally"]' \
  "$(run_skew bodyfake create-item --title t --body-file "$BODY_SRC" --labels a,b)"
assert_eq "--body still passes through untouched" '["--title","t","--body","inline"]' \
  "$(run_skew bodyfake create-item --title t --body inline)"
assert_eq "a --body value spelled --body-file is not read as the flag" \
  '["--title","t","--body","--body-file"]' \
  "$(run_skew bodyfake create-item --title t --body --body-file)"
run_skew bodyfake create-item --title t --body x --body-file "$BODY_SRC" >/dev/null 2>&1
assert_eq "--body with --body-file → exit 2" "2" "$?"
run_skew bodyfake create-item --title t --body-file "$TEST_TMPDIR/missing.md" >/dev/null 2>&1
assert_eq "unreadable --body-file → exit 2" "2" "$?"
: >"$TEST_TMPDIR/empty-body.md"
run_skew bodyfake create-item --title t --body-file "$TEST_TMPDIR/empty-body.md" >/dev/null 2>&1
assert_eq "empty --body-file → exit 2" "2" "$?"
run_skew bodyfake create-item --title t --body-file >/dev/null 2>&1
assert_eq "--body-file without a value → exit 2" "2" "$?"

for m in "$SCRIPT_DIR"/adapters/*/capabilities.json "$SCRIPT_DIR"/seeds/*/capabilities.json; do
  p="$(jq -r '.change_link.branch_pattern' "$m")"
  a="$(basename "$(dirname "$m")")"
  case "$a" in jira | linear) ref="ENG-12" ;; *) ref="12" ;; esac
  if [[ "feat/${ref}-slug" =~ $p ]]; then
    assert_eq "$a grammar captures the ref last" "$ref" "${BASH_REMATCH[${#BASH_REMATCH[@]} - 1]}"
  else
    fail "$a grammar matches feat/${ref}-slug" "match" "no match"
  fi
  if [[ "feat/${ref}oops" =~ $p ]]; then
    fail "$a grammar needs a delimiter after the ref" "no match" "matched"
  else
    pass "$a grammar needs a delimiter after the ref"
  fi
done

STATUS_STUB="$TEST_TMPDIR/status-stub-bin"
mkdir -p "$STATUS_STUB"
cat >"$STATUS_STUB/gh" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do
  case "$a" in
  orgs/*/issue-fields)
    case "$STATUS_FIELDS" in
    present) printf '%s\n' '[{"data_type":"single_select","id":15462270,"name":"Size","options":[{"id":1,"name":"Small"}]},{"data_type":"single_select","id":48625799,"name":"Work status","options":[{"id":2,"name":"needs-triage"},{"id":3,"name":"agent-ready"}]}]' ;;
    absent) printf '%s\n' '[{"data_type":"single_select","id":15462270,"name":"Size","options":[{"id":1,"name":"Small"}]}]' ;;
    *) printf '%s\n' "$STATUS_FIELDS" >&2; exit 1 ;;
    esac
    exit 0
    ;;
  esac
done
exit 90
EOF
chmod +x "$STATUS_STUB/gh"
STATUS_GH_BINDING="$TEST_TMPDIR/status-github.json"
printf '%s\n' '{"schema_version":"1.0","provider":"github","config":{"lease_ttl_hours":24}}' >"$STATUS_GH_BINDING"

run_status_github() {
  OUT="$(STATUS_FIELDS="$1" PATH="$STATUS_STUB:$PATH" WORK_ITEM_TRACKER_BINDING="$STATUS_GH_BINDING" \
    WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" bash "$DISPATCHER" status-storage --repo o/r 2>/dev/null)"
  RC=$?
}

run_status_github present
assert_eq "status-storage github, field present → exit 0" "0" "$RC"
assert_eq "status-storage github, field present → field" "field" "$(jq -r '.storage' <<<"$OUT")"
assert_eq "status-storage github, field present names the field" "Work status" "$(jq -r '.field' <<<"$OUT")"

run_status_github absent
assert_eq "status-storage github, field absent → exit 0" "0" "$RC"
assert_eq "status-storage github, field absent → labels" "labels" "$(jq -r '.storage' <<<"$OUT")"
assert_eq "status-storage github, labels names no field" "null" "$(jq -r '.field' <<<"$OUT")"

run_status_github "gh: Not Found (HTTP 404)"
assert_eq "status-storage github, user-owned repo listing → exit 0" "0" "$RC"
assert_eq "status-storage github, user-owned repo listing → labels" "labels" "$(jq -r '.storage' <<<"$OUT")"

run_status_github "gh: Forbidden (HTTP 403)"
assert_eq "status-storage github, listing without read:org → exit 0" "0" "$RC"
assert_eq "status-storage github, listing without read:org → labels" "labels" "$(jq -r '.storage' <<<"$OUT")"

run_status_github "gh: API rate limit exceeded for user ID 1. (HTTP 403)"
assert_eq "status-storage github, rate-limited 403 → adapter's exit 4" "4" "$RC"
assert_eq "status-storage github, rate-limited 403 → no answer" "" "$OUT"

run_status_github "To get started with GitHub CLI, please run: gh auth login (not logged in)"
assert_eq "status-storage github, gh not logged in → adapter's exit 4" "4" "$RC"

run_status_github "dial tcp: connection refused"
assert_eq "status-storage github, provider unreachable → adapter's exit 8" "8" "$RC"
assert_eq "status-storage github, provider unreachable → no answer" "" "$OUT"

FIELD_DIR="$TEST_TMPDIR/adapters/fieldfake"
mkdir -p "$FIELD_DIR"
printf '%s\n' '{"schema_version":"1.0","provider":"fieldfake","verbs":{"list-items":true,"get-field-options":true,"get-statuses":true,"capabilities":true}}' \
  >"$FIELD_DIR/capabilities.json"
cat >"$FIELD_DIR/list-items.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '{"schema_version":"1.0","items":[{"id":"fieldfake:o/r#1","state":"open","assignees":[],"labels":["needs-human"],"blocked_by_count":0},{"id":"fieldfake:o/r#2","state":"open","assignees":[],"labels":[],"blocked_by_count":0},{"id":"fieldfake:o/r#3","state":"open","assignees":[],"labels":["needs-spec"],"blocked_by_count":0},{"id":"fieldfake:o/r#4","state":"open","assignees":[],"labels":["provenance: untrusted"],"blocked_by_count":0},{"id":"fieldfake:o/r#5","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0}],"truncated":false}'
EOF
cat >"$FIELD_DIR/get-field-options.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "get-field-options $*" >>"$FIELD_LOG"
case "$FIELD_STORAGE" in
field) printf '%s\n' '{"schema_version":"1.0","field":"Work status","options":[{"id":1,"name":"agent-ready"}]}' ;;
labels) printf '%s\n' '{"schema_version":"1.0","field":"Work status","options":[]}' ;;
*) echo "provider unreachable" >&2; exit 8 ;;
esac
EOF
cat >"$FIELD_DIR/get-statuses.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "get-statuses $*" >>"$FIELD_LOG"
[[ "$FIELD_STATUSES" != "fail" ]] || { echo "rate limit" >&2; exit 8; }
[[ "$FIELD_STATUSES" != "config" ]] || { echo "status_trust: trust list unread" >&2; exit 3; }
printf '{"schema_version":"1.0","statuses":%s}\n' "$FIELD_STATUSES"
EOF
FIELD_BINDING="$TEST_TMPDIR/fieldfake.json"
printf '%s\n' '{"schema_version":"1.0","provider":"fieldfake","config":{"lease_ttl_hours":24}}' >"$FIELD_BINDING"
FIELD_LOG="$TEST_TMPDIR/fieldfake.log"
FIELD_ALL='{"fieldfake:o/r#1":"agent-ready","fieldfake:o/r#2":"needs-human","fieldfake:o/r#3":null,"fieldfake:o/r#4":"agent-ready","fieldfake:o/r#5":"agent-ready"}'

run_field_frontier() {
  : >"$FIELD_LOG"
  OUT="$(FIELD_STORAGE="$1" FIELD_STATUSES="$2" FIELD_LOG="$FIELD_LOG" WORK_ITEM_TRACKER_BINDING="$FIELD_BINDING" \
    WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" bash "$DISPATCHER" list-frontier "${@:3}" 2>"$TEST_TMPDIR/field.err")"
  RC=$?
  ERR="$(<"$TEST_TMPDIR/field.err")"
}
ids() { jq -r '[.items[].id | sub("^fieldfake:o/r"; "")] | join(",")' <<<"$OUT"; }

run_field_frontier field "$FIELD_ALL" --autonomous
assert_eq "field storage: autonomous frontier → exit 0" "0" "$RC"
assert_eq "on field storage a field hold holds, and a hold label holds only when the field is unset" "#1,#5" "$(ids)"
assert_contains "the statuses are read for the candidates" "$(cat "$FIELD_LOG")" "get-statuses --field Work status fieldfake:o/r#1"

run_field_frontier labels "$FIELD_ALL" --autonomous
assert_eq "label storage: the labels decide and no status is read" "#2,#5|0" "$(ids)|$(grep -c get-statuses "$FIELD_LOG")"

run_field_frontier field fail --autonomous
assert_eq "a failed status read fails closed with the adapter's exit" "8" "$RC"
assert_eq "a failed status read prints no envelope" "" "$OUT"
assert_contains "a failed status read says so" "$ERR" "Work status values unread"

run_field_frontier field config --autonomous
assert_eq "a status read refused for its trust configuration fails closed with exit 3" "3" "$RC"
assert_eq "a status read refused for its trust configuration prints no envelope" "" "$OUT"

BAD_DIR="$TEST_TMPDIR/adapters/badlabels"
mkdir -p "$BAD_DIR"
printf '%s\n' '{"schema_version":"1.0","provider":"badlabels","verbs":{"list-items":true,"capabilities":true}}' >"$BAD_DIR/capabilities.json"
cat >"$BAD_DIR/list-items.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '{"schema_version":"1.0","items":[{"id":"badlabels:o/r#1","state":"open","assignees":[],"labels":"needs-human","blocked_by_count":0}],"truncated":false}'
EOF
printf '%s\n' '{"schema_version":"1.0","provider":"badlabels","config":{"lease_ttl_hours":24}}' >"$TEST_TMPDIR/badlabels.json"
for args in "" --autonomous; do
  OUT="$(WORK_ITEM_TRACKER_BINDING="$TEST_TMPDIR/badlabels.json" WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" \
    bash "$DISPATCHER" list-frontier ${args:+"$args"} 2>"$TEST_TMPDIR/bad.err")"
  assert_eq "labels that are no list → exit 1 and no envelope (${args:-plain})" "1|" "$?|$OUT"
  assert_contains "labels that are no list name the item (${args:-plain})" "$(<"$TEST_TMPDIR/bad.err")" "badlabels:o/r#1: labels is not a list"
done

run_field_frontier field '{"fieldfake:o/r#1":null,"fieldfake:o/r#2":"needs-owner-decision","fieldfake:o/r#3":null,"fieldfake:o/r#4":null,"fieldfake:o/r#5":"ready"}' --autonomous
assert_eq "a hold state on the field drops the item, and an unset field leaves its labels to hold it" "#5" "$(ids)"

run_field_frontier unreachable "$FIELD_ALL" --autonomous
assert_eq "an unread status storage fails closed with the adapter's exit" "8" "$RC"
assert_eq "an unread status storage prints no envelope" "" "$OUT"

run_field_frontier field '"x"' --autonomous
assert_eq "a malformed status answer exits 1" "1" "$RC"
assert_eq "a malformed status answer prints no envelope" "" "$OUT"

run_field_frontier field "$FIELD_ALL"
assert_eq "the default frontier reads no status" "#1,#2,#3,#4,#5|" "$(ids)|$(cat "$FIELD_LOG")"

run_field_frontier field '{"fieldfake:o/r#1":"needs-human","fieldfake:o/r#2":"needs-triage","fieldfake:o/r#3":"needs-spec","fieldfake:o/r#4":"needs-triage","fieldfake:o/r#5":"agent-ready"}' --autonomous
assert_eq "a field that mirrors the labels changes no frontier answer" "#2,#5" "$(ids)"

printf '%s\n' '{"schema_version":"1.0","provider":"fieldfake","config":{"lease_ttl_hours":24,"role_labels":{"human-gated":"gated","owner-decision":"awaiting-owner"}}}' >"$FIELD_BINDING"
run_field_frontier field '{"fieldfake:o/r#1":"gated","fieldfake:o/r#2":"awaiting-owner","fieldfake:o/r#3":"needs-human","fieldfake:o/r#4":"needs-owner-decision","fieldfake:o/r#5":"agent-ready"}' --autonomous
assert_eq "with the hold roles remapped, the role label and the default name are both hold states" "#5" "$(ids)"

printf '%s\n' '{"schema_version":"1.0","provider":"fieldfake","config":{"lease_ttl_hours":24,"role_labels":{"owner-decision":""}}}' >"$FIELD_BINDING"
run_field_frontier field "$FIELD_ALL" --autonomous
assert_eq "a role label that cannot be resolved stops the frontier" "3|" "$RC|$OUT"

STATUS_LM_BINDING="$TEST_TMPDIR/status-local-markdown.json"
jq -n --arg dir "$TEST_TMPDIR/status-lm-items" \
  '{schema_version:"1.0",provider:"local-markdown",config:{lease_ttl_hours:24,storage_dir:$dir}}' \
  >"$STATUS_LM_BINDING"
OUT="$(WORK_ITEM_TRACKER_BINDING="$STATUS_LM_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" \
  bash "$DISPATCHER" status-storage 2>/dev/null)"
assert_eq "status-storage local-markdown → exit 0" "0" "$?"
assert_eq "status-storage local-markdown → labels" "labels" "$(jq -r '.storage' <<<"$OUT")"
assert_eq "status-storage local-markdown schema_version" "1.0" "$(jq -r '.schema_version' <<<"$OUT")"

run_dispatcher status-storage --bogus >/dev/null 2>&1
assert_eq "status-storage bad flag → exit 2" "2" "$?"

GH_ADAPTERS="$TEST_TMPDIR/gh-adapters"
mkdir -p "$GH_ADAPTERS/github"
printf '%s\n' '{"schema_version":"1.0","provider":"github","verbs":{"create-item":true,"get-item":true,"claim":true,"renew-lease":true,"release":true,"reclaim":true,"link-blocks":true,"add-sub-item":true,"list-items":true,"list-sub-items":true,"change-link":true,"capabilities":true}}' \
  >"$GH_ADAPTERS/github/capabilities.json"
for v in capabilities claim renew-lease release reclaim get-item list-items list-sub-items link-blocks add-sub-item create-item change-link; do
  cat >"$GH_ADAPTERS/github/$v.sh" <<'EOF'
#!/usr/bin/env bash
printf '{"schema_version":"1.0","items":[]}\n'
EOF
done
GH_BINDING="$TEST_TMPDIR/github.json"
printf '%s\n' '{"schema_version":"1.0","provider":"github","config":{"lease_ttl_hours":24}}' >"$GH_BINDING"

STUB_BIN="$TEST_TMPDIR/stub-bin"
mkdir -p "$STUB_BIN"
cat >"$STUB_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh version 2.45.0 (2025-07-18)\n'
EOF
chmod +x "$STUB_BIN/gh"

run_gh_verb() {
  PATH="$STUB_BIN:$PATH" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
    WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" "$@" >/dev/null 2>&1
  printf '%s\n' "$?"
}

for v in capabilities claim renew-lease release reclaim get-item; do
  assert_eq "old gh: $v dispatches (not gated)" "0" "$(run_gh_verb "$v" "github:o/r#1")"
done
assert_eq "old gh: create-item without gated flags dispatches" \
  "0" "$(run_gh_verb create-item --title t)"
assert_eq "old gh: create-item --type still dispatches (adapter degrades)" \
  "0" "$(run_gh_verb create-item --title t --type Task)"

for v in list-sub-items link-blocks add-sub-item; do
  assert_eq "old gh: $v still gated → exit 3" "3" "$(run_gh_verb "$v" "github:o/r#1")"
done
assert_eq "old gh: create-item --parent gated → exit 3" \
  "3" "$(run_gh_verb create-item --title t --parent "github:o/r#1")"
assert_eq "old gh: create-item --blocked-by gated → exit 3" \
  "3" "$(run_gh_verb create-item --title t --blocked-by "github:o/r#1")"

assert_eq "old gh: list-frontier gated via list-items" "3" "$(run_gh_verb list-frontier)"
assert_eq "old gh: list-frontier --parent gated via list-sub-items" \
  "3" "$(run_gh_verb list-frontier --parent "github:o/r#9")"

ERR="$(PATH="$STUB_BIN:$PATH" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
  WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" create-item --title t --parent "github:o/r#1" 2>&1 >/dev/null)"
assert_contains "old gh: gated --parent names the minimum" "$ERR" "2.94"
assert_contains "old gh: gated --parent names the flag" "$ERR" "--parent"

ERR="$(PATH="$STUB_BIN:$PATH" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
  WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" create-item --title t --blocked-by "github:o/r#1" 2>&1 >/dev/null)"
assert_contains "old gh: gated --blocked-by names the flag" "$ERR" "--blocked-by"

ERR="$(PATH="$STUB_BIN:$PATH" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
  WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" create-item --title t 2>&1 >/dev/null)"
assert_not_contains "old gh: plain create-item does not quote the version floor" "$ERR" "2.94"

run_gh_verb_remote() {
  CLAUDE_CODE_REMOTE=true run_gh_verb "$@"
}
printf '#!/usr/bin/env bash\nprintf "gh version 2.94.0 (2026-01-01)\\n"\n' >"$STUB_BIN/gh"
for v in list-sub-items link-blocks add-sub-item; do
  assert_eq "remote session: $v gated → exit 3" "3" "$(run_gh_verb_remote "$v" "github:o/r#1")"
done
assert_eq "remote session: create-item --parent gated → exit 3" \
  "3" "$(run_gh_verb_remote create-item --title t --parent "github:o/r#1")"
assert_eq "remote session: list-frontier dispatches (list-items reads REST)" "0" "$(run_gh_verb_remote list-frontier)"
assert_eq "remote session: list-frontier --parent gated → exit 3" \
  "3" "$(run_gh_verb_remote list-frontier --parent "github:o/r#9")"
assert_eq "remote session: plain create-item dispatches" \
  "0" "$(run_gh_verb_remote create-item --title t)"
ERR="$(CLAUDE_CODE_REMOTE=true PATH="$STUB_BIN:$PATH" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
  WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" add-sub-item "github:o/r#1" --parent "github:o/r#2" 2>&1 >/dev/null)"
assert_contains "remote session: the gate names the session" "$ERR" "unavailable in this Claude Code cloud session"

cat >"$STUB_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh version 2.94.0 (2026-01-01)\n'
EOF
for v in get-item add-sub-item; do
  assert_eq "gh 2.94: $v dispatches" "0" "$(run_gh_verb "$v" "github:o/r#1")"
done
assert_eq "gh 2.94: create-item --parent dispatches" \
  "0" "$(run_gh_verb create-item --title t --parent "github:o/r#1")"
assert_eq "gh 2.94: create-item --blocked-by dispatches" \
  "0" "$(run_gh_verb create-item --title t --blocked-by "github:o/r#1")"

cat >"$STUB_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh version 1.0.0 (2020-01-01)\n'
EOF
RC="$(
  PATH="$STUB_BIN:$PATH" WORK_ITEM_TRACKER_BINDING="$BINDING" \
    WIT_ADAPTERS_DIR="$TEST_TMPDIR/adapters" bash "$DISPATCHER" get-item "fake:o/r#1" >/dev/null 2>&1
  printf '%s\n' "$?"
)"
assert_eq "non-github provider is not version-gated" "0" "$RC"

NOGH_BIN=""
IFS=: read -ra _path_dirs <<<"$PATH"
for _d in "${_path_dirs[@]}"; do
  if [[ ! -e "$_d/gh" && ! -e "$_d/gh.exe" ]]; then
    NOGH_BIN+="${NOGH_BIN:+:}$_d"
    continue
  fi
  _m="$(mktemp -d "$TEST_TMPDIR/nogh-bin.XXXXXX")" || exit 2
  for _f in "$_d"/*; do
    _b="${_f##*/}"
    [[ -f "$_f" && "$_b" != gh && "$_b" != gh.exe ]] || continue
    MSYS=winsymlinks:nativestrict ln -s "$_f" "$_m/$_b"
  done
  NOGH_BIN+="${NOGH_BIN:+:}$_m"
done
[[ -z "$(PATH="$NOGH_BIN" command -v gh 2>/dev/null)" ]] ||
  skip_suite "could not build a gh-free PATH for the presence-gate cases"

run_gh_verb_no_gh() {
  PATH="$NOGH_BIN" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
    WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" "$@" >/dev/null 2>&1
  printf '%s\n' "$?"
}

for v in claim renew-lease release reclaim get-item add-sub-item; do
  assert_eq "no gh: $v → exit 3" "3" "$(run_gh_verb_no_gh "$v" "github:o/r#1")"
done
assert_eq "no gh: capabilities still answers" "0" "$(run_gh_verb_no_gh capabilities)"
assert_eq "no gh: change-link still answers (offline)" "0" "$(run_gh_verb_no_gh change-link "github:o/r#1")"

ERR="$(PATH="$NOGH_BIN" WORK_ITEM_TRACKER_BINDING="$GH_BINDING" \
  WIT_ADAPTERS_DIR="$GH_ADAPTERS" bash "$DISPATCHER" claim "github:o/r#1" 2>&1 >/dev/null)"
assert_contains "no gh: message names the missing binary" "$ERR" "prerequisite missing: gh"
assert_not_contains "no gh: presence error quotes no version floor" "$ERR" "2.94"

ERR="$(run_dispatcher set-labels "fake:o/r#1" --add needs-human 2>&1 >/dev/null)"
assert_eq "undeclared set-labels verb → exit 6" "6" "$?"
assert_contains "exit-6 stderr names set-labels" "$ERR" "set-labels"

run_dispatcher set-status "fake:o/r#1" needs-human >/dev/null 2>&1
assert_eq "set-status on labels adapter without set-labels → exit 6" "6" "$?"

run_dispatcher set-status >/dev/null 2>&1
assert_eq "set-status missing args → exit 2" "2" "$?"

run_dispatcher set-status "bad-id" needs-human >/dev/null 2>&1
assert_eq "set-status malformed id → exit 2" "2" "$?"

SS_STORE="$TEST_TMPDIR/ss-local-store"
mkdir -p "$SS_STORE"
SS_LOCAL_BINDING="$TEST_TMPDIR/ss-local.json"
printf '%s\n' "{\"schema_version\":\"1.0\",\"provider\":\"local-markdown\",\"config\":{\"lease_ttl_hours\":24,\"storage_dir\":\"$SS_STORE\",\"role_labels\":{\"human-gated\":\"await-human\",\"owner-decision\":\"owner-call\"}}}" >"$SS_LOCAL_BINDING"
LM_ID="$(WORK_ITEM_TRACKER_BINDING="$SS_LOCAL_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" bash "$DISPATCHER" create-item --title "local status test" --labels "agent-ready,area: docs" | jq -r '.id')"

OUT="$(WORK_ITEM_TRACKER_BINDING="$SS_LOCAL_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" bash "$DISPATCHER" set-status "$LM_ID" human-gated)"
assert_eq "set-status local-markdown hold → exit 0" "0" "$?"
assert_eq "set-status local-markdown storage is labels" "labels" "$(jq -r '.storage' <<<"$OUT")"
assert_eq "set-status local-markdown maps human-gated via role_labels" "await-human" "$(jq -r '.label' <<<"$OUT")"
assert_eq "set-status local-markdown marks held:true" "true" "$(jq -r '.held' <<<"$OUT")"
assert_eq "set-status local-markdown removes conflicting agent-ready" '["agent-ready"]' "$(jq -c '.removed_labels' <<<"$OUT")"
FRONTIER_HELD="$(WORK_ITEM_TRACKER_BINDING="$SS_LOCAL_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" bash "$DISPATCHER" list-frontier --autonomous | jq -c '[.items[].id]')"
assert_not_contains "held local-markdown item drops off autonomous frontier" "$FRONTIER_HELD" "$LM_ID"

OUT="$(WORK_ITEM_TRACKER_BINDING="$SS_LOCAL_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" bash "$DISPATCHER" set-status "$LM_ID" agent-ready)"
assert_eq "set-status local-markdown release → exit 0" "0" "$?"
assert_eq "set-status local-markdown release marks held:false" "false" "$(jq -r '.held' <<<"$OUT")"
assert_eq "set-status local-markdown release removes await-human" '["await-human"]' "$(jq -c '.removed_labels' <<<"$OUT")"
FRONTIER_FREE="$(WORK_ITEM_TRACKER_BINDING="$SS_LOCAL_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" bash "$DISPATCHER" list-frontier --autonomous | jq -c '[.items[].id]')"
assert_contains "released local-markdown item returns to autonomous frontier" "$FRONTIER_FREE" "$LM_ID"

SS_GH_BIN="$TEST_TMPDIR/ss-gh-bin"
SS_GH_LOG="$TEST_TMPDIR/ss-gh.log"
SS_GH_BODY="$TEST_TMPDIR/ss-gh.body"
SS_GH_FIELDS_FIXTURE="$SCRIPT_DIR/adapters/github/fixtures/gh-org-issue-fields.json"
SS_GH_ISSUES_FIXTURE="$SCRIPT_DIR/../../skills/morning-brief/fixtures/rest-open-issues.json"
[[ -f "$SS_GH_FIELDS_FIXTURE" && -f "$SS_GH_ISSUES_FIXTURE" ]] || {
  printf 'missing captured fixtures\n' >&2
  exit 1
}
mkdir -p "$SS_GH_BIN"
cat >"$SS_GH_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SS_GH_LOG"
case "$*" in
  *"orgs/"*"/issue-fields"*)
    if [[ "${SS_GH_MODE:-field}" == "field" ]]; then
      cat "$SS_GH_FIELDS_FIXTURE"
    else
      jq -c 'map(select(.name != "Work status"))' "$SS_GH_FIELDS_FIXTURE"
    fi
    exit 0
    ;;
  *"/issue-field-values"*)
    cat >"$SS_GH_BODY"
    jq -c '[.[] | .issue_field_values // [] | .[] | select(.issue_field_name == "Work status")]' "$SS_GH_ISSUES_FIXTURE"
    exit 0
    ;;
  *"/labels?per_page=100"*)
    names="${SS_GH_LABELS:-agent-ready,area: ci}"
    jq -c --arg names "$names" '
      ([.[] | .labels[]][0]) as $tmpl
      | [($names | split(",")[] | select(length > 0)) as $n
         | $tmpl + {name: $n, url: ("https://api.github.com/repos/o/r/labels/" + ($n | @uri))}]
    ' "$SS_GH_ISSUES_FIXTURE"
    exit 0
    ;;
  *"--method DELETE"*"/labels/"*)
    exit 0
    ;;
  *"--method POST"*"/labels"*)
    cat >"$SS_GH_BODY"
    jq -c --slurpfile body "$SS_GH_BODY" '
      ([.[] | .labels[]][0]) as $tmpl
      | [$body[0].labels[] as $n
         | $tmpl + {name: $n, url: ("https://api.github.com/repos/o/r/labels/" + ($n | @uri))}]
    ' "$SS_GH_ISSUES_FIXTURE"
    exit 0
    ;;
esac
printf 'ss-gh-stub unhandled: %s\n' "$*" >&2
exit 90
EOF
chmod +x "$SS_GH_BIN/gh"

SS_GH_BINDING="$TEST_TMPDIR/ss-gh.json"
printf '%s\n' '{"schema_version":"1.0","provider":"github","config":{"lease_ttl_hours":24}}' >"$SS_GH_BINDING"

: >"$SS_GH_LOG"
: >"$SS_GH_BODY"
OUT="$(SS_GH_MODE=field SS_GH_LOG="$SS_GH_LOG" SS_GH_BODY="$SS_GH_BODY" \
  SS_GH_FIELDS_FIXTURE="$SS_GH_FIELDS_FIXTURE" SS_GH_ISSUES_FIXTURE="$SS_GH_ISSUES_FIXTURE" \
  PATH="$SS_GH_BIN:$PATH" WIT_WRITE_SPACING_S=0 \
  WORK_ITEM_TRACKER_BINDING="$SS_GH_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" \
  bash "$DISPATCHER" set-status "github:o/r#77" owner-decision)"
assert_eq "set-status github field storage → exit 0" "0" "$?"
assert_eq "set-status github field storage reports field" "field" "$(jq -r '.storage' <<<"$OUT")"
assert_eq "set-status github field storage resolves owner-decision" "needs-owner-decision" "$(jq -r '.state' <<<"$OUT")"
assert_eq "set-status github field storage uses captured option_id" "84879218" "$(jq -r '.option_id' <<<"$OUT")"
assert_eq "set-status github field storage marks held:true" "true" "$(jq -r '.held' <<<"$OUT")"
assert_eq "set-status github field storage writes zero labels" "null" "$(jq -r '.label' <<<"$OUT")"
assert_eq "set-status github field storage POSTs Work status field" \
  '{"issue_field_values":[{"field_id":48484079,"value":"needs-owner-decision"}]}' "$(jq -c . "$SS_GH_BODY")"
assert_not_contains "set-status github field storage never calls /labels" "$(<"$SS_GH_LOG")" "/labels"

SS_GH_MODE=field SS_GH_LOG="$SS_GH_LOG" SS_GH_BODY="$SS_GH_BODY" \
  SS_GH_FIELDS_FIXTURE="$SS_GH_FIELDS_FIXTURE" SS_GH_ISSUES_FIXTURE="$SS_GH_ISSUES_FIXTURE" \
  PATH="$SS_GH_BIN:$PATH" WIT_WRITE_SPACING_S=0 \
  WORK_ITEM_TRACKER_BINDING="$SS_GH_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" \
  bash "$DISPATCHER" set-status "github:o/r#77" nonexistent-state >/dev/null 2>&1
assert_eq "set-status github field storage unknown option → exit 5" "5" "$?"

: >"$SS_GH_LOG"
: >"$SS_GH_BODY"
OUT="$(SS_GH_MODE=labels SS_GH_LOG="$SS_GH_LOG" SS_GH_BODY="$SS_GH_BODY" \
  SS_GH_FIELDS_FIXTURE="$SS_GH_FIELDS_FIXTURE" SS_GH_ISSUES_FIXTURE="$SS_GH_ISSUES_FIXTURE" \
  PATH="$SS_GH_BIN:$PATH" WIT_WRITE_SPACING_S=0 \
  WORK_ITEM_TRACKER_BINDING="$SS_GH_BINDING" WIT_ADAPTERS_DIR="$SCRIPT_DIR/adapters" \
  bash "$DISPATCHER" set-status "github:o/r#77" needs-human)"
assert_eq "set-status github labels fallback → exit 0" "0" "$?"
assert_eq "set-status github labels fallback reports labels" "labels" "$(jq -r '.storage' <<<"$OUT")"
assert_eq "set-status github labels fallback marks held:true" "true" "$(jq -r '.held' <<<"$OUT")"
assert_eq "set-status github labels fallback applies needs-human" "needs-human" "$(jq -r '.label' <<<"$OUT")"
assert_eq "set-status github labels fallback removes agent-ready" '["agent-ready"]' "$(jq -c '.removed_labels' <<<"$OUT")"
assert_not_contains "set-status github labels fallback never calls issue-field-values" "$(<"$SS_GH_LOG")" "issue-field-values"

[[ $FAILED -eq 0 ]] || exit 1
