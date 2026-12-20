#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

wit_help_if_requested "usage: create-item --title <t> [--body <b>] [--labels a,b] [--type <name>] [--parent <id>] [--blocked-by <id>[,<id>]] [--native-status <name>] [--repo <owner>/<repo>]" "$@"

title="" body="" labels="" type="" parent="" blocked_by="" native_status="" repo_override=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --title)
      [[ $# -ge 2 ]] || wit_usage_error "--title needs a value"
      title="$2"
      shift 2
      ;;
    --type)
      [[ $# -ge 2 ]] || wit_usage_error "--type needs a value"
      type="$2"
      shift 2
      ;;
    --body)
      [[ $# -ge 2 ]] || wit_usage_error "--body needs a value"
      body="$2"
      shift 2
      ;;
    --labels)
      [[ $# -ge 2 ]] || wit_usage_error "--labels needs a value"
      labels="$2"
      shift 2
      ;;
    --parent)
      [[ $# -ge 2 ]] || wit_usage_error "--parent needs a value"
      parent="$2"
      shift 2
      ;;
    --blocked-by)
      [[ $# -ge 2 ]] || wit_usage_error "--blocked-by needs a value"
      blocked_by="$2"
      shift 2
      ;;
    --native-status)
      [[ $# -ge 2 && -n "$2" ]] || wit_usage_error "--native-status needs a non-empty status name"
      if [[ "$2" =~ ^[0-9]+$ ]]; then
        wit_usage_error "--native-status must be a status name string (e.g. Backlog, Todo), not a numeric id"
      fi
      native_status="$2"
      shift 2
      ;;
    --repo)
      [[ $# -ge 2 ]] || wit_usage_error "--repo needs a value"
      repo_override="$2"
      shift 2
      ;;
    *) wit_usage_error "unknown argument: $1" ;;
  esac
done
[[ -n "$title" ]] || wit_usage_error "--title is required"

target_repo="$(wit_resolve_repo "$repo_override" write)" || exit "$?"

degrade_type() {
  type_lc="$(printf '%s' "$type" | tr '[:upper:]' '[:lower:]')"
  case "$type_lc" in
    bug | fix) type_label="type: bug" ;;
    feature | feat) type_label="type: feature" ;;
    *) type_label="type: task" ;;
  esac
  wit_run_gh read api --paginate "repos/$target_repo/labels?per_page=100" --jq '.[].name'
  if grep -qixF -- "$type_label" <<<"$WIT_GH_OUT"; then
    printf 'create-item.sh: --type requires gh >= 2.94; applying %s instead\n' \
      "$type_label" >&2
    if [[ ",${labels}," != *",${type_label},"* ]]; then
      labels="${labels:+$labels,}$type_label"
    fi
  else
    printf 'create-item.sh: --type requires gh >= 2.94; dropped the type because %s defines no "%s" label\n' \
      "$target_repo" "$type_label" >&2
  fi
}

requested_labels="$labels"
status_field="" status_value="" status_named=0 hold_label="" keep_hold=0 unsecured_hold=""
hold_states="$(wit_hold_states_json | jq -r '.[]')" || exit "$EX_INTERNAL"
default_hold_states="$(wit_default_hold_states_json | jq -r '.[]')" || exit "$EX_INTERNAL"
status_names="$(printf '%s\n' ${hold_states:+"$hold_states"} "$default_hold_states" \
  ${WIT_HUMAN_GATED_LABEL:+"$WIT_HUMAN_GATED_LABEL"} ${WIT_OWNER_DECISION_LABEL:+"$WIT_OWNER_DECISION_LABEL"} agent-ready needs-triage confirmed ready deferred)"
IFS=',' read -ra requested <<<"$labels"
for label in "${requested[@]+"${requested[@]}"}"; do
  if [[ "$label" == "status: "* ]] || grep -qxF -- "$label" <<<"$status_names"; then
    status_named=1
    break
  fi
done
if ((status_named)); then
  fields=""
  if wit_gh_capture read api -H "X-GitHub-Api-Version: 2026-03-10" "orgs/${target_repo%%/*}/issue-fields" \
    --jq '.[] | select(.name == "Work status") | "\(.id) \(.options[]?.name)"'; then
    fields="$WIT_GH_OUT"
  elif [[ "$WIT_GH_ERR" != *"HTTP 404"* ]]; then
    printf 'create-item: could not read the Work status field, so nothing was created: %s\n' "${WIT_GH_ERR:0:300}" >&2
    exit "$(wit_map_gh_error "$WIT_GH_ERR")"
  fi
  if [[ -n "$fields" ]]; then
    status_field="${fields%% *}"
    options="$(cut -d' ' -f2- <<<"$fields")"
    kept="" dropped="" held="" picked=""
    IFS=',' read -ra requested <<<"$labels"
    for label in "${requested[@]+"${requested[@]}"}"; do
      state="${label#status: }"
      roles="$(wit_hold_role_names "$label")"
      [[ "$roles" != "$label" ]] || roles="$(wit_hold_role_names "$state")"
      if [[ "$roles" == "$state" ]]; then
        match="$(grep -xF -m1 -- "$state" <<<"$options")"
      else
        match="$(grep -xF -- "$options" <<<"$(printf '%s\n' "$state" "$roles")")"
        match="$(grep -xF -m1 -- "$hold_states" <<<"$match")"
      fi
      if [[ -n "$match" ]]; then
        state="$match"
        [[ -n "$picked" ]] || picked="$state"
        dropped="${dropped:+$dropped,}$label"
        if [[ -z "$held" ]] && grep -qxF -- "$state" <<<"$hold_states"; then
          held="$state"
        fi
      else
        kept="${kept:+$kept,}$label"
      fi
    done
    status_value="${held:-$picked}"
    if [[ -n "$held" ]]; then
      gated="${WIT_HUMAN_GATED_LABEL:-$WIT_DEFAULT_HUMAN_GATED_LABEL}"
      owner="${WIT_OWNER_DECISION_LABEL:-$WIT_DEFAULT_OWNER_DECISION_LABEL}"
      requested_names="${labels//status: /}"
      if grep -qixF -- "$held" <<<"$(printf '%s\n' "$owner" "$WIT_DEFAULT_OWNER_DECISION_LABEL")" &&
        ! grep -qixF -- "$(printf '%s\n' "$gated" "$WIT_DEFAULT_HUMAN_GATED_LABEL")" <<<"${requested_names//,/$'\n'}"; then
        bound="$(unset GH_REPO && cd "${CLAUDE_PROJECT_DIR:-.}" >/dev/null && wit_resolve_repo "" 2>/dev/null)" || bound=""
        if grep -qixF -- "$target_repo" <<<"$bound"; then
          gated="$(jq -r --arg owner "$owner" --arg gated "$gated" \
            'if any(.[]; ascii_downcase == ($owner | ascii_downcase)) then $owner else $gated end' \
            <<<"${WIT_HOLD_LABELS_JSON:-$(wit_default_hold_labels_with "$owner")}")" || exit "$EX_INTERNAL"
        fi
      fi
      if ! grep -qixF -- "$gated" <<<"${kept//,/$'\n'}"; then
        hold_label="$gated"
        kept="${kept:+$kept,}$gated"
        wit_gh_load_status_trust
        [[ -z "$WIT_GH_STATUS_TRUST" ]] || keep_hold=1
      fi
    fi
    labels="$kept"
  fi
fi

native=0
wit_gh_has_native_surface && native=1
if [[ -n "$type" ]] && ((! native)); then
  degrade_type
fi

if ((native)) && [[ -n "$parent" ]]; then
  wit_require_github_id "$parent" || wit_usage_error "malformed or non-github --parent id: $parent"
  parent_url="$(wit_issue_url "$WIT_ID_OWNER" "$WIT_ID_REPO" "$WIT_ID_NUMBER")"
  # shellcheck disable=SC2016  # GraphQL query: $o/$r/$n are GraphQL variables
  wit_run_gh_native read api graphql \
    -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){subIssues(first:100){nodes{number title state closedAt repository{nameWithOwner}}}}}}' \
    -f o="$WIT_ID_OWNER" -f r="$WIT_ID_REPO" -F n="$WIT_ID_NUMBER"
  if (($? == 10)); then
    native=0
  else
    sibling="$(jq -r --arg title "$title" --arg repo "$target_repo" '
      def trimmed: gsub("^[[:space:]]+|[[:space:]]+$"; "");
      ($title | trimmed) as $t
      | [(.data.repository.issue.subIssues.nodes // [])[]
          | select(((.repository.nameWithOwner // "") | ascii_downcase) == ($repo | ascii_downcase))
          | select(((.title // "") | trimmed) == $t)
          | select(.state == "OPEN" or (.closedAt != null
              and ((.closedAt | sub("\\.[0-9]+"; "") | fromdateiso8601) > now - 86400)))]
      | (map(select(.state == "OPEN")) + map(select(.state != "OPEN")))[0] // empty
      | "\(.number) \(.state | ascii_downcase)"' <<<"$WIT_GH_OUT")" || exit "$EX_INTERNAL"
    if [[ -n "$sibling" ]]; then
      printf 'create-item: %s already has %s child github:%s#%s titled "%s"; created nothing\n' \
        "$parent" "${sibling#* }" "$target_repo" "${sibling%% *}" "$title" >&2
      wit_emit_item "${target_repo%%/*}" "${target_repo##*/}" "${sibling%% *}"
      exit 0
    fi
  fi
fi

ensure_hold_label() {
  local encoded err failed=read held_by="held by its Work status" human="${WIT_HUMAN_GATED_LABEL:-$WIT_DEFAULT_HUMAN_GATED_LABEL}"
  encoded="$(jq -rn --arg label "$hold_label" '$label | @uri')" || exit "$EX_INTERNAL"
  wit_gh_capture read api "repos/$target_repo/labels/$encoded" && return 0
  err="$WIT_GH_ERR"
  if [[ "$err" == *"HTTP 404"* ]]; then
    wit_gh_capture write api --method POST "repos/$target_repo/labels" -f "name=$hold_label" && return 0
    err="$WIT_GH_ERR" failed=make
    wit_gh_capture read api "repos/$target_repo/labels/$encoded" && return 0
  fi
  if [[ "$hold_label" != "$human" ]]; then
    printf 'create-item: could not %s %s (%s); holding the item with %s instead\n' \
      "$failed" "$hold_label" "${err:0:300}" "$human" >&2
    labels="$(tr ',' '\n' <<<"$labels" | grep -vxF -- "$hold_label" | paste -sd, -)"
    labels="${labels:+$labels,}$human"
    hold_label="$human"
    ensure_hold_label
    return
  fi
  ((! keep_hold)) || held_by="and applying it after the create, since under status_trust its Work status holds only for a trusted actor"
  printf 'create-item: could not %s %s (%s); creating the item without it, %s\n' \
    "$failed" "$hold_label" "${err:0:300}" "$held_by" >&2
  labels="$(tr ',' '\n' <<<"$labels" | grep -vxF -- "$hold_label" | paste -sd, -)"
  unsecured_hold="$hold_label"
  hold_label=""
}

if ((native)); then
  if [[ -n "$blocked_by" ]]; then
    blocker_urls=""
    IFS=',' read -ra blocker_list <<<"$blocked_by"
    for blocker in "${blocker_list[@]}"; do
      wit_require_github_id "$blocker" || wit_usage_error "malformed or non-github --blocked-by id: $blocker"
      blocker_urls+="${blocker_urls:+,}$(wit_issue_url "$WIT_ID_OWNER" "$WIT_ID_REPO" "$WIT_ID_NUMBER")"
    done
  fi
  [[ -z "$hold_label" ]] || ensure_hold_label

  args=(issue create -R "$target_repo" --title "$title" --body "$body")
  [[ -z "$type" ]] || args+=(--type "$type")
  IFS=',' read -ra label_list <<<"$labels"
  for label in ${label_list[@]+"${label_list[@]}"}; do
    args+=(--label "$label")
  done
  [[ -z "$parent" ]] || args+=(--parent "$parent_url")
  [[ -z "$blocked_by" ]] || args+=(--blocked-by "$blocker_urls")

  wit_run_gh_native write "${args[@]}"
  if (($? == 10)); then
    native=0
    [[ -z "$type" ]] || degrade_type
    if [[ -n "$unsecured_hold" ]]; then
      hold_label="$unsecured_hold" unsecured_hold=""
      labels="${labels:+$labels,}$hold_label"
      printf 'create-item: falling back to the REST create, which carries %s\n' "$hold_label" >&2
    fi
  else
    created_url="${WIT_GH_OUT##*$'\n'}"
    number="${created_url##*/}"
    [[ "$number" =~ ^[0-9]+$ ]] || {
      printf 'create-item: could not parse the created issue URL (%s); the item may exist%s, so do not retry the create\n' \
        "$created_url" "${held:+ and may be unheld}" >&2
      exit "$EX_INTERNAL"
    }
  fi
fi

if ((! native)); then
  if [[ -n "$parent" || -n "$blocked_by" ]]; then
    wit_require_graphql_session "--parent and --blocked-by"
    wit_usage_error "--parent and --blocked-by require gh >= 2.94 and a session that allows GraphQL"
  fi
  rest_args=(api --method POST "repos/$target_repo/issues" -f "title=$title" -f "body=$body")
  IFS=',' read -ra label_list <<<"$labels"
  for label in ${label_list[@]+"${label_list[@]}"}; do
    rest_args+=(-f "labels[]=$label")
  done
  wit_run_gh write "${rest_args[@]}" --jq .number
  number="$WIT_GH_OUT"
  [[ "$number" =~ ^[0-9]+$ ]] || {
    printf 'create-item: could not parse the created issue number (%s); the item may exist%s, so do not retry the create\n' \
      "$number" "${held:+ and may be unheld}" >&2
    exit "$EX_INTERNAL"
  }
fi

if [[ -n "$status_value" ]]; then
  field_body="$(jq -n -c --argjson field "$status_field" --arg value "$status_value" '{issue_field_values: [{field_id: $field, value: $value}]}')" ||
    exit "$EX_INTERNAL"
  if ! wit_gh_capture write api -X POST -H "X-GitHub-Api-Version: 2026-03-10" \
    "repos/$target_repo/issues/$number/issue-field-values" --input - <<<"$field_body"; then
    extra_hold=""
    if [[ -n "$unsecured_hold" ]] && ! grep -qixF -- "$unsecured_hold" <<<"${dropped//,/$'\n'}"; then
      extra_hold="$unsecured_hold"
    fi
    applied="$dropped${extra_hold:+,$extra_hold}"
    printf 'create-item: created %s#%s but could not set its Work status to %s (%s); applying %s as labels\n' \
      "$target_repo" "$number" "$status_value" "${WIT_GH_ERR:0:300}" "$applied" >&2
    label_args=()
    IFS=',' read -ra dropped_list <<<"$dropped"
    for label in "${dropped_list[@]}"; do
      label_args+=(-f "labels[]=$label")
    done
    unlabeled=0
    if ! wit_gh_capture write api --method POST "repos/$target_repo/issues/$number/labels" "${label_args[@]}"; then
      printf 'create-item: could not apply %s as labels either (%s); set the Work status of %s#%s by hand and do not retry the create\n' \
        "$dropped" "${WIT_GH_ERR:0:300}" "$target_repo" "$number" >&2
      unlabeled=1
      [[ "$dropped" != *,* ]] || extra_hold="$unsecured_hold"
    fi
    if [[ -n "$extra_hold" ]] &&
      ! wit_gh_capture write api --method POST "repos/$target_repo/issues/$number/labels" -f "labels[]=$extra_hold"; then
      printf 'create-item: could not apply %s as a label either (%s); set the Work status of %s#%s by hand and do not retry the create\n' \
        "$extra_hold" "${WIT_GH_ERR:0:300}" "$target_repo" "$number" >&2
      unlabeled=1
    fi
    if ((unlabeled)); then
      wit_emit_item "${target_repo%%/*}" "${target_repo##*/}" "$number"
      exit "$EX_INTERNAL"
    fi
    if [[ -n "$held" ]]; then
      printf 'create-item: %s#%s has no Work status, and %s is a hold state; set it by hand and do not retry the create\n' \
        "$target_repo" "$number" "$held" >&2
      wit_emit_item "${target_repo%%/*}" "${target_repo##*/}" "$number"
      exit "$EX_INTERNAL"
    fi
  elif [[ -n "$unsecured_hold" ]] && ((keep_hold)); then
    if ! wit_gh_capture write api --method POST "repos/$target_repo/issues/$number/labels" -f "labels[]=$unsecured_hold"; then
      printf 'create-item: %s#%s is unheld: under status_trust its Work status holds only for a trusted actor, and %s could not be applied (%s); apply it by hand and do not retry the create\n' \
        "$target_repo" "$number" "$unsecured_hold" "${WIT_GH_ERR:0:300}" >&2
      wit_emit_item "${target_repo%%/*}" "${target_repo##*/}" "$number"
      exit "$EX_INTERNAL"
    fi
  elif [[ -n "$hold_label" ]] && ((! keep_hold)); then
    encoded="$(jq -rn --arg label "$hold_label" '$label | @uri')" || exit "$EX_INTERNAL"
    if ! wit_gh_capture write api --method DELETE "repos/$target_repo/issues/$number/labels/$encoded" &&
      [[ "$WIT_GH_ERR" != *"HTTP 404"* ]]; then
      printf 'create-item: set the Work status of %s#%s to %s but could not remove %s (%s)\n' \
        "$target_repo" "$number" "$status_value" "$hold_label" "${WIT_GH_ERR:0:300}" >&2
    fi
  fi
fi

labels="$requested_labels"
target_native_status="$native_status"
if [[ -z "$target_native_status" && -n "$labels" ]]; then
  ready_a="$(printf '%s' "${WIT_AUTONOMOUS_ELIGIBLE_LABEL:-$WIT_DEFAULT_AUTONOMOUS_ELIGIBLE_LABEL}" | tr '[:upper:]' '[:lower:]')"
  ready_s="$(printf '%s' "${WIT_SESSION_OWNED_LABEL:-$WIT_DEFAULT_SESSION_OWNED_LABEL}" | tr '[:upper:]' '[:lower:]')"
  IFS=',' read -ra created_labels <<<"$labels"
  for label in ${created_labels[@]+"${created_labels[@]}"}; do
    label_lc="$(printf '%s' "$label" | tr '[:upper:]' '[:lower:]')"
    if [[ "$label_lc" == "$ready_a" || "$label_lc" == "$ready_s" || "$label_lc" == "status: ready" ]]; then
      target_native_status="Todo"
      break
    fi
  done
fi
if [[ -n "$target_native_status" ]]; then
  wit_gh_try_set_native_status "${target_repo%%/*}" "${target_repo##*/}" "$number" "$target_native_status" || true
fi

wit_emit_item "${target_repo%%/*}" "${target_repo##*/}" "$number"
