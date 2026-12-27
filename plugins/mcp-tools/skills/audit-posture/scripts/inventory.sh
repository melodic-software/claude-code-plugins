#!/usr/bin/env bash
# Exit: 0 ok; 2 on a usage error, jq missing, unparsable JSON, or a number/boolean server map.
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
inventory.sh: list the MCP servers Claude Code would load, classified for supply-chain posture.

Usage:
  inventory.sh [--claude-json F] [--project D] [--mcp-json F] [--managed-dir D]
               [--config F]... [--date YYYY-MM-DD]
  inventory.sh --help

  --claude-json F   user and local scope (default $HOME/.claude.json)
  --project D       project whose local scope and .mcp.json are read
                    (default $CLAUDE_PROJECT_DIR, else $PWD)
  --mcp-json F      project scope (default <project>/.mcp.json)
  --managed-dir D   managed-mcp.json, managed-settings.json, managed-settings.d/*.json
                    (default per OS: /Library/Application Support/ClaudeCode,
                    /etc/claude-code, or C:/Program Files/ClaudeCode)
  --config F        extra file with an mcpServers object, scope "file" (repeatable)
  --date D          date for the title line (default today)

Reads files only. A missing file is reported as absent, not an error; a server map that
is a string or array (a plugin.json path reference) is reported as skipped.
Exit: 0 ok; 2 on a usage error, jq missing, unparsable JSON, or a number/boolean server map.
EOF
}

CLAUDE_JSON=""
PROJECT=""
MCP_JSON=""
MANAGED_DIR=""
DATE=""
CONFIGS=()

need_value() {
  if [[ "$2" -lt 2 ]]; then
    echo "inventory.sh: $1 requires a value" >&2
    exit 2
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --claude-json | --project | --mcp-json | --managed-dir | --config | --date)
      need_value "$1" $#
      case "$1" in
        --claude-json) CLAUDE_JSON="$2" ;;
        --project) PROJECT="$2" ;;
        --mcp-json) MCP_JSON="$2" ;;
        --managed-dir) MANAGED_DIR="$2" ;;
        --config) CONFIGS+=("$2") ;;
        --date) DATE="$2" ;;
        *) ;;
      esac
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "inventory.sh: unknown arg '$1'" >&2
      exit 2
      ;;
  esac
done

POSTURE_PROGRAM=""
for program in value-form.jq unwrap-command.jq package-spec.jq launched-package.jq posture-rows.jq; do
  [[ -r "$SCRIPT_DIR/$program" ]] || {
    echo "inventory.sh: cannot read $SCRIPT_DIR/$program; reinstall the mcp-tools plugin" >&2
    exit 2
  }
  POSTURE_PROGRAM+="$(<"$SCRIPT_DIR/$program")"$'\n'
done
if ! command -v jq >/dev/null 2>&1; then
  echo "inventory.sh: jq is required but was not found on PATH" >&2
  exit 2
fi

if [[ -n "$DATE" && ! "$DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
  echo "inventory.sh: --date must be YYYY-MM-DD" >&2
  exit 2
fi
[[ -z "$DATE" ]] && DATE="$(date +%F)"
[[ -z "$CLAUDE_JSON" ]] && CLAUDE_JSON="${CLAUDE_CONFIG_DIR:-${HOME:-}}/.claude.json"
[[ -z "$PROJECT" ]] && PROJECT="${CLAUDE_PROJECT_DIR:-$PWD}"
[[ -z "$MCP_JSON" ]] && MCP_JSON="${PROJECT%/}/.mcp.json"
if [[ -z "$MANAGED_DIR" ]]; then
  case "$(uname -s 2>/dev/null)" in
    Darwin) MANAGED_DIR="/Library/Application Support/ClaudeCode" ;;
    MINGW* | MSYS* | CYGWIN*) MANAGED_DIR="C:/Program Files/ClaudeCode" ;;
    *) MANAGED_DIR="/etc/claude-code" ;;
  esac
fi

PROJECT_KEY="$PROJECT"
if command -v cygpath >/dev/null 2>&1; then
  converted="$(cygpath -m "$PROJECT" 2>/dev/null | tr -d '\r')"
  [[ -n "$converted" ]] && PROJECT_KEY="$converted"
fi

JQ_NORM='def norm: gsub("\\\\"; "/") | sub("/+$"; "") | if test("^[A-Za-z]:") then ascii_downcase else . end;'

SOURCES=""
ROWS=""
STATUS=""
MANAGED_PRESENT=false
META_LOCAL='{"matched": false, "disabled": [], "disabledJson": [], "enabledJson": [], "enableAll": false}'
SKIPPED_TEXT="skipped (mcpServers is a path; pass that file as --config)"

add_source() {
  SOURCES+="# source $1 $2 $3"$'\n'
}

die_json() {
  echo "inventory.sh: $1: $2" >&2
  exit 2
}

dropin_shown() {
  if [[ "${1##*/}" != *[!\ -~]* ]] && jq -en --arg f "${1##*/}" "$(<"$SCRIPT_DIR/value-form.jq")"' $f | vf' >/dev/null 2>&1; then
    printf '%s' "$1"
  else
    printf '%s/redacted-file' "${1%/*}"
  fi
}

add_rows() {
  local out
  out="$(jq -rc --arg s "$2" --arg p "$PROJECT_KEY" "$JQ_NORM"'
    ('"$3"') as $m
    | ($m | type) as $t
    | if $t == "null" then "found-empty"
      elif $t == "object" then ("found", ($m | to_entries[] | {scope: $s, name: .key, cfg: .value}))
      elif $t == "string" or $t == "array" then "skipped"
      else error("non-object server map") end' 2>/dev/null <"$1" | tr -d '\r')" || {
    jq empty <"$1" >/dev/null 2>&1 || die_json "unparsable JSON" "$4"
    die_json "non-object server map" "$4"
  }
  STATUS="${out%%$'\n'*}"
  [[ "$STATUS" == "skipped" ]] && STATUS="$SKIPPED_TEXT"
  if [[ "$out" == *$'\n'* ]]; then
    ROWS+="${out#*$'\n'}"$'\n'
  fi
}

LOCAL_FILTER='[(.projects // {}) | to_entries[] | select((.key | norm) == ($p | norm))] | first | .value'

add_file_source() {
  local shown="${4:-$2}"
  if [[ "$2" == *[[:cntrl:]]* ]]; then
    echo "inventory.sh: a $1 source path contains a control character" >&2
    exit 2
  fi
  if [[ -f "$2" ]]; then
    add_rows "$2" "$1" "$3" "$shown"
    add_source "$1" "$shown" "$STATUS"
    return 0
  fi
  add_source "$1" "$shown" absent
  return 1
}

if add_file_source user "$CLAUDE_JSON" '.mcpServers'; then
  META_LOCAL="$(jq -c --arg p "$PROJECT_KEY" "$JQ_NORM"'
    ('"$LOCAL_FILTER"') as $v
    | def names: if type == "array" then map(tostring) else [] end;
    {matched: ($v != null),
     disabled: ($v.disabledMcpServers // [] | names),
     disabledJson: ($v.disabledMcpjsonServers // [] | names),
     enabledJson: ($v.enabledMcpjsonServers // [] | names),
     enableAll: ($v.enableAllProjectMcpServers == true)}' <"$CLAUDE_JSON" 2>/dev/null | tr -d '\r')" ||
    die_json "non-object projects map" "$CLAUDE_JSON"
fi
if [[ "$META_LOCAL" == '{"matched":true'* ]]; then
  add_rows "$CLAUDE_JSON" local "($LOCAL_FILTER).mcpServers" "$CLAUDE_JSON"
  add_source local "$CLAUDE_JSON" "$STATUS"
else
  add_source local "$CLAUDE_JSON" absent
fi

add_file_source project "$MCP_JSON" '.mcpServers'
add_file_source managed "$MANAGED_DIR/managed-mcp.json" '.mcpServers' && MANAGED_PRESENT=true

add_file_source managed-settings "$MANAGED_DIR/managed-settings.json" '.managedMcpServers'
shopt -s nullglob
for dropin in "$MANAGED_DIR"/managed-settings.d/*.json; do
  add_file_source managed-settings "$dropin" '.managedMcpServers' "$(dropin_shown "$dropin")"
done
shopt -u nullglob

for config in ${CONFIGS[@]+"${CONFIGS[@]}"}; do
  add_file_source file "$config" '.mcpServers'
done

TABLE="$(printf '%s' "$ROWS" | jq -rs --argjson meta "$META_LOCAL" --argjson managed "$MANAGED_PRESENT" \
  "$POSTURE_PROGRAM" 2>/dev/null | tr -d '\r')" || {
  echo "inventory.sh: classification failed" >&2
  exit 2
}

printf '# mcp-posture inventory %s\n' "$DATE"
printf 'scope\tname\teffective\ttransport\tlauncher\tpackage\tpin\tpublisher\tsandboxed\tprovided_by\n'
[[ -n "$TABLE" ]] && printf '%s\n' "$TABLE"
printf '%s' "$SOURCES"
printf '%s\n' \
  '# not read: MDM/registry/plist policy' \
  '# not read: server-managed settings' \
  '# not read: claude.ai connectors' \
  '# not read: --mcp-config servers' \
  '# not read: plugin servers not passed as --config' \
  '# not evaluated: allowedMcpServers/deniedMcpServers (see /harness-config:audit)' \
  '# not evaluated: project approval in settings files (enabledMcpjsonServers, enableAllProjectMcpServers); only the ~/.claude.json project entry is read, so an unapproved project row shows approval-unknown' \
  '# not evaluated: file-scope rows are not checked for precedence against other scopes' \
  '# not evaluated: managed-settings.d drop-ins are merged by whole entry per name; key-level merging is not modeled'
exit 0
