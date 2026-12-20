#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

usage="usage: set-labels <id> [--add <a,b>] [--remove <c,d>]"
wit_help_if_requested "$usage" "$@"

id="${1:-}"
[[ -n "$id" && "$id" != --* ]] || wit_usage_error "$usage"
shift

add_raw="" remove_raw=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --add)
      [[ $# -ge 2 ]] || wit_usage_error "--add needs a value"
      add_raw="${add_raw:+$add_raw,}$2"
      shift 2
      ;;
    --remove)
      [[ $# -ge 2 ]] || wit_usage_error "--remove needs a value"
      remove_raw="${remove_raw:+$remove_raw,}$2"
      shift 2
      ;;
    *) wit_usage_error "unknown argument: $1" ;;
  esac
done

add_json="$(jq -cn --arg raw "$add_raw" '$raw | split(",") | map(gsub("^[[:space:]]+|[[:space:]]+$"; "")) | map(select(length > 0)) | unique')" || exit 1
remove_json="$(jq -cn --arg raw "$remove_raw" '$raw | split(",") | map(gsub("^[[:space:]]+|[[:space:]]+$"; "")) | map(select(length > 0)) | unique')" || exit 1
if [[ "$add_json" == "[]" && "$remove_json" == "[]" ]]; then
  wit_usage_error "at least one non-empty --add or --remove label is required"
fi

wit_require_local_id "$id" || wit_usage_error "malformed or non-local-markdown id: $id"
wit_need_storage

file="$(wit_item_file "$WIT_ID_NUMBER")"
[[ -f "$file" ]] || {
  printf 'set-labels: item not found: %s\n' "$id" >&2
  exit "$EX_NOT_FOUND"
}

current_json="$(wit_fm_field "$file" labels)"
[[ -n "$current_json" ]] || current_json='[]'

result="$(jq -cn --argjson cur "$current_json" --argjson rem "$remove_json" --argjson add "$add_json" '
  ($add | map(ascii_downcase)) as $add_lc
  | ($rem | map(ascii_downcase)) as $rem_lc
  | [$cur[] | select((ascii_downcase as $c | ($rem_lc | index($c)) != null and ($add_lc | index($c)) == null))] as $removed
  | ($removed | map(ascii_downcase)) as $removed_lc
  | [$cur[] | select((ascii_downcase as $c | ($removed_lc | index($c)) == null))] as $kept
  | ($kept | map(ascii_downcase)) as $kept_lc
  | [$add[] | select((ascii_downcase as $a | ($kept_lc | index($a)) == null))] as $added
  | {added: $added, removed: $removed, labels: ($kept + $added)}
')" || exit 1

new_labels="$(jq -c '.labels' <<<"$result")"
wit_fm_set "$file" labels "$new_labels" || exit 1

jq -nc --arg sv "$WIT_SCHEMA_VERSION" --arg id "$id" --argjson r "$result" \
  '{schema_version: $sv, id: $id, added: $r.added, removed: $r.removed, labels: $r.labels}'
