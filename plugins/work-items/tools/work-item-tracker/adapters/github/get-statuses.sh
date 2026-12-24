#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

usage="usage: get-statuses --field <name> <id>..."
wit_help_if_requested "$usage" "$@"

field="" ids=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --field)
      [[ $# -ge 2 && -n "$2" && -z "$field" ]] || wit_usage_error "--field needs one non-empty value"
      field="$2"
      shift 2
      ;;
    -*) wit_usage_error "unknown argument: $1" ;;
    *)
      wit_require_github_id "$1" || wit_usage_error "not a github item id: $1"
      ids+=("$1")
      shift
      ;;
  esac
done
[[ -n "$field" ]] || wit_usage_error "$usage"
wit_require_graphql_session "get-statuses"
wit_gh_load_status_trust
COUNTED_TRUST=""
[[ "$field" != "Work status" ]] || COUNTED_TRUST="$WIT_GH_STATUS_TRUST"

readonly FIELD_VALUE_PAGE=25
readonly FIELD_EVENT_WINDOW=100
readonly ACTIONS_BOT_ID=41898282 ACTIONS_BOT_LOGIN="github-actions[bot]" STATUS_LANES_APP="melodic-automation-lanes[bot]" # magic-id: allow GitHub platform github-actions[bot] user ID (https://docs.github.com/en/rest/users/users)

TRUST_TMP=""
[[ -z "$COUNTED_TRUST" ]] || {
  TRUST_TMP="$(mktemp -d)"
  trap 'rm -rf "$TRUST_TMP"' EXIT
}

trust_fail() {
  printf 'get-statuses: %s\n' "$2" >&2
  exit "$1"
}
for program in status-context.jq status-walk.jq; do
  [[ -z "$COUNTED_TRUST" || -r "$WIT_GH_ADAPTER_DIR/$program" ]] ||
    trust_fail "$EX_INTERNAL" "cannot read $WIT_GH_ADAPTER_DIR/$program; reinstall the work-items plugin"
done

fetch_repo_file() {
  local errfile="$TRUST_TMP/err" code
  if ! wit_gh_read api -H "Accept: application/vnd.github.raw" "repos/$1/contents/$2" >"$3" 2>"$errfile"; then
    code="$(wit_map_gh_error "$(<"$errfile")")"
    [[ "$code" != "$EX_NOT_FOUND" ]] || code="$EX_CONFIG"
    trust_fail "$code" "status_trust: $2 on $1 unread: $(head -n 1 "$errfile")"
  fi
}

fetch_standards_file() {
  local errfile="$TRUST_TMP/err" sha
  if [[ ! -s "$TRUST_TMP/standards.sha" ]]; then
    if ! wit_gh_read api "repos/$1/git/ref/heads/main" --jq .object.sha >"$TRUST_TMP/standards.sha" 2>"$errfile"; then
      trust_fail "$(wit_map_gh_error "$(<"$errfile")")" "status_trust: $1 main unread: $(head -n 1 "$errfile")"
    fi
  fi
  sha="$(<"$TRUST_TMP/standards.sha")"
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || trust_fail "$EX_CONFIG" "status_trust: $1 main is not a commit"
  [[ -s "$TRUST_TMP/standards.json" ]] || fetch_repo_file "$1" "$2?ref=$sha" "$TRUST_TMP/standards.json"
  cp "$TRUST_TMP/standards.json" "$3"
}

trust_context() {
  local repo="$1" actors_path model_path lanes actors records
  actors_path="$(jq -r '.trusted_actors' <<<"$WIT_GH_STATUS_TRUST")"
  model_path="$(jq -r '.model' <<<"$WIT_GH_STATUS_TRUST")"
  lanes="$(jq -r '.lanes_app' <<<"$WIT_GH_STATUS_TRUST")"
  if [[ "$actors_path" == standards:* ]]; then
    actors_path="${actors_path#standards:}"
    fetch_standards_file "${actors_path%%:*}" "${actors_path#*:}" "$TRUST_TMP/actors.json"
  else
    fetch_repo_file "$repo" "$actors_path" "$TRUST_TMP/actors.json"
  fi
  fetch_repo_file "$repo" "$model_path" "$TRUST_TMP/model.yaml"
  actors="$(jq -ce '(if (.actors | type) == "array" then .actors else [] end) as $a
    | select(.version == 1 and all($a[]; type == "object" and (.id | type) == "number"
        and .id == (.id | floor) and .id > 0)) | $a' "$TRUST_TMP/actors.json" 2>/dev/null)" ||
    trust_fail "$EX_CONFIG" "status_trust: $actors_path on $repo is not version 1 with a positive whole id per actor"
  records="$(wit_yaml_records "$TRUST_TMP/model.yaml" 2>&1)" ||
    trust_fail "$EX_CONFIG" "status_trust: $model_path on $repo does not parse: $(tail -n 1 <<<"$records")"
  # shellcheck disable=SC2154 # outside-limit: the sourced lib/labels.sh sets WIT_DEFAULT_READY_STATE
  CONTEXT="$(jq -R -n -c --argjson actors "$actors" --arg lanes "$lanes" \
    --argjson bot_id "$ACTIONS_BOT_ID" --arg bot_login "$ACTIONS_BOT_LOGIN" --arg lanes_bot "$STATUS_LANES_APP" \
    --arg default_ready "$WIT_DEFAULT_READY_STATE" -f "$WIT_GH_ADAPTER_DIR/status-context.jq" <<<"$records")" ||
    trust_fail "$EX_INTERNAL" "status_trust: $model_path on $repo could not be read"
  if jq -e 'has("error")' <<<"$CONTEXT" >/dev/null; then
    trust_fail "$EX_CONFIG" "status_trust: $model_path on $repo models.issue-status: $(jq -r '.error' <<<"$CONTEXT")"
  fi
}

rows="$(jq -cn '[$ARGS.positional[] | capture("^github:(?<repo>[^#]+)#(?<n>[0-9]+)$") as $m
  | {id: ., repo: $m.repo, number: ($m.n | fromjson)}] | group_by(.repo)' --args "${ids[@]+"${ids[@]}"}")"

readonly TRUST_FRAGMENTS='fragment who on Actor { __typename login ... on User { databaseId } ... on Bot { databaseId } }
fragment field on IssueFields { ... on IssueFieldSingleSelect { fullDatabaseId } }'
readonly TRUST_SELECTION="issueFieldValues(first: $FIELD_VALUE_PAGE) { nodes { ... on IssueFieldSingleSelectValue { name field { ...field } } } } timelineItems(last: $FIELD_EVENT_WINDOW, itemTypes: [ISSUE_FIELD_ADDED_EVENT, ISSUE_FIELD_CHANGED_EVENT, ISSUE_FIELD_REMOVED_EVENT]) { nodes { __typename ... on IssueFieldAddedEvent { value actor { ...who } issueField { ...field } } ... on IssueFieldChangedEvent { newValue actor { ...who } issueField { ...field } } ... on IssueFieldRemovedEvent { actor { ...who } issueField { ...field } } } }"

statuses='{}'
while IFS= read -r group; do
  [[ -n "$group" ]] || continue
  repo="$(jq -r '.[0].repo' <<<"$group")"
  count="$(jq 'length' <<<"$group")"
  [[ -z "$COUNTED_TRUST" ]] || trust_context "$repo"
  for ((i = 0; i < count; i += 100)); do
    chunk="$(jq -c --argjson i "$i" '.[$i:$i + 100]' <<<"$group")"
    if [[ -z "$COUNTED_TRUST" ]]; then
      aliases="$(jq -r 'map("i\(.number): issue(number: \(.number)) { issueFieldValues(first: 25) { nodes { ... on IssueFieldSingleSelectValue { name field { ... on IssueFieldSingleSelect { name } } } } } }") | join(" ")' <<<"$chunk")"
      fragments=""
    else
      aliases="$(jq -r --arg sel "$TRUST_SELECTION" 'map("i\(.number): issue(number: \(.number)) { \($sel) }") | join(" ")' <<<"$chunk")"
      fragments=" $TRUST_FRAGMENTS"
    fi
    query="query(\$owner: String!, \$name: String!) { repository(owner: \$owner, name: \$name) { $aliases } }$fragments"
    if [[ -z "$COUNTED_TRUST" ]]; then
      query_arg=(-f query="$query")
    else
      printf '%s' "$query" >"$TRUST_TMP/query.graphql"
      # Windows caps a command line at 32,767 characters, so the counted-trust query goes as a file:
      # https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessa
      query_arg=(-F query="@$TRUST_TMP/query.graphql")
    fi
    wit_run_gh read api graphql -f owner="${repo%%/*}" -f name="${repo#*/}" "${query_arg[@]}"
    if [[ -z "$COUNTED_TRUST" ]]; then
      page="$(jq -c --argjson chunk "$chunk" --arg f "$field" '
        .data.repository as $r
        | {statuses: (reduce $chunk[] as $c ({}; .[$c.id] =
            ([($r["i\($c.number)"].issueFieldValues.nodes // [])[] | select(.field.name? == $f) | .name] | first)))}' \
        <<<"$WIT_GH_OUT")"
    else
      page="$(jq -c --argjson chunk "$chunk" --argjson ctx "$CONTEXT" --argjson page "$FIELD_VALUE_PAGE" \
        --argjson window "$FIELD_EVENT_WINDOW" -f "$WIT_GH_ADAPTER_DIR/status-walk.jq" <<<"$WIT_GH_OUT")"
    fi || {
      echo "get-statuses: the field value answer for $repo is not JSON" >&2
      exit "$EX_INTERNAL"
    }
    if jq -e 'has("error")' <<<"$page" >/dev/null; then
      trust_fail "$EX_INTERNAL" "$(jq -r '.error' <<<"$page") ($repo)"
    fi
    statuses="$(jq -c --argjson acc "$statuses" '$acc + .statuses' <<<"$page")"
  done
done < <(jq -c '.[]' <<<"$rows")

jq -nc --arg sv "$WIT_SCHEMA_VERSION" --argjson statuses "$statuses" '{schema_version: $sv, statuses: $statuses}'
