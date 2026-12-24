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
def no_write: (.Op | IN("<", "<<<")) or (.Op == ">&" and (.Word | stat | IN("1", "2")))
  or ((.Op | IN(">", ">>", ">|", "&>", "&>>")) and (.Word | stat) == "/dev/null");
'

BNV_UNRELATED_JQ="$BNV_AST_DEFS"'
def reader: (.Background | not) and (.Cmd.Type? == "CallExpr") and ((.Cmd.Assigns // []) | length) == 0
  and ((.Cmd.Args // []) | length) > 0 and (.Cmd.Args | reads(false) and quiet) and all(.Redirs[]?; no_write and .Op != "<<<")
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
    else ($a | reads(true)) end end;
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
    else .Type | IN("BinaryCmd", "Block", "Subshell", "IfClause", "ForClause", "WhileClause", "WordIter", "CmdSubst", "Lit", "SglQuoted", "DblQuoted")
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
