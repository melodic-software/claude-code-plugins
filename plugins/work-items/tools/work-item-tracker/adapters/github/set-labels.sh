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

add_json="$(jq -cn --arg raw "$add_raw" '$raw | split(",") | map(gsub("^[[:space:]]+|[[:space:]]+$"; "")) | map(select(length > 0)) | unique')" || exit "$EX_INTERNAL"
remove_json="$(jq -cn --arg raw "$remove_raw" '$raw | split(",") | map(gsub("^[[:space:]]+|[[:space:]]+$"; "")) | map(select(length > 0)) | unique')" || exit "$EX_INTERNAL"
if [[ "$add_json" == "[]" && "$remove_json" == "[]" ]]; then
  wit_usage_error "at least one non-empty --add or --remove label is required"
fi

wit_require_github_id "$id" || wit_usage_error "malformed or non-github id: $id (expected github:<owner>/<repo>#<number>)"

wit_run_gh read api "repos/$WIT_ID_OWNER/$WIT_ID_REPO/issues/$WIT_ID_NUMBER/labels?per_page=100"
current_json="$(jq -c '[.[] | .name | select(type == "string")]' <<<"$WIT_GH_OUT")" || {
  echo "set-labels: label listing for $WIT_ID_OWNER/$WIT_ID_REPO#$WIT_ID_NUMBER is not JSON" >&2
  exit "$EX_INTERNAL"
}

to_remove="$(jq -c --argjson cur "$current_json" --argjson rem "$remove_json" --argjson add "$add_json" '
  ($add | map(ascii_downcase)) as $add_lc
  | ($rem | map(ascii_downcase)) as $rem_lc
  | [$cur[] | select((ascii_downcase as $c | ($rem_lc | index($c)) != null and ($add_lc | index($c)) == null))]
' <<<'null')" || exit "$EX_INTERNAL"

to_add="$(jq -c --argjson cur "$current_json" --argjson add "$add_json" '
  ($cur | map(ascii_downcase)) as $cur_lc
  | [$add[] | select((ascii_downcase as $a | ($cur_lc | index($a)) == null))]
' <<<'null')" || exit "$EX_INTERNAL"

removed='[]'
while IFS= read -r label; do
  [[ -n "$label" ]] || continue
  encoded="$(jq -rn --arg l "$label" '$l | @uri')" || exit "$EX_INTERNAL"
  if wit_gh_capture write api --method DELETE "repos/$WIT_ID_OWNER/$WIT_ID_REPO/issues/$WIT_ID_NUMBER/labels/$encoded"; then
    removed="$(jq -c --arg l "$label" '. + [$l]' <<<"$removed")"
  elif [[ "$WIT_GH_ERR" != *"HTTP 404"* ]]; then
    printf 'set-labels: could not remove label %s from %s: %s\n' "$label" "$id" "${WIT_GH_ERR:0:300}" >&2
    exit "$(wit_map_gh_error "$WIT_GH_ERR")"
  fi
done < <(jq -r '.[]' <<<"$to_remove")

added='[]'
if [[ "$to_add" != "[]" ]]; then
  add_body="$(jq -cn --argjson labels "$to_add" '{labels: $labels}')" || exit "$EX_INTERNAL"
  wit_run_gh write api --method POST "repos/$WIT_ID_OWNER/$WIT_ID_REPO/issues/$WIT_ID_NUMBER/labels" --input - <<<"$add_body"
  added="$to_add"
fi

final_labels="$(jq -cn --argjson cur "$current_json" --argjson rem "$removed" --argjson add "$added" '
  ($rem | map(ascii_downcase)) as $rem_lc
  | [$cur[] | select((ascii_downcase as $c | ($rem_lc | index($c)) == null))] + $add
')" || exit "$EX_INTERNAL"

jq -nc --arg sv "$WIT_SCHEMA_VERSION" --arg id "$id" \
  --argjson added "$added" --argjson removed "$removed" --argjson labels "$final_labels" \
  '{schema_version: $sv, id: $id, added: $added, removed: $removed, labels: $labels}'
