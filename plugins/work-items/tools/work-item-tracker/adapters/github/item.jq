{
  schema_version: $sv,
  id: ("github:" + $or + "#" + (.number | tostring)),
  title: .title,
  state: (.state | ascii_downcase),
  assignees: [(.assignees // [])[] | .login],
  labels: [(.labels // [])[] | .name],
  type: (.issueType.name // null),
  blocked_by_count: ([(.blockedBy.nodes // [])[] | select(.state != "CLOSED" or .reasonRead == false
    or .stateReason == "NOT_PLANNED" or .stateReason == "DUPLICATE" or .wontDoLabel == true)] | length),
  blocked_by_wont_do_count: ([(.blockedBy.nodes // [])[] | select(.state == "CLOSED"
    and (.stateReason == "NOT_PLANNED" or .stateReason == "DUPLICATE" or .wontDoLabel == true))] | length),
  parent_id: (
    if (.parent // null) != null and (.parent.url // null) != null
    then (.parent.url
          | capture("github.com/(?<o>[^/]+)/(?<r>[^/]+)/issues/(?<n>[0-9]+)")
          | "github:" + .o + "/" + .r + "#" + .n)
    else null
    end),
  url: .url,
  created_at: (.createdAt | wit_utc_ts),
  milestone: (.milestone.title // null),
  native_status: (if (.nativeStatus // null) != null then .nativeStatus
                  elif (.status | type) == "object" then (.status.name // null)
                  elif (.status | type) == "string" and (.status | length) > 0 then .status
                  else null end)
}
