#!/usr/bin/env bash
# Exit codes: 0 = allow, 2 = block (stderr reason returned to Claude)

set -uo pipefail

_src="${BASH_SOURCE[0]}"
[[ "$_src" == */* ]] || _src="./$_src"
SCRIPT_DIR="$(cd "${_src%/*}" && pwd)"
# shellcheck source=lib/run-marker.sh
source "$SCRIPT_DIR/lib/run-marker.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'TXT'
PreToolUse guard that blocks destructive Bash and PowerShell commands during a clean run. The block
reason ends with the command for the owner to run themselves once they have confirmed the dry-run.

Usage: destructive-guard.sh [--help]   (the hook runner passes PreToolUse JSON on stdin)
  --help                print this help

Exit 0 allow; 2 block (the reason on stderr).
TXT
  exit 0
fi

INPUT="$(cat)"

if [[ "${CLAUDE_PLUGIN_OPTION_CLEAN_DESTRUCTIVE_GUARD_ENABLED:-true}" == "false" ]]; then
  exit 0
fi

CLEAN_SCRIPT_NAMES='clean-caches|clean-build|git-prune|git-tree-reset-batch|git-tree-reset|git-branch-delete|remove-path|clean-batch'
CLEAN_SCRIPT_RE="(^|[[:space:][:punct:]])(${CLEAN_SCRIPT_NAMES})\\.sh([^[:alnum:]_.-]|$)"

is_destructive() {
  local cmd="$1"
  local gopt='((-C|-c|--(config|config-env|git-dir|work-tree|namespace|super-prefix|attr-source|exec-path))[[:space:]]+[^[:space:]]+[[:space:]]+|--[a-zA-Z-]+=[^[:space:]]+[[:space:]]+|(-[pP]|--[a-zA-Z-]+)[[:space:]]+)*'
  local force_re='[[:space:]]-[a-zA-Z]*f|[[:space:]]--force([^[:alnum:]_-]|$)'
  if grep -qE '(^|[[:space:];&|(])rm[[:space:]]' <<<"$cmd" &&
    grep -qE '[[:space:]]-[a-zA-Z]*[rR]|[[:space:]]--recursive([[:space:]]|=|$)' <<<"$cmd" &&
    grep -qE "$force_re" <<<"$cmd"; then
    return 0
  fi
  if grep -qE "git[[:space:]]+${gopt}clean[[:space:]]" <<<"$cmd" &&
    grep -qE "$force_re" <<<"$cmd"; then
    return 0
  fi
  if grep -qE "$CLEAN_SCRIPT_RE" <<<"$cmd" &&
    grep -qE '(^|[^[:alnum:]_-])--apply([^[:alnum:]_-]|$)' <<<"$cmd"; then
    return 0
  fi
  if grep -qE "git[[:space:]]+${gopt}worktree[[:space:]]+remove[[:space:]]" <<<"$cmd" &&
    grep -qE "$force_re" <<<"$cmd"; then
    return 0
  fi
  if grep -qE "git[[:space:]]+${gopt}branch[[:space:]]([^;&|]*[[:space:]])?['\"]?(--delete|-[a-zA-Z]*[dD])" <<<"$cmd"; then
    return 0
  fi
  local push
  while IFS= read -r push; do
    if grep -qE "[[:space:]](['\"]?(--delete|-[a-np-zA-Z]*d)|['\"]?[+]?['\"]?:[^[:space:]'\"])" <<<"$push" &&
      ! grep -qE '[[:space:]](--dry-run|-[a-np-zA-Z]*n[a-np-zA-Z]*)([[:space:]]|$)' <<<"$push"; then
      return 0
    fi
  done < <(grep -oE "git[[:space:]]+${gopt}push[[:space:]][^;&|]*" <<<"$cmd")
  grep -qE "git[[:space:]]+${gopt}reset[[:space:]]+--hard|git[[:space:]]+${gopt}checkout[[:space:]]+--[[:space:]]|git[[:space:]]+${gopt}stash[[:space:]]+(drop|clear)([[:space:]]|$)|Remove-Item[[:space:]].*-Recurse" <<<"$cmd"
}

base_name_to() {
  local _bn="${2##*/}"
  printf -v "$1" '%s' "${_bn##*\\}"
}

argv_destructive() {
  local -a w=("$@")
  local n=${#w[@]} i j sub word base script=0 apply=0
  local -a rest
  local recursive force dry del
  for ((i = 0; i < n; i++)); do
    word="${w[i]}"
    base_name_to base "$word"
    [[ "$word" == "--apply" ]] && apply=1
    [[ "$base" =~ ^(${CLEAN_SCRIPT_NAMES})\.sh$ ]] && script=1
    case "$base" in
      rm)
        recursive=0 force=0
        for ((j = i + 1; j < n; j++)); do
          [[ "${w[j]}" =~ ^-[a-zA-Z]*[rR] || "${w[j]}" =~ ^--recursive(=.*)?$ ]] && recursive=1
          [[ "${w[j]}" =~ ^-[a-zA-Z]*f || "${w[j]}" == --force ]] && force=1
        done
        ((recursive && force)) && return 0
        ;;
      Remove-Item)
        for ((j = i + 1; j < n; j++)); do
          [[ "${w[j]}" == -Recurse* ]] && return 0
        done
        ;;
      git)
        hook::git_resolve_subcommand "$i" "${w[@]}" || continue
        sub="$HOOK_GIT_SUB"
        rest=("${w[@]:HOOK_GIT_SUB_IDX+1}")
        force=0
        for word in "${rest[@]}"; do
          [[ "$word" =~ ^-[a-zA-Z]*f || "$word" == --force ]] && force=1
        done
        case "$sub" in
          clean)
            ((force)) && return 0
            ;;
          worktree)
            [[ "${rest[0]:-}" == remove ]] && ((force)) && return 0
            ;;
          branch)
            for word in "${rest[@]}"; do
              [[ "$word" =~ ^-[a-zA-Z]*[dD] || "$word" =~ ^--delete ]] && return 0
            done
            ;;
          push)
            del=0 dry=0
            for word in "${rest[@]}"; do
              [[ "$word" =~ ^--delete || "$word" =~ ^-[a-np-zA-Z]*d || "$word" =~ ^[+]?:. ]] && del=1
              [[ "$word" == --dry-run || "$word" =~ ^-[a-np-zA-Z]*n[a-np-zA-Z]*$ ]] && dry=1
            done
            ((del && ! dry)) && return 0
            ;;
          reset)
            [[ "${rest[0]:-}" == --hard ]] && return 0
            ;;
          checkout)
            [[ "${rest[0]:-}" == -- ]] && return 0
            ;;
          stash)
            [[ "${rest[0]:-}" == drop || "${rest[0]:-}" == clear ]] && return 0
            ;;
          *) ;;
        esac
        ;;
      *) ;;
    esac
  done
  ((script && apply)) && return 0
  return 1
}

ARGV_HIT=0
GUARD_DEPTH=0
GUARD_DEPTH_MAX=32

guard_parse() {
  ((ARGV_HIT)) && return 0
  if ((GUARD_DEPTH >= GUARD_DEPTH_MAX)); then
    ARGV_HIT=1
    return 0
  fi
  GUARD_DEPTH=$((GUARD_DEPTH + 1))
  local -a _gp_prev_lines=() _gp_prev_hs=() _gp_raw_prev_lines=() _gp_raw_prev_hs=() _gp_feeds=() _gp_subs=() _gp_bodies=()
  local _gp_prev_hd=0 _gp_raw_prev_hd=0 _gp_hd_feed=0 _gp_s _gp_e _gp_start _gp_end
  hook::bash_parse_segments "$1" argv_segment
  local _gp_text=$1
  _gp_bodies=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"})
  ((_gp_hd_feed)) && _gp_feeds=(${_gp_bodies[@]+"${_gp_bodies[@]}"})
  for _gp_e in ${_gp_feeds[@]+"${_gp_feeds[@]}"}; do
    [[ -n "$_gp_e" ]] || continue
    _gp_start="${_gp_e%% *}"
    _gp_e="${_gp_e#* }"
    _gp_end="${_gp_e%% *}"
    hook::_c_locale byte_slice_to _gp_e "$_gp_text" "$_gp_start" $((_gp_end - _gp_start))
    guard_parse "$_gp_e"
  done
  substitutions_to _gp_subs "$_gp_text" ${_gp_bodies[@]+"${_gp_bodies[@]}"}
  local _gp_zsh=0
  [[ -n "${HOOK_SHELL_C_ZSH:-}" || (-n "$HOOK_BPS_ZSH_AS" && "$1" == "$HOOK_BPS_ZSH_FOR") ]] && _gp_zsh=1
  for _gp_s in ${_gp_subs[@]+"${_gp_subs[@]}"}; do
    if ((_gp_zsh)); then
      HOOK_SHELL_C_ZSH=zsh HOOK_SHELL_C_OPERAND="$_gp_s" guard_parse "$_gp_s"
    else
      guard_parse "$_gp_s"
    fi
  done
  GUARD_DEPTH=$((GUARD_DEPTH - 1))
  return 0
}

byte_slice_to() {
  if (($# > 3)); then
    printf -v "$1" '%s' "${2:$3:$4}"
  else
    printf -v "$1" '%s' "${2:$3}"
  fi
}

substitutions_to() {
  local -n _st_out="$1"
  local cmd="$2"
  shift 2
  local -a chars=() bodies=("$@")
  local n i=0 b=0 nb=$# dq=0 hd=0 hd_end=0 c rest start j s
  _st_out=()
  hook::_bps_chars "$cmd"
  n=${#chars[@]}
  while ((i < n)); do
    ((hd && i >= hd_end)) && hd=0
    while ((! hd && b < nb)); do
      rest="${bodies[b]#* }"
      ((${rest%% *} <= i && ${bodies[b]%% *} < i)) || break
      b=$((b + 1))
    done
    if ((! hd && b < nb)); then
      start="${bodies[b]%% *}"
      if ((i >= start)); then
        rest="${bodies[b]#* }"
        hd_end="${rest%% *}"
        rest="${rest#* }"
        b=$((b + 1))
        if [[ "${rest%% *}" == 1 ]]; then
          i=$hd_end
          continue
        fi
        hd=1
      fi
    fi
    c="${chars[i]}"
    case "$c" in
      \\)
        i=$((i + 2))
        continue
        ;;
      "'")
        if ((! dq && ! hd)); then
          i=$((i + 1))
          while ((i < n)) && [[ "${chars[i]}" != "'" ]]; do i=$((i + 1)); done
        fi
        ;;
      '"')
        ((hd)) || dq=$((! dq))
        ;;
      '$')
        if ((dq || hd)) && [[ "${chars[i + 1]-}" == '(' ]]; then
          subst_end_to j $((i + 2))
          hook::_c_locale byte_slice_to s "$cmd" $((i + 2)) $((j - i - 2))
          _st_out+=("$s")
          i=$j
        elif ((! dq && ! hd)) && [[ "${chars[i + 1]-}" == "'" ]]; then
          i=$((i + 2))
          while ((i < n)) && [[ "${chars[i]}" != "'" ]]; do
            [[ "${chars[i]}" == \\ ]] && i=$((i + 1))
            i=$((i + 1))
          done
        fi
        ;;
      '`')
        if ((dq || hd)); then
          s=""
          for ((i++; i < n; i++)); do
            [[ "${chars[i]}" == '`' ]] && break
            [[ "${chars[i]}" == \\ && "${chars[i + 1]-}" == [\$\`\\\"] ]] && i=$((i + 1))
            s+="${chars[i]}"
          done
          _st_out+=("$s")
        fi
        ;;
      '#')
        if ((! dq && ! hd)) && { ((i == 0)) || [[ "${chars[i - 1]}" == [[:space:]\;\&\|\(\)] ]]; }; then
          while ((i + 1 < n)) && [[ "${chars[i + 1]}" != $'\n' ]]; do i=$((i + 1)); done
        fi
        ;;
      *) ;;
    esac
    i=$((i + 1))
  done
}

subst_end_to() {
  local -n _se_out="$1"
  local from="$2" close tail e s
  local -a hs=() he=()
  paren_close_to close "$from"
  hook::_c_locale byte_slice_to tail "$cmd" "$from" $((close - from))
  if [[ "$tail" == *'<<'* ]]; then
    for e in ${bodies[@]+"${bodies[@]}"}; do
      s="${e%% *}"
      ((s >= from)) || continue
      e="${e#* }"
      hs+=("$s")
      he+=("${e%% *}")
    done
    paren_close_to close "$from"
  fi
  _se_out=$close
}

paren_close_to() {
  local -n _pc_out="$1"
  local k="$2" depth=1 hb=0
  while ((k < n)); do
    if ((hb < ${#hs[@]} && k >= hs[hb])); then
      k=${he[hb]}
      hb=$((hb + 1))
      continue
    fi
    case "${chars[k]}" in
      '#')
        if [[ "${chars[k - 1]}" == [[:space:]\;\&\|\(\)] ]]; then
          while ((k + 1 < n)) && [[ "${chars[k + 1]}" != $'\n' ]]; do k=$((k + 1)); done
        fi
        ;;
      \\) k=$((k + 1)) ;;
      "'")
        k=$((k + 1))
        while ((k < n)) && [[ "${chars[k]}" != "'" ]]; do k=$((k + 1)); done
        ;;
      '"')
        k=$((k + 1))
        while ((k < n)) && [[ "${chars[k]}" != '"' ]]; do
          [[ "${chars[k]}" == \\ ]] && k=$((k + 1))
          k=$((k + 1))
        done
        ;;
      '(') depth=$((depth + 1)) ;;
      ')')
        depth=$((depth - 1))
        ((depth)) || break
        ;;
      *) ;;
    esac
    k=$((k + 1))
  done
  _pc_out=$k
}

shell_reads_stdin() {
  local -a a=("$@")
  local n=$# i=0 s=0
  while ((i < n)); do
    case "${a[i]}" in
      --)
        i=$((i + 1))
        break
        ;;
      -o | +o | -O | +O | --rcfile | --init-file) i=$((i + 2)) ;;
      -* | +*)
        [[ "${a[i]}" =~ ^-[A-Za-z]*s[A-Za-z]*$ ]] && s=1
        i=$((i + 1))
        ;;
      *) break ;;
    esac
  done
  ((s || i >= n))
}

ssh_command_to() {
  local -n _sc_out="$1"
  shift
  local -a a=("$@")
  local n=$# i=0 k t IFS=' '
  _sc_out=""
  while ((i < n)) && [[ "${a[i]}" == -* ]]; do
    t="${a[i]}"
    i=$((i + 1))
    [[ "$t" == -- ]] && break
    for ((k = 1; k < ${#t}; k++)); do
      case "${t:k:1}" in
        [BbcDEeFIiJLlmOoPpQRSWw])
          ((k + 1 < ${#t})) || i=$((i + 1))
          break
          ;;
        *) ;;
      esac
    done
  done
  ((i < n)) || return 1
  _sc_out="${a[*]:i+1}"
}

shell_name_to() {
  local -n _sn_out="$1"
  base_name_to _sn_out "$2"
  _sn_out="${_sn_out,,}"
  _sn_out="${_sn_out%.exe}"
}

stdin_script_reader() {
  local -a w=("$@")
  local n=$# i=0 wrapped=0 name line
  while ((i < n)); do
    shell_name_to name "${w[i]}"
    if [[ "${w[i]}" == *=* && "${w[i]}" != -* ]]; then
      :
    elif ((wrapped)) && [[ "${w[i]}" == -* || "${w[i]}" =~ ^[0-9.]+[smhd]?$ ]]; then
      :
    else
      case "$name" in
        sudo | doas | env | timeout | nice | nohup | time | command | exec | stdbuf | setsid) wrapped=1 ;;
        *) break ;;
      esac
    fi
    i=$((i + 1))
  done
  ((i < n)) || return 1
  case "$name" in
    bash | sh | zsh | dash | ksh | mksh) shell_reads_stdin "${w[@]:i+1}" ;;
    ssh) ssh_command_to line "${w[@]:i+1}" && [[ -z "$line" ]] ;;
    *) return 1 ;;
  esac
}

argv_segment() {
  ((ARGV_HIT)) && return 0
  local -a w=("$@") prev_lines=() prev_hs=()
  local -a ops=(${HOOK_SEG_REDIR_OP[@]+"${HOOK_SEG_REDIR_OP[@]}"})
  local -a targets=(${HOOK_SEG_REDIR_TARGET[@]+"${HOOK_SEG_REDIR_TARGET[@]}"})
  local -a hs=()
  local n=$# hd=0 prev_hd=0 i j name line dec cur_line=""
  for ((j = 0; j < ${#ops[@]}; j++)); do
    case "${ops[j]}" in
      '<<' | '<<-') hd=1 ;;
      '<<<') hs+=("${targets[j]}") ;;
      *) ;;
    esac
  done
  for ((j = 1; j < n; j++)); do
    hook::ansi_c_decode_to dec "${w[j]}"
    cur_line+="$dec "
  done
  if ((${HOOK_SEG_EXTRA:-0})); then
    prev_lines=(${_gp_raw_prev_lines[@]+"${_gp_raw_prev_lines[@]}"})
    prev_hs=(${_gp_raw_prev_hs[@]+"${_gp_raw_prev_hs[@]}"})
    prev_hd=$_gp_raw_prev_hd
    [[ -z "$cur_line" ]] || _gp_prev_lines+=("$cur_line")
  else
    prev_lines=(${_gp_prev_lines[@]+"${_gp_prev_lines[@]}"})
    prev_hs=(${_gp_prev_hs[@]+"${_gp_prev_hs[@]}"})
    prev_hd=$_gp_prev_hd
    _gp_raw_prev_lines=(${_gp_prev_lines[@]+"${_gp_prev_lines[@]}"})
    _gp_raw_prev_hs=(${_gp_prev_hs[@]+"${_gp_prev_hs[@]}"})
    _gp_raw_prev_hd=$_gp_prev_hd
    _gp_prev_lines=()
    [[ -z "$cur_line" ]] || _gp_prev_lines+=("$cur_line")
    _gp_prev_hs=(${hs[@]+"${hs[@]}"})
    _gp_prev_hd=$hd
  fi
  if argv_destructive "$@"; then
    ARGV_HIT=1
    return 0
  fi
  for ((i = 0; i < n; i++)); do
    shell_name_to name "${w[i]}"
    case "$name" in
      eval)
        guard_parse "${w[*]:i+1}"
        break
        ;;
      ssh)
        if ssh_command_to line "${w[@]:i+1}" && [[ -n "$line" ]]; then
          guard_parse "$line"
          break
        fi
        ;;
      bash | sh | zsh | dash | ksh | mksh | wsl)
        if hook::shell_c_operand "${w[@]:i}"; then
          guard_parse "$HOOK_SHELL_C_OPERAND"
          break
        fi
        ;;
      *) ;;
    esac
  done
  ((ARGV_HIT)) && return 0
  stdin_script_reader "$@" || return 0
  ((hd || prev_hd)) && _gp_hd_feed=1
  for line in ${hs[@]+"${hs[@]}"} ${prev_hs[@]+"${prev_hs[@]}"}; do
    guard_parse "$line"
  done
  for line in ${prev_lines[@]+"${prev_lines[@]}"}; do
    guard_parse "$line"
    ((ARGV_HIT)) && return 0
  done
  return 0
}

SCRIPT_HIT=0
script_segment() {
  ((SCRIPT_HIT)) && return 0
  if hook::shell_c_operand "$@"; then
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" script_segment
    return 0
  fi
  local -a w=("$@")
  local n=${#w[@]} i=0 base
  while ((i < n)) && [[ "${w[i]}" == *=* && "${w[i]}" != -* ]]; do ((i++)); done
  base_name_to base "${w[i]:-}"
  case "$base" in
    bash | sh)
      for ((i++; i < n; i++)); do [[ "${w[i]}" == -* ]] || break; done
      base_name_to base "${w[i]:-}"
      ;;
    *) ;;
  esac
  [[ "$base" =~ ^(${CLEAN_SCRIPT_NAMES})\.sh$ ]] && SCRIPT_HIT=1
  return 0
}

invokes_clean_script() {
  SCRIPT_HIT=0
  hook::bash_parse_segments "$1" script_segment
  ((SCRIPT_HIT))
}

is_destructive_bash() {
  ARGV_HIT=0
  GUARD_DEPTH=0
  guard_parse "$1"
  ((ARGV_HIT))
}

if ! command -v jq >/dev/null 2>&1; then
  if is_destructive "${INPUT//\"/ }"; then
    {
      echo "BLOCKED by the clean skill's destructive guard (degraded mode: jq not found)."
      echo "Without jq the guard cannot read the command, so destructive commands are blocked outright."
      echo "Install jq to restore the command reading and the owner-runnable command in this reason."
    } >&2
    exit 2
  fi
  exit 0
fi

CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)"
[[ -n "$CMD" ]] || exit 0
SESSION="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)"

refresh_marker() {
  [[ -z "$MARKER_FILE" ]] || run_marker_write "$MARKER_FILE"
}

MARKER_FILE="" MARKER_STATE=""
if run_marker_data_dir_ours "${CLAUDE_PLUGIN_DATA:-}" &&
  run_marker_path_to MARKER_FILE "${CLAUDE_PLUGIN_DATA:-}" "$SESSION"; then
  run_marker_state_to MARKER_STATE "$MARKER_FILE"
  [[ "$MARKER_STATE" != absent ]] || exit 0
fi

TOOL="$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null)"

load_failed() {
  echo "BLOCKED by the clean skill's destructive guard: $SCRIPT_DIR/$1 did not load, so the guard cannot read the command." >&2
  exit 2
}
# shellcheck source=hook-shell-words.sh
source "$SCRIPT_DIR/hook-shell-words.sh" || load_failed hook-shell-words.sh
# shellcheck source=hook-bash-parse.sh
source "$SCRIPT_DIR/hook-bash-parse.sh" || load_failed hook-bash-parse.sh
# shellcheck source=hook-git-parse.sh
source "$SCRIPT_DIR/hook-git-parse.sh" || load_failed hook-git-parse.sh
HOOK_BPS_MEMO=1
[[ "$TOOL" == Bash ]] && hook::bps_user_shell_runs "$CMD"

if [[ -n "$MARKER_STATE" ]]; then
  if invokes_clean_script "$CMD"; then
    MARKER_STATE=live
    refresh_marker
  fi
  if [[ "$MARKER_STATE" == stale ]]; then
    rm -f "$MARKER_FILE"
    exit 0
  fi
fi

display_unsafe() {
  local LC_ALL=C s="$1"
  [[ "$s" == *[$'\x01'-$'\x08'$'\x0a'-$'\x1f'$'\x7f']* ]] && return 0
  [[ "$s" == *$'\xc2'[$'\x80'-$'\x9f'$'\xad']* ]] && return 0
  [[ "$s" == *$'\xcd\x8f'* ]] && return 0
  [[ "$s" == *$'\xd8'[$'\x80'-$'\x85'$'\x9c']* ]] && return 0
  [[ "$s" == *$'\xdb\x9d'* || "$s" == *$'\xdc\x8f'* ]] && return 0
  [[ "$s" == *$'\xe0\xa2'[$'\x90'$'\x91']* || "$s" == *$'\xe0\xa3\xa2'* ]] && return 0
  [[ "$s" == *$'\xe1\x85'[$'\x9f'$'\xa0']* ]] && return 0
  [[ "$s" == *$'\xe1\x9e'[$'\xb4'$'\xb5']* ]] && return 0
  [[ "$s" == *$'\xe1\xa0'[$'\x8b'-$'\x8f']* ]] && return 0
  [[ "$s" == *$'\xe2\x80'[$'\x8b'-$'\x8f'$'\xa8'-$'\xae']* ]] && return 0
  [[ "$s" == *$'\xe2\x81'[$'\xa0'-$'\xaf']* ]] && return 0
  [[ "$s" == *$'\xe3\x85\xa4'* ]] && return 0
  [[ "$s" == *$'\xef\xb8'[$'\x80'-$'\x8f']* ]] && return 0
  [[ "$s" == *$'\xef\xbb\xbf'* || "$s" == *$'\xef\xbe\xa0'* ]] && return 0
  [[ "$s" == *$'\xef\xbf'[$'\xb0'-$'\xbb']* ]] && return 0
  [[ "$s" == *$'\xf0\x91\x82\xbd'* || "$s" == *$'\xf0\x91\x83\x8d'* ]] && return 0
  [[ "$s" == *$'\xf0\x93\x90'[$'\xb0'-$'\xbf']* ]] && return 0
  [[ "$s" == *$'\xf0\x9b\xb2'[$'\xa0'-$'\xa3']* ]] && return 0
  [[ "$s" == *$'\xf0\x9d\x85'[$'\xb3'-$'\xba']* ]] && return 0
  [[ "$s" == *$'\xf3\xa0'[$'\x80'-$'\xbf']* ]] && return 0
  [[ "$s" == *$'\xc2\xa0'* || "$s" == *$'\xe1\x9a\x80'* || "$s" == *$'\xe3\x80\x80'* ]] && return 0
  [[ "$s" == *$'\xe2\x80'[$'\x80'-$'\x8a'$'\xaf']* || "$s" == *$'\xe2\x81\x9f'* ]] && return 0
  [[ "$s" == *$'\xee'* || "$s" == *$'\xef'[$'\x80'-$'\xa3']* ]] && return 0
  [[ "$s" == *$'\xf3'[$'\xb0'-$'\xbf']* || "$s" == *$'\xf4'* ]] && return 0
  return 1
}

command_is_destructive() {
  if [[ "$TOOL" == Bash ]]; then is_destructive_bash "$CMD"; else is_destructive "$CMD"; fi
}
if command_is_destructive; then
  refresh_marker
  {
    echo "BLOCKED by the clean skill's destructive guard (session-scoped skill hook)."
    echo "Destructive commands during a clean run go only through the skill's dry-run -> user-confirmation gate."
    if display_unsafe "$CMD"; then
      echo "Do not retry it another way. The command holds characters that cannot be shown safely, so it is not repeated for the user to run."
    else
      case "$TOOL" in
        Bash)
          echo "Do not retry it another way. Once the user has confirmed the dry-run, ask them to run it themselves with the ! prefix:"
          printf '! %s\n' "$CMD"
          ;;
        PowerShell)
          echo "Do not retry it another way. Once the user has confirmed the dry-run, ask them to run it themselves in PowerShell:"
          printf '%s\n' "$CMD"
          ;;
        *)
          echo "Do not retry it another way. Once the user has confirmed the dry-run, give them the command to run themselves with the ! prefix."
          ;;
      esac
    fi
  } >&2
  exit 2
fi

exit 0
