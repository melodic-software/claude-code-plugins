#!/usr/bin/env bash
# Exit 0, or 2 for a usage error.

# portability-scope: the GitHub implementation of the base read under --repo; the other forms read stdin.
set -uo pipefail

# shellcheck source=pre-ready-steps.sh
source "$(dirname "${BASH_SOURCE[0]}")/pre-ready-steps.sh"
_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/lib/base-file.sh
source "${_sd%/*/*/*}/lib/base-file.sh"
# shellcheck source=plugins/source-control/lib/gh.sh
source "${_sd%/*/*/*}/lib/gh.sh"
unset _sd

usage() {
  echo "read-pre-ready: usage: read-pre-ready.sh --repo <owner/repo> --base <b>, or --base <b> --default-branch <d> (- | --http-response)" >&2
  exit 2
}

emit() {
  local source="$1" off="$2" step
  printf 'source\t%s\n' "$source"
  for step in "${PRE_READY_STEPS[@]}"; do
    if [[ "$off" == *" $step "* ]]; then
      printf '%s\tdisabled\n' "$step"
    else
      printf '%s\tenabled\n' "$step"
    fi
  done
  exit 0
}

fail_closed() { emit "fail-closed"$'\t'"${1//[[:cntrl:]]/ }" " "; }

mode="" base="" default="" repo="" has_base=0 has_default=0
while (($#)); do
  case "$1" in
    --base | --default-branch | --repo)
      (($# >= 2)) || usage
      case "$1" in
        --base) base="$2" has_base=1 ;;
        --default-branch) default="$2" has_default=1 ;;
        *)
          [[ -z "$mode" ]] || usage
          mode=--repo repo="$2"
          ;;
      esac
      shift
      ;;
    - | --http-response)
      [[ -z "$mode" ]] || usage
      mode="$1"
      ;;
    *) usage ;;
  esac
  shift
done
if [[ "$mode" == --repo ]]; then
  ((has_base && ! has_default)) || usage
  [[ "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "$repo" != *..* ]] || usage
  default=$(gh api "repos/$repo" --jq '.default_branch' 2>/dev/null) || default=""
else
  ((has_base && has_default)) && [[ -n "$mode" ]] || usage
fi

[[ -n "$base" ]] || fail_closed "the pull request's base branch could not be read"
[[ -n "$default" ]] || fail_closed "the base repository's default branch could not be read"
[[ "$base" == "$default" ]] || fail_closed "base $base is not the default branch $default"

if [[ "$mode" == --repo ]]; then
  base_file_load --http-response < <(gh api -i -X GET "repos/$repo/contents/$CONVENTION_KEY_YAML_REL" \
    -f ref="$base" -H "Accept: application/vnd.github.raw" 2>/dev/null)
else
  base_file_load "$mode"
fi
case "$BASE_FILE_STATE" in
  absent) emit default " " ;;
  failed) fail_closed "$BASE_FILE_REASON" ;;
  *) ;;
esac

base_file_items pre_ready step || fail_closed "$BASE_FILE_REASON"
((BASE_FILE_MAX >= 0)) || emit default " "

q="[\"']?"
grep -qE "(^|[[:space:]{,-])${q}enabled${q}[[:space:]]*:[[:space:]]*[\"']" <<<"$BASE_FILE_DOC" &&
  fail_closed "an enabled value in pre_ready is quoted, not a boolean"

off=" " steps_seen=" "
for ((i = 0; i <= BASE_FILE_MAX; i++)); do
  step="${BASE_FILE_ITEM["$i.step"]:-}" enabled="${BASE_FILE_ITEM["$i.enabled"]:-}"
  [[ -n "$step" ]] || fail_closed "pre_ready item $i has no step"
  [[ " ${PRE_READY_STEPS[*]} " == *" $step "* ]] || fail_closed "unknown step '$step' in pre_ready"
  [[ "$steps_seen" != *" $step "* ]] || fail_closed "step '$step' is listed twice in pre_ready"
  steps_seen+="$step "
  case "$enabled" in
    true) ;;
    false) off+="$step " ;;
    '') fail_closed "step '$step' has no enabled value in pre_ready" ;;
    *) fail_closed "step '$step' has enabled '$enabled', not true or false" ;;
  esac
done

emit config "$off"
