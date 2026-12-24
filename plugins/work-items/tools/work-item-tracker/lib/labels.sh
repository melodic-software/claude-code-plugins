#!/usr/bin/env bash

[[ -n "${_WIT_LABELS_LOADED:-}" ]] && return 0
readonly _WIT_LABELS_LOADED=1

readonly WIT_DEFAULT_HUMAN_GATED_LABEL="needs-human"
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_DEFAULT_AUTONOMOUS_ELIGIBLE_LABEL="agent-ready"
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_DEFAULT_RECURRING_MAINTENANCE_LABEL="recurring"
readonly WIT_DEFAULT_OWNER_DECISION_LABEL="needs-owner-decision"
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_DEFAULT_SESSION_OWNED_LABEL="session-owned"
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_DEFAULT_CONTAINER_LABEL="spec-container"

# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_WAYFIND_LABEL_PREFIX="wayfind:"

# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_HUMAN_FLOOR_PROVENANCE_LABELS=(
  "provenance: untrusted"
  "provenance: signal"
)

readonly WIT_HUMAN_FLOOR_STATUS_LABELS=(
  "$WIT_DEFAULT_OWNER_DECISION_LABEL"
  "needs-reporter-info"
  "needs-spec"
)

readonly WIT_HUMAN_FLOOR_STATUS_STATES=(
  "needs-human"
  "needs-owner-decision"
  "needs-reporter-info"
  "needs-spec"
)

wit_default_hold_labels_json() {
  jq -n -c '$ARGS.positional' --args "${WIT_HUMAN_FLOOR_STATUS_LABELS[@]}"
}

wit_default_hold_states_json() {
  jq -n -c '$ARGS.positional' --args "${WIT_HUMAN_FLOOR_STATUS_STATES[@]}"
}

wit_hold_states_json() {
  if [[ -n "${WIT_HOLD_STATES_JSON:-}" ]]; then
    printf '%s\n' "$WIT_HOLD_STATES_JSON"
  else
    wit_default_hold_states_json
  fi
}

wit_hold_role_names() {
  local gated="${WIT_HUMAN_GATED_LABEL:-$WIT_DEFAULT_HUMAN_GATED_LABEL}"
  local owner="${WIT_OWNER_DECISION_LABEL:-$WIT_DEFAULT_OWNER_DECISION_LABEL}"
  case "$1" in
    "$gated" | "$WIT_DEFAULT_HUMAN_GATED_LABEL") printf '%s\n' "$gated" "$WIT_DEFAULT_HUMAN_GATED_LABEL" ;;
    "$owner" | "$WIT_DEFAULT_OWNER_DECISION_LABEL") printf '%s\n' "$owner" "$WIT_DEFAULT_OWNER_DECISION_LABEL" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read it
readonly WIT_DEFAULT_READY_STATE="agent-ready"
