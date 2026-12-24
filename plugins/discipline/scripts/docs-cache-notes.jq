# GENERATED from lib/docs-cache-notes.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
($map | split("\n") | map(select(length > 0) | split("\t"))) as $rows
| (reduce $rows[] as $r ({}; .[$r[5]] += 1)) as $cnt
| (reduce $rows[] as $r ({}; if $cnt[$r[5]] == 1 then .[$r[5]] = $r[0] else . end)) as $ids
| if $mode == "stale" then
  [inputs | (try fromjson catch null) as $j
     | select(($j | type) == "object" and $j.store_version == $v and $j.key == $k and ($j.sections | type) == "array")
     | {file: input_filename, note: $j, valid: all($j.sections[]; $ids[.sha256] != null)}] as $notes
  | ($notes[] | select((.valid | not) and .note.id != $keep) | .file),
    (if $cap > 0 then
      ($notes | map(select(.valid))
       | sort_by(.note.date, (.note.id == $keep), .note.id)
       | if length > $cap then .[0:(length - $cap)][] | .file else empty end)
     else empty end)
  else
  (reduce $rows[] as $r ({}; .[$r[0]] = $r[6])) as $paths
  | [inputs | (try fromjson catch null) as $j
     | if ($j | type) == "object" then $j else {bad: input_filename} end] as $all
  | ($all[] | select(has("bad")) | "\u0001bad\t\(.bad)"),
    ($all | map(select((has("bad") | not) and .store_version == $v and .key == $k and (.sections | type) == "array"))
  | sort_by(.date, .id) | .[]
  | ([.sections[] | $ids[.sha256]]) as $cur
  | (if $q == "1" then "quarantined" elif all($cur[]; . != null) then "valid" else "expired" end) as $state
  | if $mode == "list" then [.id[0:16], $state, .date, (.sections | map(.id) | join(","))] | join("\t")
    elif $state == "valid" then
      ((.page_sha256 // "") != "" and .page_sha256 != $cur_sha) as $pdrift
      | ([.sections[] | select((.heading_path // "") != "" and .heading_path != $paths[$ids[.sha256]])
          | "warning: cited heading changed (\(.heading_path) -> \($paths[$ids[.sha256]])); verify against slice"]) as $hwarns
      | (has("quoted_spans_count") and .quoted_spans_count == 0) as $unq
      | ([$cur[] | "\(.) (\($paths[.]))"] | join("; ")) as $cites
      | if $mode == "index" then
          ([(if $pdrift then "page-drifted" else empty end),
            (if ($hwarns | length) > 0 then "heading-changed" else empty end),
            (if $unq then "unquoted" else empty end)]) as $flags
          | "note \(.id[0:16]) | \(.date) | cites: \($cites)"
            + (if ($flags | length) > 0 then " | flags: \($flags | join(","))" else "" end)
            + " | question: \(.question)"
        else
          "=== note \(.id[0:16]) ===",
          "written: \(.date) by \(.writer_model), session \(.session_id) (self-reported)",
          "page sha256: \(.page_sha256)",
          "cites: \($cites)",
          "question: \(.question)",
          (if $unq then "quotes: unquoted (0 quoted spans)" else empty end),
          (if $pdrift then "warning: page changed outside cited sections since note was written; verify against slice" else empty end),
          $hwarns[],
          "",
          .text
        end
    else empty end)
  end
