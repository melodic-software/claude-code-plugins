def norm: ascii_downcase | sub("\\[bot\\]$"; "");
def ep: fromdateiso8601;
def age: if . == null then "unknown" else (. / 86400 | floor) as $d | ((. % 86400) / 3600 | floor) as $h | ((. % 3600) / 60 | floor) as $m
  | if $d > 0 then "\($d)d \($h)h" elif $h > 0 then "\($h)h \($m)m" else "\($m)m" end end;
def pad($w): tostring | (" " * ([$w - length, 0] | max)) + .;
def reason($l):
  first($l[] | capture("^- (?:Lane code|Reason): `(?<r>[^`]+)`").r)
  // first($l[1:2][] | capture("^<!-- babysit-merge-(?<r>[a-z0-9-]+) -->").r)
  // first($l[1:2][] | capture("^<!-- work-resolve-issue outcome=(?<r>[a-z]+(-[a-z]+)*)").r)
  // "unspecified";
def bot($a): ($a.__typename // "") == "Bot" or ($a.login // "" | test("\\[bot\\]$"; "i"))
  or ($a.login // "" | norm) == ($lane | norm);
def person($a): ($a.login // "") != "" and (bot($a) | not);
def person_commit($g): if ($g.user.login // "") != "" then person($g.user)
  else ($g.email // "" | test("\\[bot\\]@users\\.noreply\\.github\\.com$"; "i") | not) end;
($op | norm) as $op
| ($trusted | map(norm)) as $trusted
| [ .. | objects | select(has("data")) | .data.search.nodes[]? | select(type == "object" and .number != null) ]
| unique_by(.number) as $items
| [ $items[] as $n
    | (if $n.__typename == "PullRequest" then "PR" else "issue" end) as $kind
    | ([ $n.labels.nodes[]? | select(.createdAt != null) ]
       + if $m == null then [] else [ $n.fields.nodes | try synthetic catch error("#\($n.number): \(.)") ] end) as $lab
    | ( ( $n.acts.nodes[]? | select(.createdAt != null and (.createdAt | ep) >= $start)
          | .createdAt as $at
          | (((.actor // .author) // {}).login // "" | norm) as $who
          | if .__typename == "PullRequestReview" and .state == "APPROVED" and $who == $op then {k: "approve"}
            elif .__typename == "MergedEvent" and $who == $op then {k: "merge"}
            elif .__typename == "IssueComment" and ($trusted | index($who)) != null
                 and ((.body // "") | split("\n")[0] | rtrimstr("\r") | test("^<!-- work-items:escalation lane=[^ ]+ kind=[^ ]+ -->$"))
              then ((.body | split("\n") | map(rtrimstr("\r"))) as $l
                | ($l[0] | capture("lane=(?<lane>[^ ]+) kind=(?<kind>[^ ]+)")) as $m
                | {k: "escalate", lane: $m.lane, ekind: $m.kind, reason: reason($l)})
            else empty end
          | . + {n: $n.number, kind: $kind, at: $at} ),
        ( $lab[] | select((.createdAt | ep) >= $start)
          | . as $e
          | ((.actor // {}).login // "" | norm) as $who
          | if .label.name == $hold and .__typename == "LabeledEvent" then {k: "hold-on"}
            elif .label.name == $hold and .__typename == "UnlabeledEvent" then
              {k: "hold-off", op: ($who == $op),
               wait: ([ $lab[] | select(.__typename == "LabeledEvent" and .label.name == $hold and (.createdAt | ep) <= ($e.createdAt | ep)) | .createdAt | ep ]
                      | max | if . == null then null else ($e.createdAt | ep) - . end)}
            elif .label.name == "do-not-merge" and .__typename == "UnlabeledEvent" and $who == $op then {k: "dnm-lift"}
            else empty end
          | . + {n: $n.number, kind: $kind, at: $e.createdAt} ) ) ] as $ev
| ([ range($start; $now + 1; 86400) | todate[0:10] ]) as $days
| ["approve", "merge", "dnm-lift", "hold-on", "hold-off", "escalate"] as $cols
| "  operator: \($op); escalations trusted from: \($trusted | unique | join(", "))",
  "  day         " + ($cols | map(pad(9)) | join("")) + "  hold-off by operator",
  ( $days[] as $d | [ $ev[] | select(.at[0:10] == $d) ] as $de
    | "  \($d)  " + ($cols | map(. as $c | [ $de[] | select(.k == $c) ] | length | pad(9)) | join(""))
      + ([ $de[] | select(.k == "hold-off" and .op) ] | length | pad(22)) ),
  ( [ $items[] | select(.__typename == "PullRequest" and .mergedAt != null and (.mergedAt | ep) >= $start)
      | (.mergedAt | ep) as $end | ((.createdAt // .mergedAt) | ep) as $open
      | ([ .touch.nodes[]? | select(if .__typename == "PullRequestCommit" then person_commit(.commit.author // {})
             else .createdAt != null and (.createdAt | ep) >= $open and (.createdAt | ep) <= $end and person(.author // {}) end) ]
         | length > 0) as $touched
      | {n: .number, touched: $touched, partial: (($touched | not) and .touch.pageInfo.hasNextPage == true)} ] as $mr
    | if ($mr | length) == 0 then "  merged with no human touch: no pull request merged in the window"
      else ([ $mr[] | select(.touched | not) ] | length) as $u
        | "  merged with no human touch: \($u) of \($mr | length) pull requests merged in the window (\($u * 100 / ($mr | length) | floor)%)",
          ( [ $mr[] | select(.partial) | "#\(.n)" ] as $p
            | if ($p | length) > 0 then "  PARTIAL: more than 100 commits, reviews and comments on \($p | join(" ")); read as untouched from the first 100" else empty end )
      end ),
  "  note: a touch is a commit on the pull request, or a review or comment from its open to its merge, by a person; a Bot account, a login ending in [bot] and the lane identity are not people, the operator login is, and the merge itself is not a touch",
  ( [ $ev[] | select(.k == "hold-off") ] as $off
    | if ($off | length) == 0 then "  hold waits: no hold lifted in the window"
      else ([ $off[] | .wait | select(. != null) ] | sort) as $w
        | "  hold waits (\($hold) applied to lifted): n=\($w | length)"
          + (if ($w | length) > 0 then ", median \($w[(($w | length) - 1) / 2 | floor] | age), max \($w[-1] | age)" else "" end)
          + (if ($off | length) > ($w | length) then ", \(($off | length) - ($w | length)) with no apply event read" else "" end)
      end ),
  ( [ $ev[] | select(.k == "escalate") ] as $es
    | if ($es | length) == 0 then "  escalations: none in the window"
      else "  escalations by lane, kind and reason:",
        ( $es | group_by([.lane, .ekind, .reason]) | map({c: length, key: "\(.[0].lane) \(.[0].ekind) \(.[0].reason)"})
          | sort_by(-.c, .key)[] | "    \(.c | pad(4))  \(.key)" )
      end ),
  ( [ $ev[] | select(.k != "hold-on" and (.k != "hold-off" or .op)) ] | group_by(.n)
    | map({n: .[0].n, kind: .[0].kind, c: length, parts: (group_by(.k) | map("\(.[0].k) \(length)") | join(", "))})
    | sort_by(-.c, .n) as $top
    | if ($top | length) == 0 then empty
      else "  most-touched items (operator actions and escalations):",
        ( $top[:$cap][] | "    #\(.n) \(.kind)  \(.parts)" ),
        ( if ($top | length) > $cap then "  PARTIAL: \($top | length) items touched; showing the top \($cap)" else empty end )
      end ),
  ( [ $items[] | select(.acts.pageInfo.hasNextPage == true
        or (.labels.pageInfo.hasPreviousPage == true
            and ([ .labels.nodes[]? | .createdAt | select(. != null) | ep ] | min // $start) >= $start))
      | "#\(.number)" ] as $t
    | if ($t | length) > 0 then "  PARTIAL: more than 100 events in the window on \($t | join(" ")); counts on those may be low" else empty end ),
  "  note: approve, merge, dnm-lift and hold-off by operator count actions under the operator login, including any agent session that holds it"
