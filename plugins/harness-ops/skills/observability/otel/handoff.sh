# shellcheck shell=bash

_OBS_HANDOFF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/skills/observability/otel/candidate-handoff.sh
source "$_OBS_HANDOFF_DIR/candidate-handoff.sh"

obs_json_escape() {
  candidate_handoff_json_escape "$@"
}

obs_resolve_repo_path() {
  local repo_dir="$1" p="$2"
  if [[ -z "$repo_dir" || "$p" == /* || "$p" =~ ^[A-Za-z]: ]]; then
    printf '%s\n' "$p"
  else
    printf '%s/%s\n' "${repo_dir%/}" "$p"
  fi
}

obs_handoff_gap() {
  candidate_handoff_gap "$@"
}

obs_csv_append() {
  local var_name="$1" item="$2"
  if [[ -n "${!var_name}" ]]; then
    printf -v "$var_name" '%s,%s' "${!var_name}" "$item"
  else
    printf -v "$var_name" '%s' "$item"
  fi
}

obs_handoff_envelope() {
  candidate_handoff_envelope "harness-ops" "observability" "$1" "$2" "$5" "$3" "$4"
}
