#!/usr/bin/env bash
# shellcheck shell=bash source-path=SCRIPTDIR

set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_WARN_PLUGIN_CACHE_WALK_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary warn-plugin-cache-walk PreToolUse open 0
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70

hook::buffer_stdin_to INPUT || exit 0

pcw::command_may_name_config() {
  local s=${1,,} v
  local esc='(^|[^\\])(\\\\)*\\u' re='^[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  if [[ "$s" =~ $esc ]]; then
    [[ "$s" == *.claude[/\\]* || "$s" == *claude_config_dir* ]]
    return
  fi
  while [[ "$s" == *'"command"'* ]]; do
    s=${s#*'"command"'}
    [[ "$s" =~ $re ]] || continue
    v=${BASH_REMATCH[1]}
    [[ "$v" == *.claude[/\\]* || "$v" == *claude_config_dir* ]] && return 0
  done
  return 1
}
pcw::command_may_name_config "$INPUT" || exit 0

hook::require jq "PreToolUse" guardrails "$INPUT"

hook::jq_fields "$INPUT" '.tool_input.command' || exit 0
((HOOK_JQ_FIELDS_NUL)) && exit 0
PCW_TEXT=${HOOK_JQ_FIELDS[0],,}
[[ "$PCW_TEXT" == *.claude[/\\]* || "$PCW_TEXT" == *claude_config_dir* ]] || exit 0

PCW_NL=$'\n'
PCW_WALKERS=" grep egrep fgrep rg find du "
PCW_WRAPPERS=" timeout nice nohup command sudo env time stdbuf ionice xargs "

pcw::unquote_to() {
  local __pcw_rest="$2" __pcw_out="" __pcw_q __pcw_seg
  local __pcw_re='^([^"'\'']*)(["'\''])(.*)$'
  while [[ "$__pcw_rest" =~ $__pcw_re ]]; do
    __pcw_out+=${BASH_REMATCH[1]}
    __pcw_q=${BASH_REMATCH[2]}
    __pcw_rest=${BASH_REMATCH[3]}
    if [[ "$__pcw_rest" == *"$__pcw_q"* ]]; then
      __pcw_seg=${__pcw_rest%%"$__pcw_q"*}
      __pcw_rest=${__pcw_rest#*"$__pcw_q"}
    else
      __pcw_seg=$__pcw_rest
      __pcw_rest=""
    fi
    __pcw_seg=${__pcw_seg//$PCW_NL/ }
    __pcw_out+=${__pcw_seg//[\;\&\|\(\)\`]/ }
  done
  printf -v "$1" '%s' "$__pcw_out$__pcw_rest"
}

pcw::anchor_rest_to() {
  local __pcw_w="$2" __pcw_r
  case "$__pcw_w" in
    *.claude/plugins*) __pcw_r=${__pcw_w#*.claude/plugins} ;;
    *claude_config_dir/plugins*) __pcw_r=${__pcw_w#*claude_config_dir/plugins} ;;
    *'claude_config_dir}/plugins'*) __pcw_r=${__pcw_w#*claude_config_dir\}/plugins} ;;
    *) return 1 ;;
  esac
  [[ -z "$__pcw_r" || "$__pcw_r" == /* ]] || return 1
  printf -v "$1" '%s' "$__pcw_r"
}

pcw::unscoped() {
  local rest="$1" glob=0 one=/ two=// IFS=/
  local -a parts=()
  while [[ "$rest" == *//* ]]; do rest=${rest//"$two"/"$one"}; done
  rest=${rest#/}
  rest=${rest%/}
  [[ -n "$rest" ]] || return 0
  [[ $- == *f* ]] || glob=1
  set -f
  # shellcheck disable=SC2206 # splitting on / is the intent; globbing is off
  parts=($rest)
  ((glob)) && set +f
  [[ "${parts[0]}" == *[\*\?\[]* ]] && return 0
  [[ "${parts[0]}" == cache ]] || return 1
  ((${#parts[@]} >= 4)) || return 0
  [[ "${parts[1]}${parts[2]}${parts[3]}" == *[\*\?\[]* ]] && return 0
  return 1
}

pcw::segment_walks() {
  local w base walker="" wi=-1 i n skip=0 wrapped=0 recursive=0 maxdepth="" hit=0 prev="" r=""
  local explicit=0 pattern_due=0 operands=1 glob=0 IFS=$' \t'
  local -a words=()
  [[ $- == *f* ]] || glob=1
  set -f
  # shellcheck disable=SC2206 # splitting on blanks is the intent; globbing is off
  words=($1)
  ((glob)) && set +f
  n=${#words[@]}

  for ((i = 0; i < n; i++)); do
    w=${words[i]}
    if ((skip)); then
      skip=0
      continue
    fi
    [[ "$w" =~ ^[a-z_][a-z0-9_]*= ]] && continue
    if ((wrapped)); then
      case "$w" in
        -s | -k | -u | -g | -c | -n | -d) skip=1 ;;
        *) ;;
      esac
      [[ "$w" == -* || "$w" =~ ^[0-9][0-9.smhd]*$ ]] && continue
    fi
    base=${w##*/}
    base=${base%.exe}
    if [[ "$PCW_WRAPPERS" == *" $base "* ]]; then
      wrapped=1
      continue
    fi
    [[ -n "$base" && "$PCW_WALKERS" == *" $base "* ]] || return 1
    walker=$base
    wi=$i
    break
  done
  ((wi >= 0)) || return 1

  case "$walker" in
    rg | find | du) recursive=1 ;;
    *) ;;
  esac
  if [[ "$walker" != find && "$walker" != du ]]; then
    for ((i = wi + 1; i < n; i++)); do
      case "${words[i]}" in
        -e | -f | --regexp | --file | --regexp=* | --file=* | --files | --type-list) explicit=1 ;;
        --*) ;;
        -*[ef] | -[ef]?*) explicit=1 ;;
        *) ;;
      esac
    done
    ((explicit)) || pattern_due=1
  fi

  skip=0
  for ((i = wi + 1; i < n; i++)); do
    w=${words[i]}
    if ((skip)); then
      skip=0
      [[ "$prev" == -d && "$w" == recurse ]] && recursive=1
      [[ "$prev" == -maxdepth && "$w" =~ ^[0-9]+$ ]] && maxdepth=$w
      prev=$w
      continue
    fi
    case "$walker" in
      find)
        if ((operands)); then
          case "$w" in
            -h | -l | -p)
              prev=$w
              continue
              ;;
            -* | '!' | ',') operands=0 ;;
            *) ;;
          esac
        fi
        [[ "$w" == -maxdepth ]] && skip=1
        if ((! operands)); then
          prev=$w
          continue
        fi
        ;;
      du) ;;
      *)
        case "$w" in
          --recursive | --dereference-recursive | --directories=recurse) recursive=1 ;;
          -e | -f | --regexp | --file | -d) skip=1 ;;
          -g | --glob | --iglob | -t | --type | --type-not) [[ "$walker" == rg ]] && skip=1 ;;
          --*) ;;
          -*)
            [[ "$w" == *r* ]] && recursive=1
            [[ "$w" == -*[ef] ]] && skip=1
            ;;
          *)
            if ((pattern_due)) && [[ ! "$w" =~ ^[0-9]+$ ]]; then
              pattern_due=0
              prev=$w
              continue
            fi
            ;;
        esac
        ;;
    esac
    if [[ "$w" != -* ]] && pcw::anchor_rest_to r "$w" && pcw::unscoped "$r"; then hit=1; fi
    prev=$w
  done

  ((hit && recursive)) || return 1
  if [[ "$walker" == find && -n "$maxdepth" ]] && ((10#$maxdepth <= 4)); then
    return 1
  fi
  return 0
}

pcw::any_segment_walks() {
  local seg glob=0 IFS=$PCW_NL
  local -a segs=()
  [[ $- == *f* ]] || glob=1
  set -f
  # shellcheck disable=SC2206 # splitting on newlines is the intent; globbing is off
  segs=($1)
  ((glob)) && set +f
  for seg in ${segs[@]+"${segs[@]}"}; do
    pcw::segment_walks "$seg" && return 0
  done
  return 1
}

PCW_TEXT=${PCW_TEXT//\\$PCW_NL/ }
PCW_TEXT=${PCW_TEXT//\\|/ }
PCW_TEXT=${PCW_TEXT//\\;/ }
PCW_TEXT=${PCW_TEXT//\\&/ }
pcw::unquote_to PCW_TEXT "$PCW_TEXT"
PCW_TEXT=${PCW_TEXT//\\//}

pcw::any_segment_walks "${PCW_TEXT//[\;\&\|\(\)\`]/$PCW_NL}" || exit 0

# shellcheck disable=SC2016  # the backticks are literal text in the warning
hook::emit_channels PreToolUse 'guardrails warn-plugin-cache-walk: this command walks the whole plugin cache (every marketplace and every cached version), not one installed plugin version. Search with the Grep or Glob tool rooted at the plugin'\''s installed version directory (its `installPath` in `plugins/installed_plugins.json` under the config directory), and bound any shell walk with `timeout` below the Bash tool'\''s own: a walk the tool times out on can keep running with no parent. The cache layout is internal and undocumented, so this check matches paths loosely. It never blocks.' ""
exit 0
