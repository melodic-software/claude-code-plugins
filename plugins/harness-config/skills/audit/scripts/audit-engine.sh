#!/usr/bin/env bash
# Exit codes:
#   0  no error-severity finding
#   1  at least one error-severity finding
#   2  fatal (jq missing, no readable project settings, bad arguments)
# shellcheck disable=SC2016

set -uo pipefail

jqs() { jq "$@" 2>/dev/null | tr -d '\r'; }

read_fields() {
  local -n _rf_out="$1"
  local _rf_x
  _rf_out=()
  while IFS= read -r -d '' _rf_x; do
    _rf_x="${_rf_x//$'\r'/}"
    while [[ "$_rf_x" == *$'\n' ]]; do _rf_x="${_rf_x%$'\n'}"; done
    _rf_out+=("$_rf_x")
  done
}
FIELDS_JQ='def f(g): first((try g catch empty), "") | tostring; def fields: map(. + "\u0000") | add;'

usage() {
  cat <<'EOF'
audit-engine.sh — decide every deterministic audit row and emit the result.

Usage:
  audit-engine.sh [--json | --table] [--out <findings.json>] [--docs-dir <dir>]
                  [--debug-log <file>] [--user-suppressions <file>] [--help]
  audit-engine.sh anchor --excerpt <text> | --excerpt-file <file>
  audit-engine.sh finding-id --check <id> --claim <claim> | --claim-file <file> --site <surface> <anchor> [--site ...]

  --json        emit the full engine document on stdout (default)
  --table       emit a human-readable summary instead
  --out <file>  also write the findings rows, in the audit-pass identity shape, to <file>
  --docs-dir    a directory holding verbatim docs pages (<slug>.md) fetched this run;
                a page found there is read instead of fetched
  --debug-log   a debug log to read the skill-listing measurement from, ahead of the
                documented locations
  --user-suppressions
                the file the audit_pass_suppressions_file userConfig option names, the
                suppression record's userConfig layer; empty or an unsubstituted
                ${user_config.*} placeholder means the option is unset
  --excerpt-file, --claim-file
                read the value from a file, so text quoted from an audited file is never
                typed into a command; line breaks at its end are dropped

Exit: 0 no error-severity finding; 1 at least one; 2 fatal.
EOF
}

sha256_hex() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -c1-64
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | cut -c1-64
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 | sed 's/.*= *//'
  else
    return 1
  fi
}

US=$'\x1f'

HASH_FILE="$(mktemp 2>/dev/null)" || HASH_FILE=""
if [[ -z "$HASH_FILE" ]]; then
  echo "ERROR: could not create a temp file for hashing" >&2
  exit 2
fi
trap 'rm -f "$HASH_FILE"' EXIT

sha256_to() {
  local _digest=""
  printf '%s' "$2" >"$HASH_FILE" || return 1
  if command -v sha256sum >/dev/null 2>&1; then
    _digest="$(sha256sum <"$HASH_FILE")"
  elif command -v shasum >/dev/null 2>&1; then
    _digest="$(shasum -a 256 <"$HASH_FILE")"
  elif command -v openssl >/dev/null 2>&1; then
    _digest="$(openssl dgst -sha256 <"$HASH_FILE")"
    _digest="${_digest##*= }"
  fi
  printf -v "$1" '%s' "${_digest:0:64}"
}

ANCHOR_SENTINEL=6e340b9c

anchor_to() {
  local line norm="" breaks="" e
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//[[:space:]]/ }"
    while [[ "$line" == *"  "* ]]; do line="${line//  / }"; done
    line="${line% }"
    if [[ -n "$line" ]]; then
      norm+="$breaks$line"
      breaks=""
    fi
    breaks+=$'\n'
  done <<<"$2"
  sha256_to e "$norm"
  printf -v "$1" 'e:%s:%s' "${e:0:12}" "$ANCHOR_SENTINEL"
}

finding_id_to() {
  local out="$1" check="$2" claim="$3"
  shift 3
  local pairs=() s a sorted line h
  while [[ $# -ge 2 ]]; do
    s="$1"
    a="$2"
    shift 2
    pairs+=("$s$US$a")
  done
  local joined="$check$US$claim"
  if [[ ${#pairs[@]} -eq 1 && "${pairs[0]}" != *$'\n'* ]]; then
    [[ -n "${pairs[0]}" ]] && joined+="$US${pairs[0]}"
  else
    sorted="$(printf '%s\n' "${pairs[@]}" | LC_ALL=C sort)"
    while IFS= read -r line; do
      [[ -n "$line" ]] && joined+="$US$line"
    done <<<"$sorted"
  fi
  sha256_to h "$joined"
  printf -v "$out" '%s' "${h:0:16}"
}

if [[ "${1:-}" == "anchor" ]]; then
  shift
  ex=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --excerpt)
        ex="$2"
        shift 2
        ;;
      --excerpt-file)
        ex="$(<"$2")" || exit 2
        shift 2
        ;;
      *)
        echo "ERROR: unknown argument: $1" >&2
        exit 2
        ;;
    esac
  done
  [[ -n "$ex" ]] || {
    echo "ERROR: --excerpt or --excerpt-file required, and not empty" >&2
    exit 2
  }
  anchor_to ex "$ex"
  printf '%s\n' "$ex"
  exit 0
fi

if [[ "${1:-}" == "finding-id" ]]; then
  shift
  check="" claim=""
  sites=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --check)
        check="$2"
        shift 2
        ;;
      --claim)
        claim="$2"
        shift 2
        ;;
      --claim-file)
        claim="$(<"$2")" || exit 2
        shift 2
        ;;
      --site)
        sites+=("$2" "$3")
        shift 3
        ;;
      *)
        echo "ERROR: unknown argument: $1" >&2
        exit 2
        ;;
    esac
  done
  [[ -n "$check" && -n "$claim" && ${#sites[@]} -ge 2 ]] || {
    echo "ERROR: --check, --claim or --claim-file, and at least one --site are required" >&2
    exit 2
  }
  finding_id_to fid "$check" "$claim" "${sites[@]}"
  printf '%s\n' "$fid"
  exit 0
fi

MODE=json
OUT=""
DOCS_DIR=""
DEBUG_LOG_ARG=""
USER_SUPPRESSIONS_ARG=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --json)
      MODE=json
      shift
      ;;
    --table)
      MODE=table
      shift
      ;;
    --out)
      OUT="${2:-}"
      [[ -n "$OUT" ]] || {
        echo "ERROR: --out needs a path" >&2
        exit 2
      }
      shift 2
      ;;
    --docs-dir)
      DOCS_DIR="${2:-}"
      shift 2
      ;;
    --debug-log)
      DEBUG_LOG_ARG="${2:-}"
      shift 2
      ;;
    --user-suppressions)
      USER_SUPPRESSIONS_ARG="${2:-}"
      shift $(($# > 1 ? 2 : 1))
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: jq required (install with: winget install jqlang.jq | apt install jq | brew install jq)" >&2
  exit 2
fi
if ! printf '' | sha256_hex >/dev/null 2>&1; then
  echo "ERROR: no SHA-256 tool found (sha256sum, shasum or openssl)" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"

RESOLVE_SCOPES_LIB="$PLUGIN_ROOT/lib/resolve-scopes.sh"
if [[ ! -r "$RESOLVE_SCOPES_LIB" ]]; then
  echo "ERROR: cannot read $RESOLVE_SCOPES_LIB; the plugin's shared scope-resolution library is missing" >&2
  exit 2
fi
# shellcheck source=plugins/harness-config/lib/resolve-scopes.sh
source "$RESOLVE_SCOPES_LIB"
PRINTABLE_LIB="$PLUGIN_ROOT/lib/printable.sh"
if [[ ! -r "$PRINTABLE_LIB" ]]; then
  echo "ERROR: cannot read $PRINTABLE_LIB; the plugin's shared printable-text library is missing" >&2
  exit 2
fi
# shellcheck source=plugins/harness-config/lib/printable.sh
source "$PRINTABLE_LIB"

FETCH_DOCS="$PLUGIN_ROOT/scripts/fetch-docs.sh"
if [[ ! -r "$FETCH_DOCS" ]]; then
  echo "ERROR: cannot read $FETCH_DOCS; the plugin's shared docs fetcher is missing" >&2
  exit 2
fi

PROJECT_ROOT=""
scopes::project_root_to PROJECT_ROOT "${SETTINGS_AUDIT_ENGINE_FIXTURE_DIR:-}"
PROJECT_ROOT="${PROJECT_ROOT//\\//}"
PROJECT_ROOT="${PROJECT_ROOT%/}"

USER_DIR=""
scopes::user_dir_to USER_DIR "${SETTINGS_AUDIT_ENGINE_USER_DIR:-}"

INSTALLED_JSON=""
scopes::installed_registry_to INSTALLED_JSON "${SETTINGS_AUDIT_ENGINE_INSTALLED_JSON:-}" "$USER_DIR"

BASELINE_FILE="${SETTINGS_AUDIT_ENGINE_BASELINE_FILE:-$PLUGIN_ROOT/skills/audit/reference/required-permissions.md}"
KNOWN_ISSUES_FILE="${SETTINGS_AUDIT_ENGINE_KNOWN_ISSUES_FILE:-$PLUGIN_ROOT/skills/audit/reference/known-issues.md}"
CR_FILE="${SETTINGS_AUDIT_ENGINE_CONSENT_RECEIPTS_FILE:-$PLUGIN_ROOT/skills/audit/reference/consent-receipts.json}"

SETTINGS="$PROJECT_ROOT/.claude/settings.json"
LOCAL="$PROJECT_ROOT/.claude/settings.local.json"
MCP="$PROJECT_ROOT/.mcp.json"
USER_SETTINGS=""
[[ -n "$USER_DIR" ]] && USER_SETTINGS="$USER_DIR/settings.json"

SURF_SETTINGS=".claude/settings.json"
SURF_LOCAL=".claude/settings.local.json"
SURF_MCP=".mcp.json"
SURF_USER="user:settings.json"

ERROR_COUNT=0
declare -A SUPPRESS_REASON=()
declare -A SUPPRESS_DATE=()
declare -A SUPPRESS_LAYER=()
declare -A SUPPRESS_SOURCE=()
PERSONAL_ONLY=()
MALFORMED=()
SUPPRESSION_ENTRIES=()

REC=()
REC_WIDTH=14

progress() {
  [[ "${SETTINGS_AUDIT_ENGINE_PROGRESS:-1}" == "0" ]] && return 0
  printf 'audit-engine: %s %s (%ss)\n' "$1" "$2" "$SECONDS" >&2
}

row() {
  local cat="$1" slug="$2" status="$3" sev="$4" surface="$5" claim="$6" detail="$7" excerpt="${8:--}"
  local check="harness-config/audit/$cat/$slug" anchor="" fid=""
  if [[ "$status" != "finding" ]]; then
    REC+=(row "$cat" "$check" "$status" "$sev" "$surface" "$claim" "$detail" "" "" "" "" "" "")
    return 0
  fi
  if [[ "$excerpt" == "-" ]]; then
    anchor="s:"
  else
    anchor_to anchor "$excerpt"
  fi
  finding_id_to fid "$check" "$claim" "$surface" "$anchor"
  if [[ -n "${SUPPRESS_REASON[$fid]:-}" ]]; then
    REC+=(suppressed "$cat" "$check" suppressed "$sev" "$surface" "$claim" "$detail" "$anchor" "$fid"
      "${SUPPRESS_REASON[$fid]}" "${SUPPRESS_DATE[$fid]}" "${SUPPRESS_LAYER[$fid]}" "${SUPPRESS_SOURCE[$fid]}")
    return 0
  fi
  [[ "$sev" == "error" ]] && ERROR_COUNT=$((ERROR_COUNT + 1))
  REC+=(finding "$cat" "$check" "$status" "$sev" "$surface" "$claim" "$detail" "$anchor" "$fid" "" "" "" "")
}

SCOPE_ROWS=()
declare -A SCOPE_STATE=()
probe_scope() {
  local label="$1" path="$2" state
  if [[ ! -f "$path" ]]; then
    state=absent
  elif ! : 2>/dev/null <"$path"; then
    state=unreadable
  elif ! tr -d '\r' <"$path" | jq empty 2>/dev/null; then
    state=invalid
  else
    state=ok
  fi
  SCOPE_STATE[$label]="$state"
  SCOPE_ROWS+=("$label" "$path" "$state")
}
probe_scope project "$SETTINGS"
probe_scope local "$LOCAL"
probe_scope mcp "$MCP"
[[ -n "$USER_SETTINGS" ]] && probe_scope user "$USER_SETTINGS"
if [[ -n "$USER_DIR" ]] && ! [[ -f "$LOCAL" && "$LOCAL" -ef "$USER_DIR/settings.local.json" ]]; then
  probe_scope user-local "$USER_DIR/settings.local.json"
fi

if [[ "${SCOPE_STATE[project]}" == "absent" ]]; then
  echo "ERROR: no project settings at $SETTINGS" >&2
  exit 2
fi

SCOPES_JSON="$(jq -cn '$ARGS.positional as $a | [range(0; $a | length; 3) | {label: $a[.], path: $a[. + 1], state: $a[. + 2]}]' --args "${SCOPE_ROWS[@]}")"

jqf() {
  local f="$1"
  shift
  tr -d '\r' <"$f" | MSYS2_ARG_CONV_EXCL='*' jqs "$@"
}

JQ_LF=()
case "${OSTYPE:-}" in
  msys* | cygwin*) JQ_LF=(-b) ;;
  *) ;;
esac
ejq() { MSYS2_ARG_CONV_EXCL='*' jq ${JQ_LF[@]+"${JQ_LF[@]}"} "$@" 2>/dev/null; }

mcp_command_on_network() {
  scopes::network_path "$1" "$PWD" && return 0
  scopes::network_path "./$1" "$PROJECT_ROOT" && return 0
  [[ "$1" == *..\\* ]] && scopes::network_path "$1" /
}

windows_shim_on_path() {
  local ext
  case "${OSTYPE:-}" in
    msys* | cygwin*) ;;
    *) return 1 ;;
  esac
  for ext in cmd bat exe; do
    command -v "$1.$ext" >/dev/null 2>&1 && return 0
  done
  return 1
}

E_DEFS='
def obj: if type == "object" then . else {} end;
def mk: split("@") | last // "";
def disp: gsub("[[:cntrl:]]"; "?");
def scopes: [{label: "user", surface: $su, s: .user}, {label: "project", surface: $sp, s: .project}, {label: "local", surface: $sl, s: .local}]
  | map(select(.s != null) | {label, surface, e: (.s | obj | .enabledPlugins | obj)});
def enabled: [(reduce scopes[] as $x ({}; . + $x.e)) | to_entries[] | select(.value == true) | .key] | sort;
def holder($S; $k): [range(0; $S | length) | select($S[.].e | has($k))] | last;
def depkey($k):
  if type == "string" then (if index("@") then . else . + "@" + ($k | mk) end)
  elif type == "object" and (.name | type) == "string" then .name + "@" + ((.marketplace | select(type == "string")) // ($k | mk))
  else null end;
def emit: map(@base64 | if . == "" then "-" else . end) | join(" ");
'
E_ARGS=(--arg su "$SURF_USER" --arg sp "$SURF_SETTINGS" --arg sl "$SURF_LOCAL")

e_scope() {
  local j=""
  [[ "$1" -eq 1 ]] && j="$(jqf "$2" -c '.')"
  printf '%s\n' "${j:-null}"
}

case "${SCOPE_STATE[project]}" in
  unreadable)
    row A settings-readable not-inspectable none "$SURF_SETTINGS" scope-unreadable "present but unreadable (sandbox denyRead or filesystem permissions); no row about this file is decidable" -
    ;;
  invalid)
    row A settings-valid-json finding error "$SURF_SETTINGS" invalid-json "settings.json is not valid JSON; every other row about it is undecidable" -
    ;;
  *) ;;
esac
case "${SCOPE_STATE[local]}" in
  unreadable) row A local-readable not-inspectable none "$SURF_LOCAL" scope-unreadable "present but unreadable; reported as not inspectable, never as clean" - ;;
  invalid) row A local-valid-json finding error "$SURF_LOCAL" invalid-json "settings.local.json is not valid JSON" - ;;
  *) ;;
esac
case "${SCOPE_STATE[mcp]}" in
  unreadable) row C mcp-readable not-inspectable none "$SURF_MCP" scope-unreadable "present but unreadable" - ;;
  invalid) row C mcp-valid-json finding error "$SURF_MCP" invalid-json ".mcp.json is not valid JSON" - ;;
  *) ;;
esac

PROJECT_OK=0
[[ "${SCOPE_STATE[project]}" == "ok" ]] && PROJECT_OK=1
LOCAL_OK=0
[[ "${SCOPE_STATE[local]}" == "ok" ]] && LOCAL_OK=1
USER_OK=0
[[ -n "$USER_SETTINGS" && "${SCOPE_STATE[user]:-absent}" == "ok" ]] && USER_OK=1
MCP_OK=0
[[ "${SCOPE_STATE[mcp]}" == "ok" ]] && MCP_OK=1

declare -A FACT=()
FACT_NAMES=(has_mcp has_hooks local_deny broad_allow allow_commit allow_fetch allow_stash
  has_denied has_match has_effort effort has_fallback fb_raw fb_dedup
  has_avail avail_mix avail_len enforce has_deep deep)
FACT_JQ="$FIELDS_JQ"'
  def allow: (.permissions.allow // [])[];
  def allows($w): [allow | select(startswith("Bash(" + $w))] | length > 0;
  def when($k; g): if has($k) then g else empty end;
  [f(has("mcpServers")), f(has("hooks")), f((.permissions.deny // []) | length),
   f([allow | select(. == "Bash(git *)" or . == "Bash(git:*)")] | join("\n")),
   f(allows("git commit")), f(allows("git fetch")), f(allows("git stash")),
   f(has("deniedModels")), f(has("availableModelsMatch")),
   f(has("effortLevel")), f(when("effortLevel"; .effortLevel | tostring)),
   f(has("fallbackModel")),
   f(when("fallbackModel"; .fallbackModel | if type=="array" then length else 1 end)),
   f(when("fallbackModel"; .fallbackModel | if type=="array" then (reduce .[] as $m ([]; if index($m) then . else . + [$m] end) | length) else 1 end)),
   f(has("availableModels")),
   f(when("availableModels"; .availableModels | if type=="array" then . else [] end | map(tostring) | . as $l | [ $l[] | select(test("^(opus|sonnet|haiku|fable)$")) ] as $fams | [ $fams[] | . as $f | select(any($l[]; . != $f and (ascii_downcase | contains($f)))) ] | join(","))),
   f(when("availableModels"; .availableModels | if type=="array" then length else 0 end)),
   f(if has("enforceAvailableModels") then (.enforceAvailableModels|tostring) else "" end),
   f(has("disableDeepLinkRegistration")),
   f(when("disableDeepLinkRegistration"; .disableDeepLinkRegistration | tostring))] | fields'
load_facts() {
  local file="$1" i=0 name k vals=()
  read_fields vals < <(tr -d '\r' <"$file" | ejq -j "$FACT_JQ")
  for name in "${FACT_NAMES[@]}"; do
    k="$file:$name"
    FACT[$k]="${vals[i]:-}"
    i=$((i + 1))
  done
}
[[ $PROJECT_OK -eq 1 ]] && load_facts "$SETTINGS"
[[ $LOCAL_OK -eq 1 ]] && load_facts "$LOCAL"
[[ $USER_OK -eq 1 ]] && load_facts "$USER_SETTINGS"

YAML_SUBSET="$PLUGIN_ROOT/lib/yaml-subset.awk"
if [[ ! -r "$YAML_SUBSET" ]]; then
  echo "ERROR: cannot read $YAML_SUBSET; the plugin's shared YAML parser is missing" >&2
  exit 2
fi

SUPPRESSION_LAYERS=()
note_layer() {
  SUPPRESSION_LAYERS+=("$1"$'\t'"$2"$'\t'"$3")
}

CONVENTION_HOME="docs/conventions"
home_rc=0
home_out="$(bash "$PLUGIN_ROOT/lib/resolve-convention-home.sh" --root "$PROJECT_ROOT" 2>/dev/null)" || home_rc=$?
if [[ $home_rc -eq 0 && -n "$home_out" ]]; then
  CONVENTION_HOME="$home_out"
elif [[ $home_rc -eq 2 || $home_rc -eq 3 ]]; then
  note_layer home "AGENTS.md or CLAUDE.md" "convention-home pointer unusable (resolve-convention-home.sh exit $home_rc); docs/conventions read"
fi
TEAM_RECORD="$CONVENTION_HOME/harness-config.yaml"
MAX_DAYS_SET=""

parse_suppressions_yaml() {
  awk -F'\t' '
    BEGIN { RS_SEP = "\x1e"; US_SEP = "\x1f"; n = 0 }
    index($1, "suppressions.") != 1 { next }
    {
      p = substr($1, 14); v = substr($0, length($1) + 2); gsub(/\t/, " ", v)
      id = p; sub(/\..*$/, "", id); rest = (p == id) ? "" : substr(p, length(id) + 2)
      if (!(id in seen)) { seen[id] = 1; order[++n] = id }
      if (rest == "check" || rest == "claim" || rest == "reason" || rest == "date") { f[id, rest] = v; next }
      if (rest ~ /^sites\.[0-9]+\.surface$/ || rest ~ /^sites\.[0-9]+\.anchor\/v1$/) {
        i = rest; sub(/^sites\./, "", i); k = i; sub(/\..*$/, "", i); sub(/^[0-9]+\./, "", k); i += 0
        if (i + 1 > ns[id]) ns[id] = i + 1
        s[id, i, k] = v
      }
    }
    END {
      for (j = 1; j <= n; j++) {
        id = order[j]; sites = ""
        for (i = 0; i < ns[id]; i++) {
          if (s[id, i, "surface"] == "" && s[id, i, "anchor/v1"] == "") continue
          sites = sites (sites == "" ? "" : RS_SEP) s[id, i, "surface"] US_SEP s[id, i, "anchor/v1"]
        }
        printf "%s\t%s\t%s\t%s\t%s\t%s\n", id, f[id, "check"], f[id, "claim"], sites, f[id, "reason"], f[id, "date"]
      }
    }'
}

parse_suppressions() {
  awk '
    BEGIN { infence = 0; inblock = 0; id = ""; RS_SEP = "\x1e"; US_SEP = "\x1f" }
    function strip(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); if (s ~ /^".*"$/) { s = substr(s, 2, length(s) - 2) } else if (s ~ /^\x27.*\x27$/) { s = substr(s, 2, length(s) - 2) } return s }
    function flush() { if (id != "") { printf "%s\t%s\t%s\t%s\t%s\t%s\n", id, check, claim, sites, reason, date } id = ""; check = ""; claim = ""; sites = ""; reason = ""; date = ""; cur_surface = ""; cur_anchor = "" }
    function flush_site() { if (cur_surface != "" || cur_anchor != "") { sites = sites (sites == "" ? "" : RS_SEP) cur_surface US_SEP cur_anchor } cur_surface = ""; cur_anchor = "" }
    /^```/ { if (infence) { flush_site(); flush(); infence = 0; inblock = 0 } else { infence = 1 } next }
    !infence { next }
    /^suppressions:/ { inblock = 1; next }
    !inblock { next }
    /^  [^ ][^:]*:[ \t]*$/ { flush_site(); flush(); id = $0; sub(/^  /, "", id); sub(/:[ \t]*$/, "", id); id = strip(id); next }
    /^    check:/ { v = $0; sub(/^    check:/, "", v); check = strip(v); next }
    /^    claim:/ { v = $0; sub(/^    claim:/, "", v); claim = strip(v); next }
    /^    reason:/ { v = $0; sub(/^    reason:/, "", v); reason = strip(v); next }
    /^    date:/ { v = $0; sub(/^    date:/, "", v); date = strip(v); next }
    /^    sites:/ { next }
    /^      - surface:/ { flush_site(); v = $0; sub(/^      - surface:/, "", v); cur_surface = strip(v); next }
    /^        anchor\/v1:/ { v = $0; sub(/^        anchor\/v1:/, "", v); cur_anchor = strip(v); next }
    END { flush_site(); flush() }
  ' "$1" 2>/dev/null | tr -d '\r'
}

declare -A TEAM_IDS=()
load_suppression_entries() {
  local layer="$1" source="$2" id check claim sites reason date rec_id
  while IFS=$'\t' read -r id check claim sites reason date; do
    [[ -n "$id" ]] || continue
    if [[ -z "$check" || -z "$claim" || -z "$sites" || -z "$reason" || -z "$date" ]]; then
      MALFORMED+=("$layer:$id missing a required key (check, claim, sites, reason, date)")
      continue
    fi
    local pairs=() site surface anchor
    IFS=$'\x1e' read -r -a sitelist <<<"$sites"
    for site in "${sitelist[@]}"; do
      surface="${site%%$'\x1f'*}"
      anchor="${site#*$'\x1f'}"
      pairs+=("$surface" "$anchor")
    done
    finding_id_to rec_id "$check" "$claim" "${pairs[@]}"
    if [[ "$rec_id" != "$id" ]]; then
      MALFORMED+=("$layer:$id constituents hash to $rec_id, not to the key")
      continue
    fi
    SUPPRESSION_ENTRIES+=("$layer$US$source$US$id$US$check$US$claim$US$reason$US$date")
    case "$layer" in
      team)
        TEAM_IDS[$id]=1
        SUPPRESS_REASON[$id]="$reason"
        SUPPRESS_DATE[$id]="$date"
        SUPPRESS_LAYER[$id]="$layer"
        SUPPRESS_SOURCE[$id]="$source"
        ;;
      *)
        if [[ -z "${TEAM_IDS[$id]:-}" ]]; then
          PERSONAL_ONLY+=("$layer:$id ($check, $claim) personal-only, not applied")
        fi
        ;;
    esac
  done
}

load_markdown_layer() {
  if [[ -f "$3" ]]; then
    note_layer "$1" "$2" "${4:-read}"
    load_suppression_entries "$1" "$2" < <(parse_suppressions "$3")
  else
    note_layer "$1" "$2" absent
  fi
}

if [[ -f "$PROJECT_ROOT/$TEAM_RECORD" ]]; then
  if team_records="$(LC_ALL=C awk -v STRICT=1 -f "$YAML_SUBSET" "$PROJECT_ROOT/$TEAM_RECORD" 2>/dev/null)"; then
    note_layer team "$TEAM_RECORD" read
    load_suppression_entries team "$TEAM_RECORD" < <(parse_suppressions_yaml <<<"$team_records")
    MAX_DAYS_SET="$(awk -F'\t' '$1 == "exceptions.max_days" { print substr($0, length($1) + 2) }' <<<"$team_records")"
  else
    team_error="$(awk -F'\t' '$1 == "error" { m = "line " $2 ": " $3 } END { print m }' <<<"$team_records")"
    team_error="${team_error//[[:cntrl:]]/?}"
    note_layer team "$TEAM_RECORD" "dropped: does not parse (${team_error:-no parser message})"
    MALFORMED+=("team:$TEAM_RECORD does not parse (${team_error:-no parser message}); no team entry applies")
  fi
else
  note_layer team "$TEAM_RECORD" absent
fi
USER_RECORD="$USER_SUPPRESSIONS_ARG"
[[ "$USER_RECORD" == '${user_config.'* ]] && USER_RECORD=""
if [[ -n "$USER_RECORD" ]]; then
  load_markdown_layer userConfig "userConfig:audit_pass_suppressions_file" "$USER_RECORD"
else
  note_layer userConfig "userConfig:audit_pass_suppressions_file" unset
fi
PERSONAL_RECORD="$CONVENTION_HOME/audit-pass.local.md"
load_markdown_layer personal "$PERSONAL_RECORD" "$PROJECT_ROOT/$PERSONAL_RECORD"

DOCS_TMP="$(mktemp -d 2>/dev/null)"
if [[ -z "$DOCS_TMP" || ! -d "$DOCS_TMP" ]]; then
  echo "ERROR: could not create a temp directory for the docs pages" >&2
  exit 2
fi
trap 'rm -rf "$DOCS_TMP"; rm -f "$HASH_FILE"' EXIT

DOCS_INDEX_URL="${FETCH_DOCS_INDEX_URL:-https://code.claude.com/docs/llms.txt}"
DOC_CNTRL='\000-\010\013-\037\177'

DOCS_MANIFEST="$DOCS_TMP/manifest.json"
fetch_pages() {
  local manifest="$1"
  shift
  if ! FETCH_DOCS_CLAUDE_BIN='' bash "$FETCH_DOCS" --out "$DOCS_TMP/fetch" --manifest "$manifest" --index-url "$DOCS_INDEX_URL" --cache --max-age 0 "$@" >/dev/null; then
    echo "ERROR: $FETCH_DOCS failed; the docs pages could not be requested" >&2
    exit 2
  fi
}
unsupplied() {
  local s
  for s in "$@"; do
    [[ -n "$DOCS_DIR" && -s "$DOCS_DIR/$s.md" ]] || printf '%s\n' "$s"
  done
}
MODS_SLUG="plugins/mods/overview"
mapfile -t DOCS_WANT < <(unsupplied settings-reference env-vars "$MODS_SLUG")
DOCS_INDEX_JSON="$(jq -cn --arg url "$DOCS_INDEX_URL" \
  '{url:$url,source:"",bytes:0,state:"not-needed",reason:"",sha256:null,content_type:null,lines:0,retrieved:null}')"
progress docs "upstream pages"
if [[ ${#DOCS_WANT[@]} -gt 0 ]]; then
  fetch_pages "$DOCS_MANIFEST" "${DOCS_WANT[@]}"
  DOCS_INDEX_JSON="$(jq -c --arg url "$DOCS_INDEX_URL" \
    '.index | {url:$url,source:(.source // ""),bytes,state,reason:(.reason // ""),sha256,content_type,lines,retrieved}' "$DOCS_MANIFEST")"
fi

declare -A PAGE_FILE=()
DOCS_PAGES_JSON='[]'
acquire_page() {
  local slug="$1" manifest="${2:-$DOCS_MANIFEST}" rec raw=""
  if [[ -n "$DOCS_DIR" && -s "$DOCS_DIR/$slug.md" ]]; then
    raw="$DOCS_DIR/$slug.md"
    rec="$(jq -cn --arg s "$slug" --arg l "$raw" --argjson b "$(wc -c <"$raw")" --argjson n "$(awk 'END { print NR }' "$raw")" \
      --arg h "$(sha256_hex <"$raw")" \
      '{slug:$s,url_or_path:$l,source:"docs-dir",bytes:$b,state:"read",reason:"",sha256:$h,content_type:null,lines:$n,retrieved:null}')"
  else
    rec="$(jq -c --arg s "$slug" '(first(.pages[] | select(.slug == $s)) // {}) as $p
      | {slug:$s,url_or_path:($p.url // ""),source:($p.source // ""),bytes:($p.bytes // 0),state:($p.state // "unread"),
         reason:($p.reason // ""),sha256:$p.sha256,content_type:$p.content_type,lines:($p.lines // 0),retrieved:$p.retrieved}' "$manifest")"
    [[ "$(jq -r '.state' <<<"$rec")" == read ]] && raw="$DOCS_TMP/fetch/$slug.md"
  fi
  if [[ -n "$raw" ]]; then
    [[ "$slug" != */* ]] || mkdir -p "$DOCS_TMP/${slug%/*}"
    tr -d "$DOC_CNTRL" <"$raw" >"$DOCS_TMP/$slug.md"
    PAGE_FILE[$slug]="$DOCS_TMP/$slug.md"
  fi
  rec="${rec%$'\r'}"
  if [[ "$DOCS_PAGES_JSON" == '[]' ]]; then
    DOCS_PAGES_JSON="[$rec]"
  else
    DOCS_PAGES_JSON="${DOCS_PAGES_JSON%]},$rec]"
  fi
}
acquire_page settings-reference
acquire_page env-vars
acquire_page "$MODS_SLUG"
SR="${PAGE_FILE["settings-reference"]:-}"
EV="${PAGE_FILE["env-vars"]:-}"

MP="${PAGE_FILE["$MODS_SLUG"]:-}"
MODS_SRC="$(jq -r --arg s "$MODS_SLUG" --arg today "$(date -u +%Y-%m-%d)" \
  'first(.[] | select(.slug == $s)) | "\(.url_or_path), fetched \(.retrieved // $today | .[0:10])"' <<<"$DOCS_PAGES_JSON")"
mods_quote() {
  [[ -n "$MP" ]] || return 0
  local q
  q="$(awk 'BEGIN { n = ARGC - 2; ARGC = 2 }
    FNR == 1 { for (i = 1; i <= n; i++) needle[i] = ARGV[i + 1] }
    { for (i = 1; i <= n; i++) if (index($0, needle[i]) == 0) next; sub(/^[ \t]+/, ""); print; exit }' "$MP" "$@")"
  [[ -n "$q" ]] && printf 'the mods overview (%s) says: "%s"' "$MODS_SRC" "$q"
}

if [[ -n "${SETTINGS_AUDIT_ENGINE_CLAUDE_BIN+x}" ]]; then
  CLAUDE_BIN="$SETTINGS_AUDIT_ENGINE_CLAUDE_BIN"
else
  CLAUDE_BIN="$(command -v claude 2>/dev/null || true)"
  [[ -n "$CLAUDE_BIN" ]] && CLAUDE_BIN="$(readlink -f "$CLAUDE_BIN" 2>/dev/null || printf '%s' "$CLAUDE_BIN")" # portability-ok: a readlink without -f falls back to the unresolved path
fi
CLAUDE_RAW=""
CLAUDE_VERSION=""
if [[ -n "$CLAUDE_BIN" && -f "$CLAUDE_BIN" ]]; then
  if command -v timeout >/dev/null 2>&1; then
    CLAUDE_RAW="$(timeout 30 "$CLAUDE_BIN" --version 2>/dev/null </dev/null | head -n 1)"
  else
    CLAUDE_RAW="$("$CLAUDE_BIN" --version 2>/dev/null </dev/null | head -n 1)"
  fi
  CLAUDE_RAW="$(tr -d '[:cntrl:]' <<<"$CLAUDE_RAW")"
  [[ "$CLAUDE_RAW" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]] && CLAUDE_VERSION="${BASH_REMATCH[1]}"
fi

version_lt() {
  local IFS=. i
  local -a a b
  read -r -a a <<<"$1"
  read -r -a b <<<"$2"
  for i in 0 1 2; do
    ((10#${a[i]:-0} < 10#${b[i]:-0})) && return 0
    ((10#${a[i]:-0} > 10#${b[i]:-0})) && return 1
  done
  return 1
}

declare -A SR_KEY=()
declare -A SR_DEPRECATED=()
declare -A SR_REQUIRES=()
declare -A SR_BODY=()
declare -A TYPE_KEYS=()
declare -A NESTED_PARENT=()
if [[ -n "$SR" ]]; then
  while IFS=$'\t' read -r k dep req typ body; do
    [[ -n "$k" ]] || continue
    SR_KEY[$k]=1
    [[ "$dep" != "-" ]] && SR_DEPRECATED[$k]="$dep"
    [[ "$req" != "-" ]] && SR_REQUIRES[$k]="$req"
    if [[ -z "${SR_BODY[$k]+x}" ]]; then
      body="${body#$'\001'}"
      SR_BODY[$k]="${body//$'\001'/$'\n'}"
      if [[ "$typ" == "* **Type**: object with "* ]]; then
        while [[ "$typ" =~ \`([A-Za-z_][A-Za-z0-9_]*)\`(.*) ]]; do
          TYPE_KEYS["$k.${BASH_REMATCH[1]}"]=1
          typ="${BASH_REMATCH[2]}"
        done
      fi
    fi
  done < <(awk '
    function flush() { if (key != "") printf "%s\t%s\t%s\t%s\t%s\n", key, (dep == "" ? "-" : dep), (req == "" ? "-" : req), (typ == "" ? "-" : typ), body; key = "" }
    /^[[:space:]]*```/ { fence = !fence; if (key != "") body = body $0 "\001"; next }
    fence { if (key != "") body = body $0 "\001"; next }
    /^(#|##|###|####) / {
      flush()
      if ($0 ~ /^### `[^`]+`$/) { key = $0; sub(/^### `/, "", key); sub(/`$/, "", key); dep = ""; req = ""; typ = ""; body = "\001" }
      warn = 0
      next
    }
    key == "" { next }
    !/^>/ { warn = 0 }
    /^>[[:space:]]*\[!WARNING\]/ { warn = 1 }
    dep == "" && (/^[[:space:]]*(\*\*|_)?Deprecated/ || (warn && /^>[[:space:]]*(\*\*|_)?Deprecated/)) { dep = $0; sub(/^[[:space:]]*(>[[:space:]]*)?/, "", dep); gsub(/\t/, " ", dep) }
    typ == "" && /^\* \*\*Type\*\*:/ { typ = $0; gsub(/\t/, " ", typ) }
    req == "" && match($0, /Requires Claude Code v[0-9]+\.[0-9]+\.[0-9]+/) { req = substr($0, RSTART + 22, RLENGTH - 22) }
    { body = body $0 "\001" }
    END { flush() }
  ' "$SR")
fi

sr_section() {
  printf '%s' "${SR_BODY[$1]:-}"
}

type_values() {
  sr_section "$1" | awk '
    mode == "list" {
      if ($0 ~ /^[[:space:]]+\* `"[^"]*"`/) { v = $0; sub(/^[[:space:]]+\* `"/, "", v); sub(/"`.*$/, "", v); vals = vals v "\n"; next }
      if ($0 ~ /^[[:space:]]+\* /) vals = ""
      exit
    }
    /^\* \*\*Type\*\*:/ {
      if ($0 ~ /string, one of:[[:space:]]*$/) { mode = "list"; next }
      if (match($0, /the string `"[^"]*"`/)) vals = substr($0, RSTART + 13, RLENGTH - 15) "\n"
      exit
    }
    END { printf "%s", vals }
  '
}

for k in "${!SR_KEY[@]}" "${!TYPE_KEYS[@]}"; do
  while [[ "$k" == *.* ]]; do
    k="${k%.*}"
    NESTED_PARENT[$k]=1
  done
done

SR_UNREAD_WHY="settings-reference was not read this run"
if [[ -n "$SR" && (-z "${SR_KEY[permissions]:-}" || -z "${SR_KEY[enabledPlugins]:-}") ]]; then
  SR=""
  SR_UNREAD_WHY="settings-reference was read but has no heading for permissions or enabledPlugins, so it did not parse"
  DOCS_PAGES_JSON="$(jq -c 'map(if .slug == "settings-reference" then .state = "unparsed" | .reason = "no-key-headings" else . end)' <<<"$DOCS_PAGES_JSON")"
fi

LINKED_PAGES=(hooks)
for f in "$SETTINGS:$PROJECT_OK" "$LOCAL:$LOCAL_OK" "$USER_SETTINGS:$USER_OK"; do
  if [[ "${f##*:}" == 1 && "$(jqf "${f%:*}" -r 'has("fallbackModel")')" == "true" ]]; then
    LINKED_PAGES+=(model-config)
    break
  fi
done
linked=()
if [[ -n "$SR" ]]; then
  for slug in "${LINKED_PAGES[@]}"; do
    grep -qE "\]\((https://[^/)]+)?/docs/(en/)?$slug(\.md)?[#)]" "$SR" && linked+=("$slug")
  done
fi
if [[ ${#linked[@]} -gt 0 ]]; then
  LINKED_MANIFEST="$DOCS_TMP/manifest-linked.json"
  mapfile -t linked_fetch < <(unsupplied "${linked[@]}")
  [[ ${#linked_fetch[@]} -gt 0 ]] && fetch_pages "$LINKED_MANIFEST" "${linked_fetch[@]}"
  for slug in "${linked[@]}"; do acquire_page "$slug" "$LINKED_MANIFEST"; done
fi

declare -A HOOK_EVENTS=()
HP="${PAGE_FILE[hooks]:-}"
HP_UNREAD_WHY="the hooks page was not read this run"
if [[ -n "$HP" ]]; then
  while IFS= read -r ev; do
    [[ -n "$ev" ]] && HOOK_EVENTS[$ev]=1
  done < <(awk '
    /^\| Event \|/ { on = 1; next }
    on && /^\| :?-/ { next }
    on && /^\| `/ { v = $0; sub(/^\| `/, "", v); sub(/`.*$/, "", v); print v; next }
    on { exit }
  ' "$HP")
  if [[ -z "${HOOK_EVENTS[PreToolUse]:-}" || -z "${HOOK_EVENTS[SessionStart]:-}" ]]; then
    HP=""
    HP_UNREAD_WHY="the hooks page was read but its Event table has no PreToolUse or SessionStart row, so it did not parse"
    DOCS_PAGES_JSON="$(jq -c 'map(if .slug == "hooks" then .state = "unparsed" | .reason = "no-event-table" else . end)' <<<"$DOCS_PAGES_JSON")"
  fi
fi

progress A "schema, structure and settings keys"

SCHEMA_URL="https://json.schemastore.org/claude-code-settings.json"
if [[ $PROJECT_OK -eq 1 ]]; then
  schema="$(jqf "$SETTINGS" -r '."$schema" // empty')"
  if [[ -z "$schema" ]]; then
    row A schema-present finding warning "$SURF_SETTINGS" "missing-key:\$schema" "no \$schema key; editors lose autocomplete and inline validation" '$schema'
  elif [[ "$schema" != "$SCHEMA_URL" ]]; then
    row A schema-url finding warning "$SURF_SETTINGS" "wrong-value:\$schema" "\$schema is not the published schema, $SCHEMA_URL" '$schema'
  else
    row A schema-present ok none "$SURF_SETTINGS" "present:\$schema" "\$schema present and pointing at the published schema" -
  fi
  fact_key="$SETTINGS:has_mcp"
  if [[ "${FACT[$fact_key]:-}" == "true" ]]; then
    row A mcp-in-settings finding error "$SURF_SETTINGS" "misplaced-key:mcpServers" "mcpServers belongs in .mcp.json, not settings.json" /mcpServers
  else
    row A mcp-in-settings ok none "$SURF_SETTINGS" "absent:mcpServers" "no mcpServers key in settings.json" -
  fi
fi
if [[ $LOCAL_OK -eq 1 ]]; then
  fact_key="$LOCAL:has_mcp"
  if [[ "${FACT[$fact_key]:-}" == "true" ]]; then
    row A mcp-in-local finding error "$SURF_LOCAL" "misplaced-key:mcpServers" "mcpServers belongs in .mcp.json, not settings.local.json" /mcpServers
  fi
  fact_key="$LOCAL:has_hooks"
  if [[ "${FACT[$fact_key]:-}" == "true" ]]; then
    row A hooks-in-local finding info "$SURF_LOCAL" "personal-key:hooks" "hooks in settings.local.json are personal, not team configuration" /hooks
  fi
fi

KP_SURF=() KP_KEY=() KP_LEAF=() KP_PTR=()
NESTED_PARENTS_JSON="$(printf '%s\0' "${!NESTED_PARENT[@]}" | jq -Rsc 'split("\u0000")[:-1]')"
check_keys() {
  local file="$1" surface="$2" k leaf ptr dep since
  while IFS= read -r -d '' k && IFS= read -r -d '' leaf && IFS= read -r -d '' ptr; do
    [[ -n "$k" ]] || continue
    if [[ -z "$SR" ]]; then
      row A key-documented not-inspectable none "$surface" "key-page-not-fetched:$k" "$SR_UNREAD_WHY; whether $k is documented is not decided" -
      continue
    fi
    if [[ -z "${SR_KEY[$k]:-}" && -z "${TYPE_KEYS[$k]:-}" ]]; then
      KP_SURF+=("$surface") KP_KEY+=("$k") KP_LEAF+=("$leaf") KP_PTR+=("$ptr")
      continue
    fi
    dep="${SR_DEPRECATED[$k]:-}"
    if [[ -z "$dep" ]]; then
      row A key-documented ok none "$surface" "documented-key:$k" "$k is documented on settings-reference" -
      continue
    fi
    if [[ "$dep" =~ since\ v([0-9]+\.[0-9]+\.[0-9]+) ]]; then
      since="${BASH_REMATCH[1]}"
      if [[ -z "$CLAUDE_VERSION" ]]; then
        row A key-deprecated skip none "$surface" "deprecated-key:$k" "settings-reference deprecates $k since v$since and the installed Claude Code version could not be read; not decided" -
        continue
      fi
      if version_lt "$CLAUDE_VERSION" "$since"; then
        row A key-deprecated ok none "$surface" "deprecated-key:$k" "installed v$CLAUDE_VERSION predates v$since, where settings-reference deprecates $k" -
        continue
      fi
    fi
    row A key-deprecated finding warning "$surface" "deprecated-key:$k" "settings-reference: \"$dep\"" "$ptr"
  done < <(jqf "$file" -j --argjson parents "$NESTED_PARENTS_JSON" '
    def esc: gsub("~"; "~0") | gsub("/"; "~1");
    def ent($p; $q): to_entries[] | . as $e | select($e.key != "" and ($p != "" or $e.key != "$schema"))
      | (if $p == "" then $e.key else "\($p).\($e.key)" end) as $np | "\($q)/\($e.key | esc)" as $nq
      | [$np, $e.key, $nq], (if ($e.value | type) == "object" and ($np | IN($parents[])) then $e.value | ent($np; $nq) else empty end);
    if type == "object" then ent(""; "") | map(gsub("\u0000"; "\\u0000")) | (.[0], "\u0000", .[1], "\u0000", .[2], "\u0000") else empty end')
}
[[ $PROJECT_OK -eq 1 ]] && check_keys "$SETTINGS" "$SURF_SETTINGS"
[[ $LOCAL_OK -eq 1 ]] && check_keys "$LOCAL" "$SURF_LOCAL"
[[ $USER_OK -eq 1 ]] && check_keys "$USER_SETTINGS" "$SURF_USER"

CR_STATE=unread CR_WHY=""
CR_KEY=() CR_OWNER=() CR_SCOPES=() CR_MEANING=() CR_ON=() CR_IN=() CR_AMB=()
cr_load() {
  local i crj scopes_json why="" f=() n
  for i in "${!KP_KEY[@]}"; do
    [[ "${KP_KEY[$i]}" == "${KP_LEAF[$i]}" ]] && {
      CR_STATE=wanted
      break
    }
  done
  [[ "$CR_STATE" == wanted ]] || return 0
  if [[ ! -f "$CR_FILE" || ! -r "$CR_FILE" ]]; then
    why="is missing or unreadable"
  else
    crj="$(tr -d '\r' <"$CR_FILE" | ejq -c -s 'if length == 1 then .[0] else empty end')"
    scopes_json="$(
      {
        e_scope "$USER_OK" "$USER_SETTINGS"
        e_scope "$PROJECT_OK" "$SETTINGS"
        e_scope "$LOCAL_OK" "$LOCAL"
      } | ejq -c -s '{user: .[0], project: .[1], local: .[2]}'
    )"
    while IFS= read -r -d '' n; do f+=("$n"); done < <(printf '%s\n%s\n' "${crj:-null}" "${scopes_json:-null}" | ejq -j -s "${E_ARGS[@]}" "$E_DEFS"'
      # A control character (U+0000-U+001F) in any field could shift the
      # NUL-separated fields below, so such a record makes the file invalid.
      def plain: type == "string" and length > 0 and (explode | all(. >= 32));
      def rec: type == "object"
        and all(("key", "meaning", "basis", "as_of", "recheck") as $f | .[$f]; plain)
        and (.scopes | type) == "array" and (.scopes | length) > 0
        and all(.scopes[]; . == "user" or . == "project" or . == "local");
      # A key listed under two owners has no single owner, so the file is invalid.
      def valid: type == "object" and (.consentReceipt | type) == "object"
        and all(.consentReceipt | to_entries[]; (.key | plain) and (.key == "claude-code" or (.key | test("^[^@]+@[^@]+$")))
          and (.value | type) == "array" and all(.value[]; rec))
        and ([.consentReceipt | to_entries[] | .key as $o | .value[] | {k: .key, $o}]
          | group_by(.k) | all(map(.o) | unique | length == 1));
      # nkeys($s; $k): how many keys of scope $s read as $k once carriage
      # returns are removed, the way check_keys reads them.
      def nkeys($s; $k): [$s | obj | keys[] | select(gsub("\r"; "") == $k)] | length;
      if length == 2 and (.[0] | valid) and (.[1] | type) == "object" then
        .[1] as $c | ($c | enabled) as $en
        | ("ok", (.[0].consentReceipt | to_entries[] | .key as $o | .value[] | .key as $k
            | ($k, $o, (.scopes | join(",")), .meaning,
               (if $o == "claude-code" then "-" elif ($en | index([$o])) != null then "yes" else "no" end),
               ([("user", "project", "local") as $l | select(($c[$l] | obj | has($k)) and nkeys($c[$l]; $k) == 1) | $l] | join(",")),
               ([("user", "project", "local") as $l | select(nkeys($c[$l]; $k) > 1) | $l] | join(",")))))
        | (., "\u0000")
      else empty end')
    if [[ "${f[0]:-}" != "ok" || $(((${#f[@]} - 1) % 7)) -ne 0 ]]; then
      why="is not valid JSON in the {\"consentReceipt\": {\"<owner>\": [records]}} shape"
    fi
  fi
  if [[ -n "$why" ]]; then
    CR_STATE=unread
    row A consent-receipt not-inspectable none "settings" "consent-receipts-unread" "reference/consent-receipts.json $why; no key is labeled a consent receipt and every undocumented key keeps its undocumented-key finding" -
    return 0
  fi
  CR_STATE=ok
  for ((i = 1; i < ${#f[@]}; i += 7)); do
    CR_KEY+=("${f[i]}") CR_OWNER+=("${f[i + 1]}") CR_SCOPES+=("${f[i + 2]}") CR_MEANING+=("${f[i + 3]}") CR_ON+=("${f[i + 4]}") CR_IN+=("${f[i + 5]}") CR_AMB+=("${f[i + 6]}")
  done
}

cr_match() {
  local surface="$1" k="$2" leaf="$3" scope j owner why note has
  CR_WHY=""
  [[ "$CR_STATE" == ok && "$k" == "$leaf" ]] || return 1
  case "$surface" in
    "$SURF_USER") scope=user ;;
    "$SURF_SETTINGS") scope=project ;;
    "$SURF_LOCAL") scope=local ;;
    *) return 1 ;;
  esac
  has="${BIN_HAS[$leaf]:-}"
  if [[ "$BIN_SEARCH" == "searched" && "$has" == "no" ]]; then
    for j in "${!CR_KEY[@]}"; do
      [[ "${CR_KEY[$j]}" == "$k" && "${CR_OWNER[$j]}" == "claude-code" && ",${CR_AMB[$j]}," != *",$scope,"* &&
        ",${CR_IN[$j]}," == *",$scope,"* && ",${CR_SCOPES[$j]}," == *",$scope,"* ]] || continue
      CR_WHY="stale consent receipt, recheck: the claude-code record names $k but the installed claude binary does not carry it"
      return 1
    done
  fi
  for j in "${!CR_KEY[@]}"; do
    [[ "${CR_KEY[$j]}" == "$k" ]] || continue
    if [[ ",${CR_AMB[$j]}," == *",$scope,"* ]]; then
      CR_WHY+="${CR_WHY:+; }a carriage-return variant of $k is also present in this file"
      continue
    fi
    [[ ",${CR_IN[$j]}," == *",$scope,"* ]] || continue
    owner="${CR_OWNER[$j]}" why="" note=""
    if [[ ",${CR_SCOPES[$j]}," != *",$scope,"* ]]; then
      why="the $owner record declares scope ${CR_SCOPES[$j]//,/, }, not $scope"
    elif [[ "$owner" == "claude-code" ]]; then
      if [[ "$BIN_SEARCH" == "searched" && "$has" == "yes" ]]; then
        note="the installed claude binary carries the name"
      else
        note="binary not checked"
      fi
    elif [[ "${CR_ON[$j]}" != "yes" ]]; then
      why="its owner $owner is not enabled in the merged enabledPlugins"
    fi
    if [[ -z "$why" ]]; then
      row A consent-receipt ok none "$surface" "consent-receipt:$k" "$k is a consent receipt owned by $owner: ${CR_MEANING[$j]}; settings-reference does not document it (record: reference/consent-receipts.json${note:+; $note})" -
      return 0
    fi
    CR_WHY+="${CR_WHY:+; }$why"
  done
  return 1
}

BIN_SEARCH=not-needed
BIN_WORD='^[A-Za-z_][A-Za-z0-9_]{3,}$'
declare -A BIN_HAS=()
bin_describe() {
  local c body
  while IFS= read -r c; do
    c="${c#*"$1":}"
    [[ "$c" == *'describe("'* ]] || continue
    body="${c%%describe(\"*}"
    c="${c#*describe(\"}"
    [[ ${#body} -le 300 && "$c" == *\"* && ! "$body" =~ ,[A-Za-z_\$][A-Za-z0-9_\$]*: ]] || continue
    printf '%s' "${c%%\"*}" | LC_ALL=C tr -d '[:cntrl:]' | cut -c1-160
  done < <(LC_ALL=C grep -aoE -- "(^|[^A-Za-z0-9_\$])$1:[^;{}]{0,800}" "$CLAUDE_BIN" 2>/dev/null | LC_ALL=C tr -d '\000') |
    LC_ALL=C sort -u | awk 'NR == 1 { d = $0 } END { if (NR == 1) print d }'
}
if [[ ${#KP_KEY[@]} -gt 0 ]]; then
  BIN_SEARCH=not-searched
  if [[ -n "$CLAUDE_BIN" && -f "$CLAUDE_BIN" && -r "$CLAUDE_BIN" ]] &&
    grep -aqF -- enabledPlugins "$CLAUDE_BIN" 2>/dev/null && grep -aqF -- permissions "$CLAUDE_BIN" 2>/dev/null; then
    BIN_SEARCH=searched
    for leaf in "${KP_LEAF[@]}"; do
      [[ -n "${BIN_HAS[$leaf]:-}" ]] && continue
      if [[ ! "$leaf" =~ $BIN_WORD ]]; then
        BIN_HAS[$leaf]=unsearchable
      elif grep -aqE -- "(^|[^A-Za-z0-9_\$])${leaf}([^A-Za-z0-9_\$]|\$)" "$CLAUDE_BIN" 2>/dev/null; then
        BIN_HAS[$leaf]=yes
      else
        BIN_HAS[$leaf]=no
      fi
    done
  fi
  cr_load
  for i in "${!KP_KEY[@]}"; do
    surface="${KP_SURF[$i]}" k="${KP_KEY[$i]}" leaf="${KP_LEAF[$i]}" ptr="${KP_PTR[$i]}"
    cr_match "$surface" "$k" "$leaf" && continue
    sev=info detail="$k is not documented on settings-reference; "
    if [[ "$BIN_SEARCH" != "searched" ]]; then
      detail+="the installed claude binary was not searched, so whether the CLI reads it is not known"
    elif [[ "${BIN_HAS[$leaf]}" == "unsearchable" ]]; then
      detail+="its name is too short or not identifier-shaped for a binary search to settle, so whether the CLI reads it is not known"
    elif [[ "${BIN_HAS[$leaf]}" == "yes" ]]; then
      desc="$(bin_describe "$leaf")"
      detail+="the installed claude binary carries $leaf as a standalone name, so it may be an internal key the CLI manages (this shows the name is in the CLI, not that the CLI reads it)${desc:+; the binary describes it: \"$desc\"}"
    else
      sev=warning detail="$k is in neither settings-reference nor the installed claude binary; Claude Code may ignore it"
    fi
    row A key-documented finding "$sev" "$surface" "undocumented-key:$k" "$detail${CR_WHY:+; not labeled a consent receipt: $CR_WHY}" "$ptr"
  done
fi

declare -A BASELINE_FAMILY=()
BASELINE_ORDER=()
if [[ -f "$BASELINE_FILE" ]]; then
  while IFS=$'\t' read -r family pattern; do
    [[ -n "$pattern" ]] || continue
    BASELINE_FAMILY[$pattern]="$family"
    BASELINE_ORDER+=("$pattern")
  done < <(awk '
    /^## sensitive-file-deny/ { fam = "sensitive-file-deny"; next }
    /^## destructive-bash-deny/ { fam = "destructive-bash-deny"; next }
    /^## ask-rules/ { fam = "ask-rules"; next }
    /^##/ { fam = "" }
    fam != "" && /^\| `/ {
      line = $0; sub(/^\| `/, "", line); sub(/`.*$/, "", line)
      # Only a permission rule shape counts: a Tool(...) pattern. The section
      # also carries tables of settings keys, which are prose, not baseline.
      if (line ~ /^[A-Za-z]+\(.*\)$/) printf "%s\t%s\n", fam, line
    }
  ' "$BASELINE_FILE" | tr -d '\r')
  if [[ ${#BASELINE_ORDER[@]} -eq 0 ]]; then
    row B baseline-reference skip none "$SURF_SETTINGS" "reference-unparsed" "required-permissions.md at $BASELINE_FILE yielded no Tool(...) pattern under its family headings; baseline presence not decided" -
  fi
else
  row B baseline-reference skip none "$SURF_SETTINGS" "reference-missing" "required-permissions.md not found at $BASELINE_FILE; baseline presence not decided" -
fi

INVENTORY_JSON='{"inventory":"none","hooks":[],"plugins":[],"levers":[],"unreadable":[],"divergence":[]}'
progress D "hook inventory (check-hook-coverage.sh)"
if [[ -x "$SCRIPT_DIR/check-hook-coverage.sh" || -f "$SCRIPT_DIR/check-hook-coverage.sh" ]]; then
  inv_out="$(HOOK_COVERAGE_FIXTURE_DIR="$PROJECT_ROOT" HOOK_COVERAGE_USER_DIR="$USER_DIR" \
    HOOK_COVERAGE_INSTALLED_JSON="$INSTALLED_JSON" HOOK_COVERAGE_MANAGED_JSON="${SETTINGS_AUDIT_MANAGED_PATH:-}" \
    bash "$SCRIPT_DIR/check-hook-coverage.sh" --json 2>/dev/null)"
  inventory_exit=$?
  if [[ $inventory_exit -ne 2 ]] && jq empty <<<"$inv_out" 2>/dev/null; then
    INVENTORY_JSON="${inv_out//$'\r'/}"
  fi
fi
INV_F=()
read_fields INV_F < <(ejq -j "$FIELDS_JQ"'
  def lever_value($k): [.levers[]? | select(.key==$k)] | map("\(.scope)=\(.value|tostring)") | join(", ");
  def mod_rows($k): [.mod_plane[]? | select(.key==$k) | [.scope, (.value|tojson)] | @tsv] | join("\n");
  [f(.inventory // "none"),
   f([.levers[]? | select(.key=="disableAllHooks" and (.value==true or .value=="true"))] | length),
   f([.levers[]? | select(
     (.key=="allowManagedHooksOnly" and (.value==true or .value=="true"))
     or (.key=="strictPluginOnlyCustomization" and (
       (.value==true or .value=="true")
       or ((.value|type)=="array" and ((.value|index("hooks")) != null))
     ))
   )] | length),
   f(.lever_state // "complete"),
   f(.managed_scope // false),
   f([.plugins[]? | [.plugin, .status, (.path // "")] | @tsv] | join("\n")),
   f([.hooks[]? | [.source, .event, .matcher, .command, ((.timeout // "-") | tostring), (.type // "command"), ((.if // "-") | if . == "" then "-" else . end), ((.args // []) | tojson)] | @tsv] | join("\n")),
   f([.divergence[]? | . + {mk: (.plugin | split("@") | .[1] // "")}] | group_by(.mk) | map([.[0].mk, (length|tostring), .[0].loaded, .[0].cached] | @tsv) | join("\n")),
   f(lever_value("disableAllHooks")), f(lever_value("allowManagedHooksOnly")), f(lever_value("strictPluginOnlyCustomization")),
   f(mod_rows("prependPlugins")), f(mod_rows("appendPlugins")), f(mod_rows("disableSideloadFlags")),
   f(mod_rows("allowManagedModsOnly")), f(mod_rows("allowModsToOverrideDenyRules"))] | fields' <<<"$INVENTORY_JSON")
INVENTORY_STATE="${INV_F[0]:-}"
INV_PLUGINS="${INV_F[5]:-}" INV_HOOKS="${INV_F[6]:-}" INV_DIVERGENCE="${INV_F[7]:-}"
declare -A INV_LEVER=([disableAllHooks]="${INV_F[8]:-}" [allowManagedHooksOnly]="${INV_F[9]:-}" [strictPluginOnlyCustomization]="${INV_F[10]:-}")
declare -A INV_MOD=([prependPlugins]="${INV_F[11]:-}" [appendPlugins]="${INV_F[12]:-}" [disableSideloadFlags]="${INV_F[13]:-}"
  [allowManagedModsOnly]="${INV_F[14]:-}" [allowModsToOverrideDenyRules]="${INV_F[15]:-}")

LEVER_DISABLE_ALL="${INV_F[1]:-}"
LEVER_MANAGED="${INV_F[2]:-}"
LEVER_STATE="${INV_F[3]:-}"
HOOKS_LIVE=1
HOOKS_LIVE_REASON="a suppression lever is set, so the hook is not live"
if [[ "$LEVER_STATE" != "complete" ]]; then
  HOOKS_LIVE=0
  HOOKS_LIVE_REASON="a settings scope did not parse, so the suppression levers could not be read and the hook cannot be assumed live"
  row D lever-state not-inspectable none "settings" "lever-state-unknown" "a settings scope did not parse, so disableAllHooks and the managed levers were not read; hook coverage cannot narrow any baseline family" -
elif [[ "${LEVER_DISABLE_ALL:-0}" != "0" || "${LEVER_MANAGED:-0}" != "0" ]]; then
  HOOKS_LIVE=0
fi

declare -A COVERED_BY=()
COVERAGE_JSON='[]'
while IFS=$'\t' read -r pkey pstatus ppath; do
  [[ -n "$pkey" && "$pstatus" == "OK" && -n "$ppath" ]] || continue
  ppath="${ppath//\\//}"
  manifest="${ppath%/}/hooks/coverage.json"
  [[ -f "$manifest" ]] || continue
  if ! jq empty "$manifest" 2>/dev/null; then
    row D coverage-manifest finding warning "plugin:$pkey" "invalid-json:hooks/coverage.json" "coverage manifest is not valid JSON; no narrowing taken from it" hooks/coverage.json
    continue
  fi
  entries="$(MSYS2_ARG_CONV_EXCL='*' jqs -c --arg p "$pkey" '(.coverage // [])[] | select(.event=="PreToolUse" and (.decision // "block")=="block") | {plugin:$p,hook:.hook,matcher:(.matcher // ""),patterns:(.patterns // []),levers:(.levers // [])}' <"$manifest")"
  [[ -n "$entries" ]] || continue
  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    COVERAGE_JSON="$(MSYS2_ARG_CONV_EXCL='*' jq -c --argjson e "$entry" '. + [$e]' <<<"$COVERAGE_JSON")"
    m_hook="$(jqs -r '.hook' <<<"$entry")"
    m_matcher="$(jqs -r '.matcher' <<<"$entry")"
    m_base="${m_hook##*/}"
    live_match=0
    [[ -n "$m_base" ]] && live_match="$(MSYS2_ARG_CONV_EXCL='*' jqs -r --arg s "plugin:$pkey" --arg m "$m_matcher" --arg h "$m_base" \
      '[.hooks[]? | select(.source==$s and .event=="PreToolUse" and .matcher==$m and (([.command] + ((.args // []) | if type == "array" then . else [.] end)) | map(tostring) | any(contains($h))))] | length' <<<"$INVENTORY_JSON")"
    if [[ "${live_match:-0}" == "0" ]]; then
      row D coverage-manifest finding warning "plugin:$pkey" "manifest-hook-not-inventoried:$m_hook:$m_matcher" "coverage.json names $m_hook on PreToolUse/$m_matcher, but no enumerated hook of this plugin matches; no narrowing taken from this entry" hooks/coverage.json
      continue
    fi
    levers="$(jqs -r '[.levers[]? | .name] | join(", ")' <<<"$entry")"
    while IFS= read -r pat; do
      [[ -n "$pat" ]] || continue
      tool="${pat%%(*}"
      case "|$m_matcher|" in
        *"|$tool|"*) ;;
        *"*"*) ;;
        *) continue ;;
      esac
      COVERED_BY[$pat]="$pkey $m_hook (levers: ${levers:-none})"
    done < <(jqs -r '.patterns[]?' <<<"$entry")
  done <<<"$entries"
done <<<"$INV_PLUGINS"

UNATTENDED_LANE=""
SC_TEAM_YAML_REL="docs/conventions/source-control.yaml"
SC_TEAM_YAML="$PROJECT_ROOT/$SC_TEAM_YAML_REL"
lane_adopted=0
lane_rung=""
lane_file=""
if [[ -n "$PROJECT_ROOT" && -f "$SC_TEAM_YAML" ]]; then
  if lane_records="$(LC_ALL=C awk -v STRICT=1 -f "$YAML_SUBSET" "$SC_TEAM_YAML" 2>/dev/null)"; then
    IFS=$'\t' read -r lane_adopted lane_rung < <(awk -F'\t' '
      index($1, "babysit_loop_") == 1 { adopted = 1 }
      $1 == "babysit_loop_merge" && val == "" { val = substr($0, length($1) + 2) }
      END { printf "%s\t%s\n", adopted ? 1 : 0, val }
    ' <<<"$lane_records")
    [[ -n "$lane_rung" ]] && lane_file="$SC_TEAM_YAML_REL"
  fi
fi
lane_source="babysit_loop_merge: $lane_rung"
if [[ -z "$lane_rung" && "$lane_adopted" == "1" ]]; then
  lane_rung="c2-mechanical"
  lane_source="loop-lane keys with no babysit_loop_merge (baseline c2-mechanical)"
  lane_file="$SC_TEAM_YAML_REL"
fi
case "$lane_rung" in
  c2-mechanical | c3-autonomous | full-autonomy)
    UNATTENDED_LANE="$lane_source in the team-tracked $lane_file declares an unattended-push lane"
    ;;
  *) ;;
esac
ASK_BLOCKS_LANES="an ask rule prompts even in auto mode and is auto-denied under dontAsk, so it blocks an unattended lane's pushes"
ASK_AUTO_MODE_ALT="if this repository runs auto-mode or unattended sessions, deny the risky push spellings (the destructive-bash-deny rows) or leave pushes to the auto-mode classifier instead of this ask rule"

progress B "permissions (${#BASELINE_ORDER[@]} baseline patterns)"

if [[ $PROJECT_OK -eq 1 && ${#BASELINE_ORDER[@]} -gt 0 ]]; then
  b_args=()
  for pat in "${BASELINE_ORDER[@]}"; do b_args+=("${BASELINE_FAMILY[$pat]}" "$pat"); done
  mapfile -t b_present < <(tr -d '\r' <"$SETTINGS" | ejq -r '
    (.permissions.deny // []) as $deny | (.permissions.ask // []) as $ask
    | $ARGS.positional as $a | range(0; $a | length; 2) as $i
    | (if $a[$i] == "ask-rules" then $ask else $deny end) | index($a[$i + 1]) != null' --args "${b_args[@]}")
  for b_i in "${!BASELINE_ORDER[@]}"; do
    pat="${BASELINE_ORDER[b_i]}"
    fam="${BASELINE_FAMILY[$pat]}"
    target=deny sev=error lane_note=""
    if [[ "$fam" == "ask-rules" ]]; then
      target=ask sev=warning lane_note="; $ASK_BLOCKS_LANES"
      [[ -n "$UNATTENDED_LANE" ]] || lane_note+="; $ASK_AUTO_MODE_ALT"
    fi
    if [[ "${b_present[b_i]:-}" == "true" ]]; then
      row B "baseline-$fam" ok none "$SURF_SETTINGS" "present-pattern:$pat" "$target carries $pat" -
      continue
    fi
    if [[ "$fam" == "ask-rules" && -n "$UNATTENDED_LANE" ]]; then
      row B "baseline-$fam" finding info "$SURF_SETTINGS" "missing-pattern:$pat" "not in permissions.$target; narrowing 1 applies: $UNATTENDED_LANE$lane_note" "/permissions/$target"
      continue
    fi
    if [[ -n "${COVERED_BY[$pat]:-}" ]]; then
      if [[ $HOOKS_LIVE -eq 1 ]]; then
        row B "baseline-$fam" finding info "$SURF_SETTINGS" "missing-pattern:$pat" "not in permissions.$target; a live PreToolUse hook already blocks it: ${COVERED_BY[$pat]}. Coverage ends if that plugin is disabled or its levers narrow it$lane_note" "/permissions/$target"
      else
        row B "baseline-$fam" finding "$sev" "$SURF_SETTINGS" "missing-pattern:$pat" "not in permissions.$target; a hook declares coverage (${COVERED_BY[$pat]}) but $HOOKS_LIVE_REASON$lane_note" "/permissions/$target"
      fi
      continue
    fi
    row B "baseline-$fam" finding "$sev" "$SURF_SETTINGS" "missing-pattern:$pat" "not in permissions.$target and no coverage manifest names it; narrowings 1 and 2 (a documented exemption or hook convention) are the model's to check$lane_note" "/permissions/$target"
  done
  fact_key="$SETTINGS:broad_allow"
  while IFS= read -r a; do
    [[ -n "$a" ]] || continue
    case "$a" in
      "Bash(git *)" | "Bash(git:*)")
        row B broad-allow finding warning "$SURF_SETTINGS" "broad-allow:$a" "a blanket git allow; split it into the operations the workflow needs" /permissions/allow
        ;;
      *) ;;
    esac
  done <<<"${FACT[$fact_key]:-}"
  for want in "git commit" "git fetch" "git stash"; do
    fact_key="$SETTINGS:allow_${want#git }"
    if [[ "${FACT[$fact_key]:-}" == "true" ]]; then
      row B allow-completeness ok none "$SURF_SETTINGS" "present-allow:$want" "an allow rule for $want exists" -
    else
      row B allow-completeness finding info "$SURF_SETTINGS" "missing-allow:$want" "no allow rule for $want; under auto mode the classifier decides it, so this is a convenience, never a gap" /permissions/allow
    fi
  done
fi
if [[ $LOCAL_OK -eq 1 ]]; then
  fact_key="$LOCAL:local_deny"
  local_deny="${FACT[$fact_key]:-}"
  if [[ "${local_deny:-0}" != "0" ]]; then
    row B deny-in-local finding error "$SURF_LOCAL" "misplaced-rules:permissions.deny" "$local_deny deny rule(s) in settings.local.json, where they are ignored; move them to settings.json" /permissions/deny
  else
    row B deny-in-local ok none "$SURF_LOCAL" "absent:permissions.deny" "no deny rules in settings.local.json" -
  fi
fi

progress C "MCP servers"

if [[ $MCP_OK -eq 1 ]]; then
  servers="$(jqf "$MCP" -r '.mcpServers // {} | keys[]')"
  while IFS= read -r srv; do
    [[ -n "$srv" ]] || continue
    stype="$(jqf "$MCP" -r --arg s "$srv" '.mcpServers[$s].type // "stdio"')"
    if [[ "$stype" == "stdio" ]]; then
      cmd="$(jqf "$MCP" -r --arg s "$srv" '.mcpServers[$s].command // empty')"
      if [[ -z "$cmd" ]]; then
        row C server-command finding error "$SURF_MCP" "missing-command:$srv" "stdio server $srv declares no command" "/mcpServers/$srv/command"
      elif mcp_command_on_network "$cmd"; then
        row C server-command skip none "$SURF_MCP" "network-path:$srv" "the command $srv declares is a network path, so this engine did not check that it exists" -
      elif [[ "$cmd" == /* || "$cmd" == ./* || "$cmd" == ../* ]]; then
        if [[ -f "$cmd" || -f "$PROJECT_ROOT/./$cmd" ]]; then
          row C server-command ok none "$SURF_MCP" "command-resolves:$srv" "the command $srv declares exists" -
        else
          row C server-command finding error "$SURF_MCP" "command-missing:$srv" "the command $srv declares does not exist" "/mcpServers/$srv/command"
        fi
      elif command -v "$cmd" >/dev/null 2>&1 || windows_shim_on_path "$cmd"; then
        row C server-command ok none "$SURF_MCP" "command-resolves:$srv" "the command $srv declares is on PATH" -
      else
        row C server-command finding error "$SURF_MCP" "command-missing:$srv" "the command $srv declares is not on PATH here" "/mcpServers/$srv/command"
      fi
    else
      url="$(jqf "$MCP" -r --arg s "$srv" '.mcpServers[$s].url // empty')"
      if [[ "$url" =~ ^https?://[^[:space:]]+$ ]]; then
        row C server-url ok none "$SURF_MCP" "url-wellformed:$srv" "$srv declares a well-formed http(s) URL" -
      else
        row C server-url finding warning "$SURF_MCP" "url-malformed:$srv" "$srv declares $([[ -n "$url" ]] && echo "a url that is not a well-formed http(s) URL" || echo "no url")" "/mcpServers/$srv/url"
      fi
    fi
    bare="$(jqf "$MCP" -r --arg s "$srv" '(.mcpServers[$s].env // {}) | to_entries[] | select(.value | tostring | test("\\$[A-Za-z_]")) | .key')"
    while IFS= read -r ek; do
      [[ -n "$ek" ]] || continue
      row C env-syntax finding warning "$SURF_MCP" "bare-env-reference:$srv:$ek" "env $ek uses a bare \$VAR; .mcp.json expands \${VAR} only" "/mcpServers/$srv/env/$ek"
    done <<<"$bare"
  done <<<"$servers"
  if [[ $PROJECT_OK -eq 1 ]]; then
    if [[ "$(jqf "$SETTINGS" -r '.enableAllProjectMcpServers // false')" == "true" ]]; then
      row C enable-all finding error "$SURF_SETTINGS" "enableAllProjectMcpServers:true" "every .mcp.json server is auto-approved; use the enabled/disabled allowlists instead" /enableAllProjectMcpServers
    fi
    sorted_servers="$(printf '%s\n' "$servers" | sort)"
    listed_servers="$(jqf "$SETTINGS" -r '((.enabledMcpjsonServers // []) + (.disabledMcpjsonServers // []))[]' | sort)"
    uncovered="$(comm -23 <(printf '%s\n' "$sorted_servers") <(printf '%s\n' "$listed_servers") | grep -v '^$' || true)"
    while IFS= read -r u; do
      [[ -n "$u" ]] || continue
      row C server-coverage finding error "$SURF_SETTINGS" "unlisted-server:$u" "$u is in .mcp.json but in neither enabledMcpjsonServers nor disabledMcpjsonServers" /enabledMcpjsonServers
    done <<<"$uncovered"
    unknown="$(comm -13 <(printf '%s\n' "$sorted_servers") <(printf '%s\n' "$listed_servers") | grep -v '^$' || true)"
    while IFS= read -r u; do
      [[ -n "$u" ]] || continue
      row C server-names finding error "$SURF_SETTINGS" "unknown-server:$u" "$u is listed in settings.json but is not a server in .mcp.json" /disabledMcpjsonServers
    done <<<"$unknown"
  fi
fi

SECRET_RE='(^|[^A-Za-z0-9_])ghs_[A-Za-z0-9._-]{36,}|ghs_([0-9]+_)?eyJ[A-Za-z0-9._-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{5,}|sk-[A-Za-z0-9_-]{16,}|AKIA[0-9A-Z]{16}|xox[abp]-[A-Za-z0-9-]{10,}'

ASSIGN_RE='^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?='
resolve_hook_path() {
  local cmd="$1" ppath="$2" tok="" c i q="" depth=0 bt=0 qstack=""
  HOOK_ASSIGNED=0
  HOOK_UNPARSED=0
  if [[ "$4" == exec ]]; then
    tok="$cmd"
  else
    for ((i = 0; i <= ${#cmd}; i++)); do
      c="${cmd:i:1}"
      if [[ "$c" == "$q" && -n "$q" ]]; then
        q=""
        [[ $depth -eq 0 && $bt -eq 0 ]] || tok+="$c"
        continue
      fi
      if [[ -z "$q" && ("$c" == '"' || "$c" == "'") ]]; then
        q="$c"
        [[ $depth -eq 0 && $bt -eq 0 ]] || tok+="$c"
        continue
      fi
      if [[ "$q" != "'" ]]; then
        if [[ "$c" == '$' && "${cmd:i+1:1}" == '(' ]]; then
          depth=$((depth + 1))
          qstack+="${q:-_}"
          q=""
        elif [[ "$c" == ')' && -z "$q" && $depth -gt 0 ]]; then
          depth=$((depth - 1))
          q="${qstack: -1}"
          qstack="${qstack%?}"
          [[ "$q" != _ ]] || q=""
        elif [[ "$c" == '`' && $bt -eq 1 ]]; then
          bt=0
          q="${qstack: -1}"
          qstack="${qstack%?}"
          [[ "$q" != _ ]] || q=""
        elif [[ "$c" == '`' ]]; then
          bt=1
          qstack+="${q:-_}"
          q=""
        fi
      fi
      if [[ -z "$q" && $depth -eq 0 && $bt -eq 0 && (-z "$c" || "$c" == [[:space:]]) ]]; then
        [[ -n "$tok" ]] || continue
        [[ "$tok" =~ $ASSIGN_RE ]] || break
        HOOK_ASSIGNED=1
        tok=""
        continue
      fi
      tok+="$c"
    done
    if [[ -n "$q" || $depth -ne 0 || $bt -ne 0 ]]; then
      tok=""
      HOOK_UNPARSED=1
    fi
    [[ -z "${HOME:-}" ]] || tok="${tok/#\~\//$HOME/}"
  fi
  tok="${tok//\$\{CLAUDE_PROJECT_DIR\}/$PROJECT_ROOT}"
  tok="${tok//\$CLAUDE_PROJECT_DIR/$PROJECT_ROOT}"
  if [[ -n "$ppath" ]]; then
    tok="${tok//\$\{CLAUDE_PLUGIN_ROOT\}/$ppath}"
    tok="${tok//\$CLAUDE_PLUGIN_ROOT/$ppath}"
  fi
  printf -v "$3" '%s' "$tok"
}

secret_shaped() {
  local LC_ALL=C
  [[ "$1" =~ $SECRET_RE ]]
}
PLACEHOLDER_RE='(^|[^"])\$(\{CLAUDE_(PROJECT_DIR|PLUGIN_ROOT|PLUGIN_DATA)\}|CLAUDE_(PROJECT_DIR|PLUGIN_ROOT|PLUGIN_DATA))'

progress D "hook checks"
declare -A HOOK_SEEN=()
declare -A MATCHER_SEEN=()
declare -A EVENT_SEEN=()
declare -A PLUGIN_PATH=()
while IFS=$'\t' read -r pkey pstatus ppath; do
  [[ -n "$pkey" ]] || continue
  PLUGIN_PATH["plugin:$pkey"]="${ppath//\\//}"
done <<<"$INV_PLUGINS"

while IFS=$'\t' read -r src event matcher cmd timeout htype hif hargs; do
  [[ -n "$src" ]] || continue
  [[ "$timeout" == "-" ]] && timeout=""
  [[ "$hif" == "-" ]] && hif=""
  surface="$src"
  [[ "$src" == "settings:project" ]] && surface="$SURF_SETTINGS"
  [[ "$src" == "settings:local" ]] && surface="$SURF_LOCAL"
  [[ "$src" == "settings:user" ]] && surface="$SURF_USER"
  cmd_ref="$cmd"
  cmd_public=1
  if [[ "$surface" == "$SURF_LOCAL" || "$surface" == "$SURF_USER" ]] || secret_shaped "$cmd"; then
    anchor_to cmd_ref "$cmd"
    cmd_ref="cmd:$cmd_ref"
    cmd_public=0
  fi
  key="$src|$event|$matcher|$cmd|$hif|$hargs"
  if [[ -n "${HOOK_SEEN[$key]:-}" ]]; then
    row D duplicate-hook finding info "$surface" "duplicate-hook:$event:$matcher:$cmd_ref" "the same command is registered twice for $event/$matcher" "$event/$matcher/$cmd"
  fi
  HOOK_SEEN[$key]=1
  if [[ -z "${EVENT_SEEN["$src|$event"]:-}" ]]; then
    EVENT_SEEN["$src|$event"]=1
    if [[ -z "$HP" ]]; then
      row D hook-event not-inspectable none "$surface" "hook-event-page-not-read:$event" "$HP_UNREAD_WHY; whether $event is a hook event is not decided" -
    elif [[ -n "${HOOK_EVENTS[$event]:-}" ]]; then
      row D hook-event ok none "$surface" "documented-hook-event:$event" "$event is an event the hooks page lists" -
    else
      row D hook-event finding error "$surface" "undocumented-hook-event:$event" "$event is not an event the hooks page lists; Claude Code may never run its hooks" "$event"
    fi
  fi
  [[ "$htype" == "command" || -z "$htype" ]] || continue
  if [[ -n "$timeout" && "$timeout" =~ ^[0-9]+$ && $timeout -ge 1000 && $((timeout % 1000)) -eq 0 ]]; then
    row D timeout-unit finding warning "$surface" "millisecond-timeout:$event:$cmd_ref" "timeout $timeout reads as milliseconds; the field is seconds" "$event/$matcher/$cmd"
  fi
  mkey="$src|$event|$matcher"
  if [[ -z "${MATCHER_SEEN[$mkey]:-}" && -n "$matcher" && "$matcher" != "*" && ! "$matcher" =~ ^[A-Za-z0-9_\ ,|-]+$ ]]; then
    MATCHER_SEEN[$mkey]=1
    if [[ ! "$matcher" =~ ^\^.*\$$ ]]; then
      row D matcher-anchoring finding warning "$surface" "unanchored-regex-matcher:$event:$matcher" "matcher $matcher is a regex and is not anchored with ^...\$, so it also matches longer tool names" "$event/$matcher"
    fi
  fi
  hform="exec"
  if [[ "$hargs" == "[]" || -z "$hargs" ]]; then
    hform=shell
    if [[ "$cmd" =~ $PLACEHOLDER_RE ]]; then
      row D placeholder-quoting finding warning "$surface" "unquoted-placeholder:$event:$cmd_ref" "a path placeholder in shell form is not wrapped in double quotes; a space in the path breaks the hook" "$event/$matcher/$cmd"
    fi
  fi
  ppath="${PLUGIN_PATH[$src]:-}"
  first=""
  resolve_hook_path "$cmd" "$ppath" first "$hform"
  first_shown="$first"
  [[ $cmd_public -eq 1 ]] || first_shown="the resolved first token"
  if [[ $HOOK_UNPARSED -eq 1 ]]; then
    row D hook-path skip none "$surface" "unparsed-command:$event:$cmd_ref" "the command ends inside an open quote, \$( or backtick, so this engine could not find its program and does not path-check it" -
    continue
  fi
  if [[ $HOOK_ASSIGNED -eq 1 && "$first" != */* ]]; then
    row D hook-path skip none "$surface" "shell-assignment:$event:$cmd_ref" "the command opens with a shell variable assignment, not a path; this engine does not path-check it" -
    continue
  fi
  if scopes::network_path "$first" "$PWD"; then
    row D hook-path skip none "$surface" "network-path:$event:$cmd_ref" "the command's program is a network path, so this engine did not check that it exists" -
    continue
  fi
  case "$first" in
    */*)
      if [[ "$first" == *'$'* ]]; then
        row D hook-path skip none "$surface" "unexpanded-placeholder:$cmd_ref" "first token still carries a placeholder this engine cannot expand; the model resolves it" -
      elif [[ ! -e "$first" ]]; then
        row D hook-path finding error "$surface" "hook-path-missing:$event:$cmd_ref" "$first_shown does not exist" "$event/$matcher/$cmd"
      elif [[ ! -r "$first" ]]; then
        row D hook-path finding error "$surface" "hook-path-unreadable:$event:$cmd_ref" "$first_shown is not readable" "$event/$matcher/$cmd"
      else
        row D hook-path ok none "$surface" "hook-path-resolves:$event:$cmd_ref" "$first_shown exists and is readable" -
      fi
      ;;
    *) ;;
  esac
done <<<"$INV_HOOKS"

for lever in disableAllHooks allowManagedHooksOnly strictPluginOnlyCustomization; do
  lv="${INV_LEVER[$lever]}"
  if [[ -n "$lv" && "$lever" == "strictPluginOnlyCustomization" ]]; then
    detail="$(jqs -r --arg k "$lever" '
      [.levers[]? | select(.key==$k)] | .[0].value as $v |
      if $v == true or $v == "true" then
        "strictPluginOnlyCustomization is true: skills, agents, hooks, and mcp are locked to plugins and managed settings, so every non-plugin hook is not coverage. The mcp surface blocks MCP servers from user and project settings; v2.1.257 closed the /mcp reconnect bypass."
      elif ($v|type) == "array" then
        (if (($v|index("hooks")) != null) then "hooks are locked, so user, project, and local settings hooks are not coverage. " else "hooks are not locked. " end)
        + (if (($v|index("mcp")) != null) then "mcp blocks MCP servers from ~/.claude.json and .mcp.json; plugin servers, managed-mcp.json, and managedMcpServers still load. v2.1.257 closed the /mcp reconnect bypass. " else "" end)
        + "set: " + ($v|tostring)
      else
        "strictPluginOnlyCustomization value was not true or a surface array: " + ($v|tostring)
      end
    ' <<<"$INVENTORY_JSON")"
    row D hook-levers ok none "settings" "lever-set:$lever" "$detail" -
  elif [[ -n "$lv" ]]; then
    row D hook-levers ok none "settings" "lever-set:$lever" "$lever set: $lv (every hook it switches off is not coverage)" -
  else
    row D hook-levers ok none "settings" "lever-unset:$lever" "$lever unset in every scope read" -
  fi
done
BUILTIN_MODS_PTR="https://code.claude.com/docs/en/plugins/mods/overview#mods-built-into-claude-code"
BUILTIN_MODS_Q="$(mods_quote "built-in mods" disableAllHooks --bare --safe-mode)"
if [[ -z "$BUILTIN_MODS_Q" ]]; then
  row D builtin-mods-survive-levers not-inspectable none "settings" "builtin-mods-survive-levers" "what disableAllHooks, --bare and --safe-mode do to built-in mods could not be confirmed: the mods overview was not read this run or no longer holds a sentence on it; check $BUILTIN_MODS_PTR" -
elif [[ "${LEVER_DISABLE_ALL:-0}" != "0" ]]; then
  row D builtin-mods-survive-levers finding info "settings" "builtin-mods-survive-levers" "disableAllHooks is set, so an operator may believe every mod is off; $BUILTIN_MODS_Q See $BUILTIN_MODS_PTR" "disableAllHooks"
else
  row D builtin-mods-survive-levers ok none "settings" "builtin-mods-survive-levers" "$BUILTIN_MODS_Q See $BUILTIN_MODS_PTR" -
fi

declare -A SURF_BY_SCOPE=([project]="$SURF_SETTINGS" [local]="$SURF_LOCAL" [user]="$SURF_USER")
MANAGED_SCOPE="${INV_F[4]:-}"
for key in prependPlugins appendPlugins disableSideloadFlags allowManagedModsOnly allowModsToOverrideDenyRules; do
  case "$key" in
    prependPlugins | appendPlugins)
      honored="managed user"
      [[ "$MANAGED_SCOPE" == true ]] && honored="managed"
      meaning="orders the organization's mods around users' mods; user scope counts only on a machine with no managed settings, for a user not signed in with a Team or Enterprise plan"
      ;;
    disableSideloadFlags)
      honored="managed"
      meaning="when true, rejects --plugin-dir, --plugin-url, --agents and --mcp-config at startup, so no mod loads from a directory"
      ;;
    allowManagedModsOnly)
      honored="managed"
      meaning="a built-in guard option under pluginConfigs[\"cc-plugin-sec-default@builtin\"].options; when true, only the organization's mods and built-in mods load; users' settings hooks keep running"
      ;;
    allowModsToOverrideDenyRules)
      honored="managed"
      meaning="a built-in guard option; when true, a user's mod may approve a tool call a deny rule refuses, so permissions.deny is no longer the last word"
      ;;
    *) ;;
  esac
  set_rows="${INV_MOD[$key]}"
  if [[ -z "$set_rows" ]]; then
    row D mod-plane ok none "settings" "mod-key-unset:$key" "$key unset in every scope read" -
    continue
  fi
  while IFS=$'\t' read -r sc val; do
    [[ -n "$sc" ]] || continue
    if [[ " $honored " == *" $sc "* ]]; then
      row D mod-plane ok none "settings" "mod-key-set:$key:$sc" "$key set in $sc to $val ($meaning)" -
    else
      row D mod-plane finding info "${SURF_BY_SCOPE[$sc]:-$sc}" "mod-key-unread-scope:$key:$sc" "$key is set in $sc, a scope Claude Code does not read for it ($honored only); it has no effect there" "$key"
    fi
  done <<<"$set_rows"
done
case "$INVENTORY_STATE" in
  complete) row D hook-inventory ok none "settings" "inventory:complete" "every enabled plugin resolved and every hook source parsed" - ;;
  partial) row D hook-inventory skip none "settings" "inventory:partial" "some plugin or hook config could not be read; families those could cover stay conditional" - ;;
  *) row D hook-inventory skip none "settings" "inventory:none" "no hook inventory was taken" - ;;
esac
while IFS=$'\t' read -r mk count example_loaded example_cached; do
  [[ -n "$mk" ]] || continue
  row E cache-divergence finding info "marketplace:$mk" "cache-vs-loaded:$mk" "$count plugin(s) from $mk load from the marketplace directory (for example $example_loaded) while the registry cache holds an older snapshot (for example $example_cached); a tool resolving through the registry reads the snapshot, the session does not" "$mk"
done <<<"$INV_DIVERGENCE"

progress E "plugins"

NUL_FIELDS=()
nul_fields() {
  local opt x bin="$DOCS_TMP/fields.bin"
  NUL_FIELDS=()
  for opt in -d --decode -D; do
    if base64 "$opt" <<<"$1" >"$bin" 2>/dev/null; then
      while IFS= read -r -d '' x; do NUL_FIELDS+=("$x"); done <"$bin"
      return 0
    fi
  done
  return 1
}

E_ROW_BAD=0
e_rows() {
  local i
  nul_fields "$(ejq -R -s -r '
    def b64: test("^([A-Za-z0-9+/]{4})*([A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$");
    [split("\n")[] | sub("\r$"; "") | select(. != "") | [splits("[ \t]+") | select(. != "")]
     | if length == 7 and all(.[]; . == "-" or b64)
       then ["ok"] + map(if . == "-" then "" else @base64d | gsub("\u0000"; "") end)
       else [length | tostring, "", "", "", "", "", "", ""] end]
    | flatten | map(. + "\u0000") | add // "" | @base64')" || NUL_FIELDS=()
  for ((i = 0; i + 7 < ${#NUL_FIELDS[@]}; i += 8)); do
    if [[ "${NUL_FIELDS[i]}" == ok ]]; then
      row E "${NUL_FIELDS[@]:i+1:7}"
    else
      E_ROW_BAD=$((E_ROW_BAD + 1))
      row E plugin-state not-inspectable none "settings" "row-undecodable:$E_ROW_BAD" \
        "a category E row came back with ${NUL_FIELDS[i]} fields or a field that does not decode, so the plugin check it carried went unreported" -
    fi
  done
}

KNOWN_MK_JSON=null
if [[ -n "$USER_DIR" && -f "$USER_DIR/plugins/known_marketplaces.json" ]]; then
  KNOWN_MK_JSON="$(tr -d '\r' <"$USER_DIR/plugins/known_marketplaces.json" | ejq -c '.')"
  KNOWN_MK_JSON="${KNOWN_MK_JSON:-null}"
fi
E_CTX="$(
  {
    e_scope "$USER_OK" "$USER_SETTINGS"
    e_scope "$PROJECT_OK" "$SETTINGS"
    e_scope "$LOCAL_OK" "$LOCAL"
    printf '%s\n' "$KNOWN_MK_JSON" "$INVENTORY_JSON"
  } | ejq -c -s '{user: .[0], project: .[1], local: .[2], known: .[3], inv: .[4]}'
)"

if [[ -n "$E_CTX" ]]; then
  DEP_RECS=""
  dep_parse=()
  nul_fields "$(printf '%s\n' "$E_CTX" | ejq -r "${E_ARGS[@]}" "$E_DEFS"'
    . as $c | [enabled | to_entries[] | .key as $i | .value as $k
    | ([$c.inv.plugins[]? | select(type == "object" and .plugin == $k and (.status == "OK" or .status == "NO-HOOKS"))] | first | .path) as $p
    | ($i | tostring), (if ($p | type) == "string" then $p else "" end) | gsub("\u0000"; "") + "\u0000"] | add // "" | @base64')" || NUL_FIELDS=()
  for ((j = 0; j + 1 < ${#NUL_FIELDS[@]}; j += 2)); do
    di="${NUL_FIELDS[j]}"
    dpath="${NUL_FIELDS[j + 1]//\\//}"
    manifest="${dpath%/}/.claude-plugin/plugin.json"
    if [[ -z "$dpath" ]]; then
      DEP_RECS+="{\"i\":$di,\"deps\":null,\"why\":\"no install path resolved in the plugin inventory\"}"$'\n'
    elif [[ ! -e "$manifest" ]]; then
      DEP_RECS+="{\"i\":$di,\"deps\":[]}"$'\n'
    elif [[ ! -f "$manifest" || ! -r "$manifest" ]]; then
      DEP_RECS+="{\"i\":$di,\"deps\":null,\"why\":\"its plugin.json is not a readable file\"}"$'\n'
    else
      text=""
      IFS= read -r -d '' text <"$manifest"
      dep_parse+=("$di" "${text//$'\r'/}")
    fi
  done
  if [[ ${#dep_parse[@]} -gt 0 ]]; then
    DEP_RECS+="$(printf '%s\0' "${dep_parse[@]}" | base64 | tr -d '\r\n' | ejq -R -c '
      @base64d | split("\u0000")[:-1] as $f | range(0; $f | length; 2) as $j | ($f[$j] | tonumber) as $i
      | (if ($f[$j + 1] | test("^[[:space:]]*$")) then null else (try ($f[$j + 1] | fromjson | {v: .}) catch null) end)
      | if . == null then {i: $i, deps: null, why: "its plugin.json is not valid JSON"}
        else .v | {i: $i, deps: (if type == "object" then (.dependencies // []) else null end), why: "plugin.json is not an object or its dependencies is not an array"} end')"
  fi

  if e_out="$(printf '%s\n%s' "$E_CTX" "$DEP_RECS" | ejq -r -s "${E_ARGS[@]}" "$E_DEFS"'
    .[0] as $c | (.[1:] | map(select(type == "object"))) as $recs
    | ($c | scopes) as $S
    | ($c | enabled) as $en
    | (reduce $recs[] as $r ({}; if ($r.i | type) == "number" and $r.i < ($en | length) then .[$en[$r.i]] = $r else . end)) as $R
    | ([$en[] as $k | $R[$k].deps as $d | select(($d | type) == "array") | $d[] | depkey($k) | select(type == "string") | {dep: ., by: $k}]
       | group_by(.dep) | map({key: .[0].dep, value: ([.[].by] | unique)}) | from_entries) as $D
    | ([($c.user, $c.project, $c.local) | obj | .extraKnownMarketplaces | obj | keys[]] + ($c.known | obj | keys)
       | map({key: ., value: true}) | from_entries) as $K
    | ($c.project | obj | .extraKnownMarketplaces | obj) as $PD
    | (
        ($en[] as $k | $R[$k] as $r | select(($r.deps | type) != "array")
          | ["dependency-disabled", "not-inspectable", "none", $S[holder($S; $k)].surface, "dependencies-unread:" + $k,
             "\($k) is enabled but its declared dependencies were not read (\($r.why // "no install record")); a disabled dependency of it would go unreported", "-"]),
        (range(0; $S | length) as $i | $S[$i] as $x | $x.e | to_entries[] | select(.value == false) | .key as $k
          | holder($S; $k) as $h
          | if $h == $i and ($D | has($k)) then
              ["dependency-disabled", "finding", "warning", $x.surface, "dependency-disabled:" + $k,
               "\($k) is disabled (\($x.label)) but enabled plugin(s) \($D[$k] | join(", ")) declare it as a dependency; a plugin whose dependency is disabled is itself disabled at the next plugin load", "/enabledPlugins/" + $k]
            else
              ["disabled-plugin", "ok", "none", $x.surface, "disabled-plugin:" + $k,
               "\($k) is false in \($x.label)" + (if $h > $i and $S[$h].e[$k] == true then "; shadowed by true at \($S[$h].label)" else "" end), "-"]
            end),
        ($S[] as $x | select($x.label != "user") | $x.e | keys[] | select(. != "") as $k | ($k | mk) as $m | select($m != "builtin" and ($K | has($m) | not))
          | ["marketplace-known", "finding", "error", $x.surface, "unknown-marketplace:" + $k, "\($k) names marketplace \($m), which no scope registers", "/enabledPlugins/" + $k]),
        ($S[] as $x | select($x.label != "user")
          | [$x.e | keys[] | select(mk as $m | ($K | has($m)) and ($PD | has($m) | not))] | select(length > 0)
          | ["drift", "skip", "none", $x.surface, "drift-coverage:" + $x.surface,
             "\(length) enabledPlugins key(s) in \($x.surface) name a marketplace \(if $x.label == "project" then "this file" else $sp end) does not declare, so they were not diffed: \(map(disp) | join(", "))", "-"])
      )
    | emit')"; then
    e_rows <<<"$e_out"
  else
    row E plugin-state skip none "settings" "plugin-state-unread" "the enabledPlugins program failed; dependency, marketplace and coverage rows not decided" -
  fi
else
  row E plugin-state skip none "settings" "plugin-state-unread" "the settings scopes could not be assembled for the enabledPlugins rows; dependency, marketplace and coverage rows not decided" -
fi

DRIFT_JSON='[]'
DRIFT_STATE=skipped
if [[ "${SETTINGS_AUDIT_ENGINE_SKIP_DRIFT:-0}" != "1" && $PROJECT_OK -eq 1 && -f "$SCRIPT_DIR/check-plugin-drift.sh" ]]; then
  progress E "plugin drift (check-plugin-drift.sh)"
  drift_tmp="$(mktemp)"
  NO_COLOR=1 CLAUDE_SETTINGS_FILE="$SETTINGS" SETTINGS_AUDIT_OUTPUT_JSON="$drift_tmp" \
    bash "$SCRIPT_DIR/check-plugin-drift.sh" >/dev/null 2>&1
  if [[ -s "$drift_tmp" ]] && jq empty "$drift_tmp" 2>/dev/null; then
    DRIFT_JSON="$(tr -d '\r' <"$drift_tmp")"
    DRIFT_STATE=ran
  fi
  rm -f "$drift_tmp"
fi
drift_rows() {
  local out
  if out="$(printf '%s\n' "$DRIFT_JSON" | ejq -r "${E_ARGS[@]}" "$E_DEFS $2")"; then
    e_rows <<<"$out"
  else
    row E drift not-inspectable none "$SURF_SETTINGS" "drift-$1-unread" "the drift findings could not be read for the $1 rows, so they went unreported" -
  fi
}
if [[ "$DRIFT_STATE" == "ran" ]]; then
  drift_rows skipped '.[] | select(type == "object" and .status == "skipped")
    | (.key | tostring) as $mk
    | ["drift", "skip", "none", $sp, "drift-skipped:" + $mk, "marketplace \($mk) not diffed: \(.skip_reason // "")", "-"]
    | emit'
  drift_rows orphan '.[] | select(type == "object") | .orphans[]? | select(type == "object")
    | "\(.name)@\(.marketplace)" as $k | (.marketplace | tostring) as $mk
    | (if (.reason | type) == "string" and .reason != "" then " (" + .reason + ")" else "" end) as $why
    | if .enabled == false then
        ["drift-orphan", "finding", "info", $sp, "orphan-disabled:" + $k,
         "\($k) is disabled and gone from the \($mk) catalog; the entry is removable" + $why, "/enabledPlugins/" + $k]
      elif .enabled == true then
        ["drift-orphan", "finding", "warning", $sp, "orphan-enabled:" + $k,
         "\($k) is enabled but no longer in the \($mk) catalog; review before removing" + $why, "/enabledPlugins/" + $k]
      else
        ["drift-orphan", "finding", "warning", $sp, "orphan-nonboolean:" + $k,
         "\($k) holds \(.enabled | tojson | disp), neither true nor false, and is no longer in the \($mk) catalog; review before removing" + $why, "/enabledPlugins/" + $k]
      end
    | emit'
  if [[ -n "$E_CTX" ]]; then
    e_rows < <(printf '%s\n%s\n' "$E_CTX" "$DRIFT_JSON" | ejq -r -s "${E_ARGS[@]}" "$E_DEFS"'
      .[0] as $c
      | ([($c.user, $c.project, $c.local) | obj | .enabledPlugins | obj | keys[]] | map({key: ., value: true}) | from_entries) as $A
      | .[1] | if type == "array" then .[] else empty end | select(type == "object")
      | .key as $mk
      | [.new_upstream[]? | select(type == "object" and (.name | type) == "string" and (.marketplace | type) == "string")
         | .name + "@" + .marketplace | . as $k | select($A | has($k) | not)] | unique
      | select(length > 0)
      | ["drift-new", "ok", "none", $sp, "drift-new:\($mk)",
         "\(length) plugin(s) in the \($mk) catalog have no enabledPlugins entry in any scope (for example \(.[0] | disp))", "-"]
      | emit')
  fi
  drift_rows rename '.[] | select(type == "object") | .renames[]? | select(type == "object" and (.to | type) == "string")
    | ["drift-rename", "finding", "warning", $sp, "possible-rename:\(.from)->\(.to)@\(.marketplace)",
       (if .source == "renames" then
          "\(.from) is renamed to \(.to) in the \(.marketplace) catalog; replace the key in this file, or open a Claude Code session in this checkout and commit the rewrite it makes"
        else
          "\(.from) may have been renamed to \(.to) in \(.marketplace); confirm before editing the key"
        end),
       "/enabledPlugins/\(.from)@\(.marketplace)"]
    | emit'
  drift_rows removed '.[] | select(type == "object") | .removed[]? | select(type == "object")
    | "\(.name)@\(.marketplace)" as $k | (.marketplace | tostring) as $mk
    | ["drift-removed", "finding",
       (if .enabled == false then "info" else "warning" end),
       $sp, "removed:" + $k,
       "\($k) is removed per the \($mk) catalog renames map; remove the key from this file, or open a Claude Code session in this checkout and commit the rewrite it makes",
       "/enabledPlugins/" + $k]
    | emit'
else
  row E drift skip none "$SURF_SETTINGS" "drift-not-run" "plugin drift not computed (skipped, no project settings, or the drift script produced no document)" -
fi

progress F "environment variables"

if [[ $PROJECT_OK -eq 1 ]]; then
  if LC_ALL=C grep -Eq "$SECRET_RE" < <(tr -d '\r' <"$SETTINGS"); then
    row F secrets finding error "$SURF_SETTINGS" "secret-shaped-value" "a token-shaped value is present in the tracked settings file; move it to settings.local.json or a credential store" /env
  else
    row F secrets ok none "$SURF_SETTINGS" "no-secret-shaped-value" "no token-shaped value in settings.json" -
  fi
  while IFS= read -r ek; do
    [[ -n "$ek" ]] || continue
    if [[ -n "$EV" ]]; then
      if grep -qF -- "\`$ek\`" "$EV"; then
        row F documented-var ok none "$SURF_SETTINGS" "documented-on-env-vars:$ek" "$ek is documented on env-vars" -
      else
        row F documented-var finding info "$SURF_SETTINGS" "not-on-env-vars-page:$ek" "$ek is not on the env-vars page; it may be documented elsewhere or be a justified custom variable (the model decides)" "/env/$ek"
      fi
    else
      row F documented-var not-inspectable none "$SURF_SETTINGS" "env-page-not-fetched:$ek" "env-vars was not read this run; documentation status of $ek not decided" -
    fi
  done < <(jqf "$SETTINGS" -r '(.env // {}) | keys_unsorted[] | [.] | @tsv')
fi
FUNCTION_HOOKS_PTR="https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off"
FUNCTION_HOOKS_Q="$(mods_quote CLAUDE_CODE_ENABLE_FUNCTION_HOOKS)"
f_function_hooks() {
  [[ "$1" -eq 1 ]] || return 0
  [[ "$(jqf "$2" -r '(.env // {}) | if type == "object" and has("CLAUDE_CODE_ENABLE_FUNCTION_HOOKS") then "set" else "" end')" == "set" ]] || return 0
  if [[ -z "$FUNCTION_HOOKS_Q" ]]; then
    row F function-hooks-flag-dead not-inspectable none "$3" "function-hooks-flag-dead" "CLAUDE_CODE_ENABLE_FUNCTION_HOOKS is set in env; whether Claude Code still reads it could not be confirmed: the mods overview was not read this run or no longer holds a sentence on it; check $FUNCTION_HOOKS_PTR" -
  else
    row F function-hooks-flag-dead finding warning "$3" "function-hooks-flag-dead" "CLAUDE_CODE_ENABLE_FUNCTION_HOOKS is set in env; this audit treats it as a dead mods switch, and $FUNCTION_HOOKS_Q Remove it and check the levers that turn mods off: $FUNCTION_HOOKS_PTR" "/env/CLAUDE_CODE_ENABLE_FUNCTION_HOOKS"
  fi
}
f_function_hooks "$USER_OK" "$USER_SETTINGS" "$SURF_USER"
f_function_hooks "$PROJECT_OK" "$SETTINGS" "$SURF_SETTINGS"
f_function_hooks "$LOCAL_OK" "$LOCAL" "$SURF_LOCAL"

progress G "skill listing and skillOverrides"

DEBUG_LOG=""
DEBUG_LOG_PROVENANCE="explicit"
if [[ -n "$DEBUG_LOG_ARG" && -f "$DEBUG_LOG_ARG" ]]; then
  DEBUG_LOG="$DEBUG_LOG_ARG"
elif [[ -n "${CLAUDE_CODE_DEBUG_LOGS_DIR:-}" && -f "${CLAUDE_CODE_DEBUG_LOGS_DIR}" ]]; then
  DEBUG_LOG="$CLAUDE_CODE_DEBUG_LOGS_DIR"
else
  DEBUG_LOG_PROVENANCE="discovered"
  debug_dir="${SETTINGS_AUDIT_ENGINE_DEBUG_DIR:-}"
  [[ -z "$debug_dir" && -n "$USER_DIR" ]] && debug_dir="$USER_DIR/debug"
  if [[ -d "$debug_dir" ]]; then
    DEBUG_LOG="$(find "$debug_dir" -maxdepth 1 -name '*.txt' -type f -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -n 1 | cut -d' ' -f2- || true)"
    if [[ -z "$DEBUG_LOG" ]]; then
      newest=""
      for f in "$debug_dir"/*.txt; do
        [[ -f "$f" ]] || continue
        if [[ -z "$newest" || "$f" -nt "$newest" ]]; then newest="$f"; fi
      done
      DEBUG_LOG="$newest"
    fi
  fi
fi
G_JSON='{"measured":false}'
if [[ -n "$DEBUG_LOG" ]]; then
  if [[ "$DEBUG_LOG_PROVENANCE" == "discovered" ]] && grep -qF -- "$PROJECT_ROOT" "$DEBUG_LOG" 2>/dev/null; then
    DEBUG_LOG_PROVENANCE="project"
  fi
  gline="$(grep -E 'Skill listing over budget: [0-9]+ skills, [0-9]+ chars > [0-9]+ budget' "$DEBUG_LOG" 2>/dev/null | tail -n 1 || true)"
  if [[ -n "$gline" ]]; then
    g_skills="$gline" g_chars="$gline" g_budget="$gline"
    g_re='.*over budget: ([0-9]+) skills'
    [[ "$gline" =~ $g_re ]] && g_skills="${BASH_REMATCH[1]}"
    g_re='.*skills, ([0-9]+) chars'
    [[ "$gline" =~ $g_re ]] && g_chars="${BASH_REMATCH[1]}"
    g_re='.*chars > ([0-9]+) budget'
    [[ "$gline" =~ $g_re ]] && g_budget="${BASH_REMATCH[1]}"
    G_JSON="$(jq -cn --arg log "$DEBUG_LOG" --arg p "$DEBUG_LOG_PROVENANCE" --argjson s "$g_skills" --argjson c "$g_chars" --argjson b "$g_budget" \
      '{measured:true,route:"debug-log",provenance:$p,log:$log,skills:$s,chars:$c,budget:$b,over_by:($c-$b),overflow:true}')"
    row G listing-budget finding warning "settings" "listing-over-budget" "debug log $DEBUG_LOG ($DEBUG_LOG_PROVENANCE): $g_skills skills, $g_chars chars against a $g_budget budget, over by $((g_chars - g_budget)); descriptions of the least-used skills are cut" "skill-listing"
  elif [[ "$DEBUG_LOG_PROVENANCE" == "discovered" ]]; then
    G_JSON="$(jq -cn --arg log "$DEBUG_LOG" '{measured:false,route:"debug-log",provenance:"discovered",log:$log}')"
    row G listing-budget skip none "settings" "listing-unverified" "newest debug log $DEBUG_LOG carries no over-budget warning but does not name this project root, so it may be another session's; pass --debug-log with a log from a session in this project to decide" -
  else
    G_JSON="$(jq -cn --arg log "$DEBUG_LOG" --arg p "$DEBUG_LOG_PROVENANCE" '{measured:true,route:"debug-log",provenance:$p,log:$log,overflow:false}')"
    row G listing-budget ok none "settings" "listing-fits" "debug log $DEBUG_LOG ($DEBUG_LOG_PROVENANCE) carries no over-budget warning; the listing fit its budget in that session" -
  fi
else
  row G listing-budget skip none "settings" "listing-not-measured" "no debug log found (--debug-log, CLAUDE_CODE_DEBUG_LOGS_DIR, or <user dir>/debug/*.txt); measure with /doctor interactively or a --debug relaunch, never report clean" -
fi

G_PLUGINS="$(
  {
    [[ -n "$INSTALLED_JSON" && -f "$INSTALLED_JSON" ]] &&
      tr -d '\r' <"$INSTALLED_JSON" | ejq -c '.plugins | if type == "object" then keys else [] end'
    for gf in "$USER_OK:$USER_SETTINGS" "$PROJECT_OK:$SETTINGS" "$LOCAL_OK:$LOCAL"; do
      [[ "${gf%%:*}" == "1" ]] && tr -d '\r' <"${gf#*:}" | ejq -c '.enabledPlugins | if type == "object" then keys else [] end'
    done
  } | ejq -c -s 'add // [] | map(select(type == "string") | sub("@[^@]*$"; "") | {key: ., value: true}) | from_entries'
)"
[[ -n "$G_PLUGINS" ]] || G_PLUGINS='{}'

G_SCANNED=()
g_overrides() {
  local ok="$1" file="$2" surface="$3" seen kind ptr key prefix
  [[ "$ok" -eq 1 ]] || return 0
  for seen in "${G_SCANNED[@]}"; do
    [[ "$file" -ef "$seen" ]] && return 0
  done
  G_SCANNED+=("$file")
  while IFS=$'\t' read -r kind ptr key prefix; do
    [[ -n "$kind" ]] || continue
    if [[ "$kind" == "plugin" ]]; then
      row G skill-override-plugin finding warning "$surface" "skill-override-plugin:$key" \
        "skillOverrides key $key names plugin $prefix, and plugin skills are not affected by skillOverrides (skills: \"Plugin skills are not affected by \`skillOverrides\`\"; settings-reference: \"Overrides don't apply to plugin skills, which you manage through \`/plugin\`\"), so this entry never takes effect. The reachable levers are enabledPlugins or /plugin for the whole plugin, or disable-model-invocation in the skill's frontmatter, which is the plugin author's to set" \
        "$ptr"
    else
      row G skill-override-plugin skip none "$surface" "skill-override-plugin:$key" \
        "skillOverrides key $key has a colon but $prefix names no plugin in the installed registry or any enabledPlugins key; it may be a nested directory-qualified skill (apps/web:deploy) or a claude.ai-synced skill (anthropic-skills:), and the docs do not settle whether an override reaches it; not decided" -
    fi
  done < <(tr -d '\r' <"$file" | ejq -r --argjson P "$G_PLUGINS" '
    .skillOverrides | if type == "object" then keys_unsorted[] else empty end
    | select(contains(":")) | . as $k | (split(":") | .[0]) as $p
    | [(if $P | has($p) then "plugin" else "unresolved" end),
       ("/skillOverrides/" + ($k | gsub("~"; "~0") | gsub("/"; "~1"))), $k, $p] | @tsv')
}
g_overrides "$USER_OK" "$USER_SETTINGS" "$SURF_USER"
g_overrides "$PROJECT_OK" "$SETTINGS" "$SURF_SETTINGS"
g_overrides "$LOCAL_OK" "$LOCAL" "$SURF_LOCAL"

G_UL_STATE="${SCOPE_STATE["user-local"]:-}"
if [[ -z "$G_UL_STATE" && -n "$USER_DIR" && -f "$LOCAL" && "$LOCAL" -ef "$USER_DIR/settings.local.json" ]]; then
  G_UL_STATE=local
fi
if [[ -n "$G_UL_STATE" && "$G_UL_STATE" != absent ]]; then
  G_UL="$USER_DIR/settings.local.json"
  g_ul_ok=0
  g_ul_report=1
  if [[ "$G_UL_STATE" == local ]]; then
    g_ul_ok=$LOCAL_OK
    g_ul_report=0
  elif [[ "$G_UL_STATE" == ok ]]; then
    g_ul_ok=1
  fi
  if [[ $g_ul_ok -eq 1 ]]; then
    g_ul_n="$(tr -d '\r' <"$G_UL" | ejq -r '.skillOverrides | if type == "object" then length else 0 end')"
    if [[ "${g_ul_n:-0}" =~ ^[0-9]+$ && "${g_ul_n:-0}" -gt 0 ]]; then
      row G skill-override-home-local finding info "user:settings.local.json" "skill-override-home-local" \
        "the user dir's settings.local.json holds skillOverrides entries ($g_ul_n). It is the project-local settings file for sessions started in the home directory only (settings: Project local is .claude/settings.local.json, \"You, in this one project only\"; User is ~/.claude/settings.json), so these entries do not reach sessions in other projects. A user-wide override belongs in settings.json. The /skills menu saves here from a home-rooted session, so this may be intended" \
        /skillOverrides
    fi
  elif [[ $g_ul_report -eq 1 ]]; then
    row G skill-override-home-local not-inspectable none "user:settings.local.json" "skill-override-home-local" \
      "the user dir's settings.local.json is present but unreadable or not valid JSON; whether it holds skillOverrides entries is not decided" -
  fi
fi

progress H "model and effort values"

value_documented() {
  local v="$1" a pat rest ph='^([^<]*)[<][^>]*[>](.*)$'
  shopt -s extglob
  [[ -n "$v" && "$v" != *$'\n'* ]] || return 1
  while IFS= read -r a; do
    if [[ "$a" == *'<'*'>'* ]]; then
      pat="" rest="$a"
      while [[ "$rest" =~ $ph ]]; do
        pat+="${BASH_REMATCH[1]}"
        rest="${BASH_REMATCH[2]}"
        if [[ -n "$rest" ]]; then pat+="+([!${rest:0:1}])"; else pat+='?*'; fi
      done
      pat+="$rest"
      # shellcheck disable=SC2053
      [[ "$v" == $pat ]] && return 0
    elif [[ "$v" == "$a" ]]; then
      return 0
    fi
  done <<<"$2"
  return 1
}

documented_value() {
  local cat="$1" slug="$2" key="$3" v="$4" surface="$5" accepted
  if [[ -z "$SR" ]]; then
    row "$cat" "$slug" not-inspectable none "$surface" "$key:$v" "$SR_UNREAD_WHY; the values $key accepts are not known" -
    return 0
  fi
  accepted="$(type_values "$key")"
  if [[ -z "$accepted" ]]; then
    row "$cat" "$slug" skip none "$surface" "$key:$v" "the Type bullet of $key on settings-reference did not parse to a value set; not decided" -
  elif value_documented "$v" "$accepted"; then
    row "$cat" "$slug" ok none "$surface" "$key:$v" "$v is a value settings-reference documents for $key" -
  else
    row "$cat" "$slug" finding warning "$surface" "$key:$v" "$key is $v, which is not among the values its settings-reference Type bullet documents (${accepted//$'\n'/, })" "/$key"
  fi
}

mc_key="model-config"
MC="${PAGE_FILE[$mc_key]:-}"
MC_CHAINS=""
[[ -n "$MC" ]] && MC_CHAINS="$(awk '
  /^[[:space:]]*```/ { fence = !fence; next }
  fence { next }
  /^#+ / { if (on && length($1) <= lvl) exit; if ($0 ~ /^#+ Fallback model chains$/) { on = 1; lvl = length($1) } next }
  on { print }
' "$MC")"
if [[ -z "$MC" ]]; then
  MC_UNREAD_WHY="model-config was not read this run"
  [[ -z "$SR" ]] && MC_UNREAD_WHY="$SR_UNREAD_WHY, so model-config was not requested"
elif [[ -z "$MC_CHAINS" ]]; then
  MC_UNREAD_WHY="model-config was read but has no Fallback model chains section"
else
  MC_UNREAD_WHY=""
fi

fallback_cap() {
  local t
  t="$(tr '\n' ' ' <<<"$MC_CHAINS")"
  t="${t,,}"
  [[ "$t" =~ (at\ most|up\ to|no\ more\ than|caps\ chains\ at)\ ([0-9]+|one|two|three|four|five|six|seven|eight|nine|ten)(\ [a-z]+){0,2}\ models ]] || return 0
  case "${BASH_REMATCH[2]}" in
    one) echo 1 ;; two) echo 2 ;; three) echo 3 ;; four) echo 4 ;; five) echo 5 ;;
    six) echo 6 ;; seven) echo 7 ;; eight) echo 8 ;; nine) echo 9 ;; ten) echo 10 ;;
    *) echo "${BASH_REMATCH[2]}" ;;
  esac
}

check_h() {
  local file="$1" surface="$2"
  local raw dedup cap mix enforce avail_len req policy key k k2
  for policy in has_denied=deniedModels has_match=availableModelsMatch; do
    key="${policy#*=}"
    k="$file:${policy%%=*}"
    if [[ "${FACT[$k]:-}" == "true" ]]; then
      row H managed-only-model-policy finding warning "$surface" "$key-outside-managed" "$key is set outside managed settings, where Claude Code ignores it, so this model policy is not in force" "/$key"
    fi
  done
  k="$file:has_effort"
  if [[ "${FACT[$k]:-}" == "true" ]]; then
    k2="$file:effort"
    documented_value H effort-level effortLevel "${FACT[$k2]:-}" "$surface"
  fi
  k="$file:has_fallback"
  if [[ "${FACT[$k]:-}" == "true" ]]; then
    k="$file:fb_raw"
    raw="${FACT[$k]:-}"
    k="$file:fb_dedup"
    dedup="${FACT[$k]:-}"
    cap="$(fallback_cap)"
    if [[ -n "$MC_UNREAD_WHY" ]]; then
      row H fallback-chain not-inspectable none "$surface" "fallbackModel-cap" "$MC_UNREAD_WHY; how many fallback models the chain keeps is not known" -
    elif [[ -z "$cap" ]]; then
      row H fallback-chain skip none "$surface" "fallbackModel-cap" "the Fallback model chains section on model-config states no chain length; not decided" -
    else
      if [[ "$dedup" -gt "$cap" ]]; then
        row H fallback-chain finding warning "$surface" "fallbackModel-dedup-length:$dedup" "fallbackModel keeps $dedup distinct entries; model-config caps a chain at most $cap distinct models, so later entries may be ignored" /fallbackModel
      fi
      if [[ "$raw" -gt "$cap" ]]; then
        row H fallback-chain skip none "$surface" "fallbackModel-raw-length:$raw" "fallbackModel has $raw entries against the $cap model-config keeps; a limit on the raw array belongs to the declared schema, which this run does not read; not decided" -
      fi
    fi
  fi
  k="$file:has_avail"
  if [[ "${FACT[$k]:-}" == "true" ]]; then
    k="$file:avail_mix"
    mix="${FACT[$k]:-}"
    if [[ -n "$mix" ]]; then
      row H available-models finding warning "$surface" "availableModels-wildcard-mix:$mix" "a family wildcard ($mix) sits beside a specific model of the same family; the specific entry disables the wildcard" /availableModels
    fi
    k="$file:avail_len"
    avail_len="${FACT[$k]:-}"
  else
    avail_len=0
  fi
  k="$file:enforce"
  enforce="${FACT[$k]:-}"
  if [[ "$enforce" == "true" && "${avail_len:-0}" -eq 0 ]]; then
    req="${SR_REQUIRES[enforceAvailableModels]:-}"
    if [[ -z "$SR" ]]; then
      row H enforce-available not-inspectable none "$surface" "enforceAvailableModels-without-list" "$SR_UNREAD_WHY; the version enforceAvailableModels requires is not known" -
    elif [[ -n "$req" && -z "$CLAUDE_VERSION" ]]; then
      row H enforce-available skip none "$surface" "enforceAvailableModels-without-list" "enforceAvailableModels requires Claude Code v$req and the installed version could not be read; not decided" -
    elif [[ -n "$req" ]] && version_lt "$CLAUDE_VERSION" "$req"; then
      row H enforce-available ok none "$surface" "enforceAvailableModels-without-list" "installed v$CLAUDE_VERSION predates v$req, the first version that reads enforceAvailableModels" -
    else
      row H enforce-available finding error "$surface" "enforceAvailableModels-without-list" "enforceAvailableModels is true with no availableModels; the flag has no effect, so the Default option is not constrained" /enforceAvailableModels
    fi
  fi
}
[[ $PROJECT_OK -eq 1 ]] && check_h "$SETTINGS" "$SURF_SETTINGS"
[[ $LOCAL_OK -eq 1 ]] && check_h "$LOCAL" "$SURF_LOCAL"
[[ $USER_OK -eq 1 ]] && check_h "$USER_SETTINGS" "$SURF_USER"

progress I "deep-link registration"

check_i() {
  local file="$1" surface="$2" k k2
  k="$file:has_deep"
  if [[ "${FACT[$k]:-}" == "true" ]]; then
    k2="$file:deep"
    documented_value I deep-link-value disableDeepLinkRegistration "${FACT[$k2]:-}" "$surface"
  fi
}
[[ $PROJECT_OK -eq 1 ]] && check_i "$SETTINGS" "$SURF_SETTINGS"
[[ $USER_OK -eq 1 ]] && check_i "$USER_SETTINGS" "$SURF_USER"

check_enum() {
  local file="$1" surface="$2" key val
  [[ -n "$SR" ]] || return 0
  while IFS=$'\t' read -r key val; do
    [[ -n "${SR_KEY[$key]:-}" && -n "$(type_values "$key")" ]] || continue
    documented_value H enum-value "$key" "$val" "$surface"
  done < <(jqf "$file" -r 'if type == "object" then to_entries[] | select(.value | type == "string") | select(.key | IN("effortLevel", "disableDeepLinkRegistration") | not) | [.key, .value] | @tsv else empty end')
}
[[ $PROJECT_OK -eq 1 ]] && check_enum "$SETTINGS" "$SURF_SETTINGS"
[[ $USER_OK -eq 1 ]] && check_enum "$USER_SETTINGS" "$SURF_USER"

progress J "known-issues fix versions"

if [[ -f "$KNOWN_ISSUES_FILE" ]]; then
  ki_re='#([0-9]+)\].*[Ff]ixed in v?([0-9]+\.[0-9]+\.[0-9]+)'
  while IFS= read -r line; do
    [[ "$line" =~ $ki_re ]] || continue
    ki_issue="${BASH_REMATCH[1]}" ki_fix="${BASH_REMATCH[2]}"
    if [[ -z "$CLAUDE_VERSION" ]]; then
      row J known-issue-fixed skip none known-issues "fix-version:#$ki_issue" "known-issues records #$ki_issue as fixed in v$ki_fix and the installed Claude Code version could not be read; not decided" -
    elif version_lt "$CLAUDE_VERSION" "$ki_fix"; then
      row J known-issue-fixed ok none known-issues "fix-version:#$ki_issue" "installed v$CLAUDE_VERSION predates v$ki_fix, where #$ki_issue is fixed" -
    else
      row J known-issue-fixed finding info known-issues "fix-version:#$ki_issue" "installed v$CLAUDE_VERSION is at or past v$ki_fix, where known-issues records #$ki_issue as fixed; the workaround may no longer be needed" -
    fi
  done <"$KNOWN_ISSUES_FILE"
fi

progress K "suppression age"

days_to() {
  local y m d era yoe doy
  printf -v "$1" '%s' ""
  [[ "$2" =~ ^([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$ ]] || return 0
  y=$((10#${BASH_REMATCH[1]})) m=$((10#${BASH_REMATCH[2]})) d=$((10#${BASH_REMATCH[3]}))
  ((m <= 2)) && y=$((y - 1))
  era=$((y / 400)) yoe=$((y % 400))
  doy=$(((153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1))
  printf -v "$1" '%s' $((era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468))
}

MAX_DAYS=90
if [[ -n "$MAX_DAYS_SET" ]]; then
  if [[ "$MAX_DAYS_SET" =~ ^[1-9][0-9]{0,5}$ ]]; then
    MAX_DAYS="$MAX_DAYS_SET"
  else
    row K max-days finding warning "$TEAM_RECORD" max-days-invalid "exceptions.max_days is '${MAX_DAYS_SET//[[:cntrl:]]/?}', not a whole number of days from 1; the default of 90 applies" -
  fi
fi
days_to today_days "${SETTINGS_AUDIT_ENGINE_TODAY:-$(date -u +%Y-%m-%d)}"
for entry in "${SUPPRESSION_ENTRIES[@]}"; do
  IFS="$US" read -r s_layer s_source s_id s_check s_claim s_reason s_date <<<"$entry"
  days_to s_days "$s_date"
  if [[ -z "$today_days" || -z "$s_days" ]] || ((s_days > today_days)); then
    row K suppression-age skip none "$s_source" "suppression-age:$s_id" "suppression $s_id ($s_layer layer) is dated '${s_date//[[:cntrl:]]/?}', not a past YYYY-MM-DD date; its age against exceptions.max_days $MAX_DAYS was not judged" -
  elif ((today_days - s_days > MAX_DAYS)); then
    row K suppression-age finding warning "$s_source" "suppression-age:$s_id" "suppression $s_id ($s_check, $s_claim; $s_layer layer) is $((today_days - s_days)) days old (dated $s_date), past exceptions.max_days $MAX_DAYS; reconfirm and re-date it, or remove it (the audit removes nothing); reason: $s_reason" -
  else
    row K suppression-age ok none "$s_source" "suppression-age:$s_id" "suppression $s_id ($s_layer layer) is $((today_days - s_days)) days old, within exceptions.max_days $MAX_DAYS" -
  fi
done

progress assemble "${#REC[@]} fields"
rows_json='[]' findings_json='[]' suppressed_json='[]'
if [[ ${#REC[@]} -gt 0 ]]; then
  {
    IFS= read -r rows_json
    IFS= read -r findings_json
    IFS= read -r suppressed_json
  } < <(printf '%s\0' "${REC[@]}" | base64 | tr -d '\r\n' | ejq -R -c --argjson w "$REC_WIDTH" '
    @base64d | split("\u0000")[:-1] as $f
    | [range(0; $f | length; $w) | $f[. : . + $w]
       | {kind: .[0], category: .[1], check: .[2], status: .[3], severity: .[4], surface: .[5], claim: .[6],
          detail: .[7], anchor: .[8], finding_id: .[9], reason: .[10], date: .[11], layer: .[12], source: .[13]}
       | {kind, row: ({category, check, status, severity, surface, claim, detail}
           + (if .kind == "row" then {} else {anchor, finding_id} end)
           + (if .kind == "suppressed" then {suppressed: {reason, date, layer, source}} else {} end)),
          finding: (if .kind == "finding" then
            {record: "finding", finding_id, identity: {check, claim, sites: [{surface, "anchor/v1": .anchor}]}, severity, category, detail,
             lane: "harness-config/audit", tier: "derived"} else null end)}] as $all
    | [$all[].row], [$all[] | .finding | select(. != null)], [$all[] | select(.kind == "suppressed") | .row]')
fi
lines_json() {
  if [[ $# -gt 0 ]]; then printf '%s\n' "$@" | jq -Rcn '[inputs]'; else echo '[]'; fi
}
personal_json="$(lines_json ${PERSONAL_ONLY[@]+"${PERSONAL_ONLY[@]}"})"
malformed_json="$(lines_json ${MALFORMED[@]+"${MALFORMED[@]}"})"
layers_json="$(printf '%s\n' "${SUPPRESSION_LAYERS[@]}" | jq -Rcn '[inputs | split("\t") | {layer: .[0], source: .[1], state: .[2]}]')"

inv_json="$(jq -c '{inventory:.inventory, levers:(.levers // []), mod_plane:(.mod_plane // []), unreadable:(.unreadable // []), divergence:(.divergence // [])}' <<<"$INVENTORY_JSON")"
version_json="$(jq -cn --arg raw "$CLAUDE_RAW" --arg v "$CLAUDE_VERSION" --arg bin "$CLAUDE_BIN" --arg search "$BIN_SEARCH" \
  '{raw:$raw,version:(if $v == "" then null else $v end),state:(if $v == "" then "unreadable" else "read" end),binary:{path:$bin,key_search:$search}}')"
docs_json="$(jq -c --argjson idx "$DOCS_INDEX_JSON" '{index:$idx,pages:.}' <<<"$DOCS_PAGES_JSON")"

DOC="$(printf '%s\n' \
  "${SCOPES_JSON:-null}" "${rows_json:-null}" "${findings_json:-null}" \
  "${suppressed_json:-null}" "${personal_json:-null}" "${malformed_json:-null}" \
  "${inv_json:-null}" "${COVERAGE_JSON:-null}" "${G_JSON:-null}" \
  "${version_json:-null}" "${docs_json:-null}" "${layers_json:-null}" |
  jq -s \
    --arg root "$PROJECT_ROOT" \
    --arg drift_state "$DRIFT_STATE" \
    --argjson errors "$ERROR_COUNT" \
    '. as [$scopes,$rows,$findings,$suppressed,$personal,$malformed,$inv,$coverage,$listing,$version,$docs,$layers] |
     {engine:"harness-config/audit-engine/1",project_root:$root,claude_version:$version,docs:$docs,scopes:$scopes,
      hook_inventory:$inv,coverage_manifests:$coverage,drift:{state:$drift_state},skill_listing:$listing,
      suppressions:{layers:$layers,applied:$suppressed,personal_only:$personal,malformed:$malformed},
      summary:{rows:($rows|length),findings:($findings|length),errors:$errors,
        warnings:([$findings[]|select(.severity=="warning")]|length),
        info:([$findings[]|select(.severity=="info")]|length)},
      rows:$rows,findings:$findings}')"

if [[ -n "$OUT" ]]; then
  printf '%s\n' "${findings_json:-null}" "${suppressed_json:-null}" |
    jq -s --arg root "$PROJECT_ROOT" \
      '. as [$f,$s] | {schemaVersion:1,producer:"harness-config/audit-engine/1",target:$root,lane:"harness-config/audit",findings:$f,suppressed:$s}' >"$OUT"
fi

if [[ "$MODE" == "json" ]]; then
  jq '.' <<<"$DOC"
else
  DOC="$(jq "$JQ_PRINTABLE"'walk(if type == "string" then printable else . end)' <<<"$DOC")"
  echo "Audit engine"
  echo "============"
  jq -r '"Project root: \(.project_root)"' <<<"$DOC"
  jq -r '.scopes[] | "  \(.label): \(.state) (\(.path))"' <<<"$DOC"
  jq -r '.claude_version | "Claude Code: \(.version // "unreadable") (\(.state); --version printed \"\(.raw)\")"' <<<"$DOC"
  echo "Docs read this run:"
  jq -r '.docs.index | "  index: \(.state) \(.bytes) bytes (\(.url))\(if .reason != "" then "; " + .reason else "" end)"' <<<"$DOC"
  jq -r '.docs.pages[] | "  \(.slug): \(.state) \(.bytes) bytes (\(.source) \(.url_or_path))\(if .reason != "" then "; " + .reason else "" end)"' <<<"$DOC"
  echo
  jq -r '.summary | "Rows: \(.rows)  Findings: \(.findings)  errors=\(.errors) warnings=\(.warnings) info=\(.info)"' <<<"$DOC"
  echo
  echo "Findings:"
  jq -r '.findings[] | "  [\(.severity)] \(.category) \(.identity.check | sub("^harness-config/audit/"; "")) \(.identity.claim)\n      \(.detail)\n      suppress: id \(.finding_id) surface \(.identity.sites[0].surface) anchor \(.identity.sites[0]["anchor/v1"])"' <<<"$DOC"
  echo
  echo "Mod-plane keys set:"
  jq -r '.rows[] | select(.claim | startswith("mod-key-set:")) | "  \(.detail)"' <<<"$DOC"
  echo
  echo "Suppressed:"
  jq -r '.suppressions.layers[]? | "  layer \(.layer): \(.source) (\(.state))"' <<<"$DOC"
  jq -r '.suppressions.applied[]? | "  \(.check | sub("^harness-config/audit/"; "")) \(.claim): \(.suppressed.reason) (\(.suppressed.layer) \(.suppressed.source), \(.suppressed.date))"' <<<"$DOC"
  jq -r '.suppressions.personal_only[]? | "  \(.)"' <<<"$DOC"
  jq -r '.suppressions.malformed[]? | "  malformed: \(.)"' <<<"$DOC"
  echo
  echo "Skipped or not inspectable:"
  jq -r '.rows[] | select(.status=="skip" or .status=="not-inspectable") | "  \(.category) \(.check | sub("^harness-config/audit/"; "")): \(.detail)"' <<<"$DOC"
  echo
  jq -r '.skill_listing | if .measured then "Skill listing: measured from \(.log); overflow=\(.overflow)" else "Skill listing: not measured" end' <<<"$DOC"
  [[ -n "$OUT" ]] && jq -rn --arg out "$OUT" "$JQ_PRINTABLE"'"Findings written to: \($out | printable)"'
fi

[[ $ERROR_COUNT -eq 0 ]] && exit 0
exit 1
