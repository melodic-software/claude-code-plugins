#!/usr/bin/env bash
# Exit 0, or 2 for a usage error.
set -uo pipefail

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/lib/base-file.sh
source "${_sd%/*/*/*}/lib/base-file.sh"
unset _sd

CLASSES=(markdown renames skills rules tests)
REPLACEABLE=" markdown renames skills rules "
SKILL_RE='^/[a-z0-9]+(-[a-z0-9]+)*(:[a-z0-9]+(-[a-z0-9]+)*)?$'
unset AUDIT
declare -A AUDIT=()

usage() {
  echo "read-prep-audits: usage: read-prep-audits.sh --base <b> --default-branch <d> -" >&2
  exit 2
}

emit() {
  local source="$1" class
  printf 'source\t%s\n' "$source"
  for class in "${CLASSES[@]}"; do
    printf '%s\t%s\n' "$class" "${AUDIT[$class]:-default}"
  done
  exit 0
}

fail_closed() {
  AUDIT=()
  emit "fail-closed"$'\t'"${1//[[:cntrl:]]/ }"
}

base="" default="" has_base=0 has_default=0 has_stdin=0
while (($#)); do
  case "$1" in
    --base | --default-branch)
      (($# >= 2)) || usage
      if [[ "$1" == --base ]]; then base="$2" has_base=1; else default="$2" has_default=1; fi
      shift
      ;;
    -) has_stdin=1 ;;
    *) usage ;;
  esac
  shift
done
((has_base && has_default && has_stdin)) || usage

[[ -n "$base" ]] || fail_closed "the pull request's base branch could not be read"
[[ -n "$default" ]] || fail_closed "the repository's default branch could not be read"
[[ "$base" == "$default" ]] || fail_closed "base $base is not the default branch $default"

base_file_load -
[[ "$BASE_FILE_STATE" == ok ]] || fail_closed "$BASE_FILE_REASON"

base_file_items prep_audits class skill || fail_closed "$BASE_FILE_REASON"
((BASE_FILE_MAX >= 0)) || emit default

q="[\"']?"
grep -qE "(^|[[:space:]{,-])${q}enabled${q}[[:space:]]*:[[:space:]]*[\"']" <<<"$BASE_FILE_BLOCK" &&
  fail_closed "an enabled value in prep_audits is quoted, not a boolean"

classes_seen=" "
for ((i = 0; i <= BASE_FILE_MAX; i++)); do
  class="${BASE_FILE_ITEM["$i.class"]:-}" enabled="${BASE_FILE_ITEM["$i.enabled"]:-}"
  [[ -n "$class" ]] || fail_closed "prep_audits item $i has no class"
  [[ " ${CLASSES[*]} " == *" $class "* ]] || fail_closed "unknown class '$class' in prep_audits"
  [[ "$classes_seen" != *" $class "* ]] || fail_closed "class '$class' is listed twice in prep_audits"
  classes_seen+="$class "
  case "$enabled" in
    true | false) ;;
    '') fail_closed "class '$class' has no enabled value in prep_audits" ;;
    *) fail_closed "class '$class' has enabled '$enabled', not true or false" ;;
  esac
  if [[ -n "${BASE_FILE_ITEM["$i.skill"]+set}" ]]; then
    skill="${BASE_FILE_ITEM["$i.skill"]}"
    [[ "$REPLACEABLE" == *" $class "* ]] || fail_closed "class '$class' cannot be replaced, only turned off"
    [[ "$enabled" == true ]] || fail_closed "class '$class' is off and also names a skill"
    [[ "$skill" =~ $SKILL_RE ]] || fail_closed "class '$class' has skill '$skill', not /<plugin>:<skill> or /<skill>"
    AUDIT[$class]="replace"$'\t'"$skill"
  elif [[ "$enabled" == false ]]; then
    AUDIT[$class]=off
  fi
done

emit config
