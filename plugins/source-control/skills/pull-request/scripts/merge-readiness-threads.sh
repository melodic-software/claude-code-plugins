# GENERATED from lib/merge-readiness-threads.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # false-positive: MG_* globals are set and read by merge-readiness.sh

_mg_threads_graphql() {
  local cursor="" all="" line pages=0 next of=-f rf=-f
  # -F reads a value that starts with @ as a file: https://cli.github.com/manual/gh_api
  [[ "${MG_REPO%%/*}" == '{owner}' ]] && of=-F
  [[ "${MG_REPO#*/}" == '{repo}' ]] && rf=-F
  local -a page
  # shellcheck disable=SC2016  # GraphQL variables, not shell
  local q='query($o:String!,$r:String!,$n:Int!,$c:String){repository(owner:$o,name:$r){pullRequest(number:$n){reviewThreads(first:100,after:$c){pageInfo{hasNextPage endCursor} nodes{isResolved path line originalLine comments(first:1){nodes{body url}}}}}}}'
  while :; do
    ((++pages <= MG_MAX_PAGES)) || {
      MG_ERR="more than $((MG_MAX_PAGES * 100)) review threads"
      return 1
    }
    page=("$of" o="${MG_REPO%%/*}" "$rf" r="${MG_REPO#*/}" -F n="$MG_NUM")
    [[ -n "$cursor" ]] && page+=(-f c="$cursor")
    # shellcheck disable=SC2016  # jq string interpolation, not shell
    _mg_api graphql -f query="$q" "${page[@]}" --jq '
      .data.repository.pullRequest.reviewThreads as $t
      | if $t == null then error("no reviewThreads in the response") else . end
      | (if $t.pageInfo.hasNextPage then "\u001fnext \($t.pageInfo.endCursor // "")" else empty end),
        ($t.nodes[] | select(.isResolved == false)
          | "\(.path):\(.line // .originalLine // "?")  \((.comments.nodes[0].body // "") | split("\n")[0] | .[0:120])  \(.comments.nodes[0].url // "")")' ||
      return 1
    next=""
    while IFS= read -r line; do
      if [[ "$line" == $'\x1f'next\ * ]]; then
        next="${line#*next }"
      elif [[ -n "$line" ]]; then
        all+="$line"$'\n'
      fi
    done <<<"$MG_OUT"
    [[ -n "$next" ]] || break
    cursor="$next"
  done
  MG_OUT="${all%$'\n'}"
}
_mg_threads_ccr() {
  local base="https://github.com/$MG_REPO/pull/$MG_NUM#discussion_r"
  _mg_api "repos/$MG_REPO/pulls/$MG_NUM/ccr/review_threads" --jq '
    if type != "array" then error("unexpected review_threads response") else . end
    | .[] | select(.resolved == false)
    | "\(.path):\(.line // "?")  \(if ((.comment_ids // []) | length) > 0 then "'"$base"'\(.comment_ids[0])" else "" end)"'
}
