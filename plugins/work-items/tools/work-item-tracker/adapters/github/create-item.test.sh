#!/usr/bin/env bash
# shellcheck disable=SC2154  # FAILED/CASE_NUM initialized by the sourced helper
set -uo pipefail
unset RUNNER_TEMP
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GITHUB_ACTIONS

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/create-item.sh"
source "$(dirname "$S")/../../lib/verb-test-helpers.sh"

assert_help "$S"
assert_usage_error "$S" --nope
assert_usage_error "$S" --title x --type
assert_usage_error "$S" --title x --native-status
assert_usage_error "$S" --title x --native-status 3

if command -v jq >/dev/null 2>&1; then
  STUB="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  cp "$(dirname "$S")/fixtures/gh-org-issue-fields.json" "$STUB/issue-fields.json" || exit 1
  PROJECT="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$PROJECT" init -q
  cat >"$STUB/gh" <<'EOF'
#!/usr/bin/env bash
set -o pipefail
if [[ "$1" == "--version" ]]; then
  printf 'gh version %s (test)\n' "${GH_STUB_VERSION:-2.45.0}"
  exit 0
fi
printf '%s\n' "$*" >>"${GH_STUB_DIR:?}/calls.log"
native=0
[[ "${GH_STUB_VERSION:-2.45.0}" == 2.94.0 && -z "${GH_STUB_REFUSE:-}" ]] && native=1
case "$1 $2" in
"issue create")
  if ((native)); then
    printf '%s\n' "${GH_STUB_CREATE_URL:-https://github.com/o/r/issues/42}"
    exit 0
  fi
  ;;
"issue view")
  if ((native)); then
    printf '{"number":%s,"title":"t","state":"OPEN","assignees":[],"labels":[{"name":"a"}],"url":"https://github.com/o/r/issues/%s"}\n' "$3" "$3"
    exit 0
  fi
  ;;
"api graphql")
  if ((native)); then
    no_children='{"data":{"repository":{"issue":{"subIssues":{"nodes":[]}}}}}'
    printf '%s\n' "${GH_STUB_SUBISSUES:-$no_children}"
    exit 0
  fi
  printf 'HTTP 403: GitHub GraphQL is not available from Claude Code sessions\n' >&2
  exit 1
  ;;
esac
case "$1" in
repo)
  if [[ "$2 $3" == "set-default --view" ]]; then
    printf 'No default remote repository has been set for this directory.\n' >&2
    exit 0
  fi
  printf 'HTTP 403: GitHub GraphQL is not available from Claude Code sessions\n' >&2
  exit 1
  ;;
issue)
  printf 'HTTP 403: GitHub GraphQL is not available from Claude Code sessions\n' >&2
  exit 1
  ;;
api)
  case "$*" in
  *"--jq .permissions.push") [[ "$2" == repos/up/r ]] && echo false || echo true ;;
  *"/issue-fields"*)
    if [[ -n "${GH_STUB_FIELDS_ERR:-}" ]]; then
      printf '%s\n' "$GH_STUB_FIELDS_ERR" >&2
      exit 1
    fi
    filter="" prev=""
    for a in "$@"; do
      [[ "$prev" != --jq ]] || filter="$a"
      prev="$a"
    done
    [[ -n "$filter" ]] || { printf 'gh stub: no --jq filter\n' >&2; exit 1; }
    jq --arg o "${GH_STUB_OPTIONS-}" 'map(if .name != "Work status" then .
      elif $o == "" then empty
      elif $o == "captured" then .
      else .options as $cap | .options = [($o | split(",")[]) as $n
        | (first($cap[] | select(.name == $n)) // ($cap[0] + {name: $n}))] end)' \
      "$GH_STUB_DIR/issue-fields.json" | jq -r "$filter" || {
      printf 'gh stub: the issue-fields capture could not be read\n' >&2
      exit 1
    }
    ;;
  *"-X PATCH"*)
    if [[ -n "${GH_STUB_PATCH_ERR:-}" ]]; then
      printf '%s\n' "$GH_STUB_PATCH_ERR" >&2
      exit 1
    fi
    st=""
    for a in "$@"; do
      case "$a" in status=*) st="${a#status=}" ;; *) : ;; esac
    done
    jq -cn --arg s "$st" '{number: 42, status: {id: 3, name: $s, category: "planned"}}'
    ;;
  *"/issue-field-values"*)
    cat >"$GH_STUB_DIR/field.json"
    if [[ -n "${GH_STUB_FIELD_WRITE_ERR:-}" ]]; then
      printf '%s\n' "$GH_STUB_FIELD_WRITE_ERR" >&2
      exit 1
    fi
    ;;
  *"--method DELETE repos/o/r/issues/42/labels/"*)
    if [[ -n "${GH_STUB_DEL_LABEL_ERR:-}" ]]; then
      printf '%s\n' "$GH_STUB_DEL_LABEL_ERR" >&2
      exit 1
    fi
    ;;
  *"--method POST repos/o/r/issues/42/labels"*)
    if [[ -n "${GH_STUB_ADD_LABELS_ERR:-}" ]]; then
      printf '%s\n' "$GH_STUB_ADD_LABELS_ERR" >&2
      exit 1
    fi
    if [[ -n "${GH_STUB_ADD_LABEL_ERR_FOR:-}" && " $* " == *" labels[]=$GH_STUB_ADD_LABEL_ERR_FOR "* ]]; then
      printf 'gh: Validation Failed (HTTP 422)\n' >&2
      exit 1
    fi
    ;;
  *"--method POST repos/o/r/labels -f name="*)
    if [[ -n "${GH_STUB_LABEL_CREATE_ERR:-}" ]]; then
      printf '%s\n' "$GH_STUB_LABEL_CREATE_ERR" >&2
      exit 1
    fi
    printf '{}\n'
    ;;
  *"--method POST"*) printf '%s\n' "${GH_STUB_CREATE_NUMBER:-42}" ;;
  "api repos/o/r/labels/"*)
    if [[ -n "${GH_STUB_LABEL_READ_ERR:-}" && "$2" == *"/labels/${GH_STUB_LABEL_READ_ERR_FOR:-}"* ]]; then
      printf '%s\n' "$GH_STUB_LABEL_READ_ERR" >&2
      exit 1
    fi
    if [[ -n "${GH_STUB_LABEL_MISSING_ONCE:-}" && ! -e "${GH_STUB_DIR:?}/label-read" ]]; then
      : >"$GH_STUB_DIR/label-read"
      printf 'gh: Not Found (HTTP 404)\n' >&2
      exit 1
    fi
    if [[ -n "${GH_STUB_LABEL_MISSING:-}" ]]; then
      printf 'gh: Not Found (HTTP 404)\n' >&2
      exit 1
    fi
    printf '{}\n'
    ;;
  *"/labels?"*) printf '%b' "${GH_STUB_LABELS-type: bug\ntype: feature\ntype: task\n}" ;;
  *"repos/{owner}/{repo}"*) printf 'o/r\n' ;;
  *"--jq .full_name") printf '%s\n' "${2#repos/}" ;;
  *)
    if [[ -n "${GH_STUB_ISSUE_STATUS:-}" ]]; then
      jq -cn --arg s "$GH_STUB_ISSUE_STATUS" '{number: 42, title: "t", state: "open", assignees: [], labels: [{name: "a"}, {name: "type: task"}], type: {name: "Task"}, html_url: "https://github.com/o/r/issues/42", status: {id: 3, name: $s, category: "planned"}}'
    else
      printf '{"number":42,"title":"t","state":"open","assignees":[],"labels":[{"name":"a"},{"name":"type: task"}],"type":{"name":"Task"},"html_url":"https://github.com/o/r/issues/42"}\n'
    fi
    ;;
  esac
  exit 0
  ;;
esac
printf 'gh-stub: unhandled\n' >&2
exit 90
EOF
  chmod +x "$STUB/gh"
  run_create() {
    : >"$STUB/calls.log"
    (cd "$PROJECT" && CLAUDE_PROJECT_DIR="$PROJECT" GH_STUB_DIR="$STUB" WIT_WRITE_SPACING_S="${WIT_WRITE_SPACING_S:-0}" PATH="$STUB:$PATH" bash "$S" "$@")
  }

  OUT="$(GH_STUB_VERSION=2.45.0 run_create --title t --body b --labels a,b --repo o/r)"
  rc=$?
  assert_eq "create-item on gh 2.45 (REST only) → exit 0" "0" "$rc"
  assert_eq "create-item on gh 2.45 emits id" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_eq "create-item on gh 2.45 emits state" "open" "$(jq -r '.state' <<<"$OUT")"
  assert_eq "create-item on gh 2.45 emits labels" '["a","type: task"]' "$(jq -c '.labels' <<<"$OUT")"
  assert_eq "create-item on gh 2.45 emits the html url" "https://github.com/o/r/issues/42" \
    "$(jq -r '.url' <<<"$OUT")"
  assert_eq "create-item on gh 2.45 emits the issue type" "Task" "$(jq -r '.type' <<<"$OUT")"
  assert_eq "create-item on gh 2.45 parent_id is null" "null" "$(jq -r '.parent_id' <<<"$OUT")"
  assert_eq "create-item on gh 2.45 blocked_by_count is 0" "0" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item on gh 2.45 POSTs to the issues endpoint" "$CALLS" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=b --jq .number"
  assert_not_contains "create-item on gh 2.45 never calls issue create" "$CALLS" "issue create"

  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=agent-ready,needs-human,ready run_create --title t --body b --labels a,agent-ready,status:\ ready,needs-human --repo o/r)"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item with a Work status field keeps the other labels as labels, and creates a held item with the human-gated label" "$CALLS" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  assert_contains "create-item removes the human-gated label once the hold state is in the field" "$CALLS" \
    "api --method DELETE repos/o/r/issues/42/labels/needs-human"
  assert_contains "create-item with a Work status field writes the hold state to the field" "$CALLS" \
    "api -X POST -H X-GitHub-Api-Version: 2026-03-10 repos/o/r/issues/42/issue-field-values --input -"
  assert_eq "create-item with a Work status field writes needs-human, the hold, as the value" "needs-human" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  assert_eq "create-item writes the value to the captured Work status field id" "48484079" "$(jq -r '.issue_field_values[0].field_id' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=captured run_create --title t --body b --labels a,needs-human --repo o/r >/dev/null
  rc=$?
  CALLS="$(<"$STUB/calls.log")"
  assert_eq "create-item against the captured Work status options exits 0" "0" "$rc"
  assert_contains "create-item against the captured Work status options creates the item with the human-gated label" "$CALLS" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  assert_contains "create-item against the captured Work status options removes the human-gated label once the field holds it" "$CALLS" \
    "api --method DELETE repos/o/r/issues/42/labels/needs-human"
  assert_eq "create-item against the captured Work status options writes needs-human, the hold, as the value" "needs-human" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  assert_eq "create-item against the captured Work status options writes to field 48484079" "48484079" "$(jq -r '.issue_field_values[0].field_id' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HOLD_STATES_JSON='["parked"]' GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=ready,parked run_create --title t --body b --labels a,status:\ ready,status:\ parked --repo o/r)"
  assert_eq "create-item writes a configured hold state, not the first status, as the value" "parked" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HOLD_STATES_JSON='["parked"]' GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=parked run_create --title t --body b --labels a,parked --repo o/r)"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item reads a bare configured hold state as a status name" "$CALLS" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  assert_eq "create-item writes a bare configured hold state to the field" "parked" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HOLD_STATES_JSON='["parked"]' GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=ready,needs-human run_create --title t --body b --labels status:\ ready,needs-human --repo o/r)"
  assert_eq "create-item holds on the configured hold states alone, not the default list" "ready" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  assert_contains "create-item keeps a role label whose option is no configured hold state" "$(<"$STUB/calls.log")" \
    "-f labels[]=needs-human"
  rm -f "$STUB/field.json"
  OUT="$(WIT_OWNER_DECISION_LABEL=awaiting-owner GH_STUB_OPTIONS=ready,needs-owner-decision run_create --title t --body b --labels a,status:\ ready,awaiting-owner --repo o/r)"
  assert_eq "create-item writes a remapped owner-decision label as that role's option" "needs-owner-decision" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  assert_contains "create-item holds an owner-decision item with the owner-decision role label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=awaiting-owner --jq .number"
  assert_not_contains "create-item holds an owner-decision item without the human-gated label" "$(<"$STUB/calls.log")" \
    "labels[]=needs-human"
  assert_contains "create-item removes the owner-decision label it held the item with" "$(<"$STUB/calls.log")" \
    "api --method DELETE repos/o/r/issues/42/labels/awaiting-owner"
  OUT="$(WIT_HOLD_LABELS_JSON='["on hold"]' GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo o/r)"
  assert_contains "create-item holds an owner-decision item with the human-gated label when the owner-decision one is no hold label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  OUT="$(GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo o/other)"
  assert_contains "create-item holds an owner-decision item in another repository with the human-gated label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/other/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  OUT="$(GH_REPO=o/other GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision)"
  assert_contains "create-item holds an owner-decision item in another GH_REPO repository with the human-gated label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/other/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  git init -q "$TMP_ROOT/elsewhere"
  git -C "$TMP_ROOT/elsewhere" remote add origin https://github.com/o/other
  OUT="$(
    : >"$STUB/calls.log"
    cd "$TMP_ROOT/elsewhere" && CLAUDE_PROJECT_DIR="$PROJECT" GH_STUB_DIR="$STUB" WIT_WRITE_SPACING_S=0 PATH="$STUB:$PATH" WIT_OWNER_DECISION_LABEL=awaiting-owner GH_STUB_OPTIONS=needs-owner-decision bash "$S" --title t --body b --labels a,awaiting-owner
  )"
  assert_contains "create-item run from another checkout holds its owner-decision item with no remapped label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/other/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  for order in needs-owner-decision,needs-human status:\ needs-human,needs-owner-decision; do
    OUT="$(GH_STUB_OPTIONS=needs-owner-decision,needs-human run_create --title t --body b --labels "a,$order" --repo o/r)"
    assert_contains "create-item keeps a requested human-gated hold over the owner-decision one ($order)" "$(<"$STUB/calls.log")" \
      "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  done
  OUT="$(GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_LABEL_READ_ERR_FOR=needs-owner-decision GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo o/r 2>"$STUB/err")"
  assert_eq "create-item that cannot read the owner-decision label exits 0" "0" "$?"
  assert_contains "create-item holds with the human-gated label when the owner-decision one cannot be read" "$(<"$STUB/calls.log")" \
    "issue create -R o/r --title t --body b --label a --label needs-human"
  assert_contains "create-item says which label holds instead" "$(<"$STUB/err")" "could not read needs-owner-decision (gh: Server Error (HTTP 502)); holding the item with needs-human instead"
  OUT="$(GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo o/r 2>"$STUB/err")"
  assert_eq "create-item that can read neither hold label still creates the item" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item says it creates the item without either hold label" "$(<"$STUB/err")" "could not read needs-human (gh: Server Error (HTTP 502)); creating the item without it"
  assert_not_contains "create-item that can read neither hold label creates with neither" "$(grep 'issue create' "$STUB/calls.log")" "--label needs-"
  OUT="$(GH_STUB_OPTIONS=needs-owner-decision GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-owner-decision --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 1 when an owner-decision Work status cannot be written" "1" "$?"
  assert_not_contains "create-item keeps the owner-decision label when the Work status write fails" "$(<"$STUB/calls.log")" "--method DELETE"
  OUT="$(GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo O/R)"
  assert_contains "create-item knows the checkout's repository in any letter case" "$(<"$STUB/calls.log")" \
    "-f labels[]=a -f labels[]=needs-owner-decision --jq .number"
  OUT="$(WIT_HOLD_LABELS_JSON='["Needs-Owner-Decision"]' GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo o/r)"
  assert_contains "create-item matches the owner-decision hold label in any letter case" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-owner-decision --jq .number"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_OPTIONS=ready,needs-human run_create --title t --body b --labels gated --repo o/r)"
  assert_eq "create-item writes a lone remapped human-gated label as that role's option" "needs-human" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["needs-human","gated"]' GH_STUB_OPTIONS=ready,gated run_create --title t --body b --labels status:\ ready,needs-human --repo o/r)"
  assert_eq "create-item writes a default human-gated label as the remapped option" "gated" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["gated"]' GH_STUB_OPTIONS=ready,needs-human run_create --title t --body b --labels gated --repo o/r)"
  assert_contains "create-item keeps a role label whose other name is no configured hold state" "$(<"$STUB/calls.log")" \
    "-f labels[]=gated"
  assert_eq "create-item writes no field value for that role label" "absent" "$([[ -f "$STUB/field.json" ]] && echo present || echo absent)"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL='status: gated' WIT_HOLD_STATES_JSON='["needs-human","status: gated"]' GH_STUB_OPTIONS=ready,gated run_create --title t --body b --labels status:\ gated --repo o/r)"
  assert_contains "create-item keeps a prefixed role label whose bare option is no hold state" "$(<"$STUB/calls.log")" \
    "-f labels[]=status: gated"
  assert_eq "create-item writes no field value for that prefixed role label" "absent" "$([[ -f "$STUB/field.json" ]] && echo present || echo absent)"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["needs-human","gated"]' GH_STUB_OPTIONS=ready,gated run_create --title t --body b --labels status:\ needs-human --repo o/r)"
  assert_eq "create-item writes a prefixed default human-gated label as the remapped option" "gated" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json" "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["parked"]' GH_STUB_OPTIONS=ready,gated run_create --title t --body b --labels status:\ needs-human --repo o/r)"
  assert_contains "create-item keeps a prefixed default human-gated label when no role option holds" "$(<"$STUB/calls.log")" \
    "-f labels[]=status: needs-human"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["needs-human"]' GH_STUB_OPTIONS=ready,gated run_create --title t --body b --labels gated --repo o/r)"
  assert_contains "create-item keeps a role label matching an option that is no configured hold state" "$(<"$STUB/calls.log")" \
    "-f labels[]=gated"
  assert_eq "create-item writes no field value for that option" "absent" "$([[ -f "$STUB/field.json" ]] && echo present || echo absent)"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["gated"]' GH_STUB_OPTIONS=needs-human,gated run_create --title t --body b --labels needs-human --repo o/r)"
  assert_eq "create-item writes the role option that is a configured hold state when both names are options" "gated" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated WIT_HOLD_STATES_JSON='["needs-human","gated"]' GH_STUB_OPTIONS=needs-human,gated run_create --title t --body b --labels gated --repo o/r)"
  assert_eq "create-item writes a role label's own option first when both names are hold states" "gated" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json" "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_OPTIONS=ready run_create --title t --body b --labels a,status:\ ready,gated --repo o/r)"
  assert_contains "create-item keeps a role label when neither name is an option" "$(<"$STUB/calls.log")" \
    "-f labels[]=a -f labels[]=gated"
  assert_eq "create-item still writes the named status when neither role name is an option" "ready" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  rm -f "$STUB/field.json"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HOLD_STATES_JSON='["parked"' GH_STUB_VERSION=2.45.0 run_create --title t --body b --labels a --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 1 when the hold states are not JSON" "1" "$?"
  assert_not_contains "create-item creates nothing when the hold states are not JSON" "$(cat "$STUB/calls.log" 2>/dev/null)" "repos/o/r/issues"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item exits 1 when the hold-state field write fails" "1" "$?"
  assert_contains "create-item names the hold state it could not write" "$(<"$STUB/err")" "needs-human is a hold state"
  assert_eq "create-item emits the created item after a failed hold-state write" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item applies the dropped status names as labels when the Work status write fails" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues/42/labels -f labels[]=needs-human"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-spec GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-spec --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 1 when a remapped repo's hold-state field write fails" "1" "$?"
  assert_contains "create-item creates a held item with the human-gated role label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=gated --jq .number"
  assert_contains "create-item applies the dropped status names after a failed hold-state write" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues/42/labels -f labels[]=needs-spec"
  assert_not_contains "create-item keeps the human-gated label after a failed hold-state write" "$(<"$STUB/calls.log")" "--method DELETE"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HOLD_STATES_JSON='["Needs-Human"]' GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=Needs-Human GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,Needs-Human --repo o/r 2>/dev/null)"
  assert_contains "create-item adds the human-gated label when the hold state it drops is spelled in another case" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-spec GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' GH_STUB_ADD_LABELS_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-spec --repo o/r 2>"$STUB/err")"
  rc=$?
  assert_contains "create-item still holds the item with the human-gated label when both later writes fail" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=gated --jq .number"
  assert_eq "create-item exits 1 when both later writes fail" "1" "$rc"
  assert_eq "create-item prints the item when both later writes fail" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  rm -f "$STUB/calls.log"
  OUT="$(GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r)"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item on the native path checks the hold label exists" "$CALLS" "api repos/o/r/labels/needs-human"
  assert_contains "create-item on the native path creates a held item with the hold label" "$CALLS" "issue create -R o/r --title t --body b --label a --label needs-human"
  assert_not_contains "create-item on the native path makes no label that exists" "$CALLS" "--method POST repos/o/r/labels"
  OUT="$(GH_STUB_LABEL_MISSING=1 GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r)"
  assert_eq "create-item on the native path makes a missing hold label, then creates the item" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item on the native path makes the missing hold label" "$(<"$STUB/calls.log")" "api --method POST repos/o/r/labels -f name=needs-human"
  assert_contains "create-item on the native path creates with the hold label it made" "$(<"$STUB/calls.log")" "issue create -R o/r --title t --body b --label a --label needs-human"
  rm -f "$STUB/field.json"
  OUT="$(GH_STUB_LABEL_MISSING=1 GH_STUB_LABEL_CREATE_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  rc=$?
  CALLS="$(<"$STUB/calls.log")"
  assert_eq "create-item that cannot make the hold label still creates the item" "0" "$rc"
  assert_eq "create-item that cannot make the hold label prints the item" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item that cannot make the hold label creates without it" "$CALLS" "issue create -R o/r --title t --body b --label a"
  assert_not_contains "create-item that cannot make the hold label sends no such label" "$CALLS" "--label needs-human"
  assert_eq "create-item that cannot make the hold label holds the item by its Work status" "needs-human" "$(jq -r '.issue_field_values[0].value' "$STUB/field.json")"
  assert_not_contains "create-item that cannot make the hold label removes none" "$CALLS" "--method DELETE"
  assert_not_contains "create-item that cannot make the hold label applies no label after the create" "$CALLS" "issues/42/labels"
  assert_contains "create-item warns that it could not make the hold label and created the item without it" "$(<"$STUB/err")" "could not make needs-human (gh: Server Error (HTTP 502)); creating the item without it, held by its Work status"
  OUT="$(GH_STUB_LABEL_MISSING=1 GH_STUB_LABEL_CREATE_ERR='gh: Forbidden (HTTP 403)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item that may not make the hold label still creates the item" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item names the refused label write, not the later read" "$(<"$STUB/err")" "HTTP 403"
  rm -f "$STUB/label-read"
  OUT="$(GH_STUB_LABEL_MISSING_ONCE=1 GH_STUB_LABEL_CREATE_ERR='gh: Validation Failed (HTTP 422)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r)"
  rm -f "$STUB/label-read"
  assert_eq "create-item creates the item when another create made the hold label first" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item reads the hold label again after a refused label write" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/labels -f name=needs-human"$'\n'"api repos/o/r/labels/needs-human"
  assert_contains "create-item creates with the hold label another create made" "$(<"$STUB/calls.log")" "issue create -R o/r --title t --body b --label a --label needs-human"
  OUT="$(GH_STUB_LABEL_MISSING=1 GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --blocked-by bogus --repo o/r 2>/dev/null)"
  assert_eq "create-item with a bad --blocked-by exits 2 on a held item" "2" "$?"
  assert_not_contains "create-item with a bad --blocked-by makes no hold label" "$(<"$STUB/calls.log")" "repos/o/r/labels"
  OUT="$(GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human,needs-spec run_create --title t --body b --labels a,Needs-Human,needs-spec --repo o/r)"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item on the native path creates with the requested case variant of the human-gated label" "$CALLS" "issue create -R o/r --title t --body b --label a --label Needs-Human"
  assert_not_contains "create-item on the native path adds no second spelling of the human-gated label" "$CALLS" "--label needs-human"
  TRUST_BINDING="$TMP_ROOT/trust.json"
  printf '%s\n' '{"schema_version":"1.0","provider":"github","config":{"lease_ttl_hours":24,"github":{"status_trust":{"trusted_actors":"trust/actors.json","model":"trust/model.yaml","lanes_app":"lanes-app[bot]"}}}}' >"$TRUST_BINDING"
  OUT="$(WORK_ITEM_TRACKER_BINDING="$TRUST_BINDING" GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r)"
  assert_eq "create-item under status_trust creates the held item" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item under status_trust creates the item with the human-gated label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  assert_not_contains "create-item under status_trust keeps the human-gated label after the Work status write" "$(<"$STUB/calls.log")" "--method DELETE"
  OUT="$(WORK_ITEM_TRACKER_BINDING="$TRUST_BINDING" GH_STUB_OPTIONS=needs-owner-decision run_create --title t --body b --labels a,needs-owner-decision --repo o/r)"
  assert_contains "create-item under status_trust creates the item with the owner-decision label" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-owner-decision --jq .number"
  assert_not_contains "create-item under status_trust keeps the owner-decision label after the Work status write" "$(<"$STUB/calls.log")" "--method DELETE"
  BAD_TRUST="$TMP_ROOT/bad-trust.json"
  printf '%s\n' '{"schema_version":"1.0","provider":"github","config":{"lease_ttl_hours":24,"github":{"status_trust":"x"}}}' >"$BAD_TRUST"
  OUT="$(WORK_ITEM_TRACKER_BINDING="$BAD_TRUST" GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>/dev/null)"
  assert_eq "create-item with a malformed status_trust exits 3 on a held item" "3" "$?"
  assert_not_contains "create-item with a malformed status_trust creates nothing" "$(<"$STUB/calls.log")" "repos/o/r/issues"
  OUT="$(GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=ready run_create --title t --body b --labels a,status:\ ready --repo o/r)"
  assert_not_contains "create-item with no hold state reads no hold label" "$(<"$STUB/calls.log")" "repos/o/r/labels/"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human,needs-spec run_create --title t --body b --labels a,Needs-Human,needs-spec --repo o/r)"
  assert_not_contains "create-item removes no hold label the caller asked for in another case" "$(<"$STUB/calls.log")" "--method DELETE"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human GH_STUB_DEL_LABEL_ERR='gh: Label does not exist (HTTP 404)' run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item exits 0 when the hold label to remove is already gone" "0" "$?"
  assert_not_contains "create-item does not warn about a hold label that is already gone" "$(<"$STUB/err")" "could not remove"
  OUT="$(GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  rc=$?
  assert_eq "create-item that cannot read the hold label still creates the item" "0" "$rc"
  assert_not_contains "create-item that cannot read the hold label makes none" "$(<"$STUB/calls.log")" "--method POST repos/o/r/labels"
  assert_contains "create-item names the failed hold label read" "$(<"$STUB/err")" "could not read needs-human (gh: Server Error (HTTP 502))"
  assert_not_contains "create-item that cannot read the hold label applies no label after the create" "$(<"$STUB/calls.log")" "issues/42/labels"
  OUT="$(WORK_ITEM_TRACKER_BINDING="$TRUST_BINDING" GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  rc=$?
  assert_eq "create-item under status_trust exits 0 once it applies the hold label it could not read" "0" "$rc"
  assert_contains "create-item under status_trust says it applies the hold label after the create when it cannot read it" "$(<"$STUB/err")" "applying it after the create, since under status_trust"
  assert_contains "create-item under status_trust applies the hold label it could not read after the create" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues/42/labels -f labels[]=needs-human"
  OUT="$(WORK_ITEM_TRACKER_BINDING="$TRUST_BINDING" GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_ADD_LABELS_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  rc=$?
  assert_eq "create-item under status_trust exits 1 when it cannot apply the hold label after the create" "1" "$rc"
  assert_eq "create-item under status_trust prints the unheld item" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item under status_trust says the item is unheld and needs the label by hand" "$(<"$STUB/err")" \
    "o/r#42 is unheld: under status_trust its Work status holds only for a trusted actor, and needs-human could not be applied"
  OUT="$(GH_STUB_REFUSE=1 GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item that falls back to REST after an unread hold label exits 0" "0" "$?"
  assert_contains "create-item that falls back to REST after an unread hold label creates with it" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  assert_contains "create-item that falls back to REST removes the hold label once the Work status is set" "$(<"$STUB/calls.log")" \
    "api --method DELETE repos/o/r/issues/42/labels/needs-human"
  OUT="$(WORK_ITEM_TRACKER_BINDING="$TRUST_BINDING" GH_STUB_REFUSE=1 GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item under status_trust that falls back to REST after an unread hold label exits 0" "0" "$?"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item under status_trust that falls back to REST creates with the hold label" "$CALLS" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=a -f labels[]=needs-human --jq .number"
  assert_not_contains "create-item under status_trust that falls back to REST keeps the hold label" "$CALLS" "--method DELETE"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-spec GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-spec --repo o/r 2>"$STUB/err")"
  rc=$?
  assert_eq "create-item exits 1 when it cannot read the hold label and the Work status write fails" "1" "$rc"
  assert_contains "create-item applies the status labels, then the hold label it could not read, once the Work status write fails" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues/42/labels -f labels[]=needs-spec"$'\n'"api --method POST repos/o/r/issues/42/labels -f labels[]=gated"
  assert_contains "create-item names the hold label among the labels it applies after a failed Work status write" "$(<"$STUB/err")" "applying needs-spec,gated as labels"
  for failing in gated needs-spec; do
    other=gated
    [[ "$failing" != gated ]] || other=needs-spec
    rm -f "$STUB/calls.log"
    OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-spec GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' GH_STUB_ADD_LABEL_ERR_FOR="$failing" run_create --title t --body b --labels a,needs-spec --repo o/r 2>"$STUB/err")"
    rc=$?
    assert_eq "create-item exits 1 when the $failing label request fails after a failed Work status write" "1" "$rc"
    assert_eq "create-item prints the item when the $failing label request fails" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
    assert_contains "create-item still sends the status labels when the $failing label request fails" "$(<"$STUB/calls.log")" \
      "api --method POST repos/o/r/issues/42/labels -f labels[]=needs-spec"
    assert_contains "create-item still sends the hold label when the $failing label request fails" "$(<"$STUB/calls.log")" \
      "api --method POST repos/o/r/issues/42/labels -f labels[]=gated"
    assert_contains "create-item names the $failing label it could not apply" "$(<"$STUB/err")" "could not apply $failing as"
    assert_not_contains "create-item names only the $failing label request that failed" "$(<"$STUB/err")" "could not apply $other as"
  done
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human GH_STUB_DEL_LABEL_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item exits 0 when only the hold label removal fails" "0" "$?"
  assert_contains "create-item names the hold label it could not remove" "$(<"$STUB/err")" "could not remove needs-human"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human GH_STUB_DEL_LABEL_ERR='gh: Forbidden (HTTP 403)' run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item exits 0 when the hold label removal is refused" "0" "$?"
  assert_contains "create-item names the hold label a refused removal left" "$(<"$STUB/err")" "could not remove needs-human"
  assert_not_contains "create-item does not say a refused removal's label was applied" "$(<"$STUB/err")" "created with"
  OUT="$(GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  rc=$?
  assert_eq "create-item exits 1 when the unread default hold label is the status label and the Work status write fails" "1" "$rc"
  assert_eq "create-item prints the item when the unread default hold label is the status label" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item applies the unread default hold label once" "$(<"$STUB/err")" "applying needs-human as labels"
  assert_eq "create-item sends one label request for the unread default hold label" "1" \
    "$(grep -c 'POST repos/o/r/issues/42/labels' "$STUB/calls.log")"
  OUT="$(GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' GH_STUB_ADD_LABELS_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,needs-human --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 1 when the lone status label, the unread hold label, cannot be applied" "1" "$?"
  assert_eq "create-item sends no second identical request for a lone unread hold label" "1" \
    "$(grep -c 'POST repos/o/r/issues/42/labels' "$STUB/calls.log")"
  OUT="$(GH_STUB_LABEL_READ_ERR='gh: Server Error (HTTP 502)' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human,needs-spec GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' GH_STUB_ADD_LABEL_ERR_FOR=needs-spec run_create --title t --body b --labels needs-human,needs-spec --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 1 when the label request with the unread hold label fails" "1" "$?"
  assert_contains "create-item sends the unread hold label alone when its shared request fails" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues/42/labels -f labels[]=needs-human -f labels[]=needs-spec"$'\n'"api --method POST repos/o/r/issues/42/labels -f labels[]=needs-human"
  OUT="$(GH_STUB_REFUSE=1 GH_STUB_LABEL_MISSING=1 GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --blocked-by github:o/r#7 --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 2 when the native create refuses a --blocked-by item" "2" "$?"
  assert_contains "create-item made the hold label before the native create refused" "$(<"$STUB/calls.log")" "api --method POST repos/o/r/labels -f name=needs-human"
  assert_not_contains "create-item leaves the hold label it made after a refused native create" "$(<"$STUB/calls.log")" "--method DELETE"
  OUT="$(GH_STUB_CREATE_URL='not a url' GH_STUB_VERSION=2.94.0 GH_STUB_OPTIONS=needs-human run_create --title t --body b --labels a,needs-human --repo o/r 2>"$STUB/err")"
  assert_eq "create-item exits 1 when the created issue URL cannot be read" "1" "$?"
  assert_eq "create-item prints no item when the created issue URL cannot be read" "" "$OUT"
  assert_contains "create-item says an unreadable created URL may leave an item" "$(<"$STUB/err")" "may exist and may be unheld"
  assert_contains "create-item says not to create again after an unreadable created URL" "$(<"$STUB/err")" "do not retry the create"
  OUT="$(GH_STUB_CREATE_NUMBER='no number' run_create --title t --body b --labels a --repo o/r 2>"$STUB/err")"
  assert_eq "create-item exits 1 when the created issue number cannot be read" "1" "$?"
  assert_contains "create-item says not to create again after an unreadable created number" "$(<"$STUB/err")" "the item may exist, so do not retry the create"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-spec run_create --title t --body b --labels gated,needs-spec --repo o/r)"
  assert_contains "create-item keeps a requested human-gated label on a held item" "$(<"$STUB/calls.log")" \
    "api --method POST repos/o/r/issues -f title=t -f body=b -f labels[]=gated --jq .number"
  assert_not_contains "create-item removes no requested human-gated label" "$(<"$STUB/calls.log")" "--method DELETE"
  rm -f "$STUB/calls.log"
  OUT="$(WIT_HUMAN_GATED_LABEL=gated GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=ready GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels a,status:\ ready --repo o/r 2>/dev/null)"
  assert_eq "create-item exits 0 when a non-hold field write fails and the label fallback lands" "0" "$?"
  assert_not_contains "create-item adds no human-gated label when a non-hold field write fails" "$(<"$STUB/calls.log")" "labels[]=gated"
  assert_eq "create-item emits the created item after a failed non-hold write" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_OPTIONS=needs-human GH_STUB_FIELD_WRITE_ERR='gh: Server Error (HTTP 502)' GH_STUB_ADD_LABELS_ERR='gh: Server Error (HTTP 502)' run_create --title t --body b --labels needs-human --repo o/r 2>/dev/null)"
  rc=$?
  assert_eq "create-item exits 1, not the retryable 8, when the Work status write and the label fallback both fail" "1" "$rc"
  assert_eq "create-item still emits the created item when the hold could not be kept" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  OUT="$(GH_STUB_VERSION=2.45.0 run_create --title t --body b --labels a,agent-ready --repo o/r)"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item with no Work status field applies a status label as a label" "$CALLS" \
    "-f labels[]=a -f labels[]=agent-ready --jq .number"
  assert_not_contains "create-item with no Work status field writes no field" "$CALLS" "issue-field-values"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_FIELDS_ERR='gh: API rate limit exceeded (HTTP 429)' run_create --title t --body b --labels a,agent-ready --repo o/r 2>/dev/null)"
  assert_eq "create-item stops when the Work status field cannot be read" "8" "$?"
  assert_not_contains "create-item creates nothing on an unread Work status field" "$(<"$STUB/calls.log")" "repos/o/r/issues -f"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_FIELDS_ERR='gh: Resource not accessible by integration (HTTP 403)' run_create --title t --body b --labels status:\ ready --repo o/r 2>/dev/null)"
  assert_eq "create-item maps a 403 on the Work status read to EX_AUTH" "4" "$?"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_FIELDS_ERR='gh: Resource not accessible by integration (HTTP 403)' run_create --title t --body b --labels 'type: bug' --repo o/r)"
  assert_eq "create-item with no status label creates the issue whatever the field read would do" "0" "$?"
  CALLS="$(<"$STUB/calls.log")"
  assert_not_contains "create-item with no status label reads no Work status field" "$CALLS" "issue-fields"
  assert_contains "create-item with no status label applies its labels" "$CALLS" "-f labels[]=type: bug --jq .number"
  OUT="$(GH_STUB_VERSION=2.45.0 GH_STUB_FIELDS_ERR='gh: Not Found (HTTP 404)' run_create --title t --body b --labels a,agent-ready --repo o/r 2>/dev/null)"
  assert_contains "create-item on an owner with no issue fields applies the labels" "$(<"$STUB/calls.log")" \
    "-f labels[]=a -f labels[]=agent-ready --jq .number"

  OUT="$(GH_STUB_VERSION=2.45.0 run_create --title t)"
  rc=$?
  assert_eq "create-item on gh 2.45 resolves the repo over REST → exit 0" "0" "$rc"
  assert_eq "create-item on gh 2.45 repo resolve id" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_not_contains "create-item on gh 2.45 never calls repo view" "$(<"$STUB/calls.log")" "repo view"

  TYPED_ERR="$(mktemp "$TMP_ROOT/f.XXXXXX")"
  TYPED_OUT="$(GH_STUB_VERSION=2.45.0 run_create --title t --type Task --repo o/r 2>"$TYPED_ERR")"
  rc=$?
  assert_eq "create-item --type on gh 2.45 degrades → exit 0" "0" "$rc"
  assert_eq "create-item --type on gh 2.45 still emits id" "github:o/r#42" \
    "$(jq -r '.id' <<<"$TYPED_OUT")"
  assert_contains "create-item --type on gh 2.45 names the label fallback" \
    "$(<"$TYPED_ERR")" "type: task"
  assert_contains "create-item --type on gh 2.45 sends the type label" "$(<"$STUB/calls.log")" \
    "labels[]=type: task"
  assert_contains "create-item --type on gh 2.45 reads the repo labels" "$(<"$STUB/calls.log")" \
    "repos/o/r/labels?per_page=100"

  GH_STUB_VERSION=2.45.0 GH_STUB_LABELS='bug\nenhancement\n' \
    run_create --title t --type Task --repo o/r >/dev/null 2>"$TYPED_ERR"
  rc=$?
  assert_eq "create-item --type without the repo label → exit 0" "0" "$rc"
  assert_not_contains "create-item --type without the repo label sends no type label" \
    "$(<"$STUB/calls.log")" "labels[]=type:"
  assert_contains "create-item --type without the repo label notes the drop" \
    "$(<"$TYPED_ERR")" "dropped the type"

  GH_STUB_VERSION=2.45.0 GH_STUB_LABELS='Type: Task\n' \
    run_create --title t --type Task --repo o/r >/dev/null 2>"$TYPED_ERR"
  assert_contains "create-item --type matches the repo label case-insensitively" \
    "$(<"$STUB/calls.log")" "labels[]=type: task"
  rm -f "$TYPED_ERR"

  GH_STUB_VERSION=2.45.0 run_create --title t --parent github:o/r#1 --repo o/r >/dev/null 2>&1
  assert_eq "create-item --parent on gh 2.45 → usage error" "2" "$?"
  assert_not_contains "create-item --parent on gh 2.45 sends nothing" "$(<"$STUB/calls.log")" "POST"
  GH_STUB_VERSION=2.45.0 run_create --title t --blocked-by github:o/r#1 --repo o/r >/dev/null 2>&1
  assert_eq "create-item --blocked-by on gh 2.45 → usage error" "2" "$?"
  assert_not_contains "create-item --blocked-by on gh 2.45 sends nothing" "$(<"$STUB/calls.log")" "POST"

  OUT="$(GH_STUB_VERSION=2.94.0 run_create --title t --labels a --repo o/r)"
  rc=$?
  assert_eq "create-item on gh 2.94 keeps the native path → exit 0" "0" "$rc"
  assert_eq "create-item on gh 2.94 emits id" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item on gh 2.94 calls issue create" "$(<"$STUB/calls.log")" "issue create"
  assert_not_contains "create-item without --parent reads no sub-issues" "$(<"$STUB/calls.log")" "api graphql"

  siblings() {
    printf '{"data":{"repository":{"issue":{"subIssues":{"nodes":[{"number":7,"title":%s,"state":"%s","closedAt":%s,"repository":{"nameWithOwner":"O/R"}}]}}}}}' \
      "$(jq -cn --arg t "$3" '$t')" "$1" "$2"
  }
  hour_ago="\"$(jq -rn 'now - 3600 | todate')\""
  two_days_ago="\"$(jq -rn 'now - 172800 | todate')\""
  DEDUPE_ERR="$(mktemp "$TMP_ROOT/f.XXXXXX")"

  OUT="$(GH_STUB_SUBISSUES="$(siblings OPEN null '  T ')" GH_STUB_VERSION=2.94.0 \
    run_create --title T --parent github:o/r#1 --repo o/r 2>"$DEDUPE_ERR")"
  rc=$?
  assert_eq "create-item --parent with an open sibling titled T → exit 0" "0" "$rc"
  assert_eq "create-item --parent with an open sibling prints its id" "github:o/r#7" "$(jq -r '.id' <<<"$OUT")"
  assert_not_contains "create-item --parent with an open sibling creates no issue" "$(<"$STUB/calls.log")" "issue create"
  assert_contains "create-item --parent with an open sibling names it on stderr" "$(<"$DEDUPE_ERR")" "github:o/r#7"

  OUT="$(GH_STUB_SUBISSUES="$(siblings CLOSED "$hour_ago" T)" GH_STUB_VERSION=2.94.0 \
    run_create --title T --parent github:o/r#1 --repo o/r 2>"$DEDUPE_ERR")"
  rc=$?
  assert_eq "create-item --parent with a sibling closed 1h ago → exit 0" "0" "$rc"
  assert_eq "create-item --parent with a sibling closed 1h ago prints its id" "github:o/r#7" "$(jq -r '.id' <<<"$OUT")"
  assert_not_contains "create-item --parent with a sibling closed 1h ago creates no issue" "$(<"$STUB/calls.log")" "issue create"

  OUT="$(GH_STUB_SUBISSUES="$(siblings CLOSED "$two_days_ago" T)" GH_STUB_VERSION=2.94.0 \
    run_create --title T --parent github:o/r#1 --repo o/r 2>"$DEDUPE_ERR")"
  rc=$?
  assert_eq "create-item --parent with a sibling closed 2 days ago → exit 0" "0" "$rc"
  assert_eq "create-item --parent with a sibling closed 2 days ago creates a new issue" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "create-item --parent with a sibling closed 2 days ago calls issue create" "$(<"$STUB/calls.log")" "issue create"

  OUT="$(GH_STUB_SUBISSUES="$(siblings OPEN null 'T2')" GH_STUB_VERSION=2.94.0 \
    run_create --title T --parent github:o/r#1 --repo o/r 2>"$DEDUPE_ERR")"
  assert_eq "create-item --parent with a differently titled sibling creates a new issue" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  rm -f "$DEDUPE_ERR"

  OUT="$(CLAUDE_CODE_REMOTE=true GH_STUB_VERSION=2.94.0 run_create --title t --labels a --repo o/r)"
  rc=$?
  assert_eq "create-item on gh 2.94 in a remote session → exit 0" "0" "$rc"
  assert_eq "create-item on gh 2.94 in a remote session emits id" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item on gh 2.94 in a remote session POSTs over REST" "$CALLS" \
    "api --method POST repos/o/r/issues"
  assert_not_contains "create-item on gh 2.94 in a remote session skips issue create" "$CALLS" "issue create"
  assert_not_contains "create-item on gh 2.94 in a remote session skips issue view" "$CALLS" "issue view"

  CLAUDE_CODE_REMOTE=true GH_STUB_VERSION=2.94.0 run_create --title t --parent github:o/r#1 --repo o/r >/dev/null 2>"$STUB/err"
  assert_eq "create-item --parent in a remote session → exit 3" "3" "$?"
  assert_contains "create-item --parent in a remote session names the unavailable edge" \
    "$(<"$STUB/err")" "unavailable in this Claude Code cloud session"
  assert_not_contains "create-item --parent in a remote session sends nothing" "$(<"$STUB/calls.log")" "POST"

  OUT="$(GH_STUB_REFUSE=1 GH_STUB_VERSION=2.94.0 run_create --title t --labels a --repo o/r)"
  rc=$?
  assert_eq "create-item on a refused gh 2.94 create falls back → exit 0" "0" "$rc"
  assert_eq "create-item on a refused gh 2.94 create emits id" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item on a refused gh 2.94 create tries the native path first" "$CALLS" "issue create"
  assert_contains "create-item on a refused gh 2.94 create POSTs over REST" "$CALLS" \
    "api --method POST repos/o/r/issues"

  GH_STUB_REFUSE=1 GH_STUB_VERSION=2.94.0 run_create --title t --type Task --labels a --repo o/r >/dev/null 2>&1
  rc=$?
  assert_eq "create-item --type on a refused gh 2.94 create falls back → exit 0" "0" "$rc"
  CALLS="$(<"$STUB/calls.log")"
  assert_contains "create-item --type on a refused gh 2.94 create POSTs over REST" "$CALLS" \
    "api --method POST repos/o/r/issues"
  assert_contains "create-item --type on a refused gh 2.94 create keeps the given label" "$CALLS" \
    "labels[]=a"
  assert_contains "create-item --type on a refused gh 2.94 create sends the type label" "$CALLS" \
    "labels[]=type: task"

  GH_STUB_REFUSE=1 GH_STUB_VERSION=2.94.0 run_create --title t --parent github:o/r#1 --repo o/r >/dev/null 2>&1
  assert_eq "create-item --parent on a refused gh 2.94 create → usage error" "2" "$?"

  THEIRS="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$THEIRS" init -q
  git -C "$THEIRS" remote add origin https://github.com/up/r
  : >"$STUB/calls.log"
  (cd "$THEIRS" && CLAUDE_PROJECT_DIR="$THEIRS" GH_STUB_DIR="$STUB" GH_STUB_VERSION=2.45.0 PATH="$STUB:$PATH" bash "$S" --title t >/dev/null 2>&1)
  assert_eq "create-item in a clone you cannot push to → exit 3" "3" "$?"
  assert_not_contains "create-item in a clone you cannot push to files nothing" "$(<"$STUB/calls.log")" "--method POST"
  GH_STUB_VERSION=2.45.0 run_create --title t --repo up/r >/dev/null 2>&1
  assert_eq "create-item --repo naming a repository you cannot push to → exit 3" "3" "$?"
  assert_not_contains "create-item --repo naming a repository you cannot push to files nothing" "$(<"$STUB/calls.log")" "--method POST"

  OUT="$(WIT_WRITE_SPACING_S=0 GH_STUB_VERSION=2.94.0 GH_STUB_ISSUE_STATUS=Todo run_create --title t --labels agent-ready --repo o/r)"
  assert_eq "create-item --labels agent-ready exits 0" "0" "$?"
  assert_eq "create-item --labels agent-ready emits native_status Todo" "Todo" "$(jq -r '.native_status' <<<"$OUT")"
  assert_contains "create-item --labels agent-ready PATCHes native status Todo" "$(<"$STUB/calls.log")" \
    "api -X PATCH repos/o/r/issues/42 -f status=Todo"

  OUT="$(WIT_WRITE_SPACING_S=0 GH_STUB_VERSION=2.94.0 GH_STUB_ISSUE_STATUS=Todo run_create --title t --labels session-owned --repo o/r)"
  assert_eq "create-item --labels session-owned PATCHes native status Todo" "0" "$?"
  assert_contains "create-item --labels session-owned sends status=Todo" "$(<"$STUB/calls.log")" \
    "api -X PATCH repos/o/r/issues/42 -f status=Todo"

  OUT="$(WIT_WRITE_SPACING_S=0 GH_STUB_VERSION=2.94.0 GH_STUB_ISSUE_STATUS=Backlog run_create --title t --labels needs-triage --repo o/r)"
  assert_eq "create-item intake (needs-triage) exits 0" "0" "$?"
  assert_eq "create-item intake surfaces GitHub default Backlog" "Backlog" "$(jq -r '.native_status' <<<"$OUT")"
  assert_not_contains "create-item intake skips redundant PATCH" "$(<"$STUB/calls.log")" "-X PATCH"

  OUT="$(WIT_WRITE_SPACING_S=0 GH_STUB_VERSION=2.94.0 GH_STUB_ISSUE_STATUS=Backlog run_create --title t --native-status Backlog --repo o/r)"
  assert_eq "create-item --native-status Backlog exits 0" "0" "$?"
  assert_contains "create-item --native-status Backlog sends explicit PATCH" "$(<"$STUB/calls.log")" \
    "api -X PATCH repos/o/r/issues/42 -f status=Backlog"

  OUT="$(WIT_WRITE_SPACING_S=0 GH_STUB_VERSION=2.94.0 GH_STUB_PATCH_ERR='gh: Validation Failed (HTTP 422)' run_create --title t --labels agent-ready --repo o/r 2>/dev/null)"
  assert_eq "create-item degrades cleanly on HTTP 422 native status → exit 0" "0" "$?"
  assert_eq "create-item on 422 still emits created id" "github:o/r#42" "$(jq -r '.id' <<<"$OUT")"
  assert_eq "create-item on 422 emits native_status null" "null" "$(jq -r '.native_status' <<<"$OUT")"

  rm -rf "$STUB" "$PROJECT" "$THEIRS"
fi

[[ $FAILED -eq 0 ]] || exit 1
