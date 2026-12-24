($human_gated | ascii_downcase) as $human_gated
| ($default_gated | ascii_downcase) as $default_gated
| ($container | ascii_downcase) as $container
| ($session_owned | ascii_downcase) as $session_owned
| ($wayfind | ascii_downcase) as $wayfind
| ($floor | map(ascii_downcase)) as $floor
| ($status_labels | map(ascii_downcase)) as $status_labels
| {
  schema_version: .schema_version,
  items: [
    .items[]
    | (.labels // []) as $labels
    | (if ($labels | type) == "array" then . else error("\(.id): labels is not a list") end)
    | [$labels[] | select(type == "string") | ascii_downcase] as $folded
    | ((.status | type) == "string") as $field
    | select(
        .state == "open"
        and .blocked_by_count == 0
        and ((.assignees // []) | length == 0)
        and (($folded | index($container)) | not)
        and (any($folded[]; startswith($wayfind)) | not)
        and (if $auto == "true"
             then ($field or (($folded | any(. == $human_gated or . == $default_gated)) | not))
                  and (($folded | index($session_owned)) | not)
                  and (($folded | any(. as $l | $floor | index($l))) | not)
                  and ($field or (($folded | any(. as $l | $status_labels | index($l))) | not))
                  and (((.status | type) == "string" and (.status as $s | $states | index($s))) | not)
             else true
             end)
      )
  ]
} + (if has("truncated") then {truncated: .truncated} else {} end)
