# shellcheck shell=bash

# shellcheck disable=SC2034 # false-positive: read by morning-brief.sh after sourcing
PIPELINE_PATH_READ="config/pr-pipeline.yaml"

config_home() {
  local root home rc
  if [[ -n "$CONFIG_HOME_ARG" ]]; then
    printf '%s' "$CONFIG_HOME_ARG"
    return
  fi
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
  [[ -n "$root" && "$root" != "$HOME" ]] || return 1
  # shellcheck disable=SC2154 # false-positive: PLUGIN_ROOT is set by morning-brief.sh before sourcing
  if [[ -f "$PLUGIN_ROOT/lib/resolve-convention-home.sh" ]]; then
    home="$(bash "$PLUGIN_ROOT/lib/resolve-convention-home.sh" --root "$root" 2>/dev/null)"
    rc=$?
    if ((rc == 0)) && [[ -n "$home" ]]; then
      printf '%s/%s' "$root" "$home"
      return 0
    fi
  fi
  if [[ -f "$root/config/work-items.yaml" || -f "$root/config/work-items.local.yaml" ]]; then
    printf '%s/config' "$root"
  else
    printf '%s/docs/conventions' "$root"
  fi
}

config_layer() {
  local file="$1" out msg
  [[ -f "$file" ]] || return 0
  if [[ -L "$file" ]]; then
    printf 'morning-brief: %s is a symlink; that layer is skipped\n' "$file" >&2
    return 0
  fi
  # shellcheck disable=SC2154 # false-positive: PLUGIN_ROOT is set by morning-brief.sh before sourcing
  if ! out="$(awk -f "$PLUGIN_ROOT/lib/yaml-subset.awk" "$file" 2>/dev/null)"; then
    msg="$(cut -f2- <<<"$out" | tr '\t' ' ')"
    [[ "$msg" == *[[:cntrl:]]* ]] && printf -v msg '%q' "$msg"
    printf 'morning-brief: %s could not be parsed (%s); that layer is skipped\n' "$file" "$msg" >&2
    return 0
  fi
  CONFIG_SOURCES+=("${file##*/}")
  awk -F'\t' '$1 ~ /^morning_brief\./ { sub(/^morning_brief\./, "", $1); print $1 "\t" $2 }' <<<"$out"
}

binding_decision_label() {
  local out
  [[ -f "$1" && ! -L "$1" ]] || return 0
  out="$(sed -E "s/^( *[\"']?owner-decision[\"']?[[:blank:]]*:)[[:blank:]]+(null|Null|NULL|~)([[:blank:]]+#.*|[[:space:]]*)\$/\1 \"\"/" "$1" |
    awk -f "$PLUGIN_ROOT/lib/yaml-subset.awk" 2>/dev/null)" || return 0
  awk -F'\t' '$1 == "tracker.config.role_labels.owner-decision" && $2 !~ /[[:cntrl:]]/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out"
}

fetch_pipeline() {
  # shellcheck disable=SC2154 # false-positive: WORK and REPO are set by morning-brief.sh before sourcing
  [[ -f "$WORK/pipeline.yaml" ]] && return 0
  local cand
  for cand in config/pr-pipeline.yaml docs/conventions/pr-pipeline.yaml; do
    # shellcheck disable=SC2154 # false-positive: REPO is set by morning-brief.sh before sourcing
    if gh_read "$WORK/pipeline.raw" api -H 'Accept: application/vnd.github.raw' "repos/$REPO/contents/$cand"; then
      # shellcheck disable=SC2034 # false-positive: read by morning-brief.sh after sourcing
      PIPELINE_PATH_READ="$cand"
      mv "$WORK/pipeline.raw" "$WORK/pipeline.yaml"
      return 0
    fi
    # shellcheck disable=SC2154 # false-positive: LAST_ERR is set by gh_read in morning-brief.sh
    [[ "$LAST_ERR" == *"Not Found"* || "$LAST_ERR" == *"HTTP 404"* ]] || return 1
  done
  : >"$WORK/pipeline.yaml"
}
