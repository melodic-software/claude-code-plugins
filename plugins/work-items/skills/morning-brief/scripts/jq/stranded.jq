[ .. | objects | select(has("data")) | .data.repository.pullRequests.nodes[]? ]
| map(select(.mergedAt != null and ((.mergedAt | fromdateiso8601) >= $cutoff)))
| map(
    . as $pr
    | ($pr.reviewThreads.nodes // [])
      | map(select(
          .isResolved == false
          and (.comments.nodes[0].createdAt // null) != null
          and ((.comments.nodes[0].createdAt | fromdateiso8601) > ($pr.mergedAt | fromdateiso8601))
        ))
      | map({
          pr: $pr.number, title: $pr.title, url: $pr.url,
          author: (.comments.nodes[0].author.login // "unknown"),
          sev: (
            (.comments.nodes[0].body // "")
            | . as $b
            | [ ( $b | [ match("!\\[[[:space:]]*(P[0-9])[ _-]?Badge"; "i") ] ),
                ( $b | [ match("badge/(P[0-9])"; "i") ] ),
                ( $b | [ match("^[[:space:]]*\\[(P[0-9])\\]"; "i") ] ) ]
            | map(.[0].captures[0].string // empty)
            | (.[0] // "")
            | ascii_upcase
          )
        })
  )
| add // []
| group_by(.pr)
| map({
    pr: .[0].pr, title: .[0].title, url: .[0].url,
    author: (map(.author) | unique | join(", ")),
    n: length,
    sev: (map(.sev) | map(if . == "" then 99 else (.[1:] | tonumber) end) | min
          | if . == 99 then "--" else "P\(.)" end)
  })
| sort_by(if .sev == "--" then 99 else (.sev[1:] | tonumber) end, .pr)
| .[]
| "  [\(.sev)] #\(.pr) \(.title)  (\(.n) finding\(if .n == 1 then "" else "s" end))\n    \(.url)  by \(.author)"
