def listed($list): . as $x | any($list[]; . == $x);
def ours($key): (.[$key].fullDatabaseId? // null) as $f | $f != null and ($f | tostring) == $ctx.field;
def status($n):
  if . == null then {s: null}
  elif (.issueFieldValues.nodes | type) != "array" or (.timelineItems.nodes | type) != "array"
  then {e: "#\($n) Work status: the answer holds no list"}
  elif (.issueFieldValues.nodes | length) >= $page
  then {e: "#\($n) Work status: \(.issueFieldValues.nodes | length) field values fill the page"}
  else
    ([.issueFieldValues.nodes[] | objects | select(ours("field")) | .name] | first) as $value
    | .timelineItems.nodes as $events
    | [$events | reverse[] | objects | select(ours("issueField"))
        | {setter: (.actor.databaseId? // null),
           state: (if .__typename == "IssueFieldRemovedEvent" then null
                   elif .__typename == "IssueFieldChangedEvent" then .newValue else .value end)}
        | select((.setter | type) == "number"
            and ((.setter | listed($ctx.people))
              or ((.setter | listed($ctx.bots)) and .state != $ctx.ready)))] as $counted
    | if ($counted | length) > 0 then
        $counted[0].state as $state
        | if $state != null and ($state | listed($ctx.states) | not)
          then {e: "#\($n) Work status holds \($state | tojson), which models.issue-status does not map"}
          else {s: $state} end
      elif $value != null and ($events | length) >= $window
      then {e: "#\($n) Work status: no counted setter in its newest \($window) field events"}
      else {s: null} end
  end;
.data.repository as $r
| [$chunk[] as $c | {id: $c.id, out: ($r["i\($c.number)"] | status($c.number))}] as $rows
| if any($rows[]; .out | has("e")) then {error: ([$rows[] | .out.e // empty] | first)}
  else {statuses: (reduce $rows[] as $row ({}; .[$row.id] = $row.out.s))} end
