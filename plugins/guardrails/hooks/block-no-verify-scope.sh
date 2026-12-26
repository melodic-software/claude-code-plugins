# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: COMMAND, HOOK_BIND_SPECIAL_RE and REPO_HOOKS_DIR come from the files that source this one

[[ -n "${_BNV_SCOPE_LOADED:-}" ]] && return 0
_BNV_SCOPE_LOADED=1

BNV_AST_DEFS='
def stat: [.Parts[]?
    | if .Type == "Lit" then (.Value | gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; "\(.c)"))
      elif .Type == "SglQuoted" then (if .Dollar and ((.Value // "") | contains("\\")) then "\u0001" else (.Value // "") end)
      elif .Type == "DblQuoted" then ([.Parts[]?
        | if .Type == "Lit" then (.Value | gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; "\(.c)")) else "\u0001" end] | join(""))
      else "\u0001" end] | join("");
def loose: (stat | startswith("\u0001")) or any(.Parts[]?; .Type == "Lit" and (.Value | contains("{")));
def plain_words: all(.[]; loose | not);
def lacks($re): plain_words and all(.[]; stat | test($re) | not);
def special: ascii_upcase | test($special) or test("^(PS[0-9]|PROMPT|LD_|DYLD_|GIT_|RIPGREP|GREP|LESS|FUNCTIONS|ALIASES|GALIASES|SALIASES|COMMANDS|BUILTINS|.*(PAGER|EDITOR|OPT|OPTS|OPTIONS)$)");
def expands_only: (.Excl | not) and .Index == null and .Slice == null and .Names == null
  and ((.Exp.Op? // ":-") | IN(":-", "-", ":+", "+", ":?", "?", "#", "##", "%", "%%", "^", "^^", ",", ",,"));

def git_reads($more):
  (if (.[1] // {} | stat) == "-C" then .[3:] elif (.[1] // {} | stat) == "--no-pager" then .[2:] else .[1:] end) as $g
  | ($g[0] // {} | stat) as $sub
  | if $sub == "archive" and $more then ($g[1:] | lacks("^(-o|--o|--r|--e)"))
    else ($sub | IN("status", "diff", "log", "show", "ls-files", "ls-tree", "cat-file", "grep", "blame", "rev-parse", "rev-list",
      "merge-base", "describe", "check-ignore", "for-each-ref", "show-ref", "add"))
      and ($g[1:] | lacks("^(-O|--o$|--ou|--op|--ext|--textc)")) end;

def reads($more):
  (.[0] | stat) as $c | .[1:] as $a
  | if $c | IN("cat", "head", "tail", "wc", "nl", "cut", "tr", "ls", "du", "stat", "basename", "dirname", "realpath", "readlink",
      "cmp", "diff", "sha256sum", "shellcheck", "jq", "true", "false", ":", "echo", "pwd", "date", "sleep", "which") then true
    elif $c == "printf" then ($a[:1] | lacks("^-")) and all($a[]; stat | test("\\$\\(|`|=.") | not)
    elif $c | IN("test", "[") then all($a[]; stat | (test("\\$\\(|`|^-[vR]$") or (test("=.") and . != "==" and . != "!=")) | not)
    elif $c | IN("grep", "egrep", "fgrep", "rg") then ($a | lacks("^--(filter|save|pager|view|pre|host|conf|gen)"))
    elif $c == "sort" then ($a | lacks("^-[^-]*[oT]|^--[otcf]"))
    elif $c == "find" then ($a | lacks("^-(exec|ok|fprint|fls|delete)"))
    elif $c == "sed" then ($a[0] // {} | stat) == "-n" and ($a[1] // {} | stat | test("^[0-9$]+(,[0-9$]+)?p$")) and ($a[2:] | lacks("^-"))
    elif $c == "command" then ($a[0] // {} | stat) == "-v"
    elif $c == "git" then git_reads($more)
    else false end;
def no_write: (.Op | IN("<", "<<<")) or (.Op == ">&" and (.Word | stat | IN("1", "2")))
  or ((.Op | IN(">", ">>", ">|", "&>", "&>>")) and (.Word | stat) == "/dev/null");
'

BNV_UNRELATED_JQ="$BNV_AST_DEFS"'
def longs($re): plain_words and all(.[]; stat | (startswith("--") | not) or . == "--" or test("^--(" + $re + ")(=[A-Za-z0-9_./*,:@-]*)?$"));
def quiet:
  (.[0] | stat) as $c | .[1:] as $a
  | if $c | IN("cat", "head", "tail", "wc", "cmp", "sha256sum", "shellcheck", "true", "false", ":", "pwd", "sleep", "which", "test", "[",
      "sort", "sed", "command") then true
    elif $c | IN("ls", "du") then ($a | longs("all|almost-all|recursive|directory|human-readable|size|total|summarize|max-depth|colou?r"))
    elif $c | IN("grep", "egrep", "fgrep") then ($a | longs("ignore-case|line-number|recursive|include|exclude|exclude-dir|files-with-matches|files-without-match|count|only-matching|extended-regexp|fixed-strings|perl-regexp|word-regexp|line-regexp|invert-match|quiet|silent|no-messages|max-count|after-context|before-context|context|colou?r|with-filename|no-filename|text"))
    elif $c == "rg" then ($a | longs("ignore-case|smart-case|case-sensitive|line-number|no-line-number|hidden|no-ignore|glob|iglob|type|type-not|files|files-with-matches|files-without-match|count|only-matching|fixed-strings|pcre2|multiline|word-regexp|line-regexp|invert-match|quiet|no-messages|max-count|max-depth|after-context|before-context|context|colou?r|heading|no-heading|with-filename|no-filename|follow|text|sort"))
      and ($a | lacks("^-[^-]*r"))
    elif $c == "find" then ($a | lacks("^-printf"))
    elif $c == "diff" then ($a | longs("brief|recursive|unified|context|side-by-side|new-file|report-identical-files|ignore-case|ignore-all-space|ignore-space-change|ignore-blank-lines|text|minimal|exclude|colou?r"))
      and ($a | lacks("^-[^-]*[LD]"))
    elif $c == "git" then all($a[]; stat | IN("rev-parse", "check-ignore", "describe", "for-each-ref") | not)
      and ($a | longs("no-pager|stat|shortstat|numstat|summary|name-only|name-status|oneline|cached|staged|follow|colou?r|no-color|graph|all|decorate|short|porcelain|branch|branches|tags|remotes|untracked-files|ignored|abbrev-commit|max-count|since|until|after|before|author|grep|merges|no-merges|first-parent|reverse|patch|no-patch|exit-code|quiet|check|word-diff|unified|function-context|diff-filter|find-renames|ignore-all-space|ignore-space-change|others|modified|deleted|exclude-standard|error-unmatch|full-name|line-number|ignore-case|count|files-with-matches|is-ancestor|no-ext-diff|no-textconv"))
    else false end;
def unwrap_timeout:
  if length >= 3 and (.[0] | stat) == "timeout" then
    .[1:] |
    (if (.[0] | stat) | IN("--foreground", "--preserve-status", "-v", "--verbose") then .[1:] else . end) |
    (if length >= 3 and ((.[0] | stat) | IN("-k", "-s", "--kill-after", "--signal")) and (.[1] | stat | test("^[A-Za-z0-9._+-]+$")) then .[2:]
     elif length >= 2 and (.[0] | stat | test("^--(kill-after|signal)=[A-Za-z0-9._+-]+$")) then .[1:] else . end) |
    if length >= 2 and (.[0] | stat | test("^[0-9]+(\\.[0-9]+)?[smhd]?$")) then .[1:] else [] end
  else . end;
def reader: (.Background | not) and (.Cmd.Type? == "CallExpr") and ((.Cmd.Assigns // []) | length) == 0
  and ((.Cmd.Args // []) | length) > 0 and (.Cmd.Args | unwrap_timeout | length > 0 and reads(false) and quiet) and all(.Redirs[]?; no_write and .Op != "<<<")
  and all(.. | objects | select(.Type? != null); (.Type | IN("CallExpr", "Lit", "SglQuoted", "DblQuoted", "ParamExp"))
    and (.Type != "ParamExp" or expands_only));
def tail: if .Background then empty
  elif .Cmd.Type? == "BinaryCmd" and (.Cmd.Op | IN("|", "|&")) then (.Cmd.Y | select(reader)) as $y | $y, (.Cmd.X | tail)
  elif reader then . else empty end;
def own: if .Background or ((.Redirs // []) | length) > 0 then tail
  else .Cmd as $c | ($c.Type? // "") as $t
    | if $t == "BinaryCmd" and ($c.Op | IN("&&", "||")) then ($c.X, $c.Y) | own
      elif $t | IN("Block", "Subshell") then $c.Stmts[]? | own
      elif $t == "IfClause" then ($c | recurse(.Else // empty) | (.Cond[]?, .Then[]?)) | own
      elif $t | IN("ForClause", "WhileClause") then ($c.Cond[]?, $c.Do[]?) | own
      else tail end end;
[.. | objects] as $all
| [$all[] | select(.Hdoc? != null) | .Hdoc | [.Pos.Offset, .End.Offset]] as $hd
| if any($all[]; (.Type? // "") as $t
    | ($t | IN("FuncDecl", "CoprocClause"))
    or ((.Name?.Value? // "") | strings | special)
    or ($t == "ParamExp" and (.Excl or (.Param.Value | test("^(_|BASH_.*|ZSH_.*|history.*|HISTCMD|functions.*)$"))))
    or ($t == "CallExpr" and ((.Args // []) | length) > 0 and ((.Args[0] | loose or (stat | contains("\u0001"))) or (.Args[0] | stat
      | IN("exec", "eval", "source", ".", "alias", "trap", "enable", "builtin", "hash", "history", "fc", "jobs", "bind", "zmodload",
        "autoload", "functions", "noglob", "nocorrect", "-")) or ((.Args[0] | stat) == "command" and (.Args[1] // {} | stat) != "-v")))
    or (.Parts? != null and (stat | . != "/dev/null" and test("^/+$|/proc/|(^|[=:,])/+(\\./+)*((dev|proc)(/|$)|[^/]*[*?\\[{\u0001])|(^|/)dev/+(\\./+)*(std(in|out|err)|fd|tty|pts)|(^|/)\\.\\./+(dev|proc)(/|$)|(^|/)proc/+(\\./+)*(self|thread-self|[0-9*?\\[])")))) then empty
  else .Stmts[]? | own | [.Pos.Offset, .End.Offset] as $r
    | select(all($hd[]; .[0] >= $r[1] or .[1] <= $r[0])) | "\($r[0]) \($r[1])" end'

bnv_ast_to() {
  local -n _ast="$1"
  local prog="$2" out sh
  local -a to=()
  shift 2
  _ast=()
  [[ "$TOOL_NAME" != PowerShell ]] || return 1
  hook::_bps_find_shfmt || return 1
  hash jq 2>/dev/null || return 1
  sh=$(hash -t shfmt) || return 1
  command -v timeout >/dev/null 2>&1 && to=(timeout "${HOOK_BPS_TIMEOUT:-5}")
  out=$(
    set -o pipefail
    printf '%s' "$COMMAND" | ${to[@]+"${to[@]}"} "$sh" -ln bash --to-json 2>/dev/null |
      MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -r --arg special "$HOOK_BIND_SPECIAL_RE" "$@" "$prog" 2>/dev/null
  ) || return 1
  out=${out//$'\r'/}
  [[ -n "$out" ]] || return 1
  mapfile -t _ast <<<"$out"
}

BNV_REACH=""
bnv_reach_read() {
  [[ -z "$BNV_REACH" ]] || return 0
  local LC_ALL=C r
  local -a ranges=()
  BNV_REACH="$COMMAND"
  bnv_ast_to ranges "$BNV_UNRELATED_JQ" || return 0
  for r in "${ranges[@]}"; do
    [[ "$r" =~ ^([0-9]+)\ ([0-9]+)$ ]] || {
      BNV_REACH="$COMMAND"
      return 0
    }
    bnv_blank "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
  done
}

bnv_blank() {
  local fill
  printf -v fill '%*s' "$(($2 - $1))" ''
  BNV_REACH="${BNV_REACH:0:$1}${fill// /;}${BNV_REACH:$2}"
}

is_git_dir() {
  [[ -e "$1/HEAD" || -L "$1/HEAD" ]] && [[ -d "$1/objects" || -d "$1/refs" || -e "$1/commondir" ]]
}

scratch_dir_to() {
  local p base rest="" d hooks
  [[ "$2" == /* && "$2" != *[\$\`]* && "$2" != *$'\n'* && ! "$2" =~ (^|/)\.\.(/|$) ]] || return 1
  path_normalize_to p "$2"
  base="$p"
  while [[ ! -d "$base" ]]; do
    [[ ! -e "$base" && ! -L "$base" ]] || return 1
    rest="/${base##*/}$rest"
    base="${base%/*}"
    [[ -n "$base" ]] || base=/
  done
  base=$(CDPATH='' cd -P -- "$base" 2>/dev/null && pwd -P) || return 1
  p="${base%/}$rest"
  [[ ! -L "$p/hooks" && ! -L "$p/config" ]] || return 1
  [[ -n "$p" ]] || p=/
  [[ ! "${p,,}/" =~ /\.(git|githooks|husky)/ ]] || return 1
  repo_hooks_dir_read
  if [[ -n "$REPO_HOOKS_DIR" ]]; then
    hooks=$(CDPATH='' cd -P -- "$REPO_HOOKS_DIR" 2>/dev/null && pwd -P) || hooks="$REPO_HOOKS_DIR"
    for d in "$REPO_HOOKS_DIR" "$hooks"; do
      [[ "$p" != "$d" && "$p" != "$d"/* ]] || return 1
    done
  fi
  d="$p"
  while [[ -n "$d" ]]; do
    ! is_git_dir "$d" || return 1
    d="${d%/*}"
  done
  printf -v "$1" '%s' "$p"
}

BNV_SHELL_SET_RE='^(STATUS|PIPESTATUS|ARGV|ARGC|LINES|COLUMNS|ERRNO|ERRNOS|GID|EGID|USERNAME|MATCH|MBEGIN|MEND|PROMPT.*|PS[0-9]|TTY.*|TRY_.*|ZSH.*)$'

BNV_MAKES_GIT_DIR_RE='(^|[^A-Za-z0-9_-])['"'"'"\\]?(ln|mv)['"'"'"]?[[:space:]]|[[:space:]]--(bare|mirror|separate-git-dir)([^A-Za-z0-9_-]|$)|/HEAD([^A-Za-z0-9_/-]|$)|TAR_OPTIONS='

declare -gA BNV_KNOWN=() BNV_KNOWN_SET=()
BNV_LAST_SET_COUNT=0
BNV_WORD_SET_COUNT=0
known_word_targets_to() {
  local -n _kwt="$1"
  local word="$2" w="$3" v prefix tmp_repoint=0 key
  local -a values=()
  _kwt=()
  BNV_WORD_SET_COUNT=0
  [[ -n "${BNV_SCRIPT:-}" ]] && ((TMPDIR_REPOINT || SEG_TMPDIR_REPOINT || ${INHERIT_TMPDIR_REPOINT:-0})) && tmp_repoint=1
  key="$tmp_repoint"$'\001'"${BNV_SCRIPT:-$COMMAND}"$'\001'"$2"
  if [[ -z "${BNV_KNOWN[$key]+x}" ]]; then
    BNV_KNOWN[$key]=""
    BNV_KNOWN_SET[$key]=0
    if {
      if ((tmp_repoint)); then
        TMPDIR=$'\x01' hook::bash_binding "$word" "${BNV_SCRIPT:-$COMMAND}" writes
      else
        hook::bash_binding "$word" "${BNV_SCRIPT:-$COMMAND}" writes
      fi
    }; then
      prefix="${word%"$w"}"
      values=("${HOOK_BIND_VALUES[@]#"$prefix"}")
      BNV_KNOWN_SET[$key]=${#values[@]}
      for v in ${HOOK_BIND_IF_FAILED[@]+"${HOOK_BIND_IF_FAILED[@]}"}; do
        [[ "$v" != "$prefix/$BNV_UNKNOWN_PART"* ]] || continue
        [[ "$v" == "$prefix" ]] || values+=("${v#"$prefix"}")
        [[ "$v" != "$prefix" ]] || values+=("")
      done
      printf -v v '%s\n' "${values[@]}"
      BNV_KNOWN[$key]="$v"
    fi
  fi
  [[ -n "${BNV_KNOWN[$key]}" ]] || return 1
  BNV_WORD_SET_COUNT="${BNV_KNOWN_SET[$key]:-0}"
  mapfile -t _kwt <<<"${BNV_KNOWN[$key]%$'\n'}"
}

known_targets_to() {
  local -n _kt="$1"
  local w="$2" word n seen=$'\n' sc i re='\$\{?([A-Za-z_][A-Za-z0-9_]*)'
  local -a words=() one=() set_vals=() fail_vals=()
  _kt=()
  ((${BNV_OUTER_EXPANDED:-0})) && return 1
  n="$w"
  while [[ "$n" =~ $re ]]; do
    n="${n#*"${BASH_REMATCH[0]}"}"
    [[ ! "${BASH_REMATCH[1]^^}" =~ $BNV_SHELL_SET_RE ]] || return 1
  done
  for ((i = 0; i < ${#SEG_WORDS[@]}; i++)); do
    word="${SEG_WORDS[i]}"
    if [[ "$word" == "$w" ]] || { ((i > 0)) && [[ "$word" == *"$w" && "${word%"$w"}" =~ ^(-[A-Za-z]+|--[a-z-]+=|[a-z]+=)$ ]]; }; then
      [[ "$seen" == *$'\n'"$word"$'\n'* ]] || {
        seen+="$word"$'\n'
        words+=("$word")
      }
    fi
  done
  for word in ${HOOK_SEG_REDIR_TARGET[@]+"${HOOK_SEG_REDIR_TARGET[@]}"}; do
    if [[ "$word" == "$w" ]]; then
      [[ "$seen" == *$'\n'"$word"$'\n'* ]] || {
        seen+="$word"$'\n'
        words+=("$word")
      }
    fi
  done
  ((${#words[@]})) || return 1
  BNV_LAST_SET_COUNT=0
  for word in "${words[@]}"; do
    known_word_targets_to one "$word" "$w" || return 1
    sc="$BNV_WORD_SET_COUNT"
    set_vals+=("${one[@]:0:sc}")
    fail_vals+=("${one[@]:sc}")
  done
  BNV_LAST_SET_COUNT=${#set_vals[@]}
  _kt=("${set_vals[@]}" "${fail_vals[@]}")
  ((${#_kt[@]}))
}

known_cd_to() {
  local __kc_v __kc_one="" __kc_out
  local -a __kc_got=()
  known_targets_to __kc_got "$2" || return 1
  if ((${#__kc_got[@]} > BNV_LAST_SET_COUNT)) && ! scratch_dir_to __kc_out "$CD_PREFIX"; then
    return 1
  fi
  for __kc_v in "${__kc_got[@]:0:BNV_LAST_SET_COUNT}"; do
    [[ -z "$__kc_one" && "$__kc_v" != *"$BNV_UNKNOWN_PART"* ]] || return 1
    __kc_one="$__kc_v"
  done
  [[ -n "$__kc_one" ]] && known_path_to "$1" "$__kc_one"
}

known_path_to() {
  local __kp="${2//"$BNV_UNKNOWN_PART"/x}" __kp_r
  if [[ "$__kp" == '$HOME' || "$__kp" == '$HOME/'* ]]; then
    ((HOME_REPOINT || SEG_HOME_REPOINT || ${INHERIT_REPOINT:-0})) && return 1
    __kp="$HOME${__kp#\$HOME}"
  fi
  [[ "$__kp" =~ ^[A-Za-z0-9_./:@%+,=~-]+$ && "$__kp" != [A-Za-z]:* && "$__kp" != //* && "$__kp" != \~* ]] || return 1
  if [[ "$__kp" != /* ]]; then
    [[ "$CD_PREFIX" != "$CD_UNKNOWN" && "$CD_PREFIX" == /* && "$CD_PREFIX" != *[\$\`]* ]] || return 1
    __kp="$CD_PREFIX/$__kp"
  fi
  if [[ "$__kp" =~ (^|/)\.\.(/|$) ]]; then
    if __kp_r=$(realpath -m -- "$__kp" 2>/dev/null) && [[ -n "$__kp_r" ]]; then
      __kp="$__kp_r"
    else
      path_normalize_to __kp "$__kp" || return 1
    fi
  fi
  printf -v "$1" '%s' "$__kp"
}

CD_MULTI=$'\x02'

cd_candidates_to() {
  local -n _cc="$1"
  local rest
  _cc=()
  if [[ "$CD_PREFIX" == "$CD_MULTI"* ]]; then
    rest="${CD_PREFIX#"$CD_MULTI"}"
    IFS="$CD_MULTI" read -ra _cc <<<"$rest"
  elif [[ -n "$CD_PREFIX" && "$CD_PREFIX" != "$CD_UNKNOWN" ]]; then
    _cc=("$CD_PREFIX")
  fi
}

cd_prefix_all_scratch() {
  local c out
  local -a cands=()
  cd_candidates_to cands
  ((${#cands[@]})) || return 1
  for c in "${cands[@]}"; do
    [[ "$c" != *"$BNV_UNKNOWN_PART"* ]] && scratch_dir_to out "$c" || return 1
  done
}

cd_set_candidates() {
  local c joined=""
  local -a uniq=()
  local -A seen=()
  for c; do
    [[ -n "$c" && -z "${seen[$c]+x}" ]] || continue
    seen["$c"]=1
    uniq+=("$c")
    ((${#uniq[@]} <= 64)) || {
      CD_PREFIX="$CD_UNKNOWN"
      return 0
    }
  done
  if ((${#uniq[@]} == 0)); then
    CD_PREFIX="$CD_UNKNOWN"
  elif ((${#uniq[@]} == 1)) && [[ "${uniq[0]}" != *"$BNV_UNKNOWN_PART"* ]]; then
    CD_PREFIX="${uniq[0]}"
  else
    local IFS="$CD_MULTI"
    joined="${uniq[*]}"
    CD_PREFIX="$CD_MULTI$joined"
  fi
}

cd_resolve_cand_to() {
  local -n _crc="$1"
  local __crc_base="$2" __crc_rel="${3//\\//}" __crc_p __crc_out
  _crc=""
  if ((HOME_REPOINT || SEG_HOME_REPOINT || ${INHERIT_REPOINT:-0})) &&
    [[ "$__crc_rel" == '$HOME' || "$__crc_rel" == '$HOME/'* || "$__crc_rel" == \~ || "$__crc_rel" == \~/* ]]; then
    return 1
  fi
  if [[ "$__crc_rel" == *"$BNV_UNKNOWN_PART"* ]]; then
    if [[ "$__crc_rel" == "$BNV_UNKNOWN_PART"* ]] &&
      { names_hooks_or_config || [[ "${COMMAND,,}" =~ git[_-](common[_-])?(dir|path) ]]; }; then
      return 1
    fi
    local CD_PREFIX="$__crc_base"
    if [[ "$__crc_rel" != /* ]]; then
      [[ "$__crc_base" == /* && "$__crc_base" != *"$BNV_UNKNOWN_PART"* && "$__crc_base" != *[\$\`]* ]] || return 1
      __crc_rel="$__crc_base/${__crc_rel#./}"
    fi
    unknown_part_in_scratch "$__crc_rel" || return 1
    known_path_to __crc_p "$__crc_rel" || return 1
    scratch_dir_to __crc_out "$__crc_p" || return 1
    _crc="$__crc_rel"
    return 0
  fi
  if [[ "$__crc_base" == *"$BNV_UNKNOWN_PART"* && "$__crc_rel" != /* ]]; then
    [[ ! "$__crc_rel" =~ (^|/)\.\.(/|$) ]] || return 1
    __crc_rel="$__crc_base/${__crc_rel#./}"
    unknown_part_in_scratch "$__crc_rel" || return 1
    _crc="$__crc_rel"
    return 0
  fi
  local CD_PREFIX="$__crc_base"
  known_path_to __crc_p "$__crc_rel" || return 1
  _crc="$__crc_p"
}

cd_track_multi() {
  local rel="$1" c out
  local -a cur=() next=()
  cd_candidates_to cur
  if ((${#cur[@]} == 0)); then
    if cd_has_git_component "$rel"; then CD_PREFIX="$PWD/.git/hooks"; else CD_PREFIX="$CD_UNKNOWN"; fi
    return 0
  fi
  for c in "${cur[@]}"; do
    if ! cd_resolve_cand_to out "$c" "$rel"; then
      if cd_has_git_component "$rel"; then CD_PREFIX="$PWD/.git/hooks"; else CD_PREFIX="$CD_UNKNOWN"; fi
      return 0
    fi
    next+=("$out")
  done
  cd_set_candidates "${next[@]}"
}

cd_has_git_component() {
  [[ "/${1,,}/" =~ /(\.git|\.githooks|\.husky|hooks)/ ]]
}

cd_track_fallback() {
  local d="$1" v
  shift
  if cd_has_git_component "$d"; then
    cd_track "$d"
    return 0
  fi
  for v; do
    if cd_has_git_component "$v"; then
      CD_PREFIX="$PWD/.git/hooks"
      return 0
    fi
  done
  if (($# <= 1)); then
    cd_track "$d"
  else
    CD_PREFIX="$CD_UNKNOWN"
  fi
}

cd_track_var() {
  local d="$1" a v c out
  local -a vals=() cur=() next=()
  if script_makes_git_dir; then
    cd_track "$d"
    return 0
  fi
  if known_cd_to a "$d"; then
    cd_track "$a"
    return 0
  fi
  if known_targets_to vals "$d"; then
    if ((${#vals[@]} > BNV_LAST_SET_COUNT)) && ! cd_prefix_all_scratch; then
      cd_track_fallback "$d" "${vals[@]}"
      return 0
    fi
    cd_candidates_to cur
    ((${#cur[@]})) || cur=("$CD_PREFIX")
    for v in "${vals[@]}"; do
      [[ -n "$v" ]] || continue
      if [[ "$v" == /* || "$v" == '$HOME' || "$v" == '$HOME/'* ]]; then
        cd_resolve_cand_to out / "$v" || {
          cd_track_fallback "$d" "${vals[@]}"
          return 0
        }
        next+=("$out")
      else
        for c in "${cur[@]}"; do
          cd_resolve_cand_to out "$c" "$v" || {
            cd_track_fallback "$d" "${vals[@]}"
            return 0
          }
          next+=("$out")
        done
      fi
    done
    cd_set_candidates "${next[@]}"
    if [[ "$CD_PREFIX" == "$CD_UNKNOWN" ]]; then
      cd_track_fallback "$d" "${vals[@]}"
    fi
    return 0
  fi
  cd_track "$d"
}

cd_multi_path_kind_to() {
  local -n _mpk="$1"
  local rel="$2" c k stripped="${2#./}"
  local -a cur=()
  _mpk=""
  cd_candidates_to cur
  if ((${#cur[@]} == 0)); then
    local CD_PREFIX="$CD_UNKNOWN"
    path_kind_to _mpk "$rel"
    return 0
  fi
  for c in "${cur[@]}"; do
    if [[ "$c" == *"$BNV_UNKNOWN_PART"* ]]; then
      if [[ "$rel" =~ (^|/)\.\.(/|$) || "${stripped,,}" =~ ^hooks(/|$) ]]; then
        _mpk=hooks
        return 0
      elif [[ "${stripped,,}" =~ ^config(\.worktree)?$ ]]; then
        _mpk=config
        return 0
      fi
      local CD_PREFIX="${c//"$BNV_UNKNOWN_PART"/x}"
      path_kind_to k "$rel"
    else
      local CD_PREFIX="$c"
      path_kind_to k "$rel"
    fi
    if [[ -n "$k" ]]; then
      _mpk="$k"
      return 0
    fi
  done
}

cd_multi_has_git() {
  local rel="$1" c p
  local -a cur=()
  cd_candidates_to cur
  for c in "${cur[@]}"; do
    if [[ "$c" == *"$BNV_UNKNOWN_PART"* ]]; then
      [[ "$rel" =~ (^|/)\.\.(/|$) ]] && return 0
      p="${c//"$BNV_UNKNOWN_PART"/x}/${rel#./}"
    else
      p="$c/${rel#./}"
      [[ "$p" != /* || "$p" != */.* ]] || path_normalize_to p "$p"
    fi
    [[ "${p,,}/" =~ (^|/)\.git/ ]] && return 0
  done
  return 1
}

known_git_path_to() {
  local __kg_v __kg_p __kg_kind
  local -a __kg_got=()
  known_targets_to __kg_got "$2" || return 0
  for __kg_v in "${__kg_got[@]}"; do
    [[ -n "$__kg_v" ]] || continue
    if [[ "$__kg_v" == "$BNV_UNKNOWN_PART"* ]] && names_hooks_or_config &&
      [[ "$HOOK_EVENTS" == *" ${__kg_v##*/} "* ]]; then
      __kg_kind=hooks
    elif known_path_to __kg_p "$__kg_v"; then
      path_kind_to __kg_kind "$__kg_p"
    elif [[ "$__kg_v" == *"$BNV_UNKNOWN_PART"* ]]; then
      continue
    else
      path_kind_to __kg_kind "$__kg_v"
    fi
    [[ -n "$__kg_kind" ]] || continue
    printf -v "$1" '%s' "$__kg_kind"
    return 0
  done
}

BNV_UNKNOWN_PART=$'\x03'

unknown_part_in_scratch() {
  local known="${1%%"$BNV_UNKNOWN_PART"*}" rest="${1#*"$BNV_UNKNOWN_PART"}" dir name p out kind
  [[ ! "/${rest,,}/" =~ /(hooks|config(\.worktree)?)/ ]] || return 1
  [[ -n "$known" ]] || names_hooks_or_config || [[ "${COMMAND,,}" =~ git[_-](common[_-])?(dir|path) ]] || known=./
  [[ -n "$known" && "$1" != *..* ]] || return 1
  [[ "$COMMAND" != *../* ]] || ! names_hooks_or_config || return 1
  name="${known##*/}"
  dir="${known%"$name"}"
  known_path_to p "${dir:-.}" || return 1
  [[ "$p" != / ]] || return 1
  scratch_dir_to out "$p" || return 1
  if [[ -z "$name" ]]; then
    [[ ! -e "$p/.git" ]] || return 1
  else
    for kind in .git .githooks .husky hooks config; do [[ "$kind" != "${name,,}"* ]] || return 1; done
  fi
  path_kind_to kind "$p/${name}x${1#*"$BNV_UNKNOWN_PART"}"
  [[ -z "$kind" ]] || return 1
  unknown_part_matches_scratch "$out" "$name$BNV_UNKNOWN_PART$rest"
}

BNV_TREE_CMD=""
BNV_TREE_BUDGET=0
declare -gA BNV_TREE_OK=()

unknown_part_file_link_safe() {
  local p="$1" tgt dir hops=0 out
  while [[ -L "$p" ]]; do
    ((++hops <= 40)) || return 1
    tgt=$(readlink -- "$p" 2>/dev/null) || return 1
    [[ "$tgt" == /* ]] && p="$tgt" || p="${p%/*}/$tgt"
  done
  [[ -e "$p" && ! -d "$p" ]] || return 1
  dir="${p%/*}"
  [[ -n "$dir" ]] || dir=/
  dir=$(CDPATH='' cd -P -- "$dir" 2>/dev/null && pwd -P) || return 1
  scratch_dir_to out "$dir"
}

unknown_part_tree_safe() {
  local allow_links=1 root cur entry out key rc=0 had_ng=0 had_dg=0 had_noglob=0
  if [[ "${1-}" == --no-links ]]; then
    allow_links=0
    shift
  fi
  if [[ "$BNV_TREE_CMD" != "$COMMAND" ]]; then
    BNV_TREE_CMD="$COMMAND"
    BNV_TREE_BUDGET=0
    BNV_TREE_OK=()
  fi
  scratch_dir_to root "$1" || return 1
  key="$allow_links:$root"
  [[ -z "${BNV_TREE_OK[$key]+x}" ]] || return 0
  local -a queue=("$root") entries=()
  local -A seen=(["$root"]=1)
  shopt -q nullglob && had_ng=1
  shopt -q dotglob && had_dg=1
  [[ $- == *f* ]] && had_noglob=1
  set +f
  shopt -s nullglob dotglob
  while ((${#queue[@]})); do
    cur="${queue[0]}"
    queue=("${queue[@]:1}")
    if ((++BNV_TREE_BUDGET > 256)); then
      rc=1
      break
    fi
    entries=()
    for entry in "$cur"/*; do
      [[ ! -d "$entry" && ! -L "$entry" ]] || entries+=("$entry")
    done
    for entry in ${entries[@]+"${entries[@]}"}; do
      if [[ -L "$entry" ]]; then
        if ((! allow_links)); then
          rc=1
          break 2
        fi
        if [[ -d "$entry" ]]; then
          if ! scratch_dir_to out "$entry"; then
            rc=1
            break 2
          fi
          key="$allow_links:$out"
          if [[ -z "${seen[$out]+x}" && -z "${BNV_TREE_OK[$key]+x}" ]]; then
            seen["$out"]=1
            queue+=("$out")
          fi
        elif ! unknown_part_file_link_safe "$entry"; then
          rc=1
          break 2
        fi
      else
        if is_git_dir "$entry" ||
          [[ -L "$entry/hooks" || -L "$entry/config" || "${entry,,}" =~ /\.(git|githooks|husky)$ ]] ||
          [[ -n "$REPO_HOOKS_DIR" && "$entry" -ef "$REPO_HOOKS_DIR" ]]; then
          rc=1
          break 2
        fi
        key="$allow_links:$entry"
        if [[ -z "${seen[$entry]+x}" && -z "${BNV_TREE_OK[$key]+x}" ]]; then
          seen["$entry"]=1
          queue+=("$entry")
        fi
      fi
    done
  done
  ((had_ng)) || shopt -u nullglob
  ((had_dg)) || shopt -u dotglob
  ((had_noglob)) && set -f
  ((rc == 0)) || return 1
  for entry in "${!seen[@]}"; do
    BNV_TREE_OK["$allow_links:$entry"]=1
  done
}

unknown_part_matches_scratch() {
  local dir="${1%/}" part glob="" hit out
  local -a parts=() hits=()
  IFS=/ read -ra parts <<<"${2//"$BNV_UNKNOWN_PART"/*}"
  repo_hooks_dir_read
  for part in "${parts[@]}"; do
    [[ -n "$part" ]] || continue
    glob+="/$part"
    mapfile -d '' -t hits < <(
      IFS=
      set +f
      shopt -s nullglob dotglob
      # shellcheck disable=SC2086 # false-positive: the unquoted part is the glob
      for hit in "$dir"$glob; do [[ ! -d "$hit" && ! -L "$hit" ]] || printf '%s\0' "$hit"; done
    )
    for hit in ${hits[@]+"${hits[@]}"}; do
      if [[ -L "$hit" ]]; then
        if [[ -d "$hit" ]]; then
          scratch_dir_to out "$hit" || return 1
          [[ "$part" != *'*'* ]] || unknown_part_tree_safe "$out" || return 1
        else
          unknown_part_file_link_safe "$hit" || return 1
        fi
      elif is_git_dir "$hit" || [[ -L "$hit/hooks" || -L "$hit/config" || "${hit,,}" =~ /\.(git|githooks|husky)$ ]] ||
        [[ -n "$REPO_HOOKS_DIR" && "$hit" -ef "$REPO_HOOKS_DIR" ]]; then
        return 1
      elif [[ "$part" == *'*'* ]]; then
        unknown_part_tree_safe "$hit" || return 1
      fi
    done
  done
}

BNV_GIT_COPIED=0
BNV_GIT_COPIED_CMD=""
BNV_SCRATCH_WRITTEN=0
BNV_SCRATCH_WRITTEN_CMD=""
BNV_SCRATCH_FIRST_SEG=""
BNV_REPEAT_RE='(^|[[:space:];&|{(])(for|while|until|select|function|trap)[[:space:](]|(^|[[:space:];&|{(])[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\([[:space:]]*\)'

copy_taint_set() {
  local definite="${1:-0}"
  BNV_GIT_COPIED=1
  if [[ "$BNV_SCRATCH_WRITTEN_CMD" == "$COMMAND" && "${BNV_SCRIPT:-$COMMAND}" =~ $BNV_REPEAT_RE ]] &&
    { ((definite)) || ((BNV_SCRATCH_WRITTEN >= 2)) || { ((BNV_SCRATCH_WRITTEN == 1)) && [[ "$BNV_SCRATCH_FIRST_SEG" != "${SEG_WORDS[*]}" ]]; }; }; then
    block "hooks-dir-write" \
      "BLOCKED: this command copies a git directory or unverified tree inside a loop or function, so a later iteration can write into its hooks or config. $HOOK_INSTALL_FIX"
  fi
}

copy_one_source_taints() {
  local v="$1" p raw_p CD_PREFIX="${2:-$CD_PREFIX}"
  BNV_COPY_DEFINITE=0
  known_path_to p "$v" || return 0
  raw_p="$v"
  if [[ "$raw_p" == '$HOME' || "$raw_p" == '$HOME/'* ]]; then
    ((HOME_REPOINT || SEG_HOME_REPOINT || ${INHERIT_REPOINT:-0})) && return 0
    raw_p="$HOME${raw_p#\$HOME}"
  fi
  [[ "$raw_p" == /* ]] || raw_p="$CD_PREFIX/$raw_p"
  if [[ -L "${raw_p%/}" || -L "${p%/}" ]]; then
    return 0
  fi
  if [[ -e "$p" ]]; then
    if is_git_dir "$p" || [[ -e "$p/.git" ]]; then
      BNV_COPY_DEFINITE=1
      return 0
    fi
    if [[ -d "$p" ]] && ! unknown_part_tree_safe --no-links "$p"; then
      return 0
    fi
  fi
  return 1
}

copy_sources_taint_git() {
  local cmd="$1" recursive="$2" w s v c link_copy=0 BNV_COPY_DEFINITE=0
  local -a vals=() cur=()
  shift 2
  if [[ "$BNV_GIT_COPIED_CMD" != "$COMMAND" ]]; then
    BNV_GIT_COPIED_CMD="$COMMAND"
    BNV_GIT_COPIED=0
  fi
  for w in ${COPY_ARGS[@]+"${COPY_ARGS[@]}"}; do
    [[ "$w" == -- ]] && break
    if [[ ("$cmd" == cp && ("$w" == --sy* || "$w" == --li* || ("$w" =~ ^-[A-Za-z0-9]+$ && "$w" == *[sl]*))) ||
      ("$cmd" == rsync && "$w" == --*-dest*) ]]; then
      copy_taint_set
      return 0
    fi
    if [[ ("$cmd" == cp && ("$w" == --no-d* || "$w" == --arch* || "$w" == --rec* || ("$w" =~ ^-[A-Za-z0-9]+$ && "$w" == *[adPrR]*))) ||
      ("$cmd" == rsync && ("$w" == --lin* || ("$w" =~ ^-[A-Za-z0-9]+$ && "$w" == *[alr]*))) ]]; then
      link_copy=1
    fi
    if [[ "$w" == *[\$\`]* ]]; then
      known_targets_to vals "$w" || {
        copy_taint_set
        return 0
      }
      for v in "${vals[@]}"; do
        if [[ "$v" == -* || "$v" == "$BNV_UNKNOWN_PART"* ]]; then
          copy_taint_set
          return 0
        fi
      done
    fi
  done
  [[ "$cmd" == rsync || -n "$recursive" || "$link_copy" == 1 ]] || return 0
  for s; do
    [[ -n "$s" ]] || continue
    if [[ "$s" == *'$'* ]]; then
      known_targets_to vals "$s" || {
        copy_taint_set
        return 0
      }
    else
      vals=("$s")
    fi
    for v in "${vals[@]}"; do
      [[ -n "$v" ]] || continue
      if [[ "$v" == -* || "$v" == *"$BNV_UNKNOWN_PART"* || "$v" == *['*?[{']* ]] ||
        [[ "$cmd" == rsync && "$v" =~ ^[^/]*: ]]; then
        copy_taint_set
        return 0
      fi
      if [[ "$v" != /* && "$CD_PREFIX" == "$CD_MULTI"* ]]; then
        cd_candidates_to cur
        for c in "${cur[@]}"; do
          if [[ "$c" == *"$BNV_UNKNOWN_PART"* ]] || copy_one_source_taints "$v" "$c"; then
            copy_taint_set "$BNV_COPY_DEFINITE"
            return 0
          fi
        done
      elif copy_one_source_taints "$v"; then
        copy_taint_set "$BNV_COPY_DEFINITE"
        return 0
      fi
    done
  done
  return 0
}

script_makes_git_dir() {
  local text remote_head='(^|[^A-Za-z0-9_./$}-]|\.\.)(refs/remotes/)?(origin|upstream)/HEAD'
  [[ "$BNV_GIT_COPIED_CMD" == "$COMMAND" && "$BNV_GIT_COPIED" == 1 ]] && return 0
  for text in "$COMMAND" ${BNV_SCRIPT:+"$BNV_SCRIPT"}; do
    while [[ "$text" =~ $remote_head ]]; do text="${text/"${BASH_REMATCH[0]}"/ }"; done
    [[ ! "$text" =~ $BNV_MAKES_GIT_DIR_RE ]] || return 0
  done
  return 1
}

BNV_VAR_WORD_RE='^\$([A-Za-z_][A-Za-z0-9_]*|[0-9])/*$|^\$\{([A-Za-z_][A-Za-z0-9_]*|[0-9])(:?\?[^}]*)?\}/*$'

word_only_numeric_vars() {
  local s="$1" re='^([^$`]*)(\$\$|\$\{\$\}|\$\{(PPID|UID|EUID|RANDOM|SECONDS|EPOCHSECONDS)\}|\$(PPID|UID|EUID|RANDOM|SECONDS|EPOCHSECONDS))(.*)$'
  [[ "$COMMAND" != *IFS* ]] || return 1
  while [[ "$s" == *'$'* ]]; do
    [[ "$s" =~ $re ]] || return 1
    [[ -z "${BASH_REMATCH[4]}" || "${BASH_REMATCH[5]}" != [A-Za-z0-9_]* ]] || return 1
    s="${BASH_REMATCH[5]}"
  done
  [[ "$s" != *'`'* ]]
}

word_is_quoted() {
  local i found=0
  ((${#SEG_WORDS[@]} == ${#HOOK_SEG_WORD_QUOTED[@]})) || return 1
  for i in "${!SEG_WORDS[@]}"; do
    if [[ "${SEG_WORDS[i]}" == "$1" ]]; then
      ((HOOK_SEG_WORD_QUOTED[i] == 2)) || return 1
      found=1
    fi
  done
  ((found))
}

known_scratch() {
  local v p out n kind
  local -a got=()
  ! script_makes_git_dir || return 1
  known_targets_to got "$1" || return 1
  for v in "${got[@]}"; do
    if [[ -z "$v" ]]; then
      [[ "$1" =~ $BNV_VAR_WORD_RE ]] && write_judged_if_empty "${BASH_REMATCH[1]:-${BASH_REMATCH[2]}}" || return 1
      continue
    fi
    if [[ "$v" == *"$BNV_UNKNOWN_PART"* ]]; then
      { word_is_quoted "$1" || word_only_numeric_vars "$1"; } || return 1
      unknown_part_in_scratch "$v" || return 1
    fi
    known_path_to p "$v" || return 1
    path_kind_to kind "$p"
    [[ -z "$kind" ]] || return 1
    scratch_dir_to out "$p" || return 1
  done
  if [[ "$BNV_SCRATCH_WRITTEN_CMD" != "$COMMAND" ]]; then
    BNV_SCRATCH_WRITTEN_CMD="$COMMAND"
    BNV_SCRATCH_WRITTEN=1
    BNV_SCRATCH_FIRST_SEG="${SEG_WORDS[*]}"
  elif [[ "$BNV_SCRATCH_FIRST_SEG" != "${SEG_WORDS[*]}" ]]; then
    BNV_SCRATCH_WRITTEN=2
  fi
}

write_judged_if_empty() {
  local n="$1" i word bare option
  local -a left=() words=("${SEG_WORDS[@]}")
  # shellcheck disable=SC2034 # false-positive: shadowed for file_write_check below
  local -a SEG_WORDS=("${words[@]}") HOOK_SEG_REDIR_OP=()
  ((! JUDGING_EMPTY && ${#words[@]} == ${#HOOK_SEG_WORD_QUOTED[@]})) || return 1
  for i in "${!words[@]}"; do
    word="${words[i]}"
    option=""
    if [[ "$word" == --*=* ]]; then
      option="${word%%=*}="
      word="${word#*=}"
    elif [[ "$word" =~ ^(-[A-Za-z]+)\$ ]]; then
      option="${BASH_REMATCH[1]}"
      word="${word#"$option"}"
    fi
    bare="${word%"${word##*[!/]}"}"
    if [[ "$bare" != "\$$n" && "$bare" != "\${$n}" && "$bare" != "\${$n?"*'}' ]]; then
      left+=("$option$word")
    elif [[ "$word" != "$bare" ]]; then
      left+=("$option/")
    elif [[ -n "$option" ]]; then
      left+=("$option")
    elif ((HOOK_SEG_WORD_QUOTED[i])); then
      case "${words[0]}" in
        rsync | unzip) left+=(.) ;;
        *) left+=("") ;;
      esac
    fi
  done
  JUDGING_EMPTY=1
  local JUDGING_EMPTY_VAR="$n"
  file_write_check "${left[@]}"
  JUDGING_EMPTY=0
}

write_known_backup_dir() {
  local dest="${1%/}" b="$2" v
  local -a vals=()
  known_targets_to vals "$b" || return 0
  for v in "${vals[@]}"; do
    [[ -n "$v" && "$v" != /* && "$v" != . ]] && write_dir_target --blanket "$dest/$v"
  done
  return 0
}

write_known_dirs() {
  local v p flag=() dir="$2"
  local -a got=()
  (($1)) && flag=(--blanket)
  shift 2
  known_targets_to got "$dir" || return 0
  for v in "${got[@]}"; do
    if [[ -z "$v" ]]; then
      [[ "$dir" =~ $BNV_VAR_WORD_RE ]] && write_judged_if_empty "${BASH_REMATCH[1]:-${BASH_REMATCH[2]}}" || true
    elif [[ "$v" == "$BNV_UNKNOWN_PART"* ]] && names_hooks_or_config && [[ "$HOOK_EVENTS" == *" ${v##*/} "* ]]; then
      block "hooks-dir-write" \
        "BLOCKED: this command writes into $dir, a folder this hook cannot tell from a git hooks directory. $HOOK_INSTALL_FIX"
    elif known_path_to p "$v"; then
      write_dir_target ${flag[@]+"${flag[@]}"} "$p" "$@"
    elif [[ "$v" != *"$BNV_UNKNOWN_PART"* ]]; then
      ((! HOME_REPOINT && ! SEG_HOME_REPOINT && ! ${INHERIT_REPOINT:-0})) && [[ "$v" == '$HOME' || "$v" == '$HOME/'* ]] && v="$HOME${v#\$HOME}"
      [[ "$v" != *'$'* && "$v" != "$dir" ]] && write_dir_target ${flag[@]+"${flag[@]}"} "$v" "$@"
    fi
  done
  return 0
}

empty_write_check() {
  [[ -z "$1" ]] || empty_write_is_safe "$1" ||
    block "hooks-dir-write" \
      "BLOCKED: if mktemp fails, its variable is empty and this command writes to $1, which this hook cannot tell from a git hooks directory. Write the variable as \"\${NAME:?}\", which stops the command when it is empty. $HOOK_INSTALL_FIX"
}

empty_write_is_safe() {
  local p out v kind var
  local -a got=()
  if [[ "$1" == *'$'* ]]; then
    [[ "$1" =~ $BNV_VAR_WORD_RE ]] || return 1
    var="${BASH_REMATCH[1]:-${BASH_REMATCH[2]}}"
    [[ "$var" != "${JUDGING_EMPTY_VAR:-}" ]] || return 1
    ! script_makes_git_dir || return 1
    known_targets_to got "$1" || return 1
    for v in "${got[@]}"; do
      [[ -n "$v" ]] || return 1
      if [[ "$v" == *"$BNV_UNKNOWN_PART"* ]]; then
        { word_is_quoted "$1" || word_only_numeric_vars "$1"; } || return 1
        unknown_part_in_scratch "$v" || return 1
      fi
      known_path_to p "$v" || return 1
      path_kind_to kind "$p"
      [[ -z "$kind" ]] || return 1
      scratch_dir_to out "$p" || return 1
    done
    return 0
  fi
  [[ "$1" != *['*?[{']* ]] && cd_resolve_to p "$1" && scratch_dir_to out "$p"
}

GIT_PATH_ERE='\.git[\\/]+(hooks|config)|\.gitconfig|\.config[\\/]+git[\\/]+config|\.githooks|\.husky|git-common-dir|git-path[[:space:]]+(hooks|config)'
GIT_JOIN_ERE='\.git[\\/]*['"'"'"][[:space:])]*[/+.][[:space:]]*(joinpath\()?[[:space:]]*[a-z]?['"'"'"][\\/]*(hooks|config)['"'"'"\\/.]'
GIT_JOIN_CALL_ERE='(join|joinpath|path|resolve|catfile|catdir)[[:space:]]*\('
GIT_JOIN_PAIR_ERE='\.git[\\/]*['"'"'"][[:space:]]*,[[:space:]]*[a-z]?['"'"'"][\\/]*(hooks|config)['"'"'"\\/.]'

repo_hooks_path_named() {
  local lc="$1" p esc
  local pre=$'(^|[[:space:]\'"=(,])(\\./)?' post=$'(/|$|[[:space:]\'"),;])'
  repo_hooks_dir_read
  [[ -n "$REPO_HOOKS_DIR" ]] || return 1
  for p in "${REPO_HOOKS_DIR,,}" "${REPO_HOOKS_REL,,}"; do
    [[ -n "$p" ]] || continue
    esc="${p//\\/\\\\}"
    esc="${esc//./\\.}"
    esc="${esc//+/\\+}"
    [[ "$lc" =~ ${pre}${esc}${post} ]] && return 0
  done
  return 1
}

names_git_path() {
  local lc="${1,,}" t
  [[ "$lc" =~ $GIT_PATH_ERE ]] && return 0
  if [[ "$lc" == *.git* ]]; then
    t="${lc//\\\"/\"}"
    [[ "$t" =~ $GIT_JOIN_ERE ]] && return 0
    [[ "$t" =~ $GIT_JOIN_PAIR_ERE && "$t" =~ $GIT_JOIN_CALL_ERE ]] && return 0
  fi
  repo_hooks_path_named "$lc"
}

interpreter_clear() {
  names_git_path "$COMMAND" || return 0
  [[ "$TOOL_NAME" != PowerShell ]] || return 1
  bnv_reach_read
  ! names_git_path "$BNV_REACH"
}
