# GENERATED from lib/merge-readiness-binding.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: MG_* globals are set and read by merge-readiness.sh

# --include puts the status on stdout, so a 404 reads with no stderr file: https://cli.github.com/manual/gh_api
_mg_binding_holds() {
  local records
  if ! _mg_api --include -H 'Accept: application/vnd.github.raw' "repos/$MG_REPO/contents/docs/conventions/work-items.yaml"; then
    [[ "$MG_ERR" == *"HTTP 404"* || "${MG_OUT%%$'\n'*}" =~ ^HTTP/[0-9.]+\ 404 ]] && MG_OUT='[]' && return 0
    return 1
  fi
  MG_OUT="${MG_OUT//$'\r'/}"
  [[ "$MG_OUT" == HTTP/*$'\n\n'* ]] || {
    MG_ERR="work-items.yaml came back without its headers"
    return 1
  }
  records="$(LC_ALL=C awk -f "$_MG_DIR/yaml-subset.awk" <<<"${MG_OUT#*$'\n\n'}" 2>/dev/null)" || {
    [[ "${records##*$'\n'}" =~ ^error$'\t'([0-9]+)$'\t' ]] &&
      _mg_refuse_merge hold-label \
        "BLOCKED: line ${BASH_REMATCH[1]} of the tracker binding, docs/conventions/work-items.yaml, could not be parsed, so this merge is refused (--admin and --auto included)." \
        "Correct that line on the default branch. This refuses the pull request that corrects it too, so a person merges that one on GitHub."
    MG_ERR="work-items.yaml did not parse"
    return 1
  }
  # shellcheck disable=SC2016
  MG_OUT="$(jq -Rsc '"tracker.config.merge_hold_labels" as $list
    | def unset: IN("null", "Null", "NULL", "~");
      def trim: gsub("^[[:space:]]+|[[:space:]]+$"; "");
      [split("\n")[] | {k: sub("\t.*"; ""), v: sub("^[^\t]*\t"; "")}]
    | map(select(.k | startswith($list + "."))) as $entries
    | if any(.[]; ((.k | IN("tracker", "tracker.config", $list)) and (.v | unset | not))
        or (.k | test("^tracker\\.(config\\.)?[0-9]+(\\.|$)")))
        or ($entries | map(.k)) != [range($entries | length) | "\($list).\(.)"]
        or any($entries[]; .v | test("\\p{Cc}") or (trim | . == "" or unset))
      then false
      else $entries | map(.v | trim) end' <<<"$records")" ||
    {
      MG_ERR="its merge_hold_labels did not read"
      return 1
    }
  [[ "$MG_OUT" == \[* ]] ||
    _mg_refuse_merge hold-label \
      "BLOCKED: the tracker binding does not give merge_hold_labels as a list of labels, so this merge is refused (--admin and --auto included)." \
      "Correct tracker.config.merge_hold_labels in docs/conventions/work-items.yaml on the default branch. This refuses the pull request that corrects it too, so a person merges that one on GitHub."
}
