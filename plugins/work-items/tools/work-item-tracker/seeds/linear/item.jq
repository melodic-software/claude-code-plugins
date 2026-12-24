def is_done($t): ($dt | index($t)) != null;
def qualify(team; num): "linear:" + $ws + "/" + team + "#" + (num | tostring);
{
  schema_version: $sv,
  id: qualify(.team.key // ""; .number),
  title: (.title // ""),
  state: (if is_done(.state.type // "") then "closed" else "open" end),
  assignees: [ (.assignee.displayName // .assignee.email // empty) ],
  labels: [ (.labels.nodes // [])[] | .name // empty ],
  type: null,
  blocked_by_count: ([ (.inverseRelations.nodes // [])[]
    | select(.type == "blocks")
    | (.issue.state.type // "") as $t
    | select((is_done($t) and $t == "completed") | not) ] | length),
  blocked_by_wont_do_count: ([ (.inverseRelations.nodes // [])[]
    | select(.type == "blocks")
    | (.issue.state.type // "") as $t
    | select(is_done($t) and $t != "completed") ] | length),
  parent_id: (if (.parent // null) == null then null
              else qualify(.parent.team.key // ""; .parent.number) end),
  url: (.url // ""),
  created_at: (.createdAt | wit_utc_ts),
  milestone: null
}
