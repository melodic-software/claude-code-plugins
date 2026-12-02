#!/usr/bin/env bash
# Exit:
#   0  a reading was produced: a VERDICT or an honest WITHHELD
#   2  the events file is missing or unreadable, or jq is missing
#   3  invoked with bad arguments
set -uo pipefail

EX_OK=0
EX_NO_STORE=2
EX_USAGE=3

USAGE='usage: skill-pair-cooccurrence.sh --events PATH [--pair CALLER,CALLEE]
                                  [--floor-days N] [--floor-groups N] [--json]

  --events PATH       skill invocations as skill-events.sh prints them (OTEL
                      skill_activated, else transcripts); - reads stdin
  --pair A,B          ordered pair. Default: implementation:implement,tdd:principles
  --floor-days N      minimum observed span before any rate is reportable (default 30,
                      matching audit_skill_visibility.py exposure_floor_days)
  --floor-groups N    minimum CALLER-bearing sessions (the denominator) before any rate
                      is reportable (default 5)
  --json              emit the report as one JSON object instead of prose

exit: 0 a reading or a WITHHELD; 2 the events file is missing or unreadable, or jq
      is missing; 3 bad arguments'

die_usage() {
  printf 'skill-pair-cooccurrence.sh: %s\n\n%s\n' "$1" "$USAGE" >&2
  exit "$EX_USAGE"
}

need_value() { [[ "$2" -ge 2 ]] || die_usage "$1 needs a value"; }

EVENTS=""
PAIR="implementation:implement,tdd:principles"
FLOOR_DAYS=30
FLOOR_GROUPS=5
AS_JSON=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      printf '%s\n' "$USAGE"
      exit "$EX_OK"
      ;;
    --events)
      need_value "$1" "$#"
      EVENTS="$2"
      shift 2
      ;;
    --pair)
      need_value "$1" "$#"
      PAIR="$2"
      shift 2
      ;;
    --floor-days)
      need_value "$1" "$#"
      FLOOR_DAYS="$2"
      shift 2
      ;;
    --floor-groups)
      need_value "$1" "$#"
      FLOOR_GROUPS="$2"
      shift 2
      ;;
    --json)
      AS_JSON=1
      shift
      ;;
    *) die_usage "unexpected argument: $1" ;;
  esac
done

[[ "$FLOOR_DAYS" =~ ^[0-9]+$ ]] || die_usage "--floor-days must be a non-negative integer: $FLOOR_DAYS"
[[ "$FLOOR_GROUPS" =~ ^[0-9]+$ ]] || die_usage "--floor-groups must be a non-negative integer: $FLOOR_GROUPS"

[[ "$PAIR" == *,* ]] || die_usage "--pair must be CALLER,CALLEE: $PAIR"
CALLER="${PAIR%%,*}"
CALLEE="${PAIR#*,}"
[[ -n "$CALLER" && -n "$CALLEE" ]] || die_usage "--pair needs a non-empty name on both sides: $PAIR"
[[ "$CALLEE" != *,* ]] || die_usage "--pair takes exactly two names: $PAIR"

[[ -n "$EVENTS" ]] || die_usage "--events is required"

command -v jq >/dev/null 2>&1 || {
  printf 'skill-pair-cooccurrence.sh: jq is required to read the events\n' >&2
  exit "$EX_NO_STORE"
}

if [[ "$EVENTS" == - ]]; then
  EVENTS=/dev/stdin
elif [[ ! -r "$EVENTS" ]]; then
  printf 'skill-pair-cooccurrence.sh: no readable events file at %s\n' "$EVENTS" >&2
  exit "$EX_NO_STORE"
fi

REPORT="$(
  jq -Rnc \
    --arg caller "$CALLER" \
    --arg callee "$CALLEE" \
    --argjson floor_days "$FLOOR_DAYS" \
    --argjson floor_groups "$FLOOR_GROUPS" '
    def count($o): map(select(. == $o)) | length;
    def epoch: sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
    # earliest timestamp of skill $s in a group; null when it never fired there
    def first_ts($s): map(select(.skill == $s) | .ts) | min;
    # Raw input plus `fromjson?` is what makes a bad row cost only itself.
    # `jq -s` would fail the ENTIRE file on the first unparsable line, which is
    # the opposite of the stated posture.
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
    # one entry per group where CALLER fired: where CALLEE stands relative to it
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
  ' <"$EVENTS" 2>/dev/null
)" || true

if [[ -z "$REPORT" ]]; then
  printf 'skill-pair-cooccurrence.sh: %s could not be parsed as skill events\n' "$EVENTS" >&2
  exit "$EX_NO_STORE"
fi

if ((AS_JSON)); then
  jq -c '. + {proxy_limit: "Co-occurrence within a session, NOT caller attribution: no skill event names the skill that invoked another. Consistent with causation; does not demonstrate it."}' <<<"$REPORT"
  exit "$EX_OK"
fi

jq -r '
  "Skill-pair co-occurrence — " + .caller + " -> " + .callee,
  "",
  "Events read:       " + (.events_read | tostring) + " skill invocation(s) across " + (.groups_total | tostring) + " session(s)",
  "Observed horizon:  " + ((.horizon_start // "none")) + " .. " + ((.horizon_end // "none")) + "  (" + (.span_days | tostring) + "d, floor " + (.floor_days | tostring) + "d)",
  "Denominator:       " + (.denominator | tostring) + " session(s) where " + .caller + " fired (floor " + (.floor_groups | tostring) + ")",
  "",
  (if .verdict == "READING" then
     "VERDICT: " + (.rate | tostring) + "% — " + (.numerator | tostring) + " of " + (.denominator | tostring) + " session(s) carrying " + .caller + " also carry " + .callee + ".",
     "  ordering: " + (.order_callee_first | tostring) + " with " + .callee + " first, "
       + (.order_caller_first | tostring) + " with " + .caller + " first, "
       + (.order_same_timestamp | tostring) + " at the same timestamp."
   else
     "WITHHELD: " + .reason
   end),
  "",
  "PROXY LIMIT — this reading is co-occurrence, not attribution.",
  "  No skill event names the skill that invoked another. A " + .callee + " the user",
  "  invoked by hand in the same session is indistinguishable here from one " + .caller + " caused.",
  "  Read this as consistent with causation, never as demonstrating it."
' <<<"$REPORT"

exit "$EX_OK"
