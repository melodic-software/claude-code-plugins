#!/usr/bin/env bash
[[ -n "${_WIT_BINDING_LOADED:-}" ]] && return 0
readonly _WIT_BINDING_LOADED=1

_WIT_BINDING_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=labels.sh
source "$_WIT_BINDING_LIB_DIR/labels.sh"

WIT_YAML_PARSER="${_WIT_BINDING_LIB_DIR%/*/*/*}/skills/triage/scripts/yaml-subset.awk"
WIT_HOME_RESOLVER="${_WIT_BINDING_LIB_DIR%/*/*/*}/lib/resolve-convention-home.sh"
WIT_STANDARDS_CHECKOUT="${_WIT_BINDING_LIB_DIR%/*/*/*}/lib/standards-checkout.sh"
WIT_AUTOMATION_CONVENTIONS="${_WIT_BINDING_LIB_DIR%/*/*/*}/lib/automation-conventions.sh"
readonly WIT_DEFAULT_CONVENTION_HOME="docs/conventions"
readonly WIT_ORG_BINDING_REL="docs/conventions/work-items.org.yaml"
readonly WIT_LEGACY_BINDING=".work-item-tracker.json"
readonly WIT_YAML_EMPTY_SEQ=$'\002[]'
readonly WIT_YAML_NULL=$'\002null'

wit_project_root() {
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    printf '%s\n' "$CLAUDE_PROJECT_DIR"
    return 0
  fi
  git rev-parse --show-toplevel 2>/dev/null
}

wit_convention_home() {
  local home rc
  [[ -f "$WIT_HOME_RESOLVER" && -f "$WIT_YAML_PARSER" ]] || return 2
  home="$(bash "$WIT_HOME_RESOLVER" --root "$1" 2>/dev/null)"
  rc=$?
  case "$rc" in
    0) printf '%s\n' "$home" ;;
    1) printf '%s\n' "$WIT_DEFAULT_CONVENTION_HOME" ;;
    3)
      bash "$WIT_HOME_RESOLVER" --root "$1" >/dev/null
      return 3
      ;;
    *) return 1 ;;
  esac
}

wit_wayfind_labels() {
  local root binding json='{}'
  root="$(wit_project_root)"
  if [[ -z "$root" ]] || ! wit_convention_home "$root" >/dev/null; then
    printf 'work-item-tracker: no convention home resolves under %s; run /work-items:setup check to see why\n' "${root:-the working directory}" >&2
    return 1
  fi
  if binding="$(wit_find_binding)"; then
    wit_read_binding "$binding" && json="$(wit_effective_binding_json "$binding")" || return 1
  elif [[ -n "${WORK_ITEM_TRACKER_BINDING:-}" ]]; then
    printf 'work-item-tracker: %s\n' "$(wit_no_binding_reason)" >&2
    return 1
  else
    WIT_WAYFIND_PREFIX="$WIT_WAYFIND_LABEL_PREFIX"
    WIT_HUMAN_GATED_LABEL="$WIT_DEFAULT_HUMAN_GATED_LABEL"
  fi
  jq -nc --argjson b "$json" --arg prefix "$WIT_WAYFIND_PREFIX" --arg gated "$WIT_HUMAN_GATED_LABEL" '
    def layer(v): if (v // "") == "" then "default" else "binding" end;
    {prefix: $prefix, prefix_source: layer($b.config.wayfind_label_prefix),
     human_gated: $gated, human_gated_source: layer($b.config.role_labels["human-gated"])}'
}

wit_yaml_mark_literals() {
  if [[ -z "${1:-}" ]]; then
    cat
    return
  fi
  LC_ALL=C awk -v marker="$1" -v nullmarker="$2" '
    BEGIN {
      key = "([A-Za-z0-9_-]+|\"([^\"\\\\]|\\\\.)*\"|\047([^\047]|\047\047)*\047)"
      lead = "^ *((- +)?" key "[ \t]*:[ \t]+|- +)"
    }
    {
      sub(/\r$/, "")
      if (NR == 1) sub(/^\357\273\277/, "")
      if (match($0, lead)) {
        value = substr($0, RLENGTH + 1)
        if (value ~ /^\[[ \t]*\][ \t]*(#.*)?$/)
          $0 = substr($0, 1, RLENGTH) "\"" marker "\""
        else if (value ~ /^(null|Null|NULL|~)([ \t]+#.*|[ \t]*)$/)
          $0 = substr($0, 1, RLENGTH) "\"" nullmarker "\""
      }
      print
    }'
}

wit_yaml_records() {
  local records
  if ! records="$({ wit_yaml_mark_literals "${2:-}" "${3:-}" | LC_ALL=C awk -f "$WIT_YAML_PARSER"; } <"$1")"; then
    printf 'work-item-tracker: %s: line %s\n' "$1" \
      "$(awk -F '\t' '$1 == "error" { print $2 ": " $3 }' <<<"$records" | tail -n 1)" >&2
    return 1
  fi
  printf '%s\n' "$records"
}

wit_yaml_has_binding() {
  local records
  records="$(wit_yaml_records "$1" 2>/dev/null)" || return 0
  grep -q $'^tracker[.\t]' <<<"$records"
}

wit_yaml_binding_json() {
  local records json bad
  records="$(wit_yaml_records "$1" "$WIT_YAML_EMPTY_SEQ" "$WIT_YAML_NULL")" || return 1
  json="$(jq -R -n -c --arg emptyseq "$WIT_YAML_EMPTY_SEQ" --arg nullmark "$WIT_YAML_NULL" '
    [inputs | select(startswith("tracker.") or startswith("tracker\t"))
      | split("\t") as $f
      | {path: ($f[0] | split(".")[1:] | map(if test("^(0|[1-9][0-9]*)$") then tonumber else . end)),
         value: ($f[1:] | join("\t") | if . == $emptyseq then [] elif . == $nullmark then null else . end)}]
    | reduce .[] as $r ({}; setpath($r.path; $r.value))' <<<"$records")" || return 1
  bad="$(jq -r 'if type != "object" then "tracker"
    else keys_unsorted - ["schema_version", "provider", "config", "docs"] | map("tracker." + .) | join(", ") end' <<<"$json")"
  if [[ -n "$bad" ]]; then
    printf 'work-item-tracker: %s: %s is not a binding key (work-items.schema.json, tracker)\n' "$1" "$bad" >&2
    return 1
  fi
  printf '%s\n' "$json"
}

wit_standards_repository() {
  local root="$1" home="${2:-}" repo="" rc=1 sc candidate records
  if [[ -f "$root/automation.json" && -f "$WIT_AUTOMATION_CONVENTIONS" ]]; then
    repo="$(
      export AUTOMATION_CONVENTIONS_DIR="${WIT_AUTOMATION_CONVENTIONS%/*}"
      # shellcheck source=/dev/null
      source "$WIT_AUTOMATION_CONVENTIONS"
      automation_conventions_get_line "$root/automation.json" conventions.standardsRepository
    )" && rc=0 || rc=$?
    if ((rc == 0)); then
      [[ "${repo,,}" != none && "${repo,,}" != false ]] || return 1
      printf '%s\n' "$repo"
      return 0
    fi
  fi
  for candidate in ${home:+"$home/source-control.yaml"} config/source-control.yaml docs/conventions/source-control.yaml; do
    sc="$root/$candidate"
    [[ -f "$sc" ]] || continue
    records="$(wit_yaml_records "$sc" 2>/dev/null)" || continue
    repo="$(awk -F '\t' '$1 == "standards_repository" && !seen++ { print substr($0, length($1) + 2) }' <<<"$records")"
    if [[ -n "$repo" ]]; then
      [[ "${repo,,}" != none && "${repo,,}" != false ]] || return 1
      printf '%s\n' "$repo"
      return 0
    fi
  done
  return 1
}

wit_find_org_binding() {
  local root="$1" home="${2:-}" org_repo org_file
  [[ -f "$WIT_STANDARDS_CHECKOUT" ]] || return 1
  org_repo="$(wit_standards_repository "$root" "$home")" || return 1
  [[ "$org_repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || return 1
  org_file="$(
    # shellcheck source=/dev/null
    source "$WIT_STANDARDS_CHECKOUT"
    if find_standards_checkout "$root" "$org_repo" "$WIT_ORG_BINDING_REL"; then
      # shellcheck disable=SC2154 # false-positive: STANDARDS_CHECKOUT is set by find_standards_checkout in sourced standards-checkout.sh
      printf '%s/%s\n' "$STANDARDS_CHECKOUT" "$WIT_ORG_BINDING_REL"
    fi
  )"
  [[ -n "$org_file" && -f "$org_file" ]] || return 1
  wit_yaml_has_binding "$org_file" || return 1
  printf '%s\n' "$org_file"
}

wit_find_binding() {
  if [[ -n "${WORK_ITEM_TRACKER_BINDING:-}" ]]; then
    [[ -f "$WORK_ITEM_TRACKER_BINDING" ]] || return 1
    printf '%s\n' "$WORK_ITEM_TRACKER_BINDING"
    return 0
  fi
  local root home yaml org_yaml
  root="$(wit_project_root)" || return 1
  [[ -n "$root" ]] || return 1
  if home="$(wit_convention_home "$root")"; then
    yaml="$root/$home/work-items.yaml"
    if [[ -f "$yaml" ]] && wit_yaml_has_binding "$yaml"; then
      printf '%s\n' "$yaml"
      return 0
    fi
    if org_yaml="$(wit_find_org_binding "$root" "$home")"; then
      printf '%s\n' "$org_yaml"
      return 0
    fi
  fi
  return 1
}

wit_no_binding_reason() {
  local root home legacy=""
  if [[ -n "${WORK_ITEM_TRACKER_BINDING:-}" ]]; then
    printf 'no binding file at WORK_ITEM_TRACKER_BINDING=%s; unset it to read <home>/work-items.yaml, which /work-items:setup apply writes\n' "$WORK_ITEM_TRACKER_BINDING"
    return 0
  fi
  root="$(wit_project_root)"
  if [[ -z "$root" ]]; then
    printf 'no binding: not in a git work tree and CLAUDE_PROJECT_DIR is unset; run /work-items:setup apply from the repository root\n'
    return 0
  fi
  [[ -f "$root/$WIT_LEGACY_BINDING" ]] && legacy="$root/$WIT_LEGACY_BINDING no longer binds the tracker, and "
  home="$(wit_convention_home "$root" 2>/dev/null)"
  case $? in
    0) ;;
    2)
      printf 'no binding: %sthe plugin is missing its shared copies %s or %s; reinstall the work-items plugin\n' "$legacy" \
        "${WIT_HOME_RESOLVER#"${_WIT_BINDING_LIB_DIR%/*/*/*}/"}" "${WIT_YAML_PARSER#"${_WIT_BINDING_LIB_DIR%/*/*/*}/"}"
      return 0
      ;;
    3)
      printf 'no binding: %sthe convention-home pointer under %s is broken; run /work-items:setup check to see why\n' "$legacy" "$root"
      return 0
      ;;
    *)
      printf 'no binding: %sno convention home applies under %s (it declines one, is the home directory or an ancestor of it, or is not a git work tree); run /work-items:setup apply from a git work tree that binds a home\n' "$legacy" "$root"
      return 0
      ;;
  esac
  if [[ -n "$legacy" ]]; then
    printf 'no binding: %s no longer binds the tracker; run /work-items:setup apply to copy it under tracker: in %s/work-items.yaml\n' "$root/$WIT_LEGACY_BINDING" "$home"
  else
    printf 'no binding: %s/%s/work-items.yaml sets no tracker: mapping; run /work-items:setup apply\n' "$root" "$home"
  fi
}

readonly WIT_OVERRIDE_ALLOWED_PATHS='[["config","lease_ttl_hours"],["config","lease_ttl_minutes"],["config","jira","auth_email"],["config","jira","auth_env"],["config","linear","auth_env"],["config","gitea","auth_env"],["docs"]]'

wit_override_path() {
  local dir name=".work-item-tracker.local.json" root home
  if [[ "$1" == *.org.yaml ]]; then
    root="$(wit_project_root 2>/dev/null)" || return 1
    [[ -n "$root" ]] || return 1
    home="$(wit_convention_home "$root" 2>/dev/null)" || return 1
    printf '%s/%s/work-items.local.yaml\n' "$root" "$home"
    return 0
  fi
  [[ "$1" == *.yaml ]] && name="work-items.local.yaml"
  dir="$(cd "$(dirname "$1")" && pwd)" || return 1
  printf '%s\n' "$dir/$name"
}

wit_find_override() {
  local override
  override="$(wit_override_path "$1")" || return 1
  [[ -f "$override" ]] || return 1
  printf '%s\n' "$override"
}

wit_binding_layer_json() {
  if [[ "$1" == *.yaml ]]; then
    wit_yaml_binding_json "$1"
  else
    jq -e -c . "$1" 2>/dev/null
  fi
}

wit_effective_binding_json() {
  local path="$1" team override override_json bad root home org_path org_json
  team="$(wit_binding_layer_json "$path")" || return 1
  if [[ -z "${WORK_ITEM_TRACKER_BINDING:-}" && "$path" == *.yaml && "$path" != *.org.yaml ]]; then
    if root="$(wit_project_root 2>/dev/null)" && [[ -n "$root" && "$path" == "$root"/* ]] &&
      home="$(wit_convention_home "$root" 2>/dev/null)" &&
      org_path="$(wit_find_org_binding "$root" "$home" 2>/dev/null)"; then
      org_json="$(wit_binding_layer_json "$org_path")" || return 1
      team="$(jq -c -s '.[0] * .[1]' <<<"$org_json"$'\n'"$team")" || return 1
    fi
  fi
  if ! override="$(wit_find_override "$path")"; then
    printf '%s\n' "$team"
    return 0
  fi
  if ! override_json="$(wit_binding_layer_json "$override")"; then
    printf 'work-item-tracker: personal override %s does not parse as a binding layer\n' "$override" >&2
    return 1
  fi
  bad="$(jq -c --argjson allowed "$WIT_OVERRIDE_ALLOWED_PATHS" '
    . as $o
    | [paths]
    | map(select(. as $p
        | ((($o | getpath($p)) | type) as $t
           | ((any($allowed[]; . == $p) and $t != "object" and $t != "array")
              or ($t == "object"
                  and any($allowed[]; (length > ($p | length)) and (.[:($p | length)] == $p)))))
        | not))' <<<"$override_json")"
  if [[ "$bad" != "[]" ]]; then
    printf 'work-item-tracker: personal override %s sets non-overridable key(s) %s — only lease TTL and per-provider auth identity (jira, linear, gitea) may be personal; see CONTRACT.md "Setup (binding file)"\n' \
      "$override" "$bad" >&2
    return 1
  fi
  jq -c -s --argjson allowed "$WIT_OVERRIDE_ALLOWED_PATHS" '
    .[0] as $team | .[1] as $o
    | [$o | paths(type != "object")] as $present
    | reduce ($allowed[] | . as $p | select(any($present[]; . == $p))) as $p
        ($team; setpath($p; $o | getpath($p)))' <<<"$team"$'\n'"$override_json"
}

wit_role_label() {
  local path="$1" json="$2" role="$3"
  jq -r -e --arg role "$role" --arg default "$4" '.config.role_labels[$role]
    | if type == "string" and (test("[[:cntrl:]]") | not) then gsub("^[[:space:]]+|[[:space:]]+$"; "") else . end
    | if . == null then $default
      elif type == "string" and test("[^[:space:]]") and (test("[[:cntrl:]]") | not)
        and . != "." and . != ".." and (contains(",") | not) and (contains("\"") | not) then .
      else error("not a label") end' \
    <<<"$json" 2>/dev/null ||
    wit_invalid "$path" "config.role_labels.$role" "$(jq -c --arg role "$role" '.config.role_labels[$role]' <<<"$json" 2>/dev/null)"
}

wit_config_list() {
  jq -c -e --arg k "$2" --argjson default "$3" '.config[$k]
    | if . == null or . == [] then $default
      elif type == "array" and all(.[]; type == "string" and test("[^[:space:]]") and (test("[[:cntrl:]]") | not)
          and (test("^[[:space:]]*(null|Null|NULL|~)[[:space:]]*$") | not)) then map(gsub("^[[:space:]]+|[[:space:]]+$"; ""))
      else false end' <<<"$1" 2>/dev/null
}

wit_config_text() {
  local value
  value="$(jq -r -e --arg k "$2" --arg trim "${4:-^[[:space:]]+}" '.config[$k]
    | if . == null then "" elif type == "string" and (. == "" or (test("[^[:space:]]") and (test("[[:cntrl:]]") | not))) then gsub($trim; "")
      else error("not a label") end' <<<"$1" 2>/dev/null)" ||
    return 1
  printf '%s\n' "${value:-$3}"
}

wit_with_role_names() {
  local names
  names="$(printf '%s\n' "$@" | jq -nRc '[inputs]')" || return 1
  jq -c --argjson names "$names" '. + (reduce $names[] as $n ([]; if any(.[]; . == $n) then . else . + [$n] end) - .)'
}

wit_default_list() {
  local list
  list="$("$@")" && [[ -n "$list" ]] || {
    printf 'work-item-tracker: could not build the default hold lists\n' >&2
    return 1
  }
  printf '%s\n' "$list"
}

wit_default_hold_labels_with() {
  wit_default_hold_labels_json | wit_with_role_names "$@"
}

wit_default_hold_states_with() {
  wit_default_hold_states_json | wit_with_role_names "$@"
}

wit_invalid() {
  local file="$1" key="$2" override present
  if override="$(wit_find_override "$file")"; then
    present="$(wit_binding_layer_json "$override" 2>/dev/null |
      jq --arg k "$key" '($k | split(".")) as $p | any(paths; . == $p)' 2>/dev/null)"
    [[ "$present" == "true" ]] && file="$override"
  fi
  [[ "$file" == *.yaml ]] && key="tracker.$key"
  printf 'work-item-tracker: %s: invalid %s: %s\n' "$file" "$key" "${3:-(absent)}" >&2
  return 1
}

wit_storage_root() {
  local root
  root="$(wit_project_root 2>/dev/null)"
  if [[ "$1" == *.org.yaml && -n "$root" ]]; then
    printf '%s\n' "$root"
  elif [[ "$1" == *.yaml && -n "$root" && "$1" == "$root"/* ]]; then
    printf '%s\n' "$root"
  else
    (cd "$(dirname "$1")" && pwd)
  fi
}

wit_read_binding() {
  local path="$1" json version provider ttl storage human_gated autonomous_eligible recurring_maintenance container minutes
  local owner_decision hold_labels hold_states wayfind session_owned default_labels default_states
  json="$(wit_effective_binding_json "$path")" || return 1
  version="$(jq -r '.schema_version // empty' <<<"$json")"
  [[ "$version" == 1.* ]] ||
    wit_invalid "$path" schema_version "$version" || return 1
  provider="$(jq -r '.provider // empty' <<<"$json")"
  [[ "$provider" =~ ^[a-zA-Z0-9_-]+$ ]] ||
    wit_invalid "$path" provider "$provider" || return 1
  ttl="$(jq -r '.config.lease_ttl_hours // empty' <<<"$json")"
  [[ "$ttl" =~ ^[0-9]+$ ]] ||
    wit_invalid "$path" config.lease_ttl_hours "$ttl" || return 1
  minutes="$(jq -r '.config.lease_ttl_minutes // 0' <<<"$json")"
  [[ "$minutes" =~ ^[0-9]+$ && "$minutes" -le 59 ]] ||
    wit_invalid "$path" config.lease_ttl_minutes "$minutes" || return 1
  storage="$(jq -r '.config.storage_dir // empty' <<<"$json")"
  [[ "$provider" != "local-markdown" || -n "$storage" ]] ||
    wit_invalid "$path" config.storage_dir "$storage" || return 1
  if [[ -n "$storage" && "$storage" != /* ]]; then
    storage="$(wit_storage_root "$path")/$storage"
  fi
  jq -e '.config.role_labels | . == null or type == "object"' <<<"$json" >/dev/null 2>&1 ||
    wit_invalid "$path" config.role_labels "$(jq -c '.config.role_labels' <<<"$json" 2>/dev/null)" || return 1
  human_gated="$(wit_role_label "$path" "$json" "human-gated" "$WIT_DEFAULT_HUMAN_GATED_LABEL")" || return 1
  autonomous_eligible="$(wit_role_label "$path" "$json" "autonomous-eligible" "$WIT_DEFAULT_AUTONOMOUS_ELIGIBLE_LABEL")" || return 1
  recurring_maintenance="$(wit_role_label "$path" "$json" "recurring-maintenance" "$WIT_DEFAULT_RECURRING_MAINTENANCE_LABEL")" || return 1
  container="$(wit_config_text "$json" container_label "$WIT_DEFAULT_CONTAINER_LABEL" '^[[:space:]]+|[[:space:]]+$')" ||
    wit_invalid "$path" config.container_label "$(jq -c '.config.container_label' <<<"$json")" || return 1
  owner_decision="$(wit_role_label "$path" "$json" "owner-decision" "$WIT_DEFAULT_OWNER_DECISION_LABEL")" || return 1
  session_owned="$(wit_role_label "$path" "$json" "session-owned" "$WIT_DEFAULT_SESSION_OWNED_LABEL")" || return 1
  default_labels="$(wit_default_list wit_default_hold_labels_with "$owner_decision")" || return 1
  default_states="$(wit_default_list wit_default_hold_states_with "$human_gated" "$owner_decision")" || return 1
  hold_labels="$(wit_config_list "$json" hold_labels "$default_labels")" ||
    wit_invalid "$path" config.hold_labels "$(jq -c '.config.hold_labels' <<<"$json")" || return 1
  hold_states="$(wit_config_list "$json" hold_states "$default_states")" ||
    wit_invalid "$path" config.hold_states "$(jq -c '.config.hold_states' <<<"$json")" || return 1
  wayfind="$(wit_config_text "$json" wayfind_label_prefix "$WIT_WAYFIND_LABEL_PREFIX")" ||
    wit_invalid "$path" config.wayfind_label_prefix "$(jq -c '.config.wayfind_label_prefix' <<<"$json")" || return 1
  WIT_PROVIDER="$provider"
  WIT_LEASE_TTL_HOURS="$ttl"
  WIT_LEASE_TTL_MINUTES="$minutes"
  WIT_STORAGE_DIR="$storage"
  WIT_HUMAN_GATED_LABEL="$human_gated"
  WIT_AUTONOMOUS_ELIGIBLE_LABEL="$autonomous_eligible"
  WIT_RECURRING_MAINTENANCE_LABEL="$recurring_maintenance"
  WIT_CONTAINER_LABEL="$container"
  WIT_OWNER_DECISION_LABEL="$owner_decision"
  WIT_HOLD_LABELS_JSON="$hold_labels"
  WIT_HOLD_STATES_JSON="$hold_states"
  WIT_WAYFIND_PREFIX="$wayfind"
  WIT_SESSION_OWNED_LABEL="$session_owned"
  export WIT_PROVIDER WIT_LEASE_TTL_HOURS WIT_LEASE_TTL_MINUTES WIT_STORAGE_DIR WIT_HUMAN_GATED_LABEL \
    WIT_AUTONOMOUS_ELIGIBLE_LABEL WIT_RECURRING_MAINTENANCE_LABEL WIT_CONTAINER_LABEL \
    WIT_OWNER_DECISION_LABEL WIT_HOLD_LABELS_JSON WIT_HOLD_STATES_JSON \
    WIT_WAYFIND_PREFIX WIT_SESSION_OWNED_LABEL
}
