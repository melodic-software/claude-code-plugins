# GENERATED from lib/hook-bash-parse-zsh.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
def own: recurse(if type == "object" and (.Type == "CmdSubst" or .Type == "ProcSubst") then empty else .[]? end);
def isword: .Parts != null and .Type != "DblQuoted";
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
  | (if any($v[]; test("[$<>|&;()`'\"#]")) then "a pattern or character outside quotes that zsh reads in its own way" else empty end),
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
def lead: .Parts[0] // {} | if .Type == "DblQuoted" then lead elif .Type == "Lit" or .Type == "SglQuoted" then .Value // "" else "" end;
def operand: lead | test("^[^-\\\\*?\\[{~=<(^$]");
def optsafe($opts): (map(onelit // "" | test($opts)) | index(false)) as $i | $i == null or (.[$i] | onelit == "--" or onelit == "-" or operand);
def fds: (.N.Value // null) as $n | if $n then [$n] elif (.Op | IN("<", "<>", "<&", "<<<")) then ["0"] elif (.Op | IN("&>", "&>>")) then ["1", "2"] else ["1"] end;
def stage: if .Cmd.Type == "BinaryCmd" and (.Cmd.Op | IN("|", "|&")) then .Cmd.Y else . end;
def quiet: (.Op | IN("<", "<<<")) and .N == null or (.Word | onelit // "" | test("^(/dev/null|[0-9]|-)$"));
def callname: (.Args // [])[0] // null | if . then onelit else null end;
def call($arrays):
  ((.Args // [])[0] // null) as $c | callname as $n | (.Args // [])[1:] as $a
  | (if $n and ($n | reads | not) and any($a[] | own | objects; .Type == "ParamExp" and .Index == null and (.Length | not)
        and (.Param.Value // "" | IN($arrays[]))) then "an array without a subscript, which zsh expands to every element," else empty end),
    (if $n and ($n | reads | not) and any($a[].Parts[]; .Type == "Lit" and (.Value | contains("**/"))) then "a recursive **/ glob" else empty end),
    (if $c and ($n // "" | test("^(\\[|:|(~/)?[A-Za-z0-9_./][A-Za-z0-9_./+-]*)$") | not) then "a command name that is not a plain word" else empty end),
    (if $n and ($n | zshword) then "the command word \($n)" else empty end),
    (if $n == "command" and ($a | any(.[]; optlike | not)) and ([$a[] | select(optlike | not)][0] | onelit // "" | test("^[A-Za-z0-9_./-]+$") and (zshword | not) | not)
      then "a builtin or a computed name run through command" else empty end),
    (if $n and any($a[]; zonly) and ($n | reads | not) then "a zsh-only word as an argument of \($n)" else empty end),
    (if $c and any((.Assigns // [])[]; zonly) then "a zsh-only word in the environment of a command" else empty end),
    (if $n == "print" and ($a | optsafe("^-[lnrNc]+$") | not) then "a print word that is or can become an option (put -- before an operand)" else empty end),
    (if $n == "printf" and (any($a[]; optlike) or ($a | optsafe("(?!)") | not) or ($a[0] // {} | zonly)) then "a printf option or a format that zsh can read as one" else empty end),
    (if $n == "read" and (all($a[]; onelit // "" | . == "-r" or (test("^[A-Za-z_][A-Za-z0-9_]*$") and (special | not))) | not)
      then "this read option or name" else empty end);
def redirect:
  (if (.Op | IN(">", ">>", "<", "<>", ">&", "<&", ">|", "&>", "&>>", "<<<") | not) or (.N and (.N.Value | test("^[0-9]+$") | not))
    then "the redirect \(.Op)" else empty end),
  (if .Word | zonly then "a zsh-only word as a redirect target" else empty end),
  (if any(.Word.Parts[]; .Type == "Lit" and (.Value | gsub("(?s)\\\\."; "") | test("[*?\\[]"))) then "a glob as a redirect target" else empty end),
  (if (.Op | IN("<", "<<<") | not) and any(.Word.Parts[]; .Type == "ProcSubst") then "output into a process substitution" else empty end);
def statement:
  ([.Redirs[]? | fds[]] | if length > (unique | length) then "two redirects of one descriptor, which zsh joins" else empty end),
  (if any(.Redirs[]?; quiet | not) and any(.Cmd | .. | objects; .Type == "CallExpr" and callname == "print") then "the output of print" else empty end),
  (if .Cmd.Type == "BinaryCmd" and (.Cmd.Op | IN("|", "|&")) then
      (if any(.Cmd.X | stage | .Redirs[]? | fds[]; . == "1") or (.Cmd.Op == "|&" and any(.Cmd.X | stage | .Redirs[]? | fds[]; . == "2"))
          or any(.Cmd.Y.Redirs[]? | fds[]; . == "0") then "a redirect of a piped descriptor, which zsh joins" else empty end)
    else empty end);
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
  (if .Parts then .Parts as $p | if any(range(1; $p | length); $p[. - 1].Type == "ParamExp" and $p[. - 1].Short and $p[.].Type == "Lit"
      and ($p[.].Value | test("^:[A-Za-z&]"))) then "a history modifier outside ${...}" else empty end else empty end),
  (if .Type == "ParamExp" then expansion elif .Type == "CallExpr" then call($arrays) else empty end),
  (if (if .Type == "BinaryCmd" and (.Op | IN("|", "|&")) then .X elif .Type == "CmdSubst" or .Type == "ProcSubst" then .Stmts else null end)
      | any(.. | objects; .Type == "CallExpr" and callname == "print") then "the output of print" else empty end),
  (if (if .Type == "BinaryCmd" and (.Op | IN("|", "|&")) then .X elif .Type == "CmdSubst" or .Type == "ProcSubst" then .Stmts else null end)
      | any(.. | objects; .Type == "CallExpr" and callname == "echo" and any(.Args[1:] | .. | objects; (.Type | IN("Lit", "SglQuoted")) and (.Value // "" | contains("\\"))))
    then "the output of echo with a backslash, which zsh decodes" else empty end),
  (if .Type == "SglQuoted" and .Dollar == true and (.Value // "" | test("^([^\\\\]|\\\\[ntr0])*$") | not) then "an escape in $'...'" else empty end),
  (if .Type == "ProcSubst" and (.Op | IN("<(", ">(") | not) then "=(COMMAND), a temp-file substitution" else empty end),
  (if .Type == "DeclClause" and ((.Variant.Value | IN("local", "export", "typeset", "declare", "readonly") | not)
      or any((.Args // [])[]; .Naked and .Value and (.Value | onelit // "" | test("^-[aAgilrUux]+$") | not))) then "this declaration" else empty end),
  (if .Type == "ForClause" and .Loop.Type != "WordIter" then "a loop of this shape" else empty end),
  (if (.Name | type) == "object" and (.Name.Value | special) then "a change to \(.Name.Value), which zsh gives a meaning" else empty end),
  (if (.Name | type) == "object" and .Index then "an assignment to a subscript" else empty end),
  (if .Type == null and .Word != null and has("OpPos") then redirect else empty end),
  (if has("Cmd") then statement else empty end);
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
  else [.. | objects | edits] | unique_by(.[0], .[1]) | reverse | .[] | "\(.[0]) \(.[1]) \(.[2])" end
