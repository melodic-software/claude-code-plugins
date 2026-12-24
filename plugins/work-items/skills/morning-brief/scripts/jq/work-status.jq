def fold: ascii_downcase;
def holds: $m["hold-states"] // [] | if length == 0 then ["needs-human", "needs-owner-decision", "needs-reporter-info", "needs-spec"] else . end;
def ready: $m["ready-state"] // "" | if . == "" then "agent-ready" else . end;
def mapped: if . == null or IN($m.options[]) then . else error("Work status `\(.)` is no option of the model") end;
def event_to: if .__typename == "IssueFieldRemovedEvent" then null elif .__typename == "IssueFieldChangedEvent" then .newValue else .value end | mapped;
def status_label($state): $m.labels[if $state == null then ($m.order // [] | last // "needs-triage") else $state end][0];
def effective($state):
  ([$m.labels | to_entries[] | .value[] | fold]) as $mapped
  | [ .[] | select(fold | IN($mapped[]) | not) ] as $kept
  | status_label($state) as $label
  | if $label == null then $kept else $kept + [$label] end;
def state_since($state; $created):
  [ .[]? | select(.issueField.fullDatabaseId == ($m["field-id"] | tostring) and .createdAt != null)
    | {at: .createdAt, to: event_to} ]
  | ([ .[] | select(.to == $state) | .at ] | max) // (if $state == null then $created else null end);
def synthetic:
  reduce (.[]? | select(.issueField.fullDatabaseId == ($m["field-id"] | tostring))) as $e ({held: null, out: []};
    ($e | event_to) as $to
    | .out += [{at: $e.createdAt, actor: $e.actor,
                from: (if $e.__typename == "IssueFieldChangedEvent" then $e.previousValue | mapped else .held end), to: $to}]
    | .held = $to)
  | .out[]
  | select(.actor.__typename != "Bot" or $m["field-events-since"] == null
           or (.at | fromdateiso8601) >= ($m["field-events-since"] | fromdateiso8601))
  | . as $e
  | (["UnlabeledEvent", $e.from], ["LabeledEvent", $e.to])
  | select(.[1] != null and .[1] != ready and $m.labels[.[1]][0] != null)
  | {__typename: .[0], createdAt: $e.at, actor: {login: ($e.actor.login // "")}, label: {name: $m.labels[.[1]][0]}};
