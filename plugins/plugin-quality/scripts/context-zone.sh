#!/usr/bin/env bash
# GENERATED from lib/context-zone.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
set -uo pipefail

unknown() {
  printf 'unknown\n'
  exit 0
}

sid="${1:-}"
[[ "$sid" =~ ^[A-Za-z0-9_-]{1,128}$ ]] || unknown
command -v jq >/dev/null 2>&1 || unknown
[[ -n "${HOME:-}" ]] || unknown

dir="$HOME/.claude/context-usage"
[[ -r "$dir/context/$sid.json" ]] || dir="$HOME/.claude/context-guard"
snap="$dir/context/$sid.json"
[[ -r "$snap" ]] || unknown

# printf %(fmt)T needs bash 4.2; on 3.2 printf fails and the clock falls back to date:
# https://tiswww.case.edu/php/chet/bash/NEWS
now_epoch=""
if ! printf -v now_epoch '%(%s)T' -1 2>/dev/null || [[ -z "$now_epoch" ]]; then
  now_epoch=$(date -u +%s 2>/dev/null) || unknown
fi
[[ "$now_epoch" =~ ^[0-9]+$ ]] || unknown

{ zone=$(jq -r --arg sid "$sid" --argjson now "$now_epoch" '
  {"light": "light", "moderate": "moderate", "heavy": "heavy",
   "smart": "light", "acceptable": "moderate", "dumb": "heavy"} as $words
  | if (type != "object") then "unknown"
    elif (.session_id? // null) != $sid then "unknown"
    elif ((.valid_until? // null) | type) != "string" then "unknown"
    elif ((.valid_until | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")) | not) then "unknown"
    elif ((try (.valid_until | fromdateiso8601) catch null) as $v | $v == null or ($v | todateiso8601) != .valid_until or $now >= $v) then "unknown"
    elif ((.zone? // null) | type) != "string" then "unknown"
    else .zone as $z | if ($words | has($z)) then $words[$z] else "unknown" end
    end' "$snap"); } 2>/dev/null || unknown
zone=${zone//$'\r'/}

case "$zone" in
  light | moderate | heavy) printf '%s\n' "$zone" ;;
  *) unknown ;;
esac

exit 0
