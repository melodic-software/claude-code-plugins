def count($o): map(select(. == $o)) | length;
def epoch: sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
def first_ts($s): map(select(.skill == $s) | .ts) | min;
[ inputs
  | fromjson?
  | select(type == "object")
  | select((.skill // "") != "" and (.ts // "") != "" and (.session_id // "") != "")
  | { skill: .skill, ts: .ts, group: .session_id }
] as $events
| ($events | map(.ts) | min) as $first
| ($events | map(.ts) | max) as $last
| (if $first == null then 0
   else (($last | epoch) - ($first | epoch)) / 86400
   end) as $span_days
| ($events | group_by(.group)) as $groups
| [ $groups[]
    | first_ts($caller) as $caller_first
    | select($caller_first != null)
    | first_ts($callee) as $callee_first
    | if $callee_first == null then "absent"
      elif $callee_first < $caller_first then "callee-first"
      elif $callee_first > $caller_first then "caller-first"
      else "same-timestamp" end
  ] as $orders
| { caller: $caller,
    callee: $callee,
    events_read: ($events | length),
    horizon_start: $first,
    horizon_end: $last,
    span_days: ($span_days | floor),
    groups_total: ($groups | length),
    denominator: ($orders | length),
    numerator: (($orders | length) - ($orders | count("absent"))),
    order_callee_first: ($orders | count("callee-first")),
    order_caller_first: ($orders | count("caller-first")),
    order_same_timestamp: ($orders | count("same-timestamp")),
    floor_days: $floor_days,
    floor_groups: $floor_groups }
| . + (
    if .events_read == 0 then
      { verdict: "WITHHELD",
        reason: "the events hold no skill invocation with a session id." }
    elif .denominator == 0 then
      { verdict: "WITHHELD",
        reason: ($caller + " was never observed, so there is no denominator to take a fraction of. An empty denominator is not a rate of zero.") }
    elif (.span_days < $floor_days) then
      { verdict: "WITHHELD",
        reason: ("the observed span is " + (.span_days | tostring) + "d, below the " + ($floor_days | tostring) + "d exposure floor; a span this short cannot distinguish never-invoked from never-observed.") }
    elif (.denominator < $floor_groups) then
      { verdict: "WITHHELD",
        reason: ("only " + (.denominator | tostring) + " session(s) carry " + $caller + ", below the floor of " + ($floor_groups | tostring) + "; a rate over that denominator would be noise reported as a finding.") }
    else
      { verdict: "READING",
        reason: "",
        rate: ((.numerator * 100 / .denominator) | floor) }
    end)
