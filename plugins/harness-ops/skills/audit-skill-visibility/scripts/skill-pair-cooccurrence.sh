#!/usr/bin/env bash
# Exit:
#   0  a reading was produced: a VERDICT or an honest WITHHELD
#   2  the events file is missing or unreadable, or jq is missing
#   3  invoked with bad arguments
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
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
    --argjson floor_groups "$FLOOR_GROUPS" -f "$SCRIPT_DIR/skill-pair-report.jq" <"$EVENTS" 2>/dev/null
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
