#!/usr/bin/env bash
# Exit: 0 events printed (possibly none), 2 no source readable or bad arguments.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OTEL_DIR="$SCRIPT_DIR/../../observability/otel"
OTEL_PROG=skill-events
# shellcheck source=../../observability/otel/otel-sql.sh
source "$OTEL_DIR/otel-sql.sh"

usage() {
  cat <<'EOF'
skill-events.sh: one JSON line per skill invocation, for audit_skill_visibility.py --skill-events
and skill-pair-cooccurrence.sh --events. Read-only.

Usage:
  bash skill-events.sh [--source auto|otel|transcript] [--config-dir DIR] [--days N]

  --source      otel reads claude_code.skill_activated from the OTEL store ($CC_OTEL_STORE), hot
                and cold tiers;
                transcript reads Skill tool calls and typed slash commands from session
                transcripts; auto (default) reads OTEL when one of its skill_activated rows
                names a skill rather than the custom_skill placeholder, else transcripts
  --config-dir  the Claude Code config directory whose projects/ holds the transcripts
                (default $CLAUDE_CONFIG_DIR, else ~/.claude)
  --days N      transcript files modified in the last N days (default 90)

Each line: {"ts","skill","session_id","invocation_trigger","source"}. A transcript carries no
invocation_trigger for a Skill tool call, so that field is null there and "user-slash" for a
typed command.

Exit: 0 events printed (possibly none), 2 no source readable or bad arguments.
EOF
}

source_sel=auto config_dir="${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}" days=90
while (($#)); do
  case "$1" in
    --source)
      [[ "${2:-}" =~ ^(auto|otel|transcript)$ ]] || die "--source needs auto, otel or transcript"
      source_sel="$2"
      shift 2
      ;;
    --config-dir)
      [[ -n "${2:-}" ]] || die "--config-dir needs a directory"
      config_dir="$2"
      shift 2
      ;;
    --days)
      [[ "${2:-}" =~ ^[1-9][0-9]*$ ]] || die "--days needs a whole number >= 1"
      days="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done
command -v jq >/dev/null 2>&1 || die "jq not found"

otel_events() {
  local store="" from
  otel_store_to store
  [[ -f "$store/cc-logs.json" ]] || return 1
  command -v duckdb >/dev/null 2>&1 || return 1
  from="SELECT event_time, event_name, skill_name, session_id, invocation_trigger FROM cc_logs_from('$(sql_path "$store/cc-logs.json")')"
  compgen -G "$store/cold/cc-logs-*.parquet" >/dev/null &&
    from+=" UNION ALL SELECT event_time, event_name, skill_name, session_id, invocation_trigger FROM cc_logs_cold(src := '$(sql_path "$store")/cold/cc-logs-*.parquet')"
  CC_OTEL_STORE="$SCRIPT_DIR/.no-store" duckdb -list -noheader -separator $'\t' -nullvalue '' \
    -init "$(sql_path "$OTEL_DIR/cc-otel.sql")" \
    -c "SELECT strftime(event_time, '%Y-%m-%dT%H:%M:%S.%gZ'), skill_name, session_id, invocation_trigger
FROM ($from)
WHERE event_name = 'skill_activated' AND skill_name IS NOT NULL
ORDER BY event_time;" 2>/dev/null | tr -d '\r' | jq -cR '
    split("\t") | select(length >= 2 and .[0] != "")
    | {ts: .[0], skill: .[1], session_id: (.[2] // "" | if . == "" then null else . end),
       invocation_trigger: (.[3] // "" | if . == "" then null else . end), source: "otel"}'
}

transcript_events() {
  [[ -d "$config_dir/projects" ]] || return 1
  find "$config_dir/projects" -name '*.jsonl' -type f -mtime "-$days" \
    -exec sh -c 'LC_ALL=C grep -h -F -e "\"name\":\"Skill\"" -e "<command-name>/" -- "$@" || [ "$?" -eq 1 ]' sh {} + 2>/dev/null |
    jq -cR '
      fromjson? | objects | . as $r
      | select(($r.timestamp | type) == "string")
      | if $r.type == "assistant" then
          ($r.message.content | if type == "array" then .[] else empty end
            | objects | select(.type == "tool_use" and .name == "Skill")
            | .input.skill | strings | ltrimstr("/") | {skill: ., invocation_trigger: null})
        elif $r.type == "user" then
          ($r.message.content | if type == "string" then . elif type == "array" then (map(.text? // "" | strings) | join("\n")) else "" end
            | capture("<command-name>/(?<s>[^<[:space:]]+)</command-name>")? | {skill: .s, invocation_trigger: "user-slash"})
        else empty end
      | select(.skill != "")
      | {ts: $r.timestamp, skill, session_id: ($r.sessionId // null), invocation_trigger, source: "transcript"}'
}

names_a_skill() {
  [[ -n "$1" ]] && grep -qv '"skill":"custom_skill"' <<<"$1"
}

if [[ "$source_sel" != transcript ]]; then
  if rows="$(otel_events)" && { [[ "$source_sel" == otel ]] || names_a_skill "$rows"; }; then
    printf 'skill-events: read the OTEL store\n' >&2
    [[ -z "$rows" ]] || printf '%s\n' "$rows"
    exit 0
  fi
  [[ "$source_sel" == otel ]] && die "no OTEL logs store or duckdb; run with --source transcript"
fi
transcript_events || die "no transcripts under $config_dir/projects"
printf 'skill-events: read transcripts modified in the last %s days under %s/projects\n' "$days" "$config_dir" >&2
