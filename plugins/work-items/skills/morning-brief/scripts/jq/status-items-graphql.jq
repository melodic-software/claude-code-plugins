($m["field-id"] | tostring) as $f
| [ .. | objects | select(has("data")) | .data.repository.issues.nodes[]? | select(type == "object" and .number != null) ]
| unique_by(.number)
| if length > 0 and all(.[]; all(.issueFieldValues.nodes[]?; (.field.fullDatabaseId? | tostring) != $f))
  then error("no open issue carries a value of Work status field \($f); check models.issue-status.field-id") else . end
| .[] | . as $n
| (try ([ .issueFieldValues.nodes[]? | select((.field.fullDatabaseId? | tostring) == $f) | . as $o
          | ([.field.options[]? | select(.id == $o.optionId) | .fullDatabaseId // empty | tostring][0]) as $id
          | $m.options[$id // ""] // error("Work status option \($id // $o.optionId) (`\($o.name)`) is no option of the model") ][0]
        | mapped)
   catch error("#\($n.number): \(.)")) as $v
| if $v == null and .issueFieldValues.pageInfo.hasNextPage == true
  then error("#\(.number): Work status is not among its first 25 field values") else . end
| {number, title: ((.title // "") | gsub("[\\r\\n]+"; " ")), url,
   parent: ((.subIssuesSummary.total // 0) > (.subIssuesSummary.completed // 0)),
   labels: ([.labels.nodes[]?.name] | effective($v)),
   status: status_label($v),
   since: (.fieldEvents.nodes | try state_since($v; $n.createdAt) catch error("#\($n.number): \(.)")),
   events: [.labelEvents.nodes[]? | select(.createdAt != null)]}
