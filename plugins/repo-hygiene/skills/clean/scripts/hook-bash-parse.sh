# GENERATED from lib/hook-bash-parse.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_BASH_PARSE_LOADED:-}" ]] && return 0
readonly _HOOK_BASH_PARSE_LOADED=1

if ! declare -F hook::_c_locale >/dev/null 2>&1; then
  hook::_c_locale() {
    local __hu_lc_set=${LC_ALL+x} __hu_lc=${LC_ALL-} __hu_lc_rc=0
    LC_ALL=C
    "$@" || __hu_lc_rc=$?
    if [[ -n "$__hu_lc_set" ]]; then LC_ALL=$__hu_lc; else unset LC_ALL; fi
    return "$__hu_lc_rc"
  }
fi

hook::ansi_c_decode_to() {
  local __hu_acd_b="${2//%/%%}"
  # shellcheck disable=SC2059 # false-positive: the body IS the format — that is how ANSI-C escapes decode; %-escaped above so it cannot inject a specifier
  printf -v "$1" -- "$__hu_acd_b" 2>/dev/null || printf -v "$1" '%s' ""
}

hook::_bps_chars() {
  [[ "${LC_ALL-}" == C ]] || {
    hook::_c_locale hook::_bps_chars "$@"
    return
  }
  local __hu_s="$1" __hu_n=${#1} __hu_o1 __hu_o2 __hu_j __hu_big __hu_bn __hu_blk __hu_bl
  chars=()
  for ((__hu_o1 = 0; __hu_o1 < __hu_n; __hu_o1 += 4096)); do
    __hu_big=${__hu_s:__hu_o1:4096}
    __hu_bn=${#__hu_big}
    for ((__hu_o2 = 0; __hu_o2 < __hu_bn; __hu_o2 += 64)); do
      __hu_blk=${__hu_big:__hu_o2:64}
      __hu_bl=${#__hu_blk}
      for ((__hu_j = 0; __hu_j < __hu_bl; __hu_j++)); do
        chars+=("${__hu_blk:__hu_j:1}")
      done
    done
  done
}

HOOK_BIND_SPECIAL_RE='^(_.*|.*PATH|BASH.*|COMP.*|READLINE.*|HIST.*|IFS|HOME|PWD|OLDPWD|ENV|SHELL.*|SHLVL|TMPDIR|DIRSTACK|FUNCNAME|GROUPS|UID|EUID|PPID|RANDOM|SRANDOM|SECONDS|LINENO|EPOCHSECONDS|EPOCHREALTIME|OPTARG|OPTIND|REPLY|MAPFILE|PIPESTATUS|GLOBIGNORE|POSIXLY_CORRECT|LANG|LC_.*|TERM|TMOUT)$'
HOOK_BIND_JQ='
def plain: ((.Parts // []) | length == 1) and .Parts[0].Type == "Lit" and (.Parts[0].Value | test("^[A-Za-z0-9_./:@%+,=#-]+$"));
def lit: .Parts[0].Value;
def sure: select(.Background | not) | ., (.Cmd | if .Type == "Block" then (.Stmts[]? | sure)
  elif .Type == "BinaryCmd" and (.Op == "&&" or .Op == "||") then (.X | sure) else empty end);
def mk($tmp):
  (.Cmd.Args | map(lit)) as $a
  | select($a[0] == "mktemp" and all($a[1:][]; IN("-d", "--directory", "-q", "--quiet", "-t")
      or ((startswith("-") | not) and contains("XXX") and (contains("/") | not))))
  | [$a[1:][] | select(startswith("-") | not)] as $t
  | select(($t | length) <= 1)
  | if ($t | length) == 0 or ($a | index("-t")) then "\($tmp)/\($t[0] // "tmp.XXXXXXXXXX")" else $t[0] end;
def risky:
  ((.Type | type) == "string" and (.Type | IN("File", "Word", "Lit", "SglQuoted", "DblQuoted", "ParamExp", "CallExpr",
    "BinaryCmd", "Block", "ForClause", "WordIter", "CmdSubst") | not))
  or (.Type == "ForClause" and .Select)
  or (.Hdoc? != null)
  or (.Type == "ParamExp" and .Param.Value == $n and (.Exp.Op? // "" | IN("=", ":=")))
  or ((.Assigns? // []) | any(.[]; .Name.Value | IN("IFS", "PATH", "TMPDIR", "BASH_ENV", "ENV")))
  or (.Type == "CallExpr" and ((.Args // []) | length) > 0 and (.Args[0] as $w
    | ($w | plain | not)
      or ($w | lit | IN("eval", "source", ".", "read", "mapfile", "readarray", "getopts", "unset", "let", "declare", "typeset",
        "local", "export", "readonly", "alias", "hash", "enable", "builtin", "command", "trap", "wait", "shopt", "compgen", "exec",
        "cd", "pushd", "popd"))
      or (($w | lit) == "printf" and any(.Args[1:][]; (plain | not) or (lit | startswith("-v"))))));
def bind:
  if .Cmd.Type == "ForClause" and .Cmd.Loop.Type == "WordIter" and .Cmd.Loop.Name.Value == $n
    and ((.Cmd.Loop.Items // []) | length > 0 and all(.[]; plain))
  then {k: "for", at: .Pos.Offset, v: [.Cmd.Loop.Items[] | lit]}
  elif .Cmd.Type == "CallExpr" and ((.Cmd.Args // []) | length) == 0 and ((.Redirs // []) | length) == 0
    and ((.Cmd.Assigns // []) | length) == 1
    and (.Cmd.Assigns[0] | .Name.Value == $n and (.Append | not) and (.Naked | not) and .Index == null and .Array == null
      and ((.Value.Parts // []) | length) == 1 and .Value.Parts[0].Type == "CmdSubst" and (.Value.Parts[0].Stmts | length) == 1)
    and (.Cmd.Assigns[0].Value.Parts[0].Stmts[0] | (.Background | not) and (.Negated | not)
      and ((.Redirs // []) | length) == 0 and .Cmd.Type == "CallExpr" and ((.Cmd.Assigns // []) | length) == 0
      and (.Cmd.Args | all(.[]; plain)))
  then .Pos.Offset as $at | [.Cmd.Assigns[0].Value.Parts[0].Stmts[0] | mk($tmp)] | select(length == 1) | {k: "mktemp", at: $at, v: .}
  else empty end;
[.. | objects] as $all
| ("(^|[^A-Za-z0-9_])" + $n + "([^A-Za-z0-9_]|$)") as $tok
| ([paths(objects and .Type? == "Lit") as $p | select(($p[-1] | IN("Param", "Name")) | not)
    | select(($p | length) >= 5 and $p[-4] == "Args" and ($p[-3] | IN(1, 2)) and $p[-2] == "Parts" and $p[-1] == 0
        and (getpath($p[:-2]) | plain) and (getpath($p[:-4]) | .Args[0] | plain and lit == "gh") | not)
    | getpath($p).Value | select(test($tok))] | length) as $nlit
| ([$all[] | .Assigns? // empty | .[] | select(.Name.Value == $n)] | length) as $na
| ([$all[] | select(.Type == "ForClause" and .Loop.Name.Value? == $n)] | length) as $nf
| [$all[] | select(.Type == "ParamExp" and .Param.Value == $n) | .Pos.Offset] as $uses
| [.Stmts[]? | sure | bind] as $b
| if any($all[]; risky) or $nlit > 0 or ($na + $nf) != 1 or ($b | length) != 1 or any($uses[]; . <= $b[0].at) then empty
  else ($b[0].k, $b[0].v[]) end'

hook::_bps_find_shfmt() {
  hash shfmt 2>/dev/null || { [[ -x "${HOME:-}/.local/bin/shfmt" ]] && hash -p "$HOME/.local/bin/shfmt" shfmt; }
}

hook::bash_binding() {
  HOOK_BIND_KIND=""
  HOOK_BIND_VALUES=()
  local __hb_re='^\$([A-Za-z_][A-Za-z0-9_]*)$|^\$\{([A-Za-z_][A-Za-z0-9_]*)(:\?[^}]*)?\}$' __hb_n __hb_out __hb_sh
  local -a __hb_to=()
  [[ "$1" =~ $__hb_re ]] || return 1
  __hb_n=${BASH_REMATCH[1]:-${BASH_REMATCH[2]}}
  [[ "$__hb_n" =~ $HOOK_BIND_SPECIAL_RE ]] && return 1
  hook::_bps_find_shfmt || return 1
  hash jq 2>/dev/null || return 1
  __hb_sh=$(hash -t shfmt) || return 1
  command -v timeout >/dev/null 2>&1 && __hb_to=(timeout "${HOOK_BPS_TIMEOUT:-5}")
  __hb_out=$(
    set -o pipefail
    printf '%s' "$2" | ${__hb_to[@]+"${__hb_to[@]}"} "$__hb_sh" -ln bash --to-json 2>/dev/null |
      MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -r --arg n "$__hb_n" --arg tmp "${TMPDIR:-/tmp}" "$HOOK_BIND_JQ" 2>/dev/null
  ) || return 1
  __hb_out=${__hb_out//$'\r'/}
  [[ -n "$__hb_out" ]] || return 1
  mapfile -t HOOK_BIND_VALUES <<<"$__hb_out"
  # shellcheck disable=SC2034 # false-positive: read by the guards that source this file
  HOOK_BIND_KIND=${HOOK_BIND_VALUES[0]}
  HOOK_BIND_VALUES=("${HOOK_BIND_VALUES[@]:1}")
  ((${#HOOK_BIND_VALUES[@]} > 0))
}

hook::bash_parse_segments() {
  hook::bash_parse_segments_uncached "$@"
}

hook::bash_parse_segments_uncached() {
  hook::bash_parse_segments_shfmt "$1" "$2"
}

HOOK_BPS_JQ='
def q: @sh | gsub("\n"; "\u0027$\u0027\\n\u0027\u0027") | gsub("\r"; "\u0027$\u0027\\r\u0027\u0027");
def span: ["S", "\(.Pos.Offset):\(.End.Offset)"];
def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; "\(.c)");
def dq_text: gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; "\(.c)");
def pieces:
  [.Parts[]? |
    if .Type == "Lit" then ["L", (.Value | lit_text)]
    elif .Type == "SglQuoted" then (if .Dollar then ["A", (.Value // "")] else ["L", (.Value // "")] end)
    elif .Type == "DblQuoted" then
      (.Parts[]? | if .Type == "Lit" then ["L", (.Value | dq_text)] else span end)
    else span end];
# shfmt drops a backslash-newline from Value, so a span longer than its text held one.
def has_esc: any(.Parts[]?; .Type == "Lit" and ((.Value | contains("\\")) or (.End.Offset - .Pos.Offset) != (.Value | utf8bytelength)));
def has_plain: any(.Parts[]?; .Type != "SglQuoted" and .Type != "DblQuoted");
def has_quoted: any(.Parts[]?; .Type == "SglQuoted" or .Type == "DblQuoted");
def prov: if (has_quoted or has_esc) then (if (has_quoted and (has_plain | not)) then 2 else 1 end) else 0 end;
def emit($q; $ps): [$q, ($ps | length)] + ($ps | add // []);
def word: emit(prov; pieces);
def textword($s): emit(0; [["L", $s]]);
def spanword: emit(0; [span]);
def assign:
  if .Array != null then spanword
  elif .Naked then
    (if .Name then textword(.Name.Value) elif .Value then (.Value | word) else spanword end)
  else
    (.Value // {Parts: []}) as $v
    | emit(($v | prov); [["S", "\(.Pos.Offset):\((.Value.Pos.Offset // .End.Offset))"]] + ($v | pieces))
  end;
def closer:
  {Block: "}", Subshell: ")", IfClause: "fi", WhileClause: "done", ForClause: "done", CaseClause: "esac"}[.Type] // ")";
def argv:
  if . == null then []
  elif .Type == "CallExpr" then
    [((.Assigns // [])[] | {o: .Pos.Offset, w: assign}), ((.Args // [])[] | {o: .Pos.Offset, w: word})]
    | sort_by(.o) | map(.w)
  elif .Type == "DeclClause" then [textword(.Variant.Value)] + [(.Args // [])[] | assign]
  elif .Type == "LetClause" then [textword("let")] + [(.Exprs // [])[] | spanword]
  elif .Type == "TestClause" then [textword("[["), (.X | spanword), textword("]]")]
  elif .Type == "ForClause" and .Loop.Type == "WordIter" then
    [textword("for"), textword(.Loop.Name.Value), textword("in")] + [(.Loop.Items // [])[] | word]
  elif .Type == "CaseClause" then [textword("case"), (.Word | word), textword("in")]
  else [] end;
def op: if . == "&>" then ">" elif . == "&>>" then ">>" else . end;
def opaque: if (.Parts | length) == 1 and .Parts[0].Type == "ProcSubst" then 1 else 0 end;
def redir: [(.Op | op), (.N.Value // ""), (.Word | prov), (.Word | opaque)] + (.Word | word);
def stmt:
  (.Cmd | argv) as $a
  | (.Redirs // []) as $r
  | (if ($a | length) > 0 then $a
     elif (.Cmd != null and ($r | length) > 0) then [textword(.Cmd | closer)]
     else [] end) as $w
  | if ($w | length) == 0 then empty
    else {o: .Pos.Offset, t: (["G", ($w | length), ($r | length)] + ($w | add) + ([$r[] | redir] | add // []))} end;
def strip_q: [.Parts[]? |
    if .Type == "Lit" then (.Value | lit_text)
    else (.Value // ([.Parts[]?.Value] | join(""))) end] | join("");
def dq_esc: any(.Parts[]?; .Type == "DblQuoted" and any(.Parts[]?; .Type == "Lit" and (.Value | contains("\\"))));
[.. | objects] as $all
| [$all[] | select(.Hdoc.Pos? != null) | [.Hdoc.Pos.Offset, .Hdoc.End.Offset]] as $hb
| [$all[] | select((.Type == "CmdSubst" and (.Backquotes | not)) or .Type == "ProcSubst")
   | [.Pos.Offset, .End.Offset]] as $subs
# Nodes that run onto a later line, less those that reach it only by holding a here-doc body or a command list.
| [$all[] | select(.Pos.Line? != null and .End.Line? != null and .End.Line > .Pos.Line)
   | select((((has("Cmd") or has("Redirs")) and (has("Type") | not))
             or .Type == "BinaryCmd" or ((.Op == "<<" or .Op == "<<-") and .Word != null)
             or (has("Patterns") and (has("Type") | not))
             or (.Type | IN("Block", "Subshell", "IfClause", "WhileClause", "ForClause", "CaseClause",
                  "FuncDecl", "TimeClause", "CoprocClause"))) | not)
   | [.Pos.Offset, .Pos.Line]] as $multiline
# A command inside a here-doc body comes after the top-level ones, so a callback
# that reads the segment before (a pipe into a shell) still reads the top-level one.
| ([$all[] | select(has("Cmd") or has("Redirs")) | select(has("Type") | not) | stmt
    | .k = (.o as $o | if any($hb[]; $o >= .[0] and $o < .[1]) then 1 else 0 end)]
   | sort_by([.k, .o]) | map(.t) | add // [])
  + ([$all[] | select((.Op == "<<" or .Op == "<<-") and .Word != null)
     | .OpPos.Offset as $op
     | .OpPos.Line as $ln
     | {o: $op,
        t: ["H", (.Hdoc.Pos.Offset // -1), $op,
            (if (.Word | has_quoted or has_esc) then 1 else 0 end),
            (if .Op == "<<-" then 1 else 0 end), (.Word | strip_q),
            ([$subs[] | select(.[0] < $op and $op < .[1]) | .[1]] | min // -1),
            (if (.Word | dq_esc) then 1 else 0 end),
            (if any($multiline[]; .[0] > $op and .[1] == $ln) then 1 else 0 end)]}]
     | sort_by(.o) | map(.t) | add // [])
  + (if any($all[]; .Type == "ExtGlob") then ["E"] else [] end)
  + ([$all[] | select(.Array != null) | ["Y", .End.Offset]] | sort_by(.[1]) | add // [])
  + ([$all[] | select(.Type == "CmdSubst" and .Backquotes)
      | ["B", .Pos.Offset, .End.Offset,
         (if any(.. | objects; .Op == "<<" or .Op == "<<-") then 1 else 0 end)]] | add // [])
| map(tostring | q) | join(" ")'

# Reads shfmt's zsh tree. Prints the byte edits that turn the command into bash with the same words, or
# "!" and the first part it does not know: a node type or field that is not listed here is refused.
HOOK_BPS_ZSH_JQ='
def own: recurse(if type == "object" and (.Type == "CmdSubst" or .Type == "ProcSubst") then empty else .[]? end);
def isword: .Parts != null and .Type != "DblQuoted";
# Glob qualifiers that only filter or sort: no e, +cmd, oe, o+ or P, which run code or add words.
def qualified: isword and (.Parts | length > 1 and (.[-1] | .Type == "Lit" and (.Value | test(
  "^\\(([/.@FNDnrwxRWX^-]|[oO][nLlamcdN]|[amc][Mwhms]?[+-]?[0-9]+|L[kmgtp]?[+-]?[0-9]+|\\[-?[0-9]+(,-?[0-9]+)?\\])+\\)$"))));
def zexp: .Type == "ParamExp" and (.Flags or .Split or .RcExpand or .IsSet or .NestedParam or .Modifiers
  or .Exp.Op == ":#" or (.Short and (.Index or .Length)));
def zonly: any(own | objects; zexp or qualified);
def onelit: if (.Parts | length) == 1 and .Parts[0].Type == "Lit" then .Parts[0].Value else null end;
def optlike: .Parts[0] | .Type == "Lit" and (.Value | startswith("-"));
def special: test("^((c?d|f|man|mail|module_)?path|(dis_)?([gs]?aliases|functions|builtins|reswords|patchars)|.*_functions|commands|options|modules|nameddirs|userdirs|parameters|argv|status|pipestatus|signals|widgets|keymaps?|psvar|prompt|watch|fignore|histchars|CDPATH|FPATH|MANPATH|MODULE_PATH|ZDOTDIR|ZSH.*|(READ)?NULLCMD|STTY|S?PROMPT.*|R?PS[0-9]*|RPROMPT.*)$");
def reads: IN("echo", "print", "printf", "ls", "cat", "head", "tail", "wc", "grep", "egrep", "fgrep", "stat", "basename",
  "dirname", "du", "realpath", "readlink", "test", "[", ":", "true");
def zshword: IN("alias", "always", "autoload", "bindkey", "builtin", "bye", "chdir", "compadd", "comparguments", "compcall",
  "compctl", "compdescribe", "compfiles", "compgroups", "compquote", "compset", "comptags", "comptry", "compvalues", "coproc",
  "declare", "disable", "disown", "do", "done", "echotc", "echoti", "elif", "else", "emulate", "enable", "end", "esac", "eval",
  "exec", "export", "fc", "fi", "float", "for", "foreach", "function", "functions", "getln", "getopts", "hash", "history", "if",
  "integer", "let", "limit", "local", "log", "logout", "nocorrect", "noglob", "private", "pushln", "r", "readonly", "rehash",
  "repeat", "sched", "select", "set", "setopt", "source", ".", "suspend", "then", "time", "trap", "ttyctl", "typeset", "unalias",
  "unfunction", "unhash", "unlimit", "unset", "unsetopt", "until", "vared", "while", "zcompile", "zed", "zformat", "zle",
  "zmodload", "zparseopts", "zpty", "zregexparse", "zselect", "zsocket", "zstat", "zstyle", "zsystem", "ztcp")
  or test("^(zmv|zcp|zln|zargs|zf_.*|sys(open|read|write|seek)|mapfile)$");
def words:
  .Parts as $p | (if qualified then $p[:-1] else $p end) as $r
  | [$r[] | if .Type == "Lit" then (.Value | gsub("(?s)\\\\."; "")) else "x" end] as $v
  | (if any($v[]; test("[$<>|&;()`\u0027\"#]")) then "a pattern or character outside quotes that zsh reads in its own way" else empty end),
    (if $r[0].Type == "Lit" and ($r[0].Value | startswith("=")) and (($p | length) > 1 or $r[0].Value != "=")
      then "=NAME, which zsh expands to a path" else empty end),
    (if $r[0].Type == "Lit" and $v[0] == "~" and (($v[1] // "") | startswith("[")) then "~[NAME], a dynamic directory" else empty end),
    (if ($v | join("")) | test("(^|/)\\^.") or (test("[*?\\[]") and test(".~")) then "an extended glob" else empty end);
def expansion:
  (if .Flags and (.Flags.Value | test("^([0@CFLMOUacfiknouv]|[sj]:[A-Za-z0-9,._/ @%+=-]*:)+$") | not)
    then "the parameter flags (\(.Flags.Value))" else empty end),
  (if .Index and (.Index | .Type == "Word" and (onelit // "" | test("^(-?[A-Za-z0-9_]+|[@*])$")) | not)
    then "a subscript that is not a plain word" else empty end),
  (if .Param and (.Param.Value | test("^([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[?$!#@*-])$") | not) then "this parameter name" else empty end),
  (if any(.Modifiers[]?; .Value | test("^[aAehlrtu][0-9]*$") | not) then "this history modifier" else empty end),
  (if .Exp and (.Exp.Op | IN(":-", "-", ":+", "+", ":?", "?", "#", "##", "%", "%%", ":#") | not)
    then "the expansion operator \(.Exp.Op)" else empty end),
  (if .Exp.Op == ":#" and (all(.Exp.Word.Parts[]?; .Type == "Lit" and (.Value | test("^[A-Za-z0-9_./*?:@%+,-]+$"))) | not)
    then "a ${NAME:#PATTERN} pattern that is not plain" else empty end),
  (if (.Modifiers and (.Exp or .Repl or .Slice))
      or (.NestedParam and (.Repl or .Slice or .Length or .IsSet or (.Exp and .Exp.Op != ":#")))
    then "an expansion with two operators" else empty end),
  (if .NestedParam and (.NestedParam | (if .Type == "DblQuoted" and (.Parts | length) == 1 then .Parts[0] else . end)
      | .Type == "CmdSubst" or .Type == "ParamExp" | not) then "a nested expansion of this shape" else empty end),
  (if any((.Exp, .Repl, .Slice) | own | objects; .Type == "SglQuoted" or .Type == "DblQuoted") then "quotes inside ${...}" else empty end);
def callname: (.Args // [])[0] // null | if . then onelit else null end;
def call($arrays):
  ((.Args // [])[0] // null) as $c | callname as $n | (.Args // [])[1:] as $a
  | (if $n and ($n | reads | not) and any($a[] | own | objects; .Type == "ParamExp" and .Index == null and (.Length | not)
        and (.Param.Value // "" | IN($arrays[]))) then "an array without a subscript, which zsh expands to every element," else empty end),
    (if $n and ($n | reads | not) and any($a[].Parts[]; .Type == "Lit" and (.Value | contains("**/"))) then "a recursive **/ glob" else empty end),
    (if $c and ($n // "" | test("^(\\[|:|(~/)?[A-Za-z0-9_./][A-Za-z0-9_./+-]*)$") | not) then "a command name that is not a plain word" else empty end),
    (if $n and ($n | zshword) then "the command word \($n)" else empty end),
    (if $n and any($a[]; zonly) and ($n | reads | not) then "a zsh-only word as an argument of \($n)" else empty end),
    (if $c and any((.Assigns // [])[]; zonly) then "a zsh-only word in the environment of a command" else empty end),
    (if $n == "print" and any($a[]; optlike and (onelit // "" | test("^-[lnrNaCc0-9-]*$") | not)) then "this print option" else empty end),
    (if $n == "printf" and (any($a[]; optlike) or ($a[0] // {} | zonly)) then "a printf option or a computed format" else empty end),
    (if $n == "read" and (all($a[]; onelit // "" | . == "-r" or (test("^[A-Za-z_][A-Za-z0-9_]*$") and (special | not))) | not)
      then "this read option or name" else empty end);
def redirect:
  (if (.Op | IN(">", ">>", "<", "<>", ">&", "<&", ">|", "&>", "&>>", "<<<") | not) or (.N and (.N.Value | test("^[0-9]+$") | not))
    then "the redirect \(.Op)" else empty end),
  (if .Word | zonly then "a zsh-only word as a redirect target" else empty end);
def problems($arrays):
  (if .Type != null and (.Type | IN("File", "Word", "Lit", "SglQuoted", "DblQuoted", "ParamExp", "CmdSubst", "ProcSubst", "ArithmExp",
      "ArithmCmd", "BinaryArithm", "UnaryArithm", "ParenArithm", "CallExpr", "DeclClause", "BinaryCmd", "Block", "Subshell", "IfClause",
      "WhileClause", "ForClause", "WordIter", "CaseClause", "TestClause", "BinaryTest", "UnaryTest", "ParenTest") | not)
    then "the syntax node \(.Type)" else empty end),
  (keys_unsorted - ["Type", "Pos", "End", "Offset", "Line", "Col", "Left", "Right", "Lparen", "Rparen", "Lbrace", "Rbrace", "OpPos",
      "ValuePos", "ValueEnd", "Position", "Semicolon", "ForPos", "DoPos", "DonePos", "WhilePos", "ThenPos", "FiPos", "InPos", "Case",
      "In", "Esac", "Dollar", "Stmts", "Cmd", "Redirs", "Negated", "Background", "Op", "Word", "N", "Args", "Assigns", "Name", "Value",
      "Array", "Elems", "Naked", "Append", "Variant", "Parts", "X", "Y", "Post", "Cond", "Then", "Else", "Do", "Until", "Loop", "Items",
      "Patterns", "Param", "Short", "Length", "Exp", "Repl", "Orig", "With", "All", "Slice", "Index", "Flags", "Split", "RcExpand",
      "IsSet", "NestedParam", "Modifiers", "Comments", "Last", "Text", "Hash"] | .[] | "the syntax field \(.)"),
  (if isword then words else empty end),
  (if .Type == "ParamExp" then expansion elif .Type == "CallExpr" then call($arrays) else empty end),
  (if (if .Type == "BinaryCmd" and (.Op | IN("|", "|&")) then .X elif .Type == "CmdSubst" or .Type == "ProcSubst" then .Stmts else null end)
      | any(.. | objects; .Type == "CallExpr" and callname == "print") then "the output of print" else empty end),
  (if .Type == "SglQuoted" and .Dollar == true and (.Value // "" | test("^([^\\\\]|\\\\[ntr0])*$") | not) then "an escape in $\u0027...\u0027" else empty end),
  (if .Type == "ProcSubst" and (.Op | IN("<(", ">(") | not) then "=(COMMAND), a temp-file substitution" else empty end),
  (if .Type == "DeclClause" and ((.Variant.Value | IN("local", "export", "typeset", "declare", "readonly") | not)
      or any((.Args // [])[]; .Naked and .Value and (.Value | onelit // "" | test("^-[aAgilrUux]+$") | not))) then "this declaration" else empty end),
  (if .Type == "ForClause" and .Loop.Type != "WordIter" then "a loop of this shape" else empty end),
  (if (.Name | type) == "object" and (.Name.Value | special) then "a change to \(.Name.Value), which zsh gives a meaning" else empty end),
  (if (.Name | type) == "object" and .Index then "an assignment to a subscript" else empty end),
  (if .Type == null and .Word != null and has("OpPos") then redirect else empty end);
def edits:
  if qualified then .Parts[-1] | [.Pos.Offset, .End.Offset, ""]
  elif zexp | not then empty
  elif .NestedParam then
    (.NestedParam | if .Type == "DblQuoted" then .Parts[0] else . end) as $i
    | [.Pos.Offset, $i.Pos.Offset, ""], [$i.End.Offset, .End.Offset, ""]
  else
    [.Pos.Offset, .Param.Pos.Offset, (if .Length then "${#" else "${" end)],
    (if .Modifiers or .Exp.Op == ":#" then [(if .Index then .Index.End.Offset + 1 else .Param.End.Offset end), .End.Offset, "}"]
     elif .Short then [.End.Offset, .End.Offset, "}"] else empty end)
  end;
[.. | objects | select(.Type == "CmdSubst" and (.Stmts | length) == 1) | .Stmts[0]
  | select(.Cmd == null and all(.Redirs[]?; .Op == "<")) | .Pos.Offset] as $reads
| [.. | objects | select(.Array != null) | .Name.Value] as $arrays
| [.. | objects | problems($arrays),
    (if (has("Cmd") or has("Redirs")) and .Cmd == null and (.Pos.Offset | IN($reads[]) | not) then "a redirect with no command" else empty end)] as $no
| if ($no | length) > 0 then "!" + $no[0]
  else [.. | objects | edits] | unique_by(.[0], .[1]) | reverse | .[] | "\(.[0]) \(.[1]) \(.[2])" end'

HOOK_BPS_TIMEOUT_MAX=15
HOOK_BPS_TIMEOUT=5
case "${OSTYPE:-}" in
  msys* | cygwin*) HOOK_BPS_TIMEOUT=15 ;;
  *) ;;
esac
[[ "${CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS-}" =~ ^0*([1-9][0-9]{0,8})(\.[0-9]*)?$ ]] &&
  HOOK_BPS_TIMEOUT=${BASH_REMATCH[1]}

hook::bps_cap_timeout() {
  ((HOOK_BPS_TIMEOUT > $1)) && HOOK_BPS_TIMEOUT=$1
  return 0
}
hook::bps_cap_timeout "$HOOK_BPS_TIMEOUT_MAX"

HOOK_BPS_MAX_PARSES=64

HOOK_BPS_FAIL_OPEN=0

HOOK_BPS_BACKQUOTES=0

HOOK_BPS_ZSH_FOR=""
HOOK_BPS_ZSH_AS=""
HOOK_BPS_ZSH_WHY=""

# Names the one text the user's shell itself runs. Only that text may be read as zsh: a bash -c
# operand, a git alias or PowerShell text never reaches zsh.
hook::bps_allow_zsh() {
  HOOK_BPS_ZSH_FOR=$1
  HOOK_BPS_ZSH_AS=""
}

hook::_bps_json() {
  {
    printf '%s' "$2" | {
      shfmt -ln "$1" --to-json <&0 2>/dev/null >&3 &
      printf '%s\n' "$!"
      wait "$!"
      printf '%s\n' "$?"
    } 2>/dev/null | {
      read -r __hu_bs_p
      read -r -t "$3" __hu_bs_rc && exit "$__hu_bs_rc"
      kill "$__hu_bs_p" 2>/dev/null
      exit 142
    }
  } 3>&1
}

hook::_bps_zsh_edit_to() {
  local __hu_ze_t=$2 __hu_ze_s __hu_ze_e __hu_ze_i
  while read -r __hu_ze_s __hu_ze_e __hu_ze_i; do
    __hu_ze_t=${__hu_ze_t:0:__hu_ze_s}$__hu_ze_i${__hu_ze_t:__hu_ze_e}
  done <<<"$3"
  printf -v "$1" '%s' "$__hu_ze_t"
}

# Sets HOOK_BPS_ZSH_AS to the bash form of the zsh command $2 and $1 to its tree. The form counts only when
# shfmt reads it as the same tree in bash and in zsh. Fails with HOOK_BPS_ZSH_WHY set when zsh reads $2.
hook::_bps_zsh_to() {
  local __hu_zt_left __hu_zt_out __hu_zt_as
  HOOK_BPS_ZSH_WHY=""
  hook::_bps_budget_left __hu_zt_left "$3" "$4" || return 1
  __hu_zt_out=$(
    set -o pipefail
    hook::_bps_json zsh "$2" "$__hu_zt_left" | jq -r "$HOOK_BPS_ZSH_JQ" 2>/dev/null
  ) || return 1
  __hu_zt_out=${__hu_zt_out//$'\r'/}
  if [[ "$__hu_zt_out" == '!'* ]]; then
    HOOK_BPS_ZSH_WHY=${__hu_zt_out#!}
    return 1
  fi
  HOOK_BPS_ZSH_WHY="a part that bash and zsh read differently"
  [[ -n "$__hu_zt_out" ]] || return 1
  hook::_c_locale hook::_bps_zsh_edit_to __hu_zt_as "$2" "$__hu_zt_out"
  __hu_zt_out=$(
    set -o pipefail
    for __hu_zt_lang in bash zsh; do
      hook::_bps_budget_left __hu_zt_left "$3" "$4" && hook::_bps_json "$__hu_zt_lang" "$__hu_zt_as" "$__hu_zt_left" || exit 1
    done | jq -sj "if length == 2 and .[0] == .[1] and all(.. | objects; .Type != \"ExtGlob\") then .[0] else error end | $HOOK_BPS_JQ" 2>/dev/null
  ) || return 1
  __hu_zt_out=${__hu_zt_out%$'\r'}
  HOOK_BPS_ZSH_AS=$__hu_zt_as
  HOOK_BPS_ZSH_WHY=""
  if ((HOOK_BPS_MEMO)); then
    HOOK_BPS_MEMO_KEY+=("$__hu_zt_as")
    HOOK_BPS_MEMO_VAL+=("$__hu_zt_out")
  fi
  printf -v "$1" '%s' "$__hu_zt_out"
}

hook::_bps_zsh_why() {
  HOOK_BPS_FAIL+="; it parses as zsh, which the Bash tool may run, but the guards do not read $HOOK_BPS_ZSH_WHY there. Write that part in bash syntax"
}

HOOK_BPS_MEMO=0
HOOK_BPS_MEMO_KEY=()
HOOK_BPS_MEMO_VAL=()
hook::_bps_shfmt_to() {
  local __hu_bs_out __hu_bs_st __hu_bs_i __hu_bs_t0 __hu_bs_s0 __hu_bs_ms=unknown __hu_bs_rr __hu_bs_left __hu_bs_sh
  HOOK_BPS_FAIL=""
  if ((HOOK_BPS_MEMO)); then
    for ((__hu_bs_i = 0; __hu_bs_i < ${#HOOK_BPS_MEMO_KEY[@]}; __hu_bs_i++)); do
      if [[ "${HOOK_BPS_MEMO_KEY[__hu_bs_i]}" == "$2" ]]; then
        printf -v "$1" '%s' "${HOOK_BPS_MEMO_VAL[__hu_bs_i]}"
        return 0
      fi
    done
  fi
  hook::_bps_find_shfmt || {
    HOOK_BPS_FAIL="shfmt is not on PATH"
    hook::_bps_install_note
    return 1
  }
  hash jq 2>/dev/null || {
    HOOK_BPS_FAIL="jq is not on PATH"
    return 1
  }
  __hu_bs_t0=${EPOCHREALTIME:-}
  __hu_bs_s0=$SECONDS
  __hu_bs_out=$(
    set -o pipefail
    {
      printf '%s' "$2" | {
        shfmt -ln bash --to-json <&0 2>/dev/null >&3 &
        printf '%s\n' "$!"
        wait "$!"
        printf '%s\n' "$?"
      } 2>/dev/null | {
        read -r __hu_bs_p
        read -r -t "${HOOK_BPS_TIMEOUT:-5}" __hu_bs_rc && exit "$__hu_bs_rc"
        __hu_bs_rr=$?
        kill "$__hu_bs_p" 2>/dev/null
        ((__hu_bs_rr > 128)) && exit 142
        exit 254
      }
    } 3>&1 | jq -j "$HOOK_BPS_JQ" 2>/dev/null
  ) || {
    __hu_bs_st=$?
    if [[ -n "$__hu_bs_t0" && -n "${EPOCHREALTIME:-}" ]]; then
      __hu_bs_ms=$(((10#${EPOCHREALTIME//[!0-9]/} - 10#${__hu_bs_t0//[!0-9]/}) / 1000))
    fi
    if ((__hu_bs_st == 142)); then
      HOOK_BPS_FAIL="shfmt ran past ${HOOK_BPS_TIMEOUT:-5} s (status 142 after $__hu_bs_ms ms)"
    elif ((__hu_bs_st == 254)); then
      HOOK_BPS_FAIL="shfmt's exit status never reached its reader, which hit end of input after $__hu_bs_ms ms, inside the ${HOOK_BPS_TIMEOUT:-5} s bound (status 254)"
    elif ((__hu_bs_st > 128)); then
      HOOK_BPS_FAIL="shfmt or jq ended on signal $((__hu_bs_st - 128)) after $__hu_bs_ms ms, not on the ${HOOK_BPS_TIMEOUT:-5} s bound (status $__hu_bs_st)"
    else
      local -a __hu_bs_to=()
      HOOK_BPS_ZSH_WHY=""
      if [[ -n "$HOOK_BPS_ZSH_FOR" && "$2" == "$HOOK_BPS_ZSH_FOR" ]]; then
        hook::_bps_zsh_to "$1" "$2" "$__hu_bs_t0" "$__hu_bs_s0" && return 0
      fi
      if ! hook::_bps_budget_left __hu_bs_left "$__hu_bs_t0" "$__hu_bs_s0"; then
        HOOK_BPS_FAIL="shfmt rejected it but the parse used the whole ${HOOK_BPS_TIMEOUT:-5} s bound, leaving no time to read why (status $__hu_bs_st after $__hu_bs_ms ms)"
        return 1
      fi
      __hu_bs_sh=$(hash -t shfmt 2>/dev/null) || __hu_bs_sh=shfmt
      command -v timeout >/dev/null 2>&1 && __hu_bs_to=(timeout "$__hu_bs_left")
      __hu_bs_out=$(printf '%s' "$2" | ${__hu_bs_to[@]+"${__hu_bs_to[@]}"} "$__hu_bs_sh" -ln bash 2>&1 >/dev/null)
      __hu_bs_rr=$?
      __hu_bs_out=${__hu_bs_out%%$'\n'*}
      if ((__hu_bs_rr == 124)); then
        HOOK_BPS_FAIL="shfmt's bash re-read ran past ${HOOK_BPS_TIMEOUT:-5} s, the bound it shares with the parse (status 124)"
      elif [[ -n "$__hu_bs_out" ]]; then
        HOOK_BPS_FAIL="shfmt rejects it as bash: $__hu_bs_out"
        if [[ -n "$HOOK_BPS_ZSH_WHY" ]]; then
          hook::_bps_zsh_why
          return 1
        fi
        hook::_bps_syntax_hint "$2" "$__hu_bs_out" || {
          hook::_bps_budget_left __hu_bs_left "$__hu_bs_t0" "$__hu_bs_s0" && {
            ((${#__hu_bs_to[@]} == 0)) || __hu_bs_to=(timeout "$__hu_bs_left")
            printf '%s' "$2" | ${__hu_bs_to[@]+"${__hu_bs_to[@]}"} "$__hu_bs_sh" -ln zsh >/dev/null 2>&1
          } && hook::_bps_zsh_hint "$2"
        }
      else
        HOOK_BPS_FAIL="shfmt or jq failed (status $__hu_bs_st after $__hu_bs_ms ms)"
      fi
    fi
    return 1
  }
  __hu_bs_out=${__hu_bs_out%$'\r'}
  if ((HOOK_BPS_MEMO)); then
    HOOK_BPS_MEMO_KEY+=("$2")
    HOOK_BPS_MEMO_VAL+=("$__hu_bs_out")
  fi
  printf -v "$1" '%s' "$__hu_bs_out"
}

hook::_bps_budget_left() {
  local __hu_bl_ms
  if [[ -n "$2" && -n "${EPOCHREALTIME:-}" ]]; then
    __hu_bl_ms=$((${HOOK_BPS_TIMEOUT:-5} * 1000 - (10#${EPOCHREALTIME//[!0-9]/} - 10#${2//[!0-9]/}) / 1000))
  else
    __hu_bl_ms=$(((${HOOK_BPS_TIMEOUT:-5} - (SECONDS - $3)) * 1000))
  fi
  ((__hu_bl_ms > 0)) || return 1
  printf -v "$1" '%d.%03d' $((__hu_bl_ms / 1000)) $((__hu_bl_ms % 1000))
}

hook::_bps_syntax_hint() {
  local LC_ALL=C __hu_sh_l __hu_sh_c __hu_sh_i __hu_sh_n __hu_sh_pre __hu_sh_cmd=''
  local __hu_sh_find='(^|[[:space:];&|(])find[[:space:]][^;&|)]*$' __hu_sh_tok="^([^\\'\"]*)(\\\\.|'[^']*'|\"([^\"\\]|\\\\.)*\")"
  local -a __hu_sh_ln=()
  case "$2" in
    *'encountered `(`'*)
      [[ "$2" =~ ^[^:]*:([0-9]+):([0-9]+): ]] || return 1
      __hu_sh_l=${BASH_REMATCH[1]} __hu_sh_c=${BASH_REMATCH[2]}
      mapfile -t -n "$__hu_sh_l" __hu_sh_ln <<<"$1"
      __hu_sh_i=$((__hu_sh_l - 1))
      __hu_sh_ln[__hu_sh_i]=${__hu_sh_ln[__hu_sh_i]:0:__hu_sh_c-1}
      __hu_sh_n=${#__hu_sh_ln[__hu_sh_i]}
      while ((__hu_sh_i > 0 && __hu_sh_n <= 2048)) && [[ "${__hu_sh_ln[__hu_sh_i - 1]}" == *\\ ]]; do
        __hu_sh_i=$((__hu_sh_i - 1))
        __hu_sh_n=$((__hu_sh_n + ${#__hu_sh_ln[__hu_sh_i]} + 1))
      done
      ((__hu_sh_n <= 2048)) || return 1
      printf -v __hu_sh_pre '%s\n' "${__hu_sh_ln[@]:__hu_sh_i}"
      while [[ "$__hu_sh_pre" =~ $__hu_sh_tok ]]; do
        __hu_sh_cmd+="${BASH_REMATCH[1]}x"
        __hu_sh_pre=${__hu_sh_pre:${#BASH_REMATCH[0]}}
      done
      __hu_sh_cmd+=${__hu_sh_pre%$'\n'}
      __hu_sh_cmd=${__hu_sh_cmd##*$'\n'}
      __hu_sh_cmd=${__hu_sh_cmd//[<>]&/ }
      __hu_sh_cmd=${__hu_sh_cmd//&>/ }
      [[ "$__hu_sh_cmd" =~ $__hu_sh_find ]] || return 1
      HOOK_BPS_FAIL+="; escape find's grouping parentheses as \( and \)"
      ;;
    *'without closing quote'*)
      HOOK_BPS_FAIL+="; the usual cause is an apostrophe inside single quotes (write it as '\\'') or a backtick inside double quotes (use single quotes for patterns)"
      ;;
    *) return 1 ;;
  esac
}

hook::_bps_zsh_hint() {
  local __hu_zh="a zsh-only construct: write it in bash syntax"
  local __hu_split='[$][{]=[A-Za-z_]' __hu_flags='[$][{][(][^)]*[)]' __hu_sw='[$][{][~^][A-Za-z_]'
  local __hu_tmp='(^|[[:space:];&|(])=[(]' __hu_qual='[]*?][(][^)]*[)]' __hu_loop='(^|[[:space:];&|])(foreach|repeat)[[:space:]]'
  if [[ "$1" =~ $__hu_split ]]; then
    __hu_zh='${=NAME}, zsh word splitting: in bash, split with read -ra ARR <<<"$NAME" and loop over "${ARR[@]}"'
  elif [[ "$1" =~ $__hu_flags ]]; then
    __hu_zh='${(flags)NAME}, zsh parameter flags: in bash, use mapfile -t, read -ra or ${NAME//from/to}'
  elif [[ "$1" =~ $__hu_sw ]]; then
    __hu_zh='${^NAME} or ${~NAME}, zsh expansion switches: in bash, loop over an array or glob the pattern unquoted'
  elif [[ "$1" =~ $__hu_tmp ]]; then
    __hu_zh='=(command), zsh temp-file substitution: in bash, use <(command) or a mktemp file'
  elif [[ "$1" =~ $__hu_qual ]]; then
    __hu_zh='a zsh glob qualifier such as *(.) or *(N): in bash, use find, or shopt -s nullglob before the glob'
  elif [[ "$1" =~ $__hu_loop ]]; then
    __hu_zh="${BASH_REMATCH[2]}, a zsh loop: in bash, use for or while"
  fi
  HOOK_BPS_FAIL+="; it parses as zsh, which the Bash tool may run, but the guards read bash only. It uses $__hu_zh"
}

HOOK_BPS_INSTALL_NOTE='.local/state/claude-guardrails/shfmt-install-failed'

hook::_bps_install_note() {
  local __hu_bn_l=""
  [[ -r "${HOME:-}/$HOOK_BPS_INSTALL_NOTE" ]] || return 0
  IFS= read -r __hu_bn_l <"$HOME/$HOOK_BPS_INSTALL_NOTE" || [[ -n "$__hu_bn_l" ]]
  [[ -n "$__hu_bn_l" ]] && HOOK_BPS_FAIL+="; the session's shfmt install failed: $__hu_bn_l"
  return 0
}

hook::_bps_refuse() {
  ((${HOOK_BPS_FAIL_OPEN:-0})) && exit 0
  local __hu_br_m="BLOCKED: the guard reads a command through shfmt and got no parse (${HOOK_BPS_FAIL:-no reason recorded}), so it cannot check this call. Fix the syntax, or install shfmt and jq, then reissue the call."
  local __hu_br_k=shfmt-unparsable __hu_br_x __hu_br_s=${HOOK_BPS_SPAN:-}
  if [[ -n "${__hu_bspan:-}" ]]; then
    if [[ -n "$__hu_br_s" ]]; then
      __hu_br_s+=", read again as $__hu_bspan"
    else
      __hu_br_s="hook-utils: $__hu_bspan"
    fi
  fi
  if [[ -n "$__hu_br_s" ]]; then
    __hu_br_x=${__hu_bcmd:0:256}
    __hu_br_x=${__hu_br_x//$'\n'/ }
    __hu_br_x=${__hu_br_x//[[:cntrl:]]/}
    ((${#__hu_br_x} > 60)) && __hu_br_x="${__hu_br_x:0:60}..."
    __hu_br_m="BLOCKED: the guard reads text it lifted from the command through shfmt and got no parse (${HOOK_BPS_FAIL:-no reason recorded}), so it cannot check this call. Lifted text: $__hu_br_s. A line:col in that reason counts from the start of that text, not of the command; the text begins: \"$__hu_br_x\". Fix the syntax there, or install shfmt and jq, then reissue the call."
    __hu_br_k=shfmt-unparsable-span
  fi
  if declare -F guard::say_once >/dev/null; then
    guard::say_once "$__hu_br_k" "$__hu_br_m"
  else
    printf '%s\n' "$__hu_br_m" >&2
  fi
  exit 2
}

hook::_bps_tree_word() {
  local __hu_bn __hu_bv __hu_btag __hu_bansi
  __hu_bq=${__hu_bt[__hu_bi++]}
  __hu_bn=${__hu_bt[__hu_bi++]}
  __hu_bw=""
  while ((__hu_bn-- > 0)); do
    __hu_btag=${__hu_bt[__hu_bi++]}
    __hu_bv=${__hu_bt[__hu_bi++]}
    case "$__hu_btag" in
      L) __hu_bw+=$__hu_bv ;;
      A)
        hook::ansi_c_decode_to __hu_bansi "$__hu_bv"
        __hu_bw+=$__hu_bansi
        ;;
      *) __hu_bw+=${__hu_bcmd:${__hu_bv%:*}:$((${__hu_bv#*:} - ${__hu_bv%:*}))} ;;
    esac
  done
}

hook::_bps_tree_decode() {
  local __hu_bi=0 __hu_bo __hu_bq __hu_bw __hu_bk __hu_bn=${#__hu_bt[@]} __hu_br __hu_bj __hu_bs __hu_bl __hu_bd __hu_be __hu_bc __hu_bp __hu_bps __hu_bnl __hu_bstrip __hu_bquoted __hu_bsub __hu_bempty __hu_bfirst __hu_bwin
  local __hu_bcn=${#__hu_bcmd}
  __hu_bp=0 __hu_bps=0
  while ((__hu_bi < __hu_bn)); do
    case "${__hu_bt[__hu_bi++]}" in
      G)
        __hu_bk=${__hu_bt[__hu_bi++]}
        __hu_br=${__hu_bt[__hu_bi++]}
        __hu_ac+=("$__hu_bk")
        __hu_rc+=("$__hu_br")
        for ((__hu_bj = 0; __hu_bj < __hu_bk; __hu_bj++)); do
          hook::_bps_tree_word
          __hu_wd+=("$__hu_bw")
          __hu_wq+=("$__hu_bq")
        done
        for ((__hu_bj = 0; __hu_bj < __hu_br; __hu_bj++)); do
          __hu_rop+=("${__hu_bt[__hu_bi++]}")
          __hu_rfd+=("${__hu_bt[__hu_bi++]}")
          __hu_bs=${__hu_bt[__hu_bi++]}
          __hu_ro+=("${__hu_bt[__hu_bi++]}")
          hook::_bps_tree_word
          __hu_rtg+=("$__hu_bw")
          ((__hu_bs)) && __hu_bs=1
          __hu_rq+=("$__hu_bs")
        done
        ;;
      H)
        __hu_bs=${__hu_bt[__hu_bi++]}
        __hu_bo=${__hu_bt[__hu_bi++]}
        __hu_bquoted=${__hu_bt[__hu_bi++]}
        __hu_bstrip=${__hu_bt[__hu_bi++]}
        __hu_bd=${__hu_bt[__hu_bi++]}
        __hu_bsub=${__hu_bt[__hu_bi++]}
        if ((${__hu_bt[__hu_bi++]})); then
          HOOK_BPS_FAIL="a here-doc delimiter with a backslash inside double quotes, which bash and shfmt end on different lines"
          return 1
        fi
        if ((__hu_bsub >= 0)) && [[ "${__hu_bcmd:__hu_bo:__hu_bsub-__hu_bo}" != *$'\n'* ]]; then
          HOOK_BPS_FAIL="a here-doc whose text starts after the substitution that opens it ends, which shells read differently"
          return 1
        fi
        __hu_be=${__hu_bcmd:__hu_bo}
        __hu_be=${__hu_be%%$'\n'*}
        __hu_bnl=$((__hu_bo + ${#__hu_be} + 1))
        if ((${__hu_bt[__hu_bi++]})) ||
          ((__hu_bs >= 0 && __hu_bs != __hu_bnl && (__hu_bs != __hu_bp || __hu_bps < __hu_bnl))); then
          HOOK_BPS_FAIL="a here-doc whose text bash and shfmt may start on different lines"
          return 1
        fi
        __hu_bempty=0
        if ((__hu_bs < 0)); then
          __hu_bempty=1
          __hu_bs=$__hu_bnl
          ((__hu_bp > __hu_bs)) && __hu_bs=$__hu_bp
        fi
        __hu_be=$__hu_bs
        __hu_bc=0
        __hu_bfirst=1
        __hu_bwin=""
        while ((__hu_be < __hu_bcn)); do
          if [[ "$__hu_bwin" != *$'\n'* ]]; then
            __hu_bwin=${__hu_bcmd:__hu_be:4096}
            [[ "$__hu_bwin" == *$'\n'* ]] || __hu_bwin=${__hu_bcmd:__hu_be}
          fi
          __hu_bl=${__hu_bwin%%$'\n'*}
          __hu_bwin=${__hu_bwin:${#__hu_bl}+1}
          ((${#__hu_bwin} > 4096)) && __hu_bwin=""
          __hu_be=$((__hu_be + ${#__hu_bl} + 1))
          if ((__hu_bstrip)); then
            while [[ "$__hu_bl" == $'\t'* ]]; do __hu_bl=${__hu_bl#?}; done
          fi
          if [[ "$__hu_bl" == "$__hu_bd" ]]; then
            __hu_bc=1
            break
          fi
          __hu_bfirst=0
        done
        if ((! __hu_bc)); then
          HOOK_BPS_FAIL="a here-doc with no closing delimiter line, so bash and the guards may disagree on where its text ends"
          return 1
        fi
        if ((__hu_bempty && ! __hu_bfirst)); then
          HOOK_BPS_FAIL="a here-doc shfmt reads as empty whose closing line comes later, so bash and the guards may disagree on where its text ends"
          return 1
        fi
        ((__hu_be > __hu_bcn)) && __hu_be=$__hu_bcn
        __hu_bps=$__hu_bs
        __hu_bp=$__hu_be
        __hu_hs+=("$__hu_bs")
        __hu_hb+=("$__hu_bs $__hu_be $__hu_bquoted $__hu_bc $__hu_bd")
        if ((! __hu_bquoted)); then
          __hu_bl=${__hu_bcmd:__hu_bs:__hu_be-__hu_bs}
          if [[ "$__hu_bl" == *$'\\\n'* ]]; then
            ((__hu_bstrip)) && __hu_bq='<<-' || __hu_bq='<<'
            __hu_bt_more+=(": $__hu_bq$__hu_bd"$'\n'"${__hu_bl//$'\\\n'/}")
          fi
        fi
        ;;
      B)
        HOOK_BPS_BACKQUOTES=$((${HOOK_BPS_BACKQUOTES:-0} + 1))
        __hu_bs=${__hu_bt[__hu_bi++]}
        __hu_be=${__hu_bt[__hu_bi++]}
        __hu_bc=${__hu_bt[__hu_bi++]}
        if ((__hu_bc)); then
          HOOK_BPS_FAIL="a here-doc opened inside backticks, which bash reads differently"
          return 1
        fi
        for __hu_bj in ${__hu_hs[@]+"${__hu_hs[@]}"}; do
          if ((__hu_bj > __hu_bs && __hu_bj < __hu_be)); then
            HOOK_BPS_FAIL="a here-doc body that starts inside backticks, which bash reads differently"
            return 1
          fi
        done
        __hu_bl=${__hu_bcmd:__hu_bs+1:__hu_be-__hu_bs-2}
        __hu_bd=${__hu_bl//\\\\/}
        __hu_bd=${__hu_bd//\\\`/}
        if [[ "$__hu_bd" == *\`* ]]; then
          HOOK_BPS_FAIL="backticks bash would end at a different backtick"
          return 1
        fi
        if [[ "$__hu_bl" == *\\\`* ]]; then
          __hu_bl=${__hu_bl//\\\\/$'\x01'}
          __hu_bl=${__hu_bl//\\\`/\`}
          __hu_bl=${__hu_bl//\\\$/\$}
          __hu_bt_more+=("${__hu_bl//$'\x01'/\\}")
        fi
        ;;
      E) __hu_bext=1 ;;
      Y)
        __hu_bs=${__hu_bt[__hu_bi++]}
        if [[ "${__hu_bcmd:__hu_bs:1}" == '#' ]]; then
          __hu_sp=${__hu_sp:-$__hu_bcmd}
          __hu_sp=${__hu_sp:0:__hu_bs+__hu_bsshift}';_'${__hu_sp:__hu_bs+__hu_bsshift+1}
          __hu_spins+=($((__hu_bs + __hu_bsshift)))
          ((__hu_bsshift += 1))
        fi
        ;;
      *)
        HOOK_BPS_FAIL="a parse tree entry the reader does not know"
        return 1
        ;;
    esac
  done
}

hook::_bps_give_up() {
  ((__hu_bsoft)) && return 1
  hook::_bps_refuse
}

hook::_bps_hd_known() {
  local __hu_ke __hu_kh __hu_ks __hu_kn __hu_ki __hu_kc __hu_kf
  for __hu_ke in ${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}; do
    __hu_ks=${__hu_ke%% *}
    __hu_ke=${__hu_ke#* }
    __hu_kn=${__hu_ke%% *}
    __hu_kc=0
    for __hu_ki in "$@"; do ((__hu_ki < __hu_ks)) && __hu_kc=$((__hu_kc + 1)); done
    __hu_ks=$((__hu_ks - __hu_kc))
    __hu_kc=0
    for __hu_ki in "$@"; do ((__hu_ki < __hu_kn)) && __hu_kc=$((__hu_kc + 1)); done
    __hu_kn=$((__hu_kn - __hu_kc))
    __hu_kf=0
    for __hu_kh in ${__hu_hb[@]+"${__hu_hb[@]}"}; do
      [[ "$__hu_kh" == "$__hu_ks $__hu_kn "* ]] && {
        __hu_kf=1
        break
      }
    done
    ((__hu_kf)) || return 1
  done
}

hook::_bps_hd_check() {
  local __hu_km=$1
  shift
  case "$__hu_km" in
    none) ((${#HOOK_HEREDOC_BODIES[@]} == 0)) && return 0 ;;
    joined) ((${#HOOK_HEREDOC_BODIES[@]} <= 1)) && return 0 ;;
    *) hook::_bps_hd_known "$@" && return 0 ;;
  esac
  HOOK_BPS_FAIL="a here-doc only a second reading of the command sees"
  hook::_bps_give_up
}

# shellcheck disable=SC2034 # false-positive: HOOK_SEG_* are read by the callback's caller
hook::bash_parse_segments_shfmt() {
  local __hu_bcmd=$1 __hu_bcb=$2 __hu_bsoft=${3:-0} __hu_bspan=${4:-} __hu_bout=""
  local __hu_sp="" __hu_bsshift=0 __hu_bext=0
  local -a __hu_spins=()
  if [[ -z "${__hu_bps_in:-}" ]]; then
    local __hu_bps_in=1
    HOOK_BPS_PARSES=0
    HOOK_BPS_BACKQUOTES=0
  fi
  HOOK_BPS_PARSES=$((${HOOK_BPS_PARSES:-0} + 1))
  if ((HOOK_BPS_PARSES > HOOK_BPS_MAX_PARSES)); then
    HOOK_BPS_FAIL="more than $HOOK_BPS_MAX_PARSES parses for one command (nested second readings)"
    hook::_bps_give_up || return 1
  fi
  local -a __hu_bt=() __hu_ac=() __hu_rc=() __hu_wd=() __hu_wq=() __hu_rop=() __hu_rfd=() __hu_rtg=() __hu_rq=() __hu_ro=() __hu_hb=() __hu_hs=() __hu_bt_more=()
  local __hu_bz=0 __hu_bt0=${EPOCHREALTIME:-} __hu_bs0=$SECONDS
  [[ -n "$HOOK_BPS_ZSH_FOR" && "$__hu_bcmd" == "$HOOK_BPS_ZSH_FOR" ]] && __hu_bz=1
  ((__hu_bz)) && [[ -n "$HOOK_BPS_ZSH_AS" ]] && __hu_bcmd=$HOOK_BPS_ZSH_AS
  hook::_bps_shfmt_to __hu_bout "$__hu_bcmd" || hook::_bps_give_up || return 1
  ((__hu_bz)) && [[ -n "$HOOK_BPS_ZSH_AS" ]] && __hu_bcmd=$HOOK_BPS_ZSH_AS
  eval "__hu_bt=($__hu_bout)"
  hook::_c_locale hook::_bps_tree_decode || hook::_bps_give_up || return 1
  if ((__hu_bext)); then
    # shfmt reads zsh's *(N) as a bash extglob pattern.
    HOOK_BPS_FAIL="an extglob pattern, which shfmt and bash do not read the same way"
    HOOK_BPS_ZSH_WHY=""
    if ((__hu_bz)) && hook::_bps_zsh_to __hu_bout "$__hu_bcmd" "$__hu_bt0" "$__hu_bs0"; then
      __hu_bcmd=$HOOK_BPS_ZSH_AS
      __hu_bt=() __hu_ac=() __hu_rc=() __hu_wd=() __hu_wq=() __hu_rop=() __hu_rfd=() __hu_rtg=() __hu_rq=() __hu_ro=() __hu_hb=() __hu_hs=() __hu_bt_more=()
      __hu_sp="" __hu_bsshift=0 __hu_spins=()
      eval "__hu_bt=($__hu_bout)"
      hook::_c_locale hook::_bps_tree_decode || hook::_bps_give_up || return 1
    else
      [[ -z "$HOOK_BPS_ZSH_WHY" ]] || hook::_bps_zsh_why
      hook::_bps_give_up || return 1
    fi
  fi
  local __hu_s __hu_w=0 __hu_r=0 __hu_a __hu_c __hu_x __hu_hm __hu_hl
  local -a __hu_argv=()
  for ((__hu_s = 0; __hu_s < ${#__hu_ac[@]}; __hu_s++)); do
    __hu_a=${__hu_ac[__hu_s]}
    __hu_c=${__hu_rc[__hu_s]}
    __hu_argv=("${__hu_wd[@]:__hu_w:__hu_a}")
    HOOK_SEG_WORD_QUOTED=("${__hu_wq[@]:__hu_w:__hu_a}")
    HOOK_SEG_REDIR_OP=(${__hu_rop[@]+"${__hu_rop[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_FD=(${__hu_rfd[@]+"${__hu_rfd[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_TARGET=(${__hu_rtg[@]+"${__hu_rtg[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_QUOTED=(${__hu_rq[@]+"${__hu_rq[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_OPAQUE=(${__hu_ro[@]+"${__hu_ro[@]:__hu_r:__hu_c}"})
    __hu_w=$((__hu_w + __hu_a))
    __hu_r=$((__hu_r + __hu_c))
    "$__hu_bcb" "${__hu_argv[@]}"
  done
  HOOK_SEG_WORD_QUOTED=()
  HOOK_SEG_REDIR_OP=()
  HOOK_SEG_REDIR_FD=()
  HOOK_SEG_REDIR_TARGET=()
  HOOK_SEG_REDIR_QUOTED=()
  HOOK_SEG_REDIR_OPAQUE=()
  if [[ -n "$__hu_sp" ]]; then
    HOOK_HEREDOC_BODIES=()
    hook::bash_parse_segments_shfmt "$__hu_sp" "$__hu_bcb" "$__hu_bsoft" "$__hu_bspan" || return 1
    hook::_bps_hd_check map ${__hu_spins[@]+"${__hu_spins[@]}"} || return 1
  fi
  for __hu_x in ${__hu_bt_more[@]+"${__hu_bt_more[@]}"}; do
    HOOK_HEREDOC_BODIES=()
    __hu_hm=none
    __hu_hl="the text inside backticks, its escaped backticks, dollars and backslashes unescaped"
    if [[ "$__hu_x" == ': <<'* ]]; then
      __hu_hm=joined
      __hu_hl="an unquoted here-doc body, its backslash-newlines joined, after a \`: <<DELIMITER\` first line"
    fi
    hook::bash_parse_segments_shfmt "$__hu_x" "$__hu_bcb" "$__hu_bsoft" "$__hu_hl" || return 1
    hook::_bps_hd_check "$__hu_hm" || return 1
  done
  HOOK_HEREDOC_BODIES=(${__hu_hb[@]+"${__hu_hb[@]}"})
  return 0
}
