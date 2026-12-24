#!/usr/bin/env bash
# shellcheck disable=SC2034 # callers read LANE_KEY, LANE_V_* and REGEN_ARGS
LANE_RELEASE_DAYS=30

resolve_option() {
  local key="$1" neutral_env="${1^^}" legacy_env="CLAUDE_PLUGIN_OPTION_${1^^}" val
  val="${!neutral_env:-}"
  if [[ -n "$val" && "$val" != *'${'* && "$val" =~ ^[1-9][0-9]*$ ]]; then
    printf '%s' "$val"
    return 0
  fi
  val="${!legacy_env:-}"
  if [[ -n "$val" && "$val" != *'${'* && "$val" =~ ^[1-9][0-9]*$ ]]; then
    printf '%s' "$val"
    return 0
  fi
  local settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
  if [[ -f "$settings" && -r "$settings" ]]; then
    val=""
    if command -v jq >/dev/null 2>&1; then
      val="$(jq -r --arg k "$key" '
        (.pluginConfigs["source-control@melodic-software"].options[$k]
         // .pluginConfigs["source-control"].options[$k]
         // empty) | tostring' "$settings" 2>/dev/null)" || val=""
    elif command -v python3 >/dev/null 2>&1; then
      val="$(python3 -I -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    pc = d.get("pluginConfigs") or {}
    for k in ("source-control@melodic-software", "source-control"):
        v = (pc.get(k) or {}).get("options", {}).get(sys.argv[2])
        if v is not None:
            print(v)
            break
except Exception:
    pass
' "$settings" "$key" 2>/dev/null)" || val=""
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
  local stale
  stale="$(resolve_stale_days)"
  resolve_option worktree_held_release_days "$stale"
}

resolve_owner_list() {
  local key="$1" neutral_env="${1^^}" legacy_env="CLAUDE_PLUGIN_OPTION_${1^^}" raw="" settings tok out=""
  raw="${!neutral_env:-}"
  [[ "$raw" == *'${'* ]] && raw=""
  if [[ -z "$raw" ]]; then
    raw="${!legacy_env:-}"
    [[ "$raw" == *'${'* ]] && raw=""
  fi
  settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
  if [[ -z "$raw" && -r "$settings" ]] && command -v jq >/dev/null 2>&1; then
    raw="$(jq -r --arg k "$key" '
      (.pluginConfigs["source-control@melodic-software"].options[$k]
       // .pluginConfigs["source-control"].options[$k] // empty)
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
    if [[ -f "$cand" ]]; then
      AUTOMATION_CONVENTIONS_DIR="${cand%/*}"
      # shellcheck source=../../lefthook/lib/automation-conventions.sh
      . "$cand" && return 0
    fi
  done
  return 1
}

lane_regen_args() {
  local name auto_out auto_rc=1
  REGEN_ARGS=()
  [[ -n "$2" ]] || return 0
  if _lane_load_automation_helper; then
    auto_out="$(git -C "$1" show "$2:automation.json" 2>/dev/null |
      automation_conventions_list - conventions.sourceControl.worktreeRegenerableFolders)"
    auto_rc=$?
  fi
  if ((auto_rc == 0)); then
    while IFS= read -r name; do
      [[ "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != . && "$name" != .. ]] && REGEN_ARGS+=(--regenerable "$name")
    done <<<"$auto_out"
    return 0
  fi
  while IFS= read -r name; do
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != . && "$name" != .. ]] && REGEN_ARGS+=(--regenerable "$name")
  done < <(git -C "$1" show "$2:docs/conventions/source-control.yaml" 2>/dev/null |
    LC_ALL=C awk -v STRICT=1 -f "$3" 2>/dev/null |
    LC_ALL=C awk -F '\t' '$1 ~ /^worktree_regenerable_folders\.[0-9]+$/ { print substr($0, length($1) + 2) }')
}

lane_conventions_scalar() {
  local auto_path="" auto_val auto_rc=1
  [[ -n "$2" ]] || return 0
  case "$4" in
    standards_repository) auto_path="conventions.standardsRepository" ;;
    subject_pattern) auto_path="conventions.sourceControl.subjectPattern" ;;
    pr_title_pattern) auto_path="conventions.sourceControl.prTitlePattern" ;;
    workspace_environment_down) auto_path="conventions.sourceControl.workspaceEnvironmentDown" ;;
    *) ;;
  esac
  if [[ -n "$auto_path" ]] && _lane_load_automation_helper; then
    auto_val="$(git -C "$1" show "$2:automation.json" 2>/dev/null |
      automation_conventions_get - "$auto_path")"
    auto_rc=$?
    if ((auto_rc == 0)); then
      printf '%s\n' "$auto_val"
      return 0
    fi
  fi
  git -C "$1" show "$2:docs/conventions/source-control.yaml" 2>/dev/null |
    LC_ALL=C awk -v STRICT=1 -f "$3" 2>/dev/null |
    LC_ALL=C awk -F '\t' -v k="$4" '$1 == k { print substr($0, length($1) + 2); exit }'
}

lane_workspace_environment_down() {
  local auto_val auto_rc=1
  [[ -n "$2" ]] || return 1
  if _lane_load_automation_helper; then
    auto_val="$(git -C "$1" show "$2:automation.json" 2>/dev/null |
      automation_conventions_get - conventions.sourceControl.workspaceEnvironmentDown)"
    auto_rc=$?
    if ((auto_rc == 0)); then
      [[ "$auto_val" == true ]]
      return
    fi
  fi
  grep -qw down < <(git -C "$1" show "$2:docs/conventions/workspace-environment.md" 2>/dev/null)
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
  LANE_V_HASH="${BASH_REMATCH[1]}" LANE_V_VERDICT="${BASH_REMATCH[2]}" LANE_V_EPOCH="${BASH_REMATCH[3]}"
  days="$3"
  [[ "$LANE_V_VERDICT" == release ]] && days="$LANE_RELEASE_DAYS"
  ((LANE_V_EPOCH <= $2 && $2 - LANE_V_EPOCH < days * 86400))
}

lane_verdict_put() {
  local file="$1" tmp line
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
  if [[ -n "${12:-}" ]]; then
    json_str "${12}"
    line+=",\"pr\":$REPLY"
  fi
  if [[ -n "${13:-}" ]]; then
    json_str "${13}"
    line+=",\"model\":$REPLY"
  fi
  if [[ -n "${14:-}" ]]; then
    json_str "${14}"
    line+=",\"effort\":$REPLY"
  fi
  if [[ -n "${15:-}" ]]; then
    json_str "${15}"
    line+=",\"cli_version\":$REPLY"
  fi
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
