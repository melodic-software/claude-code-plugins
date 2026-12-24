# shellcheck shell=bash

JQ_SCHEDULE_MINUTES='def schedule_minutes:
  if type == "object" and (.every_minutes | type) == "number"
    and .every_minutes == (.every_minutes | floor)
    and .every_minutes >= 1 and .every_minutes <= 999
  then .every_minutes | floor else null end;'

JQ_VALID_STAGE='def valid_stage:
  type == "string" and test("^[a-z0-9][a-z0-9-]*:[a-z0-9][a-z0-9-]*$");'

config_query() {
  local config="$1" out
  out="$(jq -r "$4" "$config")" || {
    err "lane config validation query failed ($3): $config"
    exit 3
  }
  printf -v "$2" '%s' "$out"
}

validate_lane_config() {
  local config="$1" n
  jq -e . "$config" >/dev/null 2>&1 || {
    err "lane config is not valid JSON: $config"
    exit 3
  }
  n="$(jq -r '(.lanes // []) | length' "$config")"
  [[ "$n" -gt 0 ]] || {
    err "lane config has no lanes: $config"
    exit 3
  }
  local dupes traversal mistyped badstage badsched retired line
  config_query "$config" dupes "duplicate lane names" \
    '[.lanes[].name | select(. != null)] | group_by(.) | map(select(length > 1) | .[0]) | join(", ")'
  [[ -z "$dupes" ]] || {
    err "lane config has duplicate lane names: $dupes (names must be unique): $config"
    exit 3
  }
  config_query "$config" traversal "lane name path safety" '
    [ .lanes[].name
      | select(. != null)
      | select(type == "string")
      | select(test("[/\\\\]") or . == "." or . == "..") ] | join(", ")'
  [[ -z "$traversal" ]] || {
    err "lane config has lane names that are not usable as a path component: $traversal"
    err "  (a name must not contain '/' or '\\', or be '.' or '..'): $config"
    exit 3
  }
  config_query "$config" mistyped "lane field typing" '
    [ .lanes
      | to_entries[]
      | .key as $i
      | .value
      | to_entries[]
      | select(.key == "name" or .key == "model" or .key == "effort" or .key == "prompt")
      | select(.value != null and (.value | type) != "string")
      | "lane #\($i) .\(.key) is \(.value | type)" ]
    | join(", ")'
  [[ -z "$mistyped" ]] || {
    err "lane config has non-string values for string fields: $mistyped"
    err "  (name/model/effort/prompt must be JSON strings): $config"
    exit 3
  }
  config_query "$config" badstage "lane stage shape" "$JQ_VALID_STAGE"'
    .lanes[] | select(.stage != null and (.stage | valid_stage | not))
    | "lane \(.name // "?" | @sh | gsub("\n"; "\\n")): stage \(.stage | tojson)"'
  while IFS= read -r line; do
    [[ -n "$line" ]] && warn "$config: $line is not a <plugin>:<skill> string (lowercase, digits, '-'); ignoring it, so the lane has no stage"
  done <<<"$badstage"
  config_query "$config" badsched "lane schedule" "$JQ_SCHEDULE_MINUTES"'
    .lanes[] | select(.schedule != null and (.schedule | schedule_minutes) == null)
    | "lane \(.name // "?" | @sh | gsub("\n"; "\\n")): schedule \(.schedule | tojson)"'
  while IFS= read -r line; do
    [[ -n "$line" ]] && warn "$config: $line is not {\"every_minutes\": <whole number 1-999>}; ignoring it, so the lane has no schedule"
  done <<<"$badsched"
  config_query "$config" retired "lane profile key" '
    .lanes[] | select(.profile != null)
    | "lane \(.name // "?" | @sh | gsub("\n"; "\\n")): profile \(.profile | tojson)"'
  while IFS= read -r line; do
    [[ -n "$line" ]] && warn "$config: $line is no longer read, so the lane starts with the plugins your settings switch on; to change them, set enabledPlugins in the lane's settings. Remove the key from the lanes config, then rerun print-schedule --write-script for a scheduled lane"
  done <<<"$retired"
}
