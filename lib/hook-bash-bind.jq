def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; if .c == "$" then "\u0001" else .c end);
def dq_text: gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; if .c == "$" then "\u0001" else .c end);
def text: [.Parts[]?
  | if .Type == "Lit" then (.Value | lit_text)
    elif .Type == "SglQuoted" and (.Dollar | not) then ((.Value // "") | gsub("\\$"; "\u0001"))
    elif .Type == "DblQuoted" then ([.Parts[]?
      | if .Type == "Lit" then (.Value | dq_text) elif .Type == "ParamExp" then "${\(.Param.Value)}" else "\u0001" end] | join(""))
    elif .Type == "ParamExp" then "${\(.Param.Value)}"
    else "\u0001" end] | join("");
def static: all(.Parts[]?; .Type == "Lit" or ((.Type == "SglQuoted" or (.Type == "DblQuoted" and all(.Parts[]?; .Type == "Lit"))) and (.Dollar | not)));
def safe: gsub("\u0003"; "x") | test("^(\\$HOME(?=/|$))?[A-Za-z0-9_./:@%+,=~-]*$") and (test("^[-~]") | not);
def names: [scan("[A-Za-z_][A-Za-z0-9_]*")];
def tracked: IN("HOME", "TMPDIR") or (test($special) or test("^(path|cdpath|fpath|manpath|mailpath|module_path|fignore|psvar|watch|status|argv|options|commands|functions|aliases)$") | not);
def names_or_names_glued_to_an_option: if startswith("-") then .[1:] as $o | [range(0; $o | length) as $i | $o[$i:] | names[]] else names end;
def system_folder: IN("bin", "boot", "dev", "etc", "home", "lib", "lib32", "lib64", "media", "mnt", "opt", "proc", "root", "run", "sbin", "srv", "sys", "tmp", "usr", "var", "nix", "snap", "private", "cores", "users", "library", "system", "applications", "volumes", "windows", "c", "d");
def may_match_a_system_folder: . as $start | any("bin", "boot", "dev", "etc", "home", "lib", "media", "mnt", "nix", "opt", "private", "proc", "root", "run", "sbin", "snap", "srv", "sys", "tmp", "usr", "var", "cores", "users", "library", "applications", "volumes", "windows"; startswith($start));
def harmless_if_empty:
  if . == "" then true
  elif test("(^|/)\\.\\.(/|$)") or (test("^/+[A-Za-z0-9_.-]*[A-Za-z0-9_]") | not) then false
  else (ascii_downcase | sub("^/+"; "") | sub("/.*"; "")) as $first | ($first | sub("[*?\\[{].*"; "")) as $start
    | if $first == $start then $first | system_folder | not else $start | may_match_a_system_folder | not end end;
def number_name: IN("$", "RANDOM", "SECONDS", "UID", "EUID", "PPID", "EPOCHSECONDS");
def changes_names: IN("eval", "source", ".", "alias", "unset", "read", "mapfile", "readarray", "getopts", "vared", "let", "export", "readonly", "declare", "typeset", "local", "integer", "float", "set", "shift", "trap", "command", "builtin", "exec");

def join_env($a; $b):
  if $a == null then $b elif $b == null then $a
  else reduce ($a | keys_unsorted[]) as $k ({}; if $b[$k] == null then . else .[$k] = (if $a[$k] == $b[$k] then $a[$k] else
      {v: ($a[$k].v + ($b[$k].v - $a[$k].v)), k: ([$a[$k].k, $b[$k].k] | if .[0] == .[1] then .[0] elif any(. == "number") then "number" else "literal" end),
       e: ($a[$k].e or $b[$k].e), failed: (($a[$k].failed // []) + ($b[$k].failed // []) | unique), start: ($a[$k].start and $b[$k].start)} end) end) end;

def param($env):
  .Param.Value as $n | (.Exp.Op? // "") as $op
  | if .Excl or .Length or .Width or .Index != null or .Slice != null or .Repl != null or .Names != null then null
    elif $op == "" and $env[$n] == null and ($n | number_name) and ($writes != "1" or ($n | IN("UID", "EUID"))) then {v: [if $n == "UID" then $uid elif $n == "EUID" then $euid else "1" end], number: true}
    elif $op == "" then $env[$n]
    elif $op == "?" then $env[$n]
    elif $op == ":?" then ($env[$n] | if . == null then null else .failed = ((.failed // []) - [""]) | .e = (.failed != []) end)
    elif ($op | IN(":-", "-")) and $env[$n] != null and ($env[$n].e | not) and ($op == "-" or all($env[$n].v[]; . != "")) then $env[$n]
    else null end;
def modifies($next): .Type == "ParamExp" and .Short and $next.Type? == "Lit" and ($next.Value | test("^(\\[|:[A-Za-z&])"));
def pieces($env):
  .Parts as $p | [range(0; $p | length) as $i | $p[$i]
    | if .Type == "Lit" then {v: [.Value | lit_text], lit: true}
      elif .Type == "SglQuoted" and (.Dollar | not) then {v: [.Value // ""], q: true}
      elif .Type == "DblQuoted" then (.Parts // []) as $d | if ($d | length) == 0 then {v: [""], q: true} else
        range(0; $d | length) as $j | $d[$j]
        | if .Type == "Lit" then {v: [.Value | dq_text], q: true}
          elif .Type == "ParamExp" and (modifies($d[$j + 1] // {}) | not) then param($env)
          else null end end
      elif .Type == "ParamExp" and (modifies($p[$i + 1] // {}) | not) then param($env)
      else null end
    | if . == null and $writes == "1" then {v: ["\u0003"], unknown: true} else . end];
def value($env):
  if $env == null then null else pieces($env) as $ps
  | if any($ps[]; . == null) or (any($ps[]; .number) and all($ps[]; .number or .v == [""])) then null
    elif ($ps | length) == 0 then {v: [""], k: "literal", e: false, own: true}
    else (reduce $ps[] as $q ([""]; if length > 256 then . else [.[] as $h | $q.v[] | $h + .] end)) as $v
      | (if any($ps[]; .e) then reduce $ps[] as $q ([{t: "", f: false}]; if length > 256 then . else [.[] as $h | ({t: $q.v[], f: false}, (if $q.e then {t: $q.failed[], f: true} else empty end)) | {t: ($h.t + .t), f: ($h.f or .f)}] end) else [] end) as $all
      | if ($v | length) > 256 or ($all | length) > 256 then null
        else {v: $v, k: (if any($ps[]; .number or .k == "number") then "number" elif ($ps | length) == 1 then ($ps[0].k // "literal") else "literal" end), e: any($ps[]; .e),
              own: any($ps[]; .lit or .q or (.k != null and (.start | not))), failed: ([$all[] | select(.f) | .t] | unique)} end end end;
def home_first: if .Parts[0].Type? == "Lit" and (.Parts[0].Value | test("^~(/|$)")) then .Parts[0].Value |= .[1:] | .Parts |= [{Type: "ParamExp", Param: {Value: "HOME"}}] + . else . end;
def assigned($env):
  home_first | value($env) | if . == null or (all(.v[]; safe) | not) then null else {v, k, e, failed, start: false} end;
def may_not_be_one_word($env):
  .Parts as $p | any($p[]; .Type != "ParamExp" and .Type != "CmdSubst") as $never_empty
  | any($p[]; if .Type == "Lit" then .Value | test("[*?\\[{]")
      elif .Type == "DblQuoted" then any(.Parts[]?; .Type == "ParamExp" and (.Param.Value == "@" or .Index != null or .Excl or .Names != null))
      elif .Type == "ParamExp" then param($env) | . == null or any(.v[]; safe | not) or (($never_empty | not) and (.e or any(.v[]; . == "")))
      else IN(.Type; "SglQuoted", "ArithmExp", "ProcSubst") | not end);
def may_be_no_word($env):
  .Parts as $p | (any($p[]?; .Type == "DblQuoted" or .Type == "SglQuoted") | not)
    and (any($p[]?; .Type == "Lit" and (.Value | test("[*?\\[]"))) or (value($env) | . == null or .e or any(.v[]; test("^[ \t\n]*$"))));
def cannot_be_an_option($env):
  if text | test("^[^-$\u0001]") then .Parts[0].Type != "Lit" or (.Parts[0].Value | test("^[*?\\[{]") | not)
  else (static | not) and (value($env) | . != null and (.e | not) and all(.v[]; test("^[^-\u0003]"))) end;
def skip_options:
  if length < 2 then . else (.[0] | text) as $t
    | if $t == "--" then .[1:] elif $t | test("^-[cl]*a$") then .[2:] | skip_options
      elif $t | test("^-([clp]+|[cl]*a.+)$") then .[1:] | skip_options else . end end;
def command_words($env):
  if length < 2 then .
  elif .[0] | text | IN("command", "builtin", "noglob", "nocorrect", "exec") then .[1:] | skip_options | command_words($env)
  elif (.[0].Parts | length) == 1 and .[0].Parts[0].Type == "ParamExp" and (.[0] | value($env) | . != null and .v == [""]) then .[1:] | command_words($env)
  else . end;

def plain_mktemp_dir($env):
  .Args as $a | [$a[] | text] as $t
  | [range(1; $a | length) | select($t[.] | IN("-p", "-dp")) | . + 1] as $p
  | ([$p[] | $a[.] // {} | assigned($env)] + [$a[1:][] | select(text | startswith("--tmpdir=")) | .Parts[0].Value |= .[9:] | assigned($env)]) as $dirs
  | [range(1; $a | length) | select(IN($p[]) | not) | select($t[.] | startswith("-") | not) | $a[.]] as $names
  | any($t[]; IN("-t", "-dt")) as $in_tmp
  | if $t[0] != "mktemp" or ($dirs | length) > 1 or ($names | length) > 1 or any($dirs[]; . == null)
      or any($t[1:][]; startswith("-") and (startswith("--tmpdir=") or IN("-d", "--directory", "-q", "--quiet", "-t", "-p", "-dt", "-dq", "-qd", "-dp") | not)) then null
    else (if ($names | length) == 0 then {v: ["tmp.XXXXXXXXXX"]} else ($names[0] | assigned($env)) end) as $v
      | (if ($dirs | length) == 1 then $dirs[0] elif $in_tmp or ($names | length) == 0 then $env.TMPDIR else {v: [""]} end) as $dir
      | if $v == null or $dir == null or (all($v.v[]; contains("XXX")) | not) or ($dir.v != [""] and any($v.v[]; contains("/"))) then null
        else {v: [$dir.v[] as $d | $v.v[] | if $d == "" then . else "\($d | sub("/+$"; ""))/\(.)" end], k: "mktemp", e: true, failed: [""], start: false} end end;

def topsubs: if type == "object" and (.Type? | IN("CmdSubst", "ProcSubst")) then . elif type == "object" or type == "array" then .[] | topsubs else empty end;
def forget($names): (if .env == null then . else reduce $names[] as $n (.; .set[$n] = true | .env |= del(.[$n])) end)
  | if any($names[]; . == "IFS") then .lost = true else . end;
def names_set_by_expansion: [.. | objects
  | ((.Index?, .Slice?) | select(. != null) | .. | objects | select(.Type? == "Lit") | .Value | names[]),
    if .Type? == "ParamExp" then (if .Exp.Op? | IN("=", ":=") then .Param.Value else empty end)
    elif .Type? | IN("ArithmExp", "ArithmCmd", "LetClause") then (del(.. | .Param?) | .. | objects | select(.Type? | IN("Lit", "SglQuoted")) | .Value // "" | names[])
    elif .Type? == "BinaryTest" and (.Op | IN("-eq", "-ne", "-lt", "-le", "-gt", "-ge")) then (del(.. | .Param?) | .. | objects | select(.Type? == "Lit") | .Value | names[])
    else empty end];

def put($n; $v): .set[$n] = true | (if $n == "IFS" then .lost = true else . end) | if .env == null then . elif $v == null or ($n | tracked | not) then .env |= del(.[$n]) else .env[$n] = $v end;
def assign($x):
  $x.Name.Value as $n
  | if $n == "IFS" and ($x.Value == null or ($x.Value | [.Parts[]? | if .Type == "DblQuoted" then "x" else .Value // "x" end] | join("") | test("^([ \t\n]|\\\\[tn])*$")) | not) then .env = {} | .lost = true
    elif $n == "IFS" then .
    elif .fixed[$n] then put($n; null)
    elif $x.Append or $x.Index != null or $x.Array != null then put($n; null)
    else .env as $env | put($n; ($x.Value // {Parts: []}) as $w
      | ($w.Parts // []) as $p | (if ($p | length) == 1 and $p[0].Type == "DblQuoted" and (($p[0].Parts // []) | length) == 1 then $p[0].Parts[0] else $p[0] end) as $only
      | if ($p | length) == 1 and $only.Type == "CmdSubst" and ($only.Stmts | length) == 1 and $only.Stmts[0].Cmd.Type? == "CallExpr"
          and (($only.Stmts[0] | .Background or .Negated) | not) and (($only.Stmts[0].Cmd.Assigns // []) | length) == 0
          and all($only.Stmts[0].Redirs[]?; .Op == ">" and .N.Value? == "2")
          and .fn.mktemp == null
        then ($only.Stmts[0].Cmd | plain_mktemp_dir($env)) else null end | if . == null then $w | assigned($env) else . end) end;

. as $file |
($w | gsub("\\$\\{(?<n>[A-Za-z_][A-Za-z0-9_]*):?\\?[^}]*\\}"; "${\(.n)}") | gsub("\\$(?<n>[A-Za-z_][A-Za-z0-9_]*|[0-9$])"; "${\(.n)}")) as $word |
def shell_command: IN("cd", "echo", "test", "[", ":", "true", "false", "pwd", "pushd", "popd", "dirs", "type", "hash", "kill", "jobs", "fg", "bg", "disown", "umask", "ulimit", "times", "history", "help", "shopt", "setopt", "unsetopt", "suspend", "logout", "caller", "compopt", "whence", "where", "which", "rehash");
def tokens: [splits("[ \t\n;&|(){}]+") | select(. != "")];
def literals: [.. | objects | select(.Type? | IN("Lit", "SglQuoted")) | .Value // empty];
def wipe: if .env == null then . else .env = {} | .set_any = true end;
def join_all($l): .env = (reduce $l[] as $e (.env; join_env(.; $e)));

([.. | objects | select(.Type? == "FuncDecl") | .Name.Value]) as $defined |
([.Stmts[]?.Cmd | select(.Type? == "FuncDecl") | .Name.Value]) as $defined_at_top |
(any(.. | objects | select(.Type? == "FuncDecl") | .Body | .. | objects | select(.Type? == "CallExpr") | .Args[]?; text == $word)) as $used_in_function |
(any(.. | objects | select(.Type? == "CallExpr") | .Args; (.[0] // {} | text) as $c | ($c | IN("eval", "source", ".", "trap", "alias")) or ($c | contains("$") or contains("\u0001")) or ($c | IN("compgen", "complete")) or (($c | IN("mapfile", "readarray")) and any(.[1:][]; text | test("^-[A-Za-z]*C|\u0001|\\$"))))
  or any(.. | objects; .Type? == "CoprocClause" or (.Type? == "DeclClause" and ([.Args[]? | select(.Naked and .Name == null) | .Value | text] as $o
    | any($o[]; test("^-[A-Za-z]*f|\u0001|\\$")) and (.Variant.Value == "export" or any($o[]; test("^-[A-Za-z]*x|\u0001|\\$"))))))) as $runs_text |
(any(.. | objects | select(.Type? == "CallExpr") | .Args[0] // {}; text == "shift") or any(.. | objects | select(.Type? == "ParamExp" and .Param.Value == "@"); .Slice != null)) as $shifts |
([.. | objects | (.Assigns[]?, (select(.Type? == "DeclClause") | .Args[]?) | (.Value, .Array.Elems[]?.Value) | select(. != null)),
    (select(.Type? == "WordIter") | .Items[]?), (.Redirs[]? | (.Word, .Hdoc) | select(. != null))]) as $stored |
([.. | objects | select(.Type? == "CallExpr") | .Args | select(.[0] // {} | text | IN($defined[], "set"))]) as $passed |
(any(($stored[], $passed[][1:][]) | text, literals[]; any(tokens[]; IN($defined[])))
  or any(($stored[], $passed[][1:][]) | text | tokens[0] // ""; startswith("-v"))
  or any(($stored[], $passed[][1:2][], ($passed[] | select($shifts or (.[0] | text) == "set") | .[2:][] | select(text != "."))) | text | tokens[0] // ""; changes_names)) as $dispatched |
def stmt($s):
def stmts($l): reduce $l[]? as $x (.; stmt($x));
def apart(f): .env as $e | .fn as $fn | .fixed as $fixed | .moved as $moved | f | .env = $e | .fn = $fn | .fixed = $fixed | .moved = $moved;
def inner($x): reduce ([$x | topsubs][]) as $c (.; apart(stmts($c.Stmts))) | forget($x | names_set_by_expansion)
  | if any($x | .. | objects | select(.Type? == "ParamExp" and .Excl); .Exp.Op? | IN("=", ":=")) then .lost = true else . end;
def joined_with_breaks(f): .breaks as $l | .breaks = [] | f | join_all(.breaks) | .breaks = $l;
def joined_with_returns(f): .returns as $l | .breaks as $b | .returns = [] | .breaks = [] | f | join_all(.returns + .breaks) | .returns = $l | .breaks = $b;
def repeat_body(f):
  def besides_values: {moved, unseen, fixed, fn, lost, ran, locals};
  def go($i): .env as $e | besides_values as $m | joined_with_breaks(.loops += 1 | f) | .loops -= 1 | join_env($e; .env) as $j
    | if $j == $e and besides_values == $m then .env = $e
      elif $i > 0 then .env = $j | go($i - 1)
      else .env = (if $e == null then $j else ($e | with_entries(.key as $k | select($j[$k] == $e[$k]))) end) | go(0) end;
  go(3);
def move($at): .moved["\($at)"] = $at;
def fix($names): forget($names) | reduce $names[] as $n (.; .fixed[$n] = true);
def names_assigned: [.. | objects | .Assigns[]?.Name.Value, (select(.Type? == "DeclClause") | .Args[]?.Name.Value?), (select(.Type? == "ForClause") | .Loop.Name.Value?) | select(. != null)];
def signal_trap($body; $static):
  [$file | .. | objects | select(.Type? == "FuncDecl") | select(.Name.Value | IN($body | tokens[]))] as $called
  | fix([$body | scan("([A-Za-z_][A-Za-z0-9_]*)\\+?=")[0]] + ($called | names_assigned))
  | if ($static | not) or any($body | tokens[]; changes_names)
      or any($called[].Body | .. | objects | select(.Type? == "CallExpr") | .Args[0] // {} | text; changes_names or IN($defined[]) or contains("$") or contains("\u0001")) then .lost = true else . end;
def record($args): .env as $env
  | reduce ($args[] | select(text == $word)) as $x (.; .seen += [{at: $x.Pos.Offset,
      before: (($x.Parts[0] | if .Type? == "ParamExp" and .Exp == null then .Param.Value else null end
        | if . == null or $env == null or (tracked | not) or $env[.].start == true then null else . end) as $n | (if $n != null and ((.set[$n] or .set_any or .lost or .depth > 0) | not) then $n else null end)), r: (.moved as $moved | if .lost then null else ($x | if $writes == "1" then home_first else . end | value($env)) end
        | if . != null and any(.v[]; test("^(/|\\$HOME(/|$))") | not) and any($moved[]; . > $x.Pos.Offset) then null else . end
        | if . == null and $writes == "1" then {v: ["\u0003"], k: "literal", e: false, own: true, failed: []} else . end)}]);

def call($c):
  ($c.Args // []) as $a
  | if ($a | length) == 0 then inner($c.Assigns) | reduce $c.Assigns[]? as $x (.; assign($x))
    else inner([$a, $c.Assigns]) | record($a) | .env as $env
      | ($a | command_words($env // {})) as $a
      | ($a[0] | if static then [text] elif any(.Parts[]; .Type == "ParamExp") and may_not_be_one_word($env // {}) then null else value($env // {}) | if . == null or any(.v[]; contains("\u0003")) then null else .v end end) as $cmds
      | (if ($cmds | length) == 1 then $cmds[0] else "\u0001" end) as $cmd
      | (if .fn[$cmd] != null then "" else $cmd end) as $builtin
      | (if ($cmd | contains("\u0001") or . == "" or IN(":", ".", "source", "eval", "exec", "export", "readonly", "return", "set", "shift", "trap", "unset", "times", "break", "continue"))
          then forget([$c.Assigns[]?.Name.Value]) else . end)
      | [$a[1:][] | {t: text, s: static}] as $r
      | ([$r[] | select(.s) | .t | names_or_names_glued_to_an_option[]] | unique) as $named
      | if $builtin == "exit" then .env = null
        elif $builtin == "return" then if .depth == 0 then . else .returns += [.env] | .env = null end
        elif $builtin | IN("break", "continue") then (if ($r | length) > 0 or (.loops == 0 and .depth > 0) then .lost = true else . end)
          | if .loops == 0 then . else .breaks += [.env] | .env = null end
        elif $builtin | IN("eval", "source", ".", "alias", "enable", "zmodload", "autoload", "emulate", "functions", "zparseopts", "compgen", "complete", "fc", "bind") then wipe | .unseen = true | move($c.Args[0].Pos.Offset)
          | if $builtin == "eval" and any($r[].t | tokens[]; IN("trap", "readonly", "declare", "typeset", "local", "export", "alias", "set", "shopt", "setopt", "integer", "float") or startswith("IFS")) then .lost = true else . end
        elif $builtin | IN("cd", "pushd", "popd", "chdir") then move($c.Args[0].Pos.Offset)
        elif ($builtin | IN("mapfile", "readarray")) and any($r[]; (.s | not) or (.t | test("^-[A-Za-z]*C"))) then wipe | .lost = true
        elif $builtin == "unset" and (any($r[].t; startswith("-") and contains("f")) or any($named[]; number_name)) then .lost = true
        elif $builtin | IN("read", "mapfile", "readarray", "getopts", "unset", "vared", "let", "wait", "export", "readonly", "declare", "typeset", "local", "integer", "float") then
          (if all($r[]; .s or ($builtin | IN("wait"))) then forget(if $builtin == "unset" then $named - ["IFS"] else $named end) else wipe end)
          | if ($builtin | IN("integer", "float", "readonly")) or (($builtin | IN("declare", "typeset", "local", "export")) and any($r[].t; test("^[-+].*[^gx+-]") and (test("^-[A-Za-z]*[pfF]") | not))) then fix($named) else . end
          | if ($builtin | IN("declare", "typeset", "local")) and any($r[]; (.s | not) or (.t | test("^-.*n"))) then .lost = true else . end
        elif $builtin | IN("printf", "print") then
          if $a[1] == null or ($a[1] | cannot_be_an_option($env // {})) then .
          elif ($r[0].s | not) or ($a[1].Parts[0].Type == "Lit" and ($r[0].t | test("^[*?\\[{]"))) then wipe
          elif any((if $builtin == "print" then $r[] else $r[0] end); .t | test("^-[A-Za-z]*v")) | not then .
          elif all($r[]; .s) then forget($named) else wipe end
        elif $builtin == "trap" then
          if ($r | length) < 2 or all($r[1:][]; .t | IN("EXIT", "0")) then .
          elif all($r[1:][]; .t | IN("EXIT", "0", "INT", "TERM", "HUP", "QUIT", "SIGINT", "SIGTERM", "SIGHUP", "SIGQUIT")) then signal_trap($r[0].t; $r[0].s) else .lost = true end
        elif $builtin == "set" then forget([range(1; 10) | tostring])
        elif $builtin == "shift" then forget([range(1; 10) | tostring])
        elif .fn[$cmd] != null and (($a | length) != ($c.Args | length) or ([$defined[] | select(. == $cmd)] | length) > 1) then wipe | .lost = true
        elif .fn[$cmd] != null then
          if .env == null then .
          elif .depth > 3 then wipe | if $used_in_function then .seen += [{at: -1, before: null, r: null}] else . end
          else .fn[$cmd] as $body | (reduce $c.Assigns[]? as $x (.; assign($x)) | .env) as $prefixed | ([range(1; ($a | length) - 1) | select($a[.] | may_not_be_one_word($env))] | first // 10) as $unsure | (reduce range(1; 10) as $i ($prefixed; ($a[$i] // null) as $x
              | (if $x == null or $i >= $unsure then null else ($x | value($env)) end) as $v
              | if $v == null or (all($v.v[]; safe) | not) then del(.[$i | tostring]) else .[$i | tostring] = ($v | {v, k: (if .k == "number" then "number" else "literal" end), e, failed, start: false}) end)) as $in
            | .loops as $loops | .locals as $locals | .depth += 1 | .loops = 0 | .locals = (reduce $c.Assigns[]? as $x ({}; .[$x.Name.Value] = $env[$x.Name.Value])) | .env = $in | joined_with_returns(stmt($body))
            | .depth -= 1 | .loops = $loops
            | reduce (.locals | to_entries[]) as $l (.; if .env == null or .env[$l.key] == null then . elif $l.value == null then .env |= del(.[$l.key])
                else .env = join_env(.env; .env + {($l.key): $l.value}) end) | .locals = $locals
            | (if $defined_at_top | index($cmd) then . else .env = join_env($env; .env) end)
            | if .env == null then . else reduce range(1; 10) as $i (.; ($i | tostring) as $k | if $env[$k] == null then .env |= del(.[$k]) else .env[$k] = $env[$k] end) end end
        elif ($cmds | length) > 1 then if any($cmds[]; changes_names or IN($defined[])) then wipe | .lost = true else . end
        elif ($cmd | contains("\u0001")) and $dispatched then wipe | .lost = true
        elif ($cmd | contains("\u0001")) and .unseen and (any($a[0].Parts[] | (., .Parts[]?); .Type == "Lit" and (.Value | contains("/"))) | not) then wipe
        elif $cmd | contains("\u0001") then
          if ($a[0].Parts | length) == 1 or any($a[0].Parts[] | (., .Parts[]?); .Type == "Lit" and (.Value | contains("/"))) then forget($named) else .lost = true end
        elif $cmd | test("^[^/]*[*?\\[{]") and . != "[" then .lost = true
        elif .unseen and ($cmd | (shell_command or contains("/")) | not) then
          if $cmd | test("^[A-Za-z0-9_.+-]+$") then .ran[$cmd] = true else wipe end
        else . end end;

def declare($c): .env as $before |
  [$c.Args[]? | select(.Naked and .Name == null) | .Value | text] as $o
  | if any($o[]; test("^-[A-Za-z]*[pfF]")) and all($c.Args[]?; .Naked) then inner($c.Args) else
  any($o[]; test("^[-+].*[^gxr+-]")) as $typed
  | inner($c.Args) | forget([$o[] | names_or_names_glued_to_an_option[]])
  | if any($o[]; test("^[-+].*n")) or $c.Variant.Value == "nameref" or any($c.Args[]?.Name.Value?; . != null and number_name) then .lost = true else . end
  | reduce ($c.Args[]? | select(.Name != null)) as $x (.;
      (if .depth > 0 and .env != null and ($c.Variant.Value | IN("export", "readonly") | not) then .env[$x.Name.Value] as $v | .locals |= (if has($x.Name.Value) and .[$x.Name.Value] != $v then .[$x.Name.Value] = null else .[$x.Name.Value] = $v end) else . end) |
      if $typed then put($x.Name.Value; null) | .fixed[$x.Name.Value] = true
      elif $x.Naked | not then assign($x)
      elif $c.Variant.Value | IN("export", "readonly") then .
      else put($x.Name.Value; null) end
      | if $c.Variant.Value == "readonly" or any($o[]; test("^-.*r")) then .fixed[$x.Name.Value] = true else . end)
  | if any($c.Args[]?; .Naked and .Name == null and (.Value | static | not)) then wipe else . end
  | if $c.Variant.Value == "local" and .depth == 0 then .env = join_env($before; .env) else . end end;

def cmd($c):
  ($c.Type? // "") as $t
  | if $t == "" then .
    elif $t == "CallExpr" then call($c)
    elif $t == "DeclClause" then declare($c)
    elif $t | IN("Block") then stmts($c.Stmts)
    elif $t == "Subshell" then apart(stmts($c.Stmts))
    elif $t == "BinaryCmd" and ($c.Op | IN("&&", "||")) then
      stmt($c.X) | .env as $x | .ok as $ok
      | if $c.Op == "&&" then .env = $ok | stmt($c.Y) | .env = join_env($x; .env)
        else (if $c.X.Cmd.Type? == "CallExpr" and (($c.X.Cmd.Args // []) | length) == 0 then (.env as $v | forget([$c.X.Cmd.Assigns[]?.Name.Value | select($v[.].e | not)])) else . end)
          | stmt($c.Y) | .env = join_env($ok; .env) | .ok = join_env($ok; .ok) end
    elif $t == "BinaryCmd" then apart(stmt($c.X)) | .env as $e | stmt($c.Y) | .env = join_env($e; .env)
    elif $t == "IfClause" then
      stmts($c.Cond) | .env as $e | stmts($c.Then) | .env as $y | .env = $e
      | (if $c.Else == null then . elif $c.Else.Cond == null or ($c.Else.Cond | length) == 0 then stmts($c.Else.Then) else cmd($c.Else + {Type: "IfClause"}) end)
      | .env = join_env($y; .env)
    elif $t == "WhileClause" then repeat_body(stmts($c.Cond) | .env as $e | stmts($c.Do) | .env = join_env($e; .env))
    elif $t == "ForClause" and $c.Loop.Type == "WordIter" then
      inner($c.Loop.Items) | $c.Loop.Name.Value as $n | .env as $env
      | [$c.Loop.Items[]? | assigned($env)] as $i
      | (if ($i | length) == 0 or any($i[]; . == null) or $c.Select or .fixed[$n] then null
         else {v: ($i | map(.v[])), k: (if any($i[]; .k == "number") then "number" else "for" end), e: any($i[]; .e), failed: ([$i[].failed[]?] | unique), start: false} end) as $v
      | put($n; $v) | repeat_body(put($n; $v) | stmts($c.Do))
      | if all($c.Loop.Items[]?; may_be_no_word($env)) then .env = join_env($env; .env) else . end
    elif $t == "ForClause" then inner($c.Loop) | forget([$c.Loop | .. | objects | select(.Type? == "Lit") | .Value | names[]]) | repeat_body(stmts($c.Do))
    elif $t == "CaseClause" then inner([$c.Word, [$c.Items[]?.Patterns]]) | .env as $e
      | reduce $c.Items[]? as $i ({s: ., out: $e}; .out as $out | .s |= (.env = join_env($e; $out) | stmts($i.Stmts)) | .out = join_env($out; .s.env)) | .out as $o | .s | .env = $o
    elif $t == "FuncDecl" then .fn[$c.Name.Value] = $c.Body
    elif $t == "TimeClause" then if $c.Stmt == null then . else stmt($c.Stmt) end
    elif $t == "LetClause" and any($c | .. | objects; .Dollar? == true or (.Type? | IN("ParamExp", "CmdSubst"))) then wipe
    elif $t | IN("TestClause", "ArithmCmd", "LetClause") then inner($c)
    else wipe | .lost = true end;

  inner($s.Redirs) | (if $writes == "1" then record([$s.Redirs[]?.Word // empty]) else . end) | forget([$s.Redirs[]? | .N.Value? // empty | names[]])
  | .env as $before
  | if $s.Background or $s.Coprocess then apart(cmd($s.Cmd)) | .ok = .env
    else cmd($s.Cmd) | ($s.Cmd // {}) as $c
      | if $c.Type? == "CallExpr" and (($c.Args // []) | length) == 0 and .env != null
        then .ok = (([$c.Assigns[]? | select(any(.. | objects; .Type? == "CmdSubst"))] | last | .Name.Value) as $n
          | .env | if $n != null and .[$n].k == "mktemp" and .[$n].failed == [""] then .[$n] |= (.e = false | .failed = []) else . end)
        elif $c.Type? == "BinaryCmd" and ($c.Op | IN("&&", "||")) or ($c.Type? == "Block" and .ok != null) then . else .ok = .env end
      | if all($s.Redirs[]?; (.Op | IN("<<", "<<-", "<<<")) or ((.Op | IN(">&", "<&")) and (.Word | static and (text | IN("0", "1", "2", "-")))) or (.Word | text) == "/dev/null") then . else .env = join_env($before; .env) end
      | if $s.Negated then .ok = .env else . end
    end;

{ok: {}, env: ({HOME: {v: ["$HOME"], k: "literal", e: false, start: true}}
      + (if $tmp | startswith("/") then {TMPDIR: {v: [$tmp | sub("/+$"; "")], k: "literal", e: false, start: true}} else {} end)),
    fn: {}, fixed: {}, set: {}, set_any: false, seen: [], breaks: [], returns: [], depth: 0, loops: 0, locals: {}, lost: any($defined[]; IN("command", "builtin", "exec", "noglob", "nocorrect", "declare", "typeset", "local", "export", "readonly", "let")), unseen: false, ran: {}, moved: {}}
| reduce $file.Stmts[]? as $s (.; stmt($s))
| .seen as $seen | .ran as $ran
| ($writes == "1" and all($word | scan("\\$\\{([A-Za-z_][A-Za-z0-9_]*)\\}")[0]; . as $n | number_name or any($file | .. | objects
    | .Assigns[]?.Name.Value, (select(.Type? == "DeclClause") | .Args[]?.Name.Value?), (select(.Type? == "ForClause") | .Loop.Name.Value?),
      (select(.Type? == "CallExpr") | .Args | select(.[0] // {} | text | IN("read", "mapfile", "readarray", "getopts", "vared", "printf")) | .[1:][] | text | names_or_names_glued_to_an_option[]);
    . == $n))) as $set_here
| if $used_in_function and $runs_text then (if $set_here then "literal", "\u0003" else empty end) elif any($seen[].before | select(. != null); . as $n | any($file | .. | objects | (select(.Type? == "ForClause") | .Loop), (.Assigns?, (select(.Type? == "DeclClause") | .Args) | .[]?); .Name.Value? == $n)) then "unset" else
[$file | .. | objects | (select(.Type? == "CallExpr") | .Args[]?), (select($writes == "1") | .Redirs[]?.Word // empty) | select(text == $word) | .Pos.Offset] as $uses
| if $writes == "1" and ($set_here | not) and any($seen[].r | select(. != null) | .v[]; contains("\u0003")) then empty
  elif $set_here and ($uses | length) > 0 and any($uses[]; . as $u | any($seen[]; .at == $u) | not) then "literal", "\u0003"
  elif ($uses | length) == 0 or any($uses[]; . as $u | any($seen[]; .at == $u) | not)
    or any($seen[].r; . == null or (.own | not) or any(.v[]; . == "" or test("[\n\u0001]")))
  then empty
  else (if $writes != "1" and (all($seen[].r.failed[]?; harmless_if_empty) | not) then "risky" else empty end),
    ([$seen[].r.k] | unique | if any(. == "number") then "number" elif length == 1 then .[0] else "literal" end), (reduce $seen[].r.v as $v ([]; if any(.[]; . == $v) then . else . + [$v] end) | .[][]),
    "\u0002", ([$seen[].r.failed[]? | select($writes == "1" or . != "")] | unique[] | "=" + .), ($ran | keys_unsorted[] | "!" + .) end end
