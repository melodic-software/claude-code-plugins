#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NONCANONICAL_COMMIT_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-noncanonical-commit PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-git.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-git.sh" || exit 70
# shellcheck source=hook-shell-words.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-telemetry.sh" || exit 70
# shellcheck source=hook-git-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-git-parse.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require jq "PreToolUse" guardrails "$INPUT"

hook::jq_fields "$INPUT" '.tool_input.command' '.cwd' '.tool_name' || exit 0

if ((HOOK_JQ_FIELDS_NUL)); then
  guard::refuse_nul
  exit 2
fi

COMMAND="${HOOK_JQ_FIELDS[0]}"
[[ -n "$COMMAND" ]] || exit 0
HOOK_CWD="${HOOK_JQ_FIELDS[1]}"
TOOL_NAME="${HOOK_JQ_FIELDS[2]:-Bash}"
RAW_COMMAND="$COMMAND"

emit_tel() { guard::emit_subject_tel block-noncanonical-commit "$@"; }

allowed() {
  local tok="$1" list=",${CLAUDE_PLUGIN_OPTION_BLOCK_NONCANONICAL_COMMIT_ALLOW:-},"
  [[ "$list" == *,"$tok",* ]]
}

_bnc_literal_jq='def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; .c);
def dq_text: gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; .c);
def plain_param: .Type == "ParamExp" and ([.Excl, .Length, .Width, .IsSet, .Index, .Slice, .Repl, .Names, .Exp] | any | not);
def flat: .Parts[]? | if .Type == "DblQuoted" and (.Dollar | not) then .Parts[]? | if .Type == "Lit" then .Value |= dq_text else . end
  elif .Type == "Lit" then .Value |= lit_text else . end;
def literal_parts: all(flat; IN(.Type; "Lit", "SglQuoted") or plain_param);
def text: [flat | if .Type == "ParamExp" then (if .Short then "$\(.Param.Value)" else "${\(.Param.Value)}" end) else .Value // "" end] | join("");
def static: if all(flat; IN(.Type; "Lit", "SglQuoted")) then text else null end;
def tokens: [.. | objects | select(IN(.Type?; "Lit", "SglQuoted")) | .Value // "" | scan("[A-Za-z_][A-Za-z0-9_]*")];
def own($at):
  if .Type == "CallExpr" and ((.Args // []) | length) == 0 then .Assigns[]? | $at + {set: .Name.Value, words: [.Value // {Parts: []}], odd: (.Array != null or .Index != null), pos: .Pos.Offset}
  elif .Type == "CallExpr" then (.Args[0] | static) as $c | $at + {call: ($c // ""), args: .Args, pos: .Pos.Offset},
    if $c | IN("eval", "source", ".", "trap", "alias") then {spoil_all: true}
    elif ($c | IN("read", "mapfile", "readarray", "unset", "getopts", "vared", "let")) or ($c == "printf" and (.Args[1] // {} | static // "-v" | startswith("-v"))) then {spoil: (.Args[1:] | tokens)}
    else empty end
  elif .Type == "DeclClause" then any(.Args[]?; .Naked and .Name == null and (.Value | static // "-n" | test("^-[xgr]+$") | not)) as $odd
    | .Args[]? | select(.Name != null) | if .Naked then {spoil: [.Name.Value]} else $at + {set: .Name.Value, words: [.Value // {Parts: []}], odd: ($odd or .Array != null or .Index != null), pos: .Pos.Offset} end
  elif .Type == "ForClause" then .Loop | if .Type == "WordIter" then $at + {set: .Name.Value, words: (.Items // []), odd: (.Items == null), pos: .Name.Pos.Offset} else {spoil: tokens} end
  elif (.Type == "BinaryArithm" and (.Op | test("^([-+*/%&|^]|<<|>>)?=$"))) or (.Type == "UnaryArithm" and IN(.Op; "++", "--")) then {spoil: (.X | tokens)}
  elif .Type == "ParamExp" and (.Exp.Op? | IN("=", ":=")) then {spoil: [.Param.Value]}
  else empty end;
def events($at):
  if type == "array" then .[] | events($at)
  elif type != "object" then empty
  elif .Type? == "FuncDecl" then .Name.Value as $n | .Body | events($at | .fn += [$n])
  elif IN(.Type?; "Subshell", "CmdSubst", "ProcSubst") or .Background or .Coprocess then "\(.Pos.Offset)\(.Type?)" as $i | (.Stmts, .Cmd, .Redirs) | events($at | .iso += [$i])
  elif .Type? == "BinaryCmd" and (.Op | IN("|", "|&")) then (.X, .Y) | "\(.Pos.Offset)|" as $i | events($at | .iso += [$i])
  else own($at), (.[] | events($at)) end;
[events({fn: [], iso: []})] as $all
| [$all[] | select(.call != null)] as $calls
| [$all[] | .spoil[]?] as $spoiled
| any($all[]; .spoil_all) as $spoiled_all
| def visible($s; $u; $d): ($s.fn | length) as $n | ($s.iso | length) as $i
    | if $d > 8 or $u.iso[0:$i] != $s.iso then false
      elif $s.fn == $u.fn then $s.pos < $u.pos
      elif $s.fn == $u.fn[0:$n] then [$calls[] | select(.call == $u.fn[$n])] as $c | ($c | length) > 0 and all($c[]; . as $c | visible($s; $c; $d + 1))
      else false end;
def known($u; $d): . as $n | def literal($at): literal_parts and all(flat | select(.Type == "ParamExp") | .Param.Value; known($at; $d + 1));
  if $d > 8 then false
  elif test("^[1-9]$") then ($u.fn[-1] // "") as $f | [$calls[] | select(.call == $f)] as $c
    | $f != "" and ($c | length) > 0 and (any($calls[]; (.call | IN("shift", "set")) and .fn[-1] == $f) | not)
      and all($c[]; . as $c | $c.args[$n | tonumber] // null | . != null and literal($c))
  else [$all[] | select(.set == $n)] as $s
    | ($spoiled_all or ($spoiled | index([$n])) != null | not) and any($s[]; visible(.; $u; 0))
      and all($s[]; . as $x | (.odd | not) and all(.words[]; literal($x))) end;
[$calls[] | select(any(.args[]; static == "commit")) | . as $u | .args[] | select(text | . == $v or (startswith("-") and endswith($v)))
  | literal_parts and all(flat | select(.Type == "ParamExp") | .Param.Value; known($u; 0))]
| length > 0 and all'

message_text_is_literal() {
  local v="$1" name sh="" set_here=0
  local re='\$\{?([A-Za-z_][A-Za-z0-9_]*|[1-9])' re_set
  local -a to=()
  [[ "$v" != *'$('* && "$v" =~ $re ]] || return 1
  while [[ "$v" =~ $re ]]; do
    v="${v#*"${BASH_REMATCH[0]}"}"
    name="${BASH_REMATCH[1]}"
    re_set="(^|[^A-Za-z0-9_])(${name}\\+?=|for[[:space:]]+${name}[[:space:]])"
    [[ "$name" == [1-9] ]] && re_set='\([[:space:]]*\)|(^|[^A-Za-z0-9_])function[[:space:]]'
    [[ "$RAW_COMMAND" =~ $re_set ]] && set_here=1
  done
  ((set_here)) && hook::_bps_find_shfmt && sh=$(hash -t shfmt) || return 1
  command -v timeout >/dev/null 2>&1 && to=(timeout "${HOOK_BPS_TIMEOUT:-5}")
  printf '%s' "$RAW_COMMAND" | ${to[@]+"${to[@]}"} "$sh" -ln bash --to-json 2>/dev/null |
    jq -e --arg v "$1" "$_bnc_literal_jq" >/dev/null 2>&1
}

msg_value_interpolates() {
  local v="$1" esc d body re_hd hd rest pre close depth i
  if [[ -n "${PS_HERESTRING_PLACEHOLDER+x}" && "$v" == "$PS_HERESTRING_PLACEHOLDER" ]]; then
    [[ "$RAW_COMMAND" == *'@"'* ]]
    return
  fi
  if [[ "$TOOL_NAME" == "PowerShell" ]]; then
    local re_ps='(^|[[:space:]])-(-m[a-z]*|[a-z]*m)(=|[[:space:]]+)?@?"([^"]|"")*[$`]'
    [[ "$RAW_COMMAND" =~ $re_ps ]]
    return
  fi
  [[ "$v" == *['$`']* ]] || return 1
  esc="${v//\\/\\\\}"
  esc="${esc//\"/\\\"}"
  esc="${esc//\$/\\\$}"
  esc="${esc//\`/\\\`}"
  rest="${RAW_COMMAND//"m '$v'"/}"
  rest="${rest//"m'$v'"/}"
  rest="${rest//"='$v'"/}"
  rest="${rest//"m \"$esc\""/}"
  rest="${rest//"=\"$esc\""/}"
  [[ "$rest" != "$RAW_COMMAND" && "$rest" != *"$v"* && "$rest" != *"$esc"* ]] && return 1
  [[ "$v" =~ ^\$(\{[A-Za-z_][A-Za-z0-9_]*\}|[A-Za-z_][A-Za-z0-9_]*)$ ]] && return 1
  message_text_is_literal "$v" && return 1
  re_hd=$'^\\$\\(cat[[:space:]]+<<-?[[:space:]]*[\'"]([A-Za-z_][A-Za-z0-9_]*)[\'"][[:space:]]*\n'
  if [[ "$v" =~ $re_hd ]]; then
    d="${BASH_REMATCH[1]}"
    hd="${BASH_REMATCH[0]}"
    rest="$RAW_COMMAND"
    [[ "$rest" == *"$hd"* ]] || return 0
    while [[ "$rest" == *"$hd"* ]]; do
      pre="${rest%%"$hd"*}"
      close='^[[:space:]]*\)([[:space:];&|)]|$)'
      [[ "$pre" == *\" ]] && close='^[[:space:]]*\)"([[:space:];&|)]|$)'
      body=$'\n'"${rest#*"$hd"}"
      [[ "$body" == *$'\n'"$d"$'\n'* ]] || return 0
      body="${body#*$'\n'"$d"$'\n'}"
      [[ "$body" =~ $close ]] || return 0
      rest="$body"
    done
    return 1
  fi
  [[ "$v" == '$(cat'* ]] && return 0
  [[ "$v" == '$('*')' ]] || return 0
  depth=0
  for ((i = 1; i < ${#v} - 1; i++)); do
    case "${v:i:1}" in
      '(') depth=$((depth + 1)) ;;
      ')')
        depth=$((depth - 1))
        ((depth > 0)) || return 0
        ;;
      *) ;;
    esac
  done
  ((depth != 1))
}

explicit_git_dir_to() {
  local -n _egd_out="$1"
  shift
  local i n=$# arg found=""
  local -a a=("$@")
  for ((i = 0; i < n; i++)); do
    arg="${a[i]}"
    case "$arg" in
      --git-dir)
        ((i + 1 < n)) && found="${a[i + 1]}"
        ((i++))
        ;;
      --git-dir=*) found="${arg#--git-dir=}" ;;
      *) ;;
    esac
  done
  _egd_out="$found"
}

HOOK_EFFECTIVE_LOCATING=()
HOOK_PROBE_LOCATING=()
HOOK_FRAME_PREFIX_HAS_C=0
declare -A _repo_git_probe_cache=()
HOOK_REPO_GIT_PROBE_OUT=""

probe_key_to() {
  local -n __pk_out="$1"
  local __pk_q __pk_a
  printf -v __pk_q '%q' "$2"
  __pk_out="$__pk_q"
  shift 2
  for __pk_a in ${HOOK_PROBE_LOCATING[@]+"${HOOK_PROBE_LOCATING[@]}"} "$@"; do
    printf -v __pk_q '%q' "$__pk_a"
    __pk_out+=$'\n'"$__pk_q"
  done
}

repo_git_probe() {
  local dir="$1" key out
  probe_key_to key "$@"
  shift
  if [[ -n "${_repo_git_probe_cache[$key]+x}" ]]; then
    HOOK_REPO_GIT_PROBE_OUT="${_repo_git_probe_cache[$key]}"
    return 0
  fi
  out=$(
    hook::git_untrusted -C "$dir" ${HOOK_PROBE_LOCATING[@]+"${HOOK_PROBE_LOCATING[@]}"} "$@" 2>/dev/null
    printf 'x'
  )
  out="${out%x}"
  out="${out%$'\n'}"
  _repo_git_probe_cache["$key"]="$out"
  HOOK_REPO_GIT_PROBE_OUT="$out"
}

declare -A _alias_launch_dir=()
HOOK_ALIAS_LAUNCH_DIR=""
alias_launch_dir() {
  local dir="$1" key toplevel frame_nglob="$2"
  probe_key_to key "$dir"
  if [[ -z "${_alias_launch_dir[$key]+x}" ]]; then
    repo_git_probe "$dir" rev-parse --show-toplevel
    toplevel="$HOOK_REPO_GIT_PROBE_OUT"
    if [[ -z "$toplevel" ]]; then
      _alias_launch_dir["$key"]=""
    else
      repo_git_probe "$dir" rev-parse --show-prefix
      if [[ -n "$HOOK_REPO_GIT_PROBE_OUT" || frame_nglob -eq 0 ]]; then
        _alias_launch_dir["$key"]="$toplevel"
      else
        _alias_launch_dir["$key"]="$dir"
      fi
    fi
  fi
  HOOK_ALIAS_LAUNCH_DIR="${_alias_launch_dir[$key]}"
  [[ -n "$HOOK_ALIAS_LAUNCH_DIR" ]]
}

collect_locating_globals() {
  local -a w=("$@")
  local n=$# j=0
  locating_globals=()
  while ((j < n)); do
    case "${w[j]}" in
      --git-dir | --work-tree | --namespace)
        ((j + 1 < n)) && locating_globals+=("${w[j]}" "${w[j + 1]}")
        ((j += 2))
        ;;
      --git-dir=* | --work-tree=* | --namespace=*)
        locating_globals+=("${w[j]}")
        ((j++))
        ;;
      *) ((j++)) ;;
    esac
  done
  return 0
}

set_probe_locating() {
  HOOK_PROBE_LOCATING=()
  if ((${#HOOK_EFFECTIVE_LOCATING[@]} && HOOK_FRAME_PREFIX_HAS_C == 0)); then
    HOOK_PROBE_LOCATING=("${HOOK_EFFECTIVE_LOCATING[@]}")
  fi
  HOOK_PROBE_LOCATING+=(${locating_globals[@]+"${locating_globals[@]}"})
}

shell_alias_inherited_locating() {
  if ((${#locating_globals[@]})); then
    HOOK_EFFECTIVE_LOCATING=("${HOOK_PROBE_LOCATING[@]}")
  else
    HOOK_EFFECTIVE_LOCATING=()
  fi
}

shell_alias_reparse() {
  local -a saved_locating=(${HOOK_EFFECTIVE_LOCATING[@]+"${HOOK_EFFECTIVE_LOCATING[@]}"})
  HOOK_ALIAS_SEEN=()
  shell_alias_inherited_locating
  HOOK_EFFECTIVE_BASE="$HOOK_ALIAS_LAUNCH_DIR"
  guard::alias_reexpand_admit shell "$1" &&
    hook::bash_parse_segments "$1" check_segment
  HOOK_EFFECTIVE_BASE="$saved_base"
  HOOK_EFFECTIVE_LOCATING=(${saved_locating[@]+"${saved_locating[@]}"})
  HOOK_ALIAS_SEEN=(${saved_seen[@]+"${saved_seen[@]}"} "$sub")
}

sequencer_in_progress() {
  local dir f repo="$1" explicit="$2"
  if [[ -n "$explicit" ]]; then
    dir="$explicit"
    [[ "$dir" == /* || "$dir" =~ ^[A-Za-z]:[\/] ]] || dir="$repo/$dir"
  else
    repo_git_probe "$repo" rev-parse --absolute-git-dir
    dir="$HOOK_REPO_GIT_PROBE_OUT"
  fi
  [[ -n "$dir" ]] || return 1
  for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply; do
    [[ -e "$dir/$f" ]] && return 0
  done
  return 1
}

HOOK_PERSISTED_ALIAS_EXPS=()
persisted_alias_expansions() {
  local dir="$1" sub="$2"
  HOOK_PERSISTED_ALIAS_EXPS=()
  repo_git_probe "$dir" config --get "alias.$sub"
  [[ -n "$HOOK_REPO_GIT_PROBE_OUT" ]] ||
    repo_git_probe "$dir" config --get "alias.$sub.command"
  [[ -n "$HOOK_REPO_GIT_PROBE_OUT" ]] && HOOK_PERSISTED_ALIAS_EXPS+=("$HOOK_REPO_GIT_PROBE_OUT")
}

HOOK_ALIAS_WORK_MAX=128
guard::alias_depth_max

ensure_seg_dir() {
  [[ -n "$seg_dir" ]] || hook::git_effective_dir_to seg_dir ${wrapper_cd[@]+"${wrapper_cd[@]}"} "${w[@]:gi:sub_idx-gi}"
}

git_alias_reexpand() {
  local -a nextw=()
  hook::env_s_split "$1"
  nextw=("${w[@]:0:sub_idx}" ${HOOK_ENV_S_WORDS[@]+"${HOOK_ENV_S_WORDS[@]}"} "${w[@]:sub_idx+1}")
  guard::alias_reexpand_admit git "${nextw[@]}" && check_segment "${nextw[@]}"
}

check_segment() {
  local -a w=()
  local gi sub sub_idx nseg k word next exempt=0
  local msg_interp=0
  local inline_alias_handled=0
  local seg_dir=""
  local explicit_gd=""
  local -a locating_globals=()

  if hook::shell_c_operand "$@"; then
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" check_segment
    return 0
  fi

  hook::git_invocation "$@" || return 0
  gi=$HOOK_GITINV_GI
  w=("${HOOK_GITINV_WORDS[@]}")
  nseg=${#w[@]}
  sub=$HOOK_GITINV_SUB
  sub_idx=$HOOK_GITINV_SUB_IDX

  local -a wrapper_cd=()
  local wdir
  for wdir in ${HOOK_GITINV_WRAPPER_DIRS[@]+"${HOOK_GITINV_WRAPPER_DIRS[@]}"}; do
    wrapper_cd+=(-C "$wdir")
  done

  local exp reparse s seen_hit=0 saved_base=""
  local -a saved_seen=() saved_shell_seen=()
  HOOK_FRAME_PREFIX_HAS_C=0
  local pf
  for ((pf = gi; pf < sub_idx; pf++)); do
    [[ "${w[pf]}" == "-C" ]] && HOOK_FRAME_PREFIX_HAS_C=1 && break
  done
  collect_locating_globals "${w[@]:gi:sub_idx-gi}"
  set_probe_locating
  if [[ "$HOOK_GITINV_ALIAS_TERM" == "config-env" ]]; then
    guard::refuse_config_env_alias "$sub"
    emit_tel "blocked" "config-env-alias"
    exit 2
  fi
  for s in ${HOOK_ALIAS_SEEN[@]+"${HOOK_ALIAS_SEEN[@]}"}; do
    [[ "$s" == "$sub" ]] && {
      seen_hit=1
      break
    }
  done
  if ((seen_hit == 0)); then
    saved_seen=(${HOOK_ALIAS_SEEN[@]+"${HOOK_ALIAS_SEEN[@]}"})
    saved_shell_seen=(${HOOK_SHELL_ALIAS_SEEN[@]+"${HOOK_SHELL_ALIAS_SEEN[@]}"})
    saved_base="${HOOK_EFFECTIVE_BASE-}"
    if ((HOOK_ALIAS_DEPTH >= HOOK_ALIAS_DEPTH_MAX)); then
      guard::refuse_alias_chain "$HOOK_ALIAS_DEPTH_MAX"
      emit_tel "blocked" "alias-depth-cap"
      exit 2
    fi
    ((++HOOK_ALIAS_DEPTH))
    HOOK_ALIAS_SEEN+=("$sub")
    if [[ "$HOOK_GITINV_ALIAS_TERM" == "inline" ]]; then
      for exp in ${HOOK_GITINV_ALIAS_EXPS[@]+"${HOOK_GITINV_ALIAS_EXPS[@]}"}; do
        [[ -n "$exp" ]] || continue
        inline_alias_handled=1
        if [[ "$exp" == '!'* ]]; then
          hook::git_alias_reparse_to reparse "$exp" "${w[@]:sub_idx+1}"
          ensure_seg_dir
          alias_launch_dir "$seg_dir" ${#locating_globals[@]} ||
            HOOK_ALIAS_LAUNCH_DIR="$seg_dir"
          shell_alias_reparse "$reparse"
        else
          git_alias_reexpand "$exp"
        fi
      done
    fi

    if ((inline_alias_handled == 0)) && [[ "$sub" != "commit" ]] &&
      ! hook::git_subcommand_ignores_alias "$sub"; then
      local pexp
      ensure_seg_dir
      persisted_alias_expansions "$seg_dir" "$sub"
      for pexp in ${HOOK_PERSISTED_ALIAS_EXPS[@]+"${HOOK_PERSISTED_ALIAS_EXPS[@]}"}; do
        if [[ "$pexp" == '!'* ]]; then
          local pkey pseen_hit=0
          alias_launch_dir "$seg_dir" ${#locating_globals[@]} ||
            HOOK_ALIAS_LAUNCH_DIR="$seg_dir"
          pkey="$HOOK_ALIAS_LAUNCH_DIR"$'\n'"$sub="$'\n'"$pexp"
          for s in ${HOOK_SHELL_ALIAS_SEEN[@]+"${HOOK_SHELL_ALIAS_SEEN[@]}"}; do
            [[ "$s" == "$pkey" ]] && {
              pseen_hit=1
              break
            }
          done
          if ((pseen_hit == 0)); then
            HOOK_SHELL_ALIAS_SEEN+=("$pkey")
            hook::git_alias_reparse_to reparse "$pexp" "${w[@]:sub_idx+1}"
            shell_alias_reparse "$reparse"
          fi
        else
          git_alias_reexpand "$pexp"
        fi
      done
    fi
    ((--HOOK_ALIAS_DEPTH))
    HOOK_ALIAS_SEEN=(${saved_seen[@]+"${saved_seen[@]}"})
    HOOK_SHELL_ALIAS_SEEN=(${saved_shell_seen[@]+"${saved_shell_seen[@]}"})
    HOOK_EFFECTIVE_BASE="$saved_base"
  fi

  [[ "$sub" == "commit" ]] || return 0

  for ((k = sub_idx + 1; k < nseg; k++)); do
    word="${w[k]}"
    next=""
    ((k + 1 < nseg)) && next="${w[k + 1]}"
    case "$word" in
      --)
        break
        ;;
      -F | --file)
        exempt=1
        ((k++))
        ;;
      --file=* | -F* | --amend | --fixup | --squash | -C | -c | --reuse-message | --reedit-message | \
        --fixup=* | --squash=* | --reuse-message=* | --reedit-message=* | -C* | -c*)
        exempt=1
        ;;
      -m | --m | --me | --mes | --mess | --messa | --messag | --message) # spellchecker:disable-line
        msg_value_interpolates "$next" && msg_interp=1
        ((k++))
        ;;
      --m=* | --me=* | --mes=* | --mess=* | --messa=* | --messag=* | --message=*) # spellchecker:disable-line
        word="${word#*=}"
        msg_value_interpolates "$word" && msg_interp=1
        ;;
      -m*)
        word="${word#-m}"
        msg_value_interpolates "$word" && msg_interp=1
        ;;
      -[!-]*m)
        msg_value_interpolates "$next" && msg_interp=1
        ((k++))
        ;;
      *)
        ;;
    esac
  done

  ((exempt)) && return 0
  ((msg_interp)) || return 0
  allowed "message-flag" && return 0
  ensure_seg_dir
  explicit_git_dir_to explicit_gd "${w[@]:gi:sub_idx-gi}"
  sequencer_in_progress "$seg_dir" "$explicit_gd" && return 0
  block_message_flag
}

block_message_flag() {
  {
    echo 'BLOCKED: this `git commit -m` message holds a `$` or a backtick the shell expands'
    echo 'before git sees it: `$x` and `$(...)` are replaced, and in PowerShell a backtick'
    echo 'starts an escape (`f becomes a form feed), so the message lands changed in history.'
    echo "Put it in single quotes, or pipe it via stdin: use /source-control:commit, or its"
    echo "canonical form directly:"
    if [[ "$TOOL_NAME" == "PowerShell" ]]; then
      echo "  @'"
      echo "  <subject>"
      echo "  '@ | git commit -F -"
    else
      echo "  git commit -F - --cleanup=verbatim <<'EOF'"
      echo "  <subject>"
      echo "  EOF"
    fi
    echo "Messages without \`\$\` or a backtick are allowed, multi-line included. --amend,"
    echo "-C/-c, --fixup/--squash, -F <path>, and an in-progress merge/rebase are exempt."
  } >&2
  emit_tel "blocked" "message-flag"
  exit 2
}

if [[ "$TOOL_NAME" == "PowerShell" ]]; then
  # shellcheck source=guard-requires.sh
  declare -F guard::require_libs >/dev/null || source "$_HOOK_SELF/guard-requires.sh"
  guard::require_libs
  ps::classify_git_command "$TOOL_NAME" "$COMMAND"
  ps_rc=$?
  if ((PS_REDUCTION_UNTRUSTED)); then
    PS_SINK_TRIGGER="${PS_REDUCTION_UNTRUSTED_REASON:-herestring-comment-char}"
    ps::print_unparsable_block_message "$COMMAND"
    emit_tel "blocked" "powershell-unparsable-${PS_SINK_TRIGGER}"
    exit 2
  fi
  ((ps_rc == 0)) || {
    re_commit='(^|[^[:alnum:]_-])git(\.exe)?[[:space:]]([^|;]*[[:space:]])?commit[[:space:]]'
    if ((ps_rc == 2)) && ! allowed "message-flag" && [[ "$RAW_COMMAND" =~ $re_commit ]] &&
      msg_value_interpolates ""; then
      block_message_flag
    fi
    emit_tel "ok" "powershell-deferred"
    exit 0
  }
  COMMAND="$PS_SAFE_COMMAND"
fi

HOOK_ALIAS_SEEN=()
HOOK_SHELL_ALIAS_SEEN=()
HOOK_ALIAS_DEPTH=0

HOOK_EFFECTIVE_BASE="${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}"

hook::bash_parse_segments "$COMMAND" check_segment

emit_tel "ok" ""
exit 0
