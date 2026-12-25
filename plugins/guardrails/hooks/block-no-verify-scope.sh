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

def git_reads:
  (if (.[1] // {} | stat) == "-C" then .[3:] elif (.[1] // {} | stat) == "--no-pager" then .[2:] else .[1:] end) as $g
  | ($g[0] // {} | stat) as $sub
  | if $sub == "archive" then ($g[1:] | lacks("^(-o|--o|--r|--e)"))
    else ($sub | IN("status", "diff", "log", "show", "ls-files", "ls-tree", "cat-file", "grep", "blame", "rev-parse", "rev-list",
      "merge-base", "describe", "check-ignore", "for-each-ref", "show-ref", "add"))
      and ($g[1:] | lacks("^(-O|--o$|--ou|--op|--ext|--textc)")) end;

def reads:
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
    elif $c == "git" then git_reads
    else false end;
def no_write: (.Op | IN("<", "<<<")) or (.Op == ">&" and (.Word | stat | IN("1", "2")))
  or ((.Op | IN(">", ">>", ">|", "&>", "&>>")) and (.Word | stat) == "/dev/null");
'

BNV_BOUND_JQ="$BNV_AST_DEFS"'
def plain: test("^[A-Za-z0-9_./:@%+,=-]+$") and (test("^[-:@%+,=]") | not) and (test("(^|/)\\.\\.(/|$)") | not);
def uses: any(.. | objects; .Type? == "ParamExp" and .Param.Value == $n);
def writer: "(^|[^A-Za-z0-9_])(tar|bsdtar|unzip|cp|mv|install|ln|rsync)([^A-Za-z0-9_]|$)";
def chain: if .Cmd.Type? == "BinaryCmd" and (.Cmd.Op | IN("&&", "||")) and (.Background | not)
  then (.Cmd.X | chain), {s: .Cmd.Y, op: .Cmd.Op} else {s: ., op: ""} end;
def pipeline: if .Cmd.Type? == "BinaryCmd" and (.Cmd.Op | IN("|", "|&")) then (.Cmd.X | pipeline), (.Cmd.Y | pipeline) else . end;
def temp: (.Args // []) as $a | ($a | map(stat)) as $w | ($w[1:] | map(select(startswith("-") | not))) as $t
  | select($w[0] == "mktemp" and ((.Assigns // []) | length) == 0 and all($a[]; loose or (stat | contains("\u0001")) | not)
    and all($w[1:][] | select(startswith("-")); IN("-d", "--directory", "-q", "--quiet", "-t", "-dt", "-dq", "-qd"))
    and any($w[1:][]; IN("-d", "--directory", "-dt", "-dq", "-qd")) and ($t | length) <= 1)
  | if ($t | length) == 0 then "\($tmp)/tmp.XXXXXXXXXX"
    else $t[0] | select(plain and (split("/") | last | contains("XXX") and length <= 64)) | if any($w[]; IN("-t", "-dt")) then select(contains("/") | not) | "\($tmp)/\(.)" else . end end;
def bound: select((.Background or .Negated) | not) | select(((.Redirs // []) | length) == 0) | .Cmd
  | select(.Type? == "CallExpr" and ((.Args // []) | length) == 0 and ((.Assigns // []) | length) == 1) | .Assigns[0]
  | select(.Name.Value == $n and (.Append | not) and (.Naked | not) and .Index == null and .Array == null) | .Value // {}
  | if ((.Parts // []) | length) == 1 and (.Parts[0] | .Type == "CmdSubst" or (.Type == "DblQuoted" and ((.Parts // []) | length) == 1
        and .Parts[0].Type == "CmdSubst"))
    then .Parts[0] | if .Type == "DblQuoted" then .Parts[0] else . end | select((.Stmts | length) == 1) | .Stmts[0]
      | select((.Background or .Negated) | not) | select(all(.Redirs[]?; .Op == ">" and .N.Value? == "2" and (.Word | stat) == "/dev/null"))
      | .Cmd | select(.Type? == "CallExpr")
      | {k: "mktemp", v: temp}
    else stat | select(plain) | {k: "literal", v: .} end;
def inert($b; $after):
  (.Args // []) as $a | if ($a | length) == 0 then true else ($a[0] | stat) as $c | ($a | map(stat)) as $w
  | if $c == "mkdir" then true
    elif uses or ($b.k == "literal" and any($w[]; contains($b.v))) then false
    elif $c == "cd" then ($a | length) == 2 and ($w[1] | startswith("-") | not)
    elif $c == "set" then all($w[1:][]; test("^([-+][eux]+o?|[-+]o|pipefail|errexit|nounset|xtrace)$"))
    elif $c == "exit" then true
    elif $c == "zcat" then true
    elif $c == "mktemp" then ($a[1:] | plain_words)
    elif $c == "curl" then ($a[1:] | plain_words) and all($w[1:][]; test("^(-[fsSLk]+|--(fail|silent|show-error|location|compressed))$") or (startswith("-") | not))
    elif $c == "tar" and (($w[1] // "") | test("^-?c[zvjJ]*f$")) and $w[2] == "-" then ($a[3:] | lacks("^--(ch|to|use|i|r|n)|^-[^C-]"))
    elif $c | IN("tar", "cp") then $after and $b.k == "mktemp"
      and all(range(1; $a | length); . as $i | ($a[$i] | loose | not) or ($c == "tar" and $w[$i - 1] == "-C"))
      and all($a[]; any(.Parts[]?; .Type == "Lit" and (.Value | test("[*?\\[]"))) | not)
      and all($w[1:][]; (startswith("-") | not) or . == "-" or . == "-C" or test("^-[xzvfjJ]+$|^--strip-components=[0-9]+$|^-[aprRfLv]+$"))
    else ($a | reads) end end;
def redir_ok($b): no_write or (.Op | IN("<<", "<<-"))
  or ((.Op | IN(">", ">>", ">|", "&>", "&>>")) and (.Word | stat | startswith("/") and plain and (test("//|/\\./") | not)
    and ($b.v as $v | . != $v and (startswith($v + "/") | not))));
def stays_inside: (.Args | map(stat)) as $w | $w[1:] as $o
  | if $w[0] | IN("tar", "bsdtar") then ($o[0] // "" | test("^(-.*|[xzvfjJaZpkmohC]+)$"))
      and ([($o[0] | select(test("^[A-Za-z]*C"))), ($o[] | select(test("^-[A-Za-z]*C|^--directory")))] | length) == 1
      and all(range(1; $o | length); . as $i | ($o[$i] | startswith("\u0001") | not) or ($o[$i - 1] | test("^-?[A-Za-z]*[fC]$|^--(file|directory)$")))
      and all($o[]; (startswith("-") | not) or . == "-" or test("^-[xzvfjJaZpkmohC]+$|^--(extract|get|file|directory|gzip|gunzip|xz|bzip2|zstd|strip-components|exclude|no-same-owner|no-same-permissions|verbose|keep-old-files|wildcards|overwrite|touch)(=|$)"))
    elif $w[0] == "rsync" then all($o[]; test("^-[^-]*[eTMB]|^--(rsh|rsync-path|backup-dir|log|partial-dir|temp|write|remote)") | not)
    elif $w[0] == "unzip" then all($o[]; test("^-.*:") | not)
    else true end;
def exit_trap: .Type? == "CallExpr" and ((.Args // []) | length) == 3 and (.Args[0] | stat) == "trap" and (.Args[2] | stat) == "EXIT";
def quiet($b; $after; $w): (if .Background then null else .Cmd end | select(exit_trap) // null) as $t | all(.. | objects;
  (if .Type? == null then true
    elif .Type == "CallExpr" then . == $w or . == $t or (inert($b; $after) and all((.Assigns // [])[]; .Value == null or (.Value | (uses or (stat | test("\\$\\(|`|[*?\\[]"))) | not)))
    elif .Type == "ParamExp" then expands_only
    elif .Type == "ForClause" then (.Select | not)
    elif .Type == "ProcSubst" then .Op == "<("
    else .Type | IN("BinaryCmd", "Block", "Subshell", "IfClause", "WhileClause", "WordIter", "CmdSubst", "Lit", "SglQuoted", "DblQuoted")
    end)
  and (if .Op? != null and .Word? != null and .Type? == null and has("OpPos") then redir_ok($b) else true end)
  and ((.Name?.Value? // "") | strings | special | not)
  and (.Array? == null and .Index? == null));
[.. | objects] as $all
| [.Stmts | to_entries[] | .key as $i | .value | [chain][] | . + {i: $i}] as $seq
| [$seq | to_entries[] | .key as $k | .value.s | bound | . + {at: $k}] as $bs
| ($seq | map([.s | pipeline | select((.Background | not) and .Cmd.Type? == "CallExpr") | .Cmd | select(uses)
    | select((.Args // [])[0] // {} | stat | IN("mkdir", "trap") | not)] | first // null)) as $ws
| ($ws | map(. != null) | index(true)) as $at
| select(($bs | length) == 1 and $at != null) | $bs[0] as $b | $ws[$at] as $w
| select($b.at < $at and ($seq[$at].s.Background | not))
| select(((.Stmts[$seq[$at].i].Background) // false) | not)
| select(($seq[$b.at].op == "" and $seq[$b.at].i < $seq[$at].i)
    or ($seq[$b.at].i == $seq[$at].i and all($seq[$b.at + 1:$at + 1][]; .op == "&&")))
| select(($w.Args[0] | stat | IN("tar", "bsdtar", "unzip", "cp", "mv", "install", "rsync")) and (($w.Assigns // []) | length) == 0 and ($w | stays_inside))
| select(any($all[]; .Type? == "FuncDecl" or (.Hdoc? != null and (.Hdoc | uses)) or (.Op? == "<<<" and (.Word | uses))) | not)
| select(([$all[] | select((.Name?.Value? // "") == $n)] | length) == 1)
| select(([$all[] | select(.Type? == "CallExpr" and uses and any((.Args // [])[]; stat | test(writer)))] | length) == 1)
| ("[$][{]?!?" + $n + "([^A-Za-z0-9_]|$)") as $named
| [$all[] | select(exit_trap) | .Args[1]] as $traps
| select(all($all[] | select(.Parts? != null) | select(. as $x | any($traps[]; . == $x) | not); stat | test($named) | not))
| select(($b.v | startswith("/")) or (any($all[]; .Type? == "CallExpr" and ((.Args // [])[0] // {} | stat | IN("cd", "pushd", "popd"))) | not))
| select(all($seq[:$b.at][].s; quiet($b; false; null)))
| select($seq[$b.at].s | quiet({k: "", v: "\u0001"}; false; null))
| select(all($seq[$b.at + 1:$at + 1][].s; quiet($b; true; $w)))
| $b.k, $b.v'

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

is_git_dir() {
  [[ -e "$1/HEAD" || -L "$1/HEAD" ]] && [[ -d "$1/objects" || -d "$1/refs" || -e "$1/commondir" ]]
}

scratch_dir_to() {
  local p base rest="" d hooks
  [[ "$2" == /* && "$2" != *[\$\`]* && "$2" != *$'\n'* && ! "$2" =~ (^|/)\.\.(/|$) ]] || return 1
  path_normalize_to p "$2"
  base="$p"
  [[ ! -L "$base" ]] || return 1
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

bound_dir_to() {
  local w="$2" n re='^\$([A-Za-z_][A-Za-z0-9_]*)$|^\$\{([A-Za-z_][A-Za-z0-9_]*)(:?\?[^}]*)?\}$'
  local -a got=()
  while [[ "$w" == ?*/ ]]; do w="${w%/}"; done
  [[ "$w" =~ $re ]] || return 1
  n="${BASH_REMATCH[1]:-${BASH_REMATCH[2]}}"
  [[ ! "${n^^}" =~ $HOOK_BIND_SPECIAL_RE && ! "${n^^}" =~ $BNV_SHELL_SET_RE ]] || return 1
  bnv_ast_to got "$BNV_BOUND_JQ" --arg n "$n" --arg tmp "${TMPDIR:-/tmp}" || return 1
  ((${#got[@]} == 2)) || return 1
  w="${got[1]}"
  [[ "$w" =~ ^[A-Za-z0-9_./:@%+,=~-]+$ && "$w" != [A-Za-z]:* && "$w" != //* ]] || return 1
  [[ "$w" == /* ]] || w="$PWD/$w"
  [[ "${got[0]}" != mktemp || (-d "${w%/*}/" && -w "${w%/*}/") ]] || return 1
  scratch_dir_to "$1" "$w" || return 1
  [[ "${got[0]}" != mktemp || "$2" == *:\?* ]] || write_judged_if_empty "$n"
}

write_judged_if_empty() {
  local n="$1" i word bare option
  local -a left=() words=("${SEG_WORDS[@]}")
  # shellcheck disable=SC2034 # false-positive: read by file_write_check below
  local -a HOOK_SEG_REDIR_OP=()
  ((! JUDGING_EMPTY && ${#words[@]} == ${#HOOK_SEG_WORD_QUOTED[@]})) || return 1
  for i in "${!words[@]}"; do
    word="${words[i]}"
    option=""
    if [[ "$word" == --*=* ]]; then
      option="${word%%=*}="
      word="${word#*=}"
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
  file_write_check "${left[@]}"
  JUDGING_EMPTY=0
}

empty_write_is_safe() {
  local p out
  [[ "$1" != *['*?[{']* ]] && cd_resolve_to p "$1" && scratch_dir_to out "$p"
}

GIT_PATH_ERE='\.git[\\/]+(hooks|config)|\.gitconfig|\.config[\\/]+git[\\/]+config|\.githooks|\.husky|git-common-dir|git-path[[:space:]]+(hooks|config)'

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
  local lc="${1,,}"
  [[ "$lc" =~ $GIT_PATH_ERE ]] || repo_hooks_path_named "$lc"
}

BNV_PROGRAMS_JQ=""
programs_jq_read() {
  [[ -z "$BNV_PROGRAMS_JQ" ]] || return 0
  IFS= read -r -d '' BNV_PROGRAMS_JQ 2>/dev/null <"$_HOOK_SELF/block-no-verify-programs.jq"
  [[ -n "$BNV_PROGRAMS_JQ" ]] || block "program-unreadable" \
    "BLOCKED: block-no-verify-programs.jq is missing beside block-no-verify-scope.sh, so this hook cannot check a command that names a git hooks path. Install the plugin again."
}

launched_unread() {
  block "program-unreadable" \
    "BLOCKED: this command names a git hooks path and this hook could not read $1 it runs, so it cannot tell whether that writes there. Run it as a plain command. $HOOK_INSTALL_FIX"
}

BNV_PROGRAM_CLEAR=""
program_writes_hooks() {
  local COMMAND="$1" CD_PREFIX="$CD_PREFIX" hooks text
  local -a found=()
  [[ "$COMMAND" != "$BNV_PROGRAM_CLEAR" ]] && names_git_path "$COMMAND" || return 1
  programs_jq_read
  repo_hooks_dir_read
  hooks="${REPO_HOOKS_DIR,,}"$'\n'"${REPO_HOOKS_REL,,}"
  bnv_ast_to found "$BNV_PROGRAMS_JQ" --arg mode program --arg hooks "$hooks" ||
    mapfile -t found < <(printf '%s' "$COMMAND" | jq -Rrs --arg mode program --arg hooks "$hooks" "$BNV_PROGRAMS_JQ" 2>/dev/null)
  text="${found[0]-}"
  case "${text%$'\r'}" in
    true) return 0 ;;
    false) ;;
    *) launched_unread "the program" ;;
  esac
  for text in "${found[@]:1}"; do
    text="${text%$'\r'}"
    ! names_git_path "$text" || shell_text_segments "$text" file_write_check
  done
  BNV_PROGRAM_CLEAR="$COMMAND"
  return 1
}

launched_check() {
  local mark="$1" append="$2" count="$3" item w
  local -a words=() listed=("${@:4:$3}")
  shift $((3 + count))
  (($#)) || return 0
  for item in "" ${listed[@]+"${listed[@]}"}; do
    words=()
    for w; do
      [[ -z "$mark" ]] || w="${w//"$mark"/"${item:-x}"}"
      words+=("$w")
    done
    [[ -z "$item" ]] || ((! append)) || words+=("$item")
    launched_words_check "${words[@]}"
  done
  ((! append || count < 2)) || launched_words_check "$@" "${listed[@]}"
}

launched_words_check() {
  if hook::shell_c_operand "$@"; then
    shell_text_segments "$HOOK_SHELL_C_OPERAND" file_write_check
  else
    file_write_check "$@"
  fi
}

xargs_long_option_to() {
  local -n _long="$1"
  local name
  local -a found=()
  for name in null arg-file delimiter eof replace max-lines max-args open-tty interactive no-run-if-empty max-chars verbose show-limits exit max-procs process-slot-var version help; do
    [[ "$name" != "$2" ]] || { _long="$name" && return 0; }
    [[ "$name" != "$2"* ]] || found+=("$name")
  done
  ((${#found[@]} == 1)) || return 1
  _long="${found[0]}"
}

# https://www.gnu.org/software/findutils/manual/html_node/find_html/xargs-options.html and https://man.freebsd.org/cgi/man.cgi?query=xargs
xargs_check() {
  local COMMAND="$1" mark="" append=1 a c long value
  local -a listed=()
  shift
  names_git_path "$COMMAND" || return 0
  programs_jq_read
  while [[ "${1-}" == -?* ]]; do
    a="$1"
    shift
    [[ "$a" != -- ]] || break
    if [[ "$a" == --* ]]; then
      long="${a:2}"
      long="${long%%=*}"
      xargs_long_option_to long "$long" || launched_unread "the xargs option $a"
      case "$long" in
        replace)
          mark="{}" append=0
          [[ "$a" != *=?* ]] || mark="${a#*=}"
          ;;
        max-args | max-lines) append=1 ;;&
        arg-file | delimiter | max-args | max-chars | max-procs | process-slot-var)
          [[ "$a" == *=* ]] || shift $(($# > 0))
          ;;
        *) ;;
      esac
      continue
    fi
    a="${a#-}"
    while [[ -n "$a" ]]; do
      c="${a:0:1}"
      a="${a:1}"
      case "$c" in
        [0oprtx]) continue ;;
        [IJaEnLsPdRS])
          value="$a"
          [[ -n "$a" ]] || { value="${1-}" && shift $(($# > 0)); }
          [[ "$c" != [IJ] ]] || { mark="$value" && append=0; }
          [[ "$c" != [nL] ]] || append=1
          ;;
        i) mark="${a:-{\}}" append=0 ;;
        l) append=1 ;;
        e) ;;
        *) launched_unread "the xargs option -$c" ;;
      esac
      break
    done
  done
  if [[ "$TOOL_NAME" != PowerShell ]]; then
    bnv_ast_to listed "$BNV_PROGRAMS_JQ" --arg mode xargs --arg hooks "" && [[ "${listed[0]}" == read ]] ||
      launched_unread "the list for the xargs command"
    listed=("${listed[@]:1}")
  fi
  launched_check "$mark" "$append" "${#listed[@]}" ${listed[@]+"${listed[@]}"} "$@"
}

find_check() {
  local text="$1" out
  local -a head=(find) run=() listed=()
  shift
  names_git_path "$text" || return 0
  programs_jq_read
  while (($#)) && [[ ! "$1" =~ ^-(exec|ok)(dir)?$ ]]; do
    head+=("$1")
    shift
  done
  out=$(MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -nr --arg mode find --arg hooks "" "$BNV_PROGRAMS_JQ" --args -- "${head[@]}" 2>/dev/null)
  out=${out//$'\r'/}
  mapfile -t listed <<<"$out"
  [[ "${listed[0]}" == read ]] || launched_unread "the search"
  listed=("${listed[@]:1}")
  while (($#)); do
    shift
    run=()
    while (($#)) && [[ "$1" != ';' && "$1" != + ]]; do
      run+=("$1")
      shift
    done
    launched_check "{}" 0 "${#listed[@]}" ${listed[@]+"${listed[@]}"} ${run[@]+"${run[@]}"}
    while (($#)) && [[ ! "$1" =~ ^-(exec|ok)(dir)?$ ]]; do shift; done
  done
}
