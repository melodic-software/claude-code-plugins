($m["field-id"] | tostring) as $f
| ([ .[] | select(has("issue_field_values") | not) | .number ][0]) as $bare
| if $bare != null then error("#\($bare): the open-issue listing carries no issue_field_values") else . end
| if length > 0 and all(.[]; all(.issue_field_values[]; (.issue_field_id | tostring) != $f))
  then error("no open issue carries a value of Work status field \($f); check models.issue-status.field-id") else . end
| .[] | . as $n
| (try ([ .issue_field_values[] | select((.issue_field_id | tostring) == $f) | .single_select_option
          | $m.options[.id | tostring] // error("Work status option \(.id) (`\(.name)`) is no option of the model") ][0]
        | mapped)
   catch error("#\($n.number): \(.)")) as $v
| {number, title: ((.title // "") | gsub("[\\r\\n]+"; " ")), url: .html_url,
   parent: ((.sub_issues_summary.total // 0) > (.sub_issues_summary.completed // 0)),
   labels: ([.labels[]?.name] | effective($v)), status: status_label($v), since: null, events: []}
