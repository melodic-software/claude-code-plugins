#!/usr/bin/env bash
LANE_RELEASE_DAYS=30

_worktree_plugin_id() {
  local src="${BASH_SOURCE[0]//\\//}" dir rest market plugin
  if [[ "$src" != /* ]]; then
    if [[ "$src" == */* ]]; then
      dir="$(cd -- "${src%/*}" 2>/dev/null && pwd)"
    else
      dir="$PWD"
    fi
    [[ -n "$dir" ]] && src="$dir/${src##*/}"
  fi
  if [[ "$src" == *"/plugins/cache/"* ]]; then
    rest="${src##*"/plugins/cache/"}"
    market="${rest%%/*}"
    rest="${rest#*/}"
    plugin="${rest%%/*}"
    if [[ -n "$market" && -n "$plugin" && "$rest" == */*/* ]]; then
      printf '%s@%s' "$plugin" "$market"
      return 0
    fi
  fi
  return 1
}

resolve_option() {
  local key="$1" name val pid=""
  for name in "${1^^}" "CLAUDE_PLUGIN_OPTION_${1^^}"; do
    val="${!name:-}"
    if [[ "$val" =~ ^[1-9][0-9]*$ ]]; then
      printf '%s' "$val"
      return 0
    fi
  done
  local settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
  if [[ -f "$settings" && -r "$settings" ]]; then
    pid="$(_worktree_plugin_id || true)"
    val=""
    if command -v jq >/dev/null 2>&1; then
      val="$(jq -r --arg k "$key" --arg pid "$pid" '
        (.pluginConfigs | if type == "object" then . else {} end) as $pc
        | ([ (if $pid != "" then $pid else ($pc | keys[] | select(startswith("source-control@"))) end),
             "source-control" ]
           | map($pc[.] | if type == "object" then .options else null end
                 | if type == "object" then .[$k] else null end
                 | select(. != null))
           | first // empty) | tostring' "$settings" 2>/dev/null)" || val=""
    elif command -v python3 >/dev/null 2>&1; then
      val="$(python3 -I -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    pc = d.get("pluginConfigs")
    if not isinstance(pc, dict):
        pc = {}
    pid = sys.argv[3]
    keys = (
        [pid]
        if pid
        else sorted(k for k in pc if isinstance(k, str) and k.startswith("source-control@"))
    ) + ["source-control"]
    for k in keys:
        entry = pc.get(k)
        opts = entry.get("options") if isinstance(entry, dict) else None
        v = opts.get(sys.argv[2]) if isinstance(opts, dict) else None
        if v is not None:
            print(v)
            break
except Exception:
    pass
' "$settings" "$key" "$pid" 2>/dev/null)" || val=""
    fi
    val="${val%$'\r'}"
    if [[ "$val" =~ ^[1-9][0-9]*$ ]]; then
      printf '%s' "$val"
      return 0
    fi
  fi
  printf '%s' "$2"
}

resolve_stale_days() {
  resolve_option worktree_stale_days 14
}

resolve_held_release_days() {
  resolve_option worktree_held_release_days "${1:-$(resolve_stale_days)}"
}

resolve_owner_list() {
  local key="$1" neutral_env="${1^^}" legacy_env="CLAUDE_PLUGIN_OPTION_${1^^}" raw="" settings tok out="" pid=""
  raw="${!neutral_env:-}"
  [[ "$raw" == *'${'* ]] && raw=""
  if [[ -z "$raw" ]]; then
    raw="${!legacy_env:-}"
    [[ "$raw" == *'${'* ]] && raw=""
  fi
  settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
  if [[ -z "$raw" && -r "$settings" ]] && command -v jq >/dev/null 2>&1; then
    pid="$(_worktree_plugin_id || true)"
    raw="$(jq -r --arg k "$key" --arg pid "$pid" '
      (.pluginConfigs | if type == "object" then . else {} end) as $pc
      | ([ (if $pid != "" then $pid
            else ($pc | [keys[] | select(startswith("source-control@"))] | if length == 1 then .[] else empty end)
            end),
           "source-control" ]
         | map($pc[.] | if type == "object" then .options else null end
               | if type == "object" then .[$k] else null end
               | select(. != null))
         | first // empty)
      | if type == "array" then map(tostring | gsub("[[:space:],]"; "!")) | join(",") else tostring end' "$settings" 2>/dev/null)" || raw=""
  fi
  while IFS= read -r tok; do
    [[ "$tok" =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,38}$ ]] && out+="${out:+ }${tok,,}"
  done < <(printf '%s\n' "${raw//[][\"]/}" | tr ', \t' '\n')
  printf '%s' "$out"
}

json_str() {
  local s="$1" out="" c i hex
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  if [[ "$s" == *[$'\x01'-$'\x1f']* ]]; then
    for ((i = 0; i < ${#s}; i++)); do
      c="${s:i:1}"
      if [[ "$c" == [$'\x01'-$'\x1f'] ]]; then
        printf -v hex '\\u%04x' "'$c"
        out+="$hex"
      else
        out+="$c"
      fi
    done
    s="$out"
  fi
  REPLY="\"$s\""
}

lane_sha256() {
  local h
  if command -v sha256sum >/dev/null 2>&1; then
    h="$(sha256sum)"
  else
    h="$(shasum -a 256)" || return 1
  fi
  printf '%s' "${h%% *}"
}

lane_repo_base() {
  local ref
  for ref in refs/remotes/origin/HEAD refs/remotes/origin/main refs/remotes/origin/master; do
    git -C "$1" rev-parse -q --verify "$ref^{commit}" >/dev/null && {
      printf '%s' "$ref"
      return 0
    }
  done
  return 1
}

_lane_load_automation_helper() {
  declare -F automation_conventions_get >/dev/null 2>&1 && return 0
  local here="${BASH_SOURCE[0]%/*}" cand
  for cand in \
    "$here/automation-conventions.sh" \
    "$here/../../lefthook/lib/automation-conventions.sh" \
    "$here/../lib/automation-conventions.sh"; do
    if [[ -s "$cand" ]]; then
      AUTOMATION_CONVENTIONS_DIR="${cand%/*}"
      # shellcheck source=../../lefthook/lib/automation-conventions.sh
      . "$cand" && return 0
    fi
  done
  return 1
}

_lane_automation_helper_folder() {
  local here="${BASH_SOURCE[0]%/*}"
  (cd "$here/../../lefthook/lib" 2>/dev/null || cd "$here" && pwd)
}

_lane_read_automation() {
  _lane_load_automation_helper || return 1
  REPLY="$(git -C "$1" show "$2:automation.json" 2>/dev/null | "automation_conventions_$3" - "$4")"
}

_lane_add_regen_args() {
  local name
  while IFS= read -r name; do
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != . && "$name" != .. ]] && REGEN_ARGS+=(--regenerable "$name")
  done
}

_lane_resolve_convention_home() {
  local key=conventions.home not_a_fix="Not a fix: deleting automation.json or its settings" entry text rc=0 home=""
  LANE_CONV_HOME="" LANE_HOME_WHY=""
  if ! entry="$(git -C "$1" ls-tree --name-only "$2" -- automation.json 2>/dev/null)" ||
    ! text="$([[ -z "$entry" ]] || git -C "$1" show "$2:$entry" 2>/dev/null)"; then
    LANE_HOME_WHY="was not read, because this clone lacks git objects. $not_a_fix. Fix: git -C $1 fetch --refetch origin"
    return 2
  fi
  [[ -n "$entry" ]] || return 1
  if _lane_load_automation_helper; then
    REPLY="$(printf '%s' "$text" | automation_conventions_get_line - "$key")" || rc=$?
    case "$rc" in
      1) return 1 ;;
      0)
        home="${REPLY%/}"
        if [[ -n "$home" && "$home" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$ && "/$home/" != */../* && "/$home/" != */./* ]]; then
          LANE_CONV_HOME="$home"
          return 0
        fi
        LANE_HOME_WHY="gives $key a value other than a repository-relative folder path. $not_a_fix. Fix: set it to a relative directory path such as config or omit it"
        return 2
        ;;
      *)
        LANE_HOME_WHY="$(automation_conventions_unread_reason "$rc" "$key")"
        [[ "$rc" != 3 || "$text" == *'"home"'* || "$text" == *\\u* ]] || return 1
        return 2
        ;;
    esac
  fi
  [[ "$text" == *'"home"'* || "$text" == *\\u* ]] || return 1
  LANE_HOME_WHY="was not read, because automation-conventions.sh is missing or empty in $(_lane_automation_helper_folder). $not_a_fix. Fix: restore it from Git or run the sync that writes it; for an installed plugin, uninstall that plugin and install it again"
  return 2
}

_lane_show_convention_file() {
  local rc=0
  _lane_resolve_convention_home "$1" "$2" || rc=$?
  case "$rc" in
    0) git -C "$1" show "$2:$LANE_CONV_HOME/$3" 2>/dev/null ;;
    1)
      git -C "$1" show "$2:config/$3" 2>/dev/null ||
        git -C "$1" show "$2:docs/conventions/$3" 2>/dev/null
      ;;
    *)
      printf 'worktree-verdicts: automation.json %s\n' "$LANE_HOME_WHY" >&2
      return 2
      ;;
  esac
}

lane_regen_args() {
  REGEN_ARGS=()
  [[ -n "$2" ]] || return 0
  if _lane_read_automation "$1" "$2" list conventions.sourceControl.worktreeRegenerableFolders; then
    _lane_add_regen_args <<<"$REPLY"
    return 0
  fi
  _lane_add_regen_args < <(_lane_show_convention_file "$1" "$2" source-control.yaml |
    LC_ALL=C awk -v STRICT=1 -f "$3" 2>/dev/null |
    LC_ALL=C awk -F '\t' '$1 ~ /^worktree_regenerable_folders\.[0-9]+$/ { print substr($0, length($1) + 2) }')
}

lane_conventions_scalar() {
  local auto_path=""
  [[ -n "$2" ]] || return 0
  case "$4" in
    standards_repository) auto_path="conventions.standardsRepository" ;;
    subject_pattern) auto_path="conventions.sourceControl.subjectPattern" ;;
    pr_title_pattern) auto_path="conventions.sourceControl.prTitlePattern" ;;
    workspace_environment_down) auto_path="conventions.sourceControl.workspaceEnvironmentDown" ;;
    *) ;;
  esac
  if [[ -n "$auto_path" ]] && _lane_read_automation "$1" "$2" get "$auto_path"; then
    printf '%s\n' "$REPLY"
    return 0
  fi
  _lane_show_convention_file "$1" "$2" source-control.yaml |
    LC_ALL=C awk -v STRICT=1 -f "$3" 2>/dev/null |
    LC_ALL=C awk -F '\t' -v k="$4" '$1 == k { print substr($0, length($1) + 2); exit }'
}

_lane_read_automation_down() {
  local key=conventions.sourceControl.workspaceEnvironmentDown not_a_fix="Not a fix: deleting automation.json or its settings" entry text rc=0
  REPLY="" LANE_DOWN_WHY=""
  if ! entry="$(git -C "$1" ls-tree --name-only "$2" -- automation.json 2>/dev/null)" ||
    ! text="$([[ -z "$entry" ]] || git -C "$1" show "$2:$entry" 2>/dev/null)"; then
    LANE_DOWN_WHY="was not read, because this clone lacks git objects. $not_a_fix. Fix: git -C $1 fetch --refetch origin"
    return 2
  fi
  [[ -n "$entry" ]] || return 1
  if _lane_load_automation_helper; then
    REPLY="$(printf '%s' "$text" | automation_conventions_get_line - "$key")" || rc=$?
    case "$rc:$REPLY" in
      0:true | 0:false | 1:*) return "$rc" ;;
      0:*) LANE_DOWN_WHY="gives $key a value other than true or false. $not_a_fix. Fix: set it to true if a worktree needs a down step before it is removed, else to false" ;;
      *) LANE_DOWN_WHY="$(automation_conventions_unread_reason "$rc" "$key")" ;;
    esac
  else
    rc=3
    LANE_DOWN_WHY="was not read, because automation-conventions.sh is missing or empty in $(_lane_automation_helper_folder). $not_a_fix. Fix: restore it from Git or run the sync that writes it; for an installed plugin, uninstall that plugin and install it again"
  fi
  [[ "$rc" != 3 || "$text" == *"${key##*.}"* || "$text" == *\\u* ]] || return 1
  return 2
}

lane_workspace_environment_down() {
  local rc=0 home_rc=0
  [[ -n "$2" ]] || return 1
  _lane_read_automation_down "$1" "$2" || rc=$?
  if ((rc == 2)); then
    LANE_DOWN_WHY="automation.json on the default branch may declare a Workspace environment down command, but it $LANE_DOWN_WHY"
    return 0
  fi
  LANE_DOWN_WHY="declares a Workspace environment down command"
  if ((rc == 0)); then
    [[ "$REPLY" == true ]]
    return
  fi
  _lane_resolve_convention_home "$1" "$2" || home_rc=$?
  if ((home_rc == 2)); then
    LANE_DOWN_WHY="automation.json on the default branch may declare a Workspace environment down command, but it $LANE_HOME_WHY"
    return 0
  fi
  if ((home_rc == 0)); then
    grep -qw down < <(git -C "$1" show "$2:$LANE_CONV_HOME/workspace-environment.md" 2>/dev/null)
    return
  fi
  grep -qw down < <(git -C "$1" show "$2:config/workspace-environment.md" 2>/dev/null ||
    git -C "$1" show "$2:docs/conventions/workspace-environment.md" 2>/dev/null)
}

lane_verdict_file() { printf '%s/verdicts/%s.json' "$1" "$(printf '%s' "$2" | lane_sha256)"; }

lane_held_fingerprint() {
  local wt="$1" rel
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    # portability-ok: GNU stat first, BSD stat -f as the fallback
    printf '%s\t%s\n' "$rel" "$(stat -c '%s:%Z' -- "$wt/$rel" 2>/dev/null || stat -f '%z:%c' -- "$wt/$rel" 2>/dev/null || printf gone)"
  done < <(printf '%s\n' "$2" | LC_ALL=C sort)
}

lane_carried_fingerprint() {
  local wt="$1" rel
  while IFS=$'\t' read -r _ rel _; do
    [[ -n "$rel" ]] || continue
    printf '%s\t%s\n' "$rel" "$({ lane_sha256 <"$wt/$rel"; } 2>/dev/null || printf gone)"
  done <<<"$2"
}

lane_verdict_key() {
  local wt="$1" head idx diff
  LANE_KEY=""
  head="$(git -C "$wt" rev-parse -q --verify HEAD)" || return 1
  idx="$(git -C "$wt" ls-files -s | lane_sha256)" || return 1
  diff="$(git -C "$wt" diff HEAD --binary | lane_sha256)" || return 1
  LANE_KEY="$(printf '%s\n' "$head" "$2" "$idx" "$diff" "$(lane_held_fingerprint "$wt" "$3")" "$4" \
    "$(lane_carried_fingerprint "$wt" "$4")" | lane_sha256)" || return 1
  [[ "$LANE_KEY" =~ ^[0-9a-f]{64}$ ]]
}

lane_current_key() {
  local scripts="$1" repo="$2" path="$3" reason="$4"
  base="$(lane_repo_base "$repo")" || base=""
  lane_regen_args "$repo" "$base" "$5"
  held_rc=0
  held="$(bash "$scripts/worktree-held-files.sh" "$path" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} 2>&1)" || held_rc=$?
  ((held_rc == 0)) && held=""
  ((held_rc <= 1)) || return 2
  inc="$(bash "$scripts/worktree-include.sh" diff "$path" --main-root "$repo" --worktree-only 2>/dev/null)"
  lane_verdict_key "$path" "$reason" "$held" "$inc" || return 1
}

lane_verdict_get() {
  local line days
  LANE_V_HASH="" LANE_V_VERDICT="" LANE_V_EPOCH=""
  [[ -f "$1" ]] || return 1
  IFS= read -r line <"$1" || [[ -n "$line" ]] || return 1
  [[ "$line" =~ ^\{\"key\":\"([0-9a-f]{64})\",\"verdict\":\"(release|keep|publish)\",\"epoch\":([0-9]+), ]] || return 1
  # shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read LANE_V_HASH
  LANE_V_HASH="${BASH_REMATCH[1]}" LANE_V_VERDICT="${BASH_REMATCH[2]}" LANE_V_EPOCH="${BASH_REMATCH[3]}"
  days="$3"
  [[ "$LANE_V_VERDICT" == release ]] && days="$LANE_RELEASE_DAYS"
  ((LANE_V_EPOCH <= $2 && $2 - LANE_V_EPOCH < days * 86400))
}

lane_verdict_put() {
  local file="$1" tmp line key i=12
  tmp="$file.$$.tmp"
  line="{\"key\":\"$2\",\"verdict\":\"$3\",\"epoch\":$4"
  TZ=UTC0 printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "$4"
  line+=",\"at\":\"$REPLY\""
  json_str "$5"
  line+=",\"path\":$REPLY"
  json_str "$6"
  line+=",\"head\":$REPLY"
  json_str "$7"
  line+=",\"reason\":$REPLY"
  json_str "$8"
  line+=",\"keep_reason\":$REPLY"
  json_str "$9"
  line+=",\"why\":$REPLY,\"evidence\":${10}"
  json_str "${11}"
  line+=",\"run\":$REPLY"
  for key in pr model effort cli_version; do
    if [[ -n "${!i:-}" ]]; then
      json_str "${!i}"
      line+=",\"$key\":$REPLY"
    fi
    i=$((i + 1))
  done
  line+="}"
  mkdir -p -- "${file%/*}" || return 1
  if ! printf '%s\n' "$line" >"$tmp" || ! mv -f -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    return 1
  fi
}

lane_verdict_expire() {
  local f
  for f in "$1"/verdicts/*.json; do
    [[ -f "$f" ]] || continue
    lane_verdict_get "$f" "$2" "$3" || rm -f -- "$f"
  done
}
