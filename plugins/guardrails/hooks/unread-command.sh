# shellcheck shell=bash

# What a guard does with a command it cannot read: it refuses when the text names a guarded action or
# a recursive delete of a target it cannot place, and lets every other command pass with a notice.

[[ -n "${_GUARDRAILS_UNREAD_COMMAND_LOADED:-}" ]] && return 0
readonly _GUARDRAILS_UNREAD_COMMAND_LOADED=1

_GUARD_UNREAD_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_GUARD_UNREAD_DIR" == "${BASH_SOURCE[0]}" ]] && _GUARD_UNREAD_DIR=.
_GUARD_UNREAD_PATTERNS="$_GUARD_UNREAD_DIR/../core/guarded-text.txt"
_GUARD_UNREAD_RULES=()
_GUARD_UNREAD_ITEMS=()

guard::_unread_rules_load() {
  ((${#_GUARD_UNREAD_RULES[@]})) && return 0
  local line owner option
  [[ -r "$_GUARD_UNREAD_PATTERNS" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" == [A-Z]* ]] || continue
    owner="${line%% *}"
    option="CLAUDE_PLUGIN_OPTION_${owner}_ENABLED"
    [[ "${!option:-true}" != false ]] && _GUARD_UNREAD_RULES+=("${line#* }")
  done <"$_GUARD_UNREAD_PATTERNS"
  if [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_REMOTE_EXEC_ENABLED:-false}" == true ]]; then
    _GUARD_UNREAD_RULES+=('[ /](npx|curl|wget)(.exe)? ')
  fi
  local prefixes="${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES:-}"
  prefixes="${prefixes,,}"
  prefixes="${prefixes//[!a-z0-9_,]/}"
  if [[ -n "${prefixes//,/}" && "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" != false ]]; then
    _GUARD_UNREAD_RULES+=("[ :](${prefixes//,/|})[a-z0-9_]*[}]? ?= ?(0|false|no|off|\\\$)")
  fi
  ((${#_GUARD_UNREAD_RULES[@]}))
}

guard::_unread_blank_quotes_to() {
  local __ub_rest="$2" __ub_out="" __ub_pre __ub_q
  while [[ "$__ub_rest" == *[\'\"]* ]]; do
    __ub_pre=${__ub_rest%%[\'\"]*}
    __ub_q=${__ub_rest:${#__ub_pre}:1}
    __ub_rest=${__ub_rest:${#__ub_pre}+1}
    __ub_out+="$__ub_pre "
    [[ "$__ub_rest" == *"$__ub_q"* ]] || break
    __ub_rest=${__ub_rest#*"$__ub_q"}
  done
  printf -v "$1" '%s' "$__ub_out$__ub_rest"
}

# Adds the simple commands of one spelling of the text to _GUARD_UNREAD_ITEMS.
guard::_unread_split() {
  local t="$1" item word
  local -a items=() words=()
  t="${t//$'\\\n'/ }"
  t="${t//$'`\n'/ }"
  t="${t//$'\r'/ }"
  t="${t//$'\t'/ }"
  t="${t//\\n/;}"
  t="${t//\`/ \$ }"
  t="${t//\\//}"
  t="${t//>&/ > }"
  t="${t//&>/ > }"
  t="${t//[$'\n'|&()]/;}"
  t="${t//[\[\]\{\},]/ }"
  t="${t//>/ > }"
  t="${t//</ < }"
  t="${t,,}"
  IFS=';' read -r -d '' -a items <<<"$t"
  for item in ${items[@]+"${items[@]}"}; do
    [[ "$item" == *[a-z]* ]] || continue
    item="${item//$'\n'/ }"
    IFS=' ' read -r -a words <<<"$item"
    item=" "
    for word in ${words[@]+"${words[@]}"}; do item+="$word "; done
    _GUARD_UNREAD_ITEMS+=("$item")
  done
}

# A recursive delete passes only when every operand is a plain path below the working directory.
guard::_unread_deletes() {
  local item="$1" moved="$2" rest word operands=0
  local -a words=()
  local del_re='[ /](rm|rmdir|rd|ri|del|erase|remove-item)(\.exe)? (.*)$'
  local rec_re=' (-[a-z]*r[a-z]*(:[^ ]*)?|--recursive|/s) ' other_re
  other_re='[ /]find .*(-delete|-exec(dir)? .*[ /]rm|-ok(dir)? .*[ /]rm) |[ /]rsync .*--del|[ /]robocopy .*/(mir|purge|move)'
  other_re+='|rmtree|rmsync|rmdirsync|removesync|remove_dir_all|removeall|rm_rf|remove_entry|[.]delete ?|worktree remove|[ /]shred '
  other_re+='|[ /]mv (-[^ ]* )*(/|~|[.]git)|[ /]dd .*of=/dev/|[ /]mkfs'
  [[ "$item" =~ $other_re ]] && return 0
  [[ "$item" =~ $del_re ]] || return 1
  rest=" ${BASH_REMATCH[3]}"
  [[ "$rest" =~ $rec_re ]] || return 1
  ((moved)) && return 0
  IFS=' ' read -r -a words <<<"$rest"
  for word in "${words[@]}"; do
    case "$word" in
      '>' | '<') break ;;
      -* | /[sqf]) continue ;;
      . | ./ | '*' | './*' | .git | .git/* | */.git | */.git/* | /* | '~'* | [a-z]:* | .. | ../* | */.. | */../* | *'$'*) return 0 ;;
      *) operands=$((operands + 1)) ;;
    esac
  done
  ((operands == 0))
}

# A word that writes a file or runs other code, anywhere in the text.
guard::text_writes() {
  local LC_ALL=C lc="${1,,}"
  local word_re='write|append|unlink|rename|remove|rmtree|delete|truncate|copy|move|chmod|chown|link|mkdir|touch|install|system|popen|spawn|subprocess|eval|exec[a-z]*[ ]*\(|new-item|(out|set|add)-(file|content)'
  word_re+='|(^|[^a-z0-9_])(rm|mv|cp|ln|dd|tee|rsync|sed|perl|curl|wget|tar|unzip|sh|bash|zsh|ni|sc|ac|ri|del|ren)[^a-z0-9_]'
  local mode_re="[\"'][rbt]*[awx][bt+]*[\\]?[\"']|(^|[^=-])>"
  [[ "$lc" =~ $word_re || "$lc" =~ $mode_re ]]
}

guard::text_writes_hooks() {
  local LC_ALL=C lc="${1,,}"
  local path_re='\.git[^a-z0-9]+(worktrees[^ ]*[^a-z0-9])?(hooks|config)|\.gitconfig|\.config[^a-z0-9]+git[^a-z0-9]+config|\.githooks|\.husky|git-(common-)?dir|git-path[^a-z]+(hooks|config)'
  [[ "$lc" =~ $path_re ]] && guard::text_writes "$1"
}

guard::text_names_danger() {
  local LC_ALL=C text="$1" bare item rule moved=0
  guard::_unread_rules_load || return 0
  [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == true ]] && guard::text_writes_hooks "$text" && return 0
  _GUARD_UNREAD_ITEMS=()
  guard::_unread_split "${text//[\'\"]/ }"
  if [[ "$text" == *[\'\"\`]* ]]; then
    guard::_unread_split "${text//[\'\"\`]/}"
    guard::_unread_blank_quotes_to bare "$text"
    guard::_unread_split "$bare"
  fi
  for item in ${_GUARD_UNREAD_ITEMS[@]+"${_GUARD_UNREAD_ITEMS[@]}"}; do
    [[ "$item" =~ [\ /](cd|chdir|pushd|sl|set-location|push-location)\  ]] && moved=1
  done
  for item in ${_GUARD_UNREAD_ITEMS[@]+"${_GUARD_UNREAD_ITEMS[@]}"}; do
    [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_ENABLED:-true}" == true ]] &&
      guard::_unread_deletes "$item" "$moved" && return 0
    for rule in "${_GUARD_UNREAD_RULES[@]}"; do
      [[ "$item" =~ $rule ]] && return 0
    done
  done
  return 1
}

# Returns 1 when the caller must refuse. Otherwise it leaves the notice and ends the guard with exit 0.
# A guard whose own evidence is wider than the shared list names a function in GUARD_UNREAD_CHECK.
guard::pass_unread() {
  local why="$1" text="${COMMAND-}"$'\n'"${2-}"
  [[ -n "${HOOK_REFUSE_PENDING[0]+x}" ]] && hook::refuse_flush
  # A missing reader is a fault of the machine, not of the command, and would leave every call unread.
  [[ "$why" == *"not on PATH"* ]] && return 1
  # block-root-delete-target lifts a text only when it names a delete command.
  [[ -n "${HOOK_BPS_SPAN:-}" ]] && return 1
  if [[ -n "${INPUT-}" ]] && hook::jq_fields "$INPUT" '.tool_input.command'; then
    text+=$'\n'"${HOOK_JQ_FIELDS[0]}"
  fi
  guard::text_names_danger "$text" && return 1
  [[ -n "${GUARD_UNREAD_CHECK-}" ]] && "$GUARD_UNREAD_CHECK" "$text" && return 1
  guard::unread_notice "$why"
  declare -F emit_tel >/dev/null && emit_tel "ok" "unread"
  exit 0
}

guard::unread_notice() {
  [[ "$_GUARD_SAID" == *" unread "* ]] && return 0
  _GUARD_SAID+="unread "
  hook::emit_channels PreToolUse \
    "guardrails: a guard could not read this command ($1). Its text names no guarded action, so the call is allowed." ""
}
