#!/usr/bin/env bash

[[ -n "${_WIT_FRONTIER_LOADED:-}" ]] && return 0
readonly _WIT_FRONTIER_LOADED=1

# shellcheck source=labels.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/labels.sh"

wit_filter_label() {
  jq -c --arg label "$1" '.items |= [.[] | select((.labels // []) | index($label))]'
}

wit_filter_frontier() {
  local autonomous="${1:-false}" human_gated="${2:-$WIT_DEFAULT_HUMAN_GATED_LABEL}" container="${3:-$WIT_DEFAULT_CONTAINER_LABEL}"
  local status_json floor_json states_json
  status_json="${WIT_HOLD_LABELS_JSON:-$(wit_default_hold_labels_json)}"
  floor_json="$(jq -n -c '$ARGS.positional' --args "${WIT_HUMAN_FLOOR_PROVENANCE_LABELS[@]}")"
  states_json="$(wit_hold_states_json)"
  jq -c --arg auto "$autonomous" --arg human_gated "$human_gated" --arg default_gated "$WIT_DEFAULT_HUMAN_GATED_LABEL" --arg container "$container" \
    --arg wayfind "${WIT_WAYFIND_PREFIX:-$WIT_WAYFIND_LABEL_PREFIX}" \
    --arg session_owned "${WIT_SESSION_OWNED_LABEL:-$WIT_DEFAULT_SESSION_OWNED_LABEL}" --argjson floor "$floor_json" --argjson states "$states_json" \
    --argjson status_labels "$status_json" '
  ($human_gated | ascii_downcase) as $human_gated
  | ($default_gated | ascii_downcase) as $default_gated
  | ($container | ascii_downcase) as $container
  | ($session_owned | ascii_downcase) as $session_owned
  | ($wayfind | ascii_downcase) as $wayfind
  | ($floor | map(ascii_downcase)) as $floor
  | ($status_labels | map(ascii_downcase)) as $status_labels
  | {
    schema_version: .schema_version,
    items: [
      .items[]
      | (.labels // []) as $labels
      | (if ($labels | type) == "array" then . else error("\(.id): labels is not a list") end)
      | [$labels[] | select(type == "string") | ascii_downcase] as $folded
      | ((.status | type) == "string") as $field
      | select(
          .state == "open"
          and .blocked_by_count == 0
          and ((.assignees // []) | length == 0)
          and (($folded | index($container)) | not)
          and (any($folded[]; startswith($wayfind)) | not)
          and (if $auto == "true"
               then ($field or (($folded | any(. == $human_gated or . == $default_gated)) | not))
                    and (($folded | index($session_owned)) | not)
                    and (($folded | any(. as $l | $floor | index($l))) | not)
                    and ($field or (($folded | any(. as $l | $status_labels | index($l))) | not))
                    and (((.status | type) == "string" and (.status as $s | $states | index($s))) | not)
               else true
               end)
        )
    ]
  } + (if has("truncated") then {truncated: .truncated} else {} end)'
}
