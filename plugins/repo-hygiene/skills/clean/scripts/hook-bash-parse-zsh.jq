def isword: .Parts != null and .Type != "DblQuoted";
def letters: "(?:[/.@=*%FNDTMUGstrwxRWXAIES^-]|[oO][nLlamcdN]|[amc][Mwhms]?[+-]?[0-9]+|[Llh]?[kmgtp]?[+-]?[0-9]+|\\[-?[0-9]+(?:,-?[0-9]+)?\\]|,)";
def group: .Type == "Lit" and (.Value | startswith("(") and endswith(")"));
def trailing_group: (.Parts | length) > 1 and (.Parts[-1] | group);
def last_group: trailing_group and (.Parts[-1].Value | contains("|") | not);
def qualified: last_group and (.Parts[-2].Value // "" | tostring | test("[?+@!]$") | not) and (.Parts[-1].Value | test("^\\(" + letters + "+\\)$"));
def moves: last_group and (.Parts[-1].Value | contains(":"));
def alternatives: .Value[1:-1] | if test("^[A-Za-z0-9_./*?@%=-]+(\\|[A-Za-z0-9_./*?@%=-]+)*$") | not then null
  elif contains("|") then "{" + gsub("\\|"; ",") + "}" else . end;
def unread: .Type == "Lit" and (.Value | gsub("(?s)\\\\."; "")
  | test("[<>|&;()`'\"]|^~\\[|(?:^|/)\\^.") or (test("[*?\\[]") and test(".~")));
def unread_part($i): ($i > 0 and (.Parts[$i - 1] | group)) as $after_group | .Parts[$i] | if group then alternatives == null else unread or ($after_group and .Type == "Lit" and (.Value | startswith("#"))) end;
def flag_raw: .Flags.Value // "";
def flag_tokens: flag_raw | [scan("[sjp]:[^:]*:|[sjp]\\.[^.]*\\.|[A-Za-z0-9@%#~^]")];
def flags_valid: (flag_tokens | join("")) == flag_raw;
def flags: flag_tokens | map(.[0:1]) | join("");
def special: test("^(dis_)?((functions|[gs]?aliases)(\\[|$)|(commands|options)\\[)");
def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; "\(.c)");
def dq_text: gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; "\(.c)");
def static: if (.Parts // [] | length) == 1 and (.Parts[0].Type | IN("Lit", "SglQuoted")) then .Parts[0].Value // "" else null end;
def word_text:
  if (.Parts // [] | length) == 0 then null
  elif all(.Parts[]; .Type | IN("Lit", "SglQuoted", "DblQuoted")) and all(.Parts[] | select(.Type == "DblQuoted") | .Parts[]?; .Type == "Lit") then
    [.Parts[] | if .Type == "Lit" then .Value | lit_text
                elif .Type == "SglQuoted" then .Value // ""
                else [.Parts[]? | .Value | dq_text] | join("") end] | join("")
  else null end;
def launcher: IN("env", "command", "builtin", "exec", "sudo", "doas", "nohup", "setsid", "time", "timeout", "gtimeout", "nice", "ionice", "stdbuf", "xargs", "gxargs", "!", "caffeinate", "flock", "watch", "taskset", "chrt", "chroot", "unshare", "nsenter", "setpriv", "prlimit", "numactl", "systemd-run", "runuser", "busybox");
def launcher_takes_arg($l):
  if $l == "sudo" then test("^-[^ugChpRTUD-]*[ugChpRTUD]$|^--(user|group|close-from|host|prompt|role|type|other-user|chdir|chroot|command-timeout)$")
  elif $l == "doas" then test("^-[^uC-]*[uC]$")
  elif $l == "env" then test("^-[^uCS-]*[uCS]$|^--(unset|chdir|split-string)$")
  elif $l | IN("timeout", "gtimeout") then test("^-[^ks-]*[ks]$|^--(kill-after|signal)$")
  elif $l == "nice" then test("^-[^n-]*n$|^--adjustment$")
  elif $l == "ionice" then test("^-[^cnpPu-]*[cnpPu]$|^--(class|classdata|pid|pgid|uid)$")
  elif $l == "stdbuf" then test("^-[^ioe-]*[ioe]$|^--(input|output|error)$")
  elif $l == "exec" then test("^-[^a-]*a$")
  elif $l == "time" then test("^-[^of-]*[of]$|^--(output|format)$")
  elif $l == "flock" then test("^-[^wE-]*[wE]$|^--(wait|timeout|conflict-exit-code)$")
  elif $l == "taskset" then test("^-[^cp-]*[cp]$|^--(cpu-list|pid)$")
  elif $l == "chrt" then test("^-[^TPDUX-]*[TPDUX]$|^--(sched-runtime|sched-period|sched-deadline|clamp-min|clamp-max)$")
  elif $l == "chroot" then test("^--(userspec|groups)$")
  elif $l == "unshare" then test("^-[^RwSGl-]*[RwSGl]$|^--(root|wd|setuid|setgid|load-interp|map-user|map-users|map-group|map-groups|propagation|setgroups|monotonic|boottime)$")
  elif $l == "nsenter" then test("^-[^tSG-]*[tSG]$|^--(target|setuid|setgid)$")
  elif $l == "setpriv" then test("^--(ambient-caps|in[h]-caps|bounding-set|ruid|euid|rgid|egid|reuid|regid|groups|securebits|pdeathsig|selinux-label|apparmor-profile)$")
  elif $l == "prlimit" then test("^-[^po-]*[po]$|^--(pid|output)$")
  elif $l == "numactl" then test("^-[^iwpPcNCmSfoLMI-]*[iwpPcNCmSfoLMI]$|^--(interleave|weighted-interleave|preferred|preferred-many|cpubind|cpunodebind|physcpubind|membind|shm|file|offset|length|shmmode|shmid)$")
  elif $l == "systemd-run" then test("^-[^HMCupE-]*[HMCupE]$|^--(host|machine|capsule|unit|property|description|slice|service-type|uid|gid|nice|working-directory|setenv|on-active|on-boot|on-startup|on-unit-active|on-unit-inactive|on-calendar|timer-property|path-property|socket-property)$")
  elif $l == "runuser" then test("^-[^ugGsw-]*[ugGsw]$|^--(user|group|supp-group|shell|whitelist-environment)$")
  elif $l == "watch" then test("^-[^nqs-]*[nqs]$|^--(interval|equexit|shotsdir)$")
  elif $l == "caffeinate" then test("^-[^tw-]*[tw]$")
  elif $l | IN("xargs", "gxargs") then test("^-[^adEILnPsJRSiel-]*[adEILnPsJRS]$|^--(arg-file|delimiter|max-args|max-procs|max-chars|process-slot-var)$")
  else false end;
def launcher_operands: if IN("flock", "taskset", "chrt", "chroot", "timeout", "gtimeout") then 1 else 0 end;
def program_at:
  . as $t | ($t | length) as $len
  | {i: 0, l: null, op: 0}
  | until(.i >= $len or .done;
      ($t[.i]) as $x | .l as $l
      | if $x == null then .done = true
        elif $l != null and $x == "--" then .i += 1 | .l = null | .op = 0
        elif $l != null and ($x | launcher_takes_arg($l)) then
          .i += 2 | if $l == "taskset" and ($x | test("^-[cp]$|^--(cpu-list|pid)$")) then .op = 0 else . end
        elif $l != null and ($x | startswith("-")) then
          .i += 1 | if $l == "taskset" and ($x | test("^-[cp]|^--(cpu-list|pid)=")) then .op = 0 else . end
        elif $l != null and .op > 0 then .i += 1 | .op -= 1 | if .op == 0 then .l = null else . end
        elif $x | test("^[A-Za-z_][A-Za-z0-9_]*=") then .i += 1
        elif ($x | split("/") | last | launcher) then ($x | split("/") | last) as $nl | .l = $nl | .op = ($nl | launcher_operands) | .i += 1
        else .done = true end)
  | .i;
def strip_zsh_mods:
  if (.[0] // "") | IN("noglob", "nocorrect", "-") then .[1:] | strip_zsh_mods
  elif ((.[0] // "") | IN("repeat", "sched")) and length > 2 then .[2:] | strip_zsh_mods
  else . end;
def shell_name: split("/") | last // "" | sub("^="; "") | IN("sh", "bash", "zsh", "dash", "ksh");
def cmd_is_shell: (.Args // [] | map(word_text) | strip_zsh_mods) as $t | ($t | program_at) as $p | ($t[$p] // "" | shell_name);
def stmt_is_shell: (.Cmd // {}) | if .Type == "CallExpr" then cmd_is_shell
  elif .Type | IN("Block", "Subshell") then any(.Stmts[]?; stmt_is_shell)
  elif .Type | IN("TimeClause", "CoprocClause") then (.Stmt // {} | stmt_is_shell)
  else false end;
def last_stage: if .Cmd.Type == "BinaryCmd" and (.Cmd.Op | IN("|", "|&")) then .Cmd.Y else . end;
def output: .Redirs // [] | any(.[]; (.N.Value? // "1") == "1" and (.Op | startswith(">") or startswith("&>")));
def bash_group($i): $i > 0 and (.Parts[$i] | group) and (.Parts[$i - 1] | .Type == "Lit" and (.Value | test(if $mode == "bash" then "[?*+@!]$" else "[?+@!]$" end))) and (unread_part($i - 1) | not);
def qual_risk: (.Value | contains("|") | not) and (.Value | test("[eP+]"));
def bad_group($i): .Parts[$i] as $p | ($p | group)
  and ($i > 0)
  and (($i == (.Parts | length) - 1 and qualified) | not)
  and ((($p | alternatives) == null) or (($p.Value | contains("|") | not) and ((bash_group($i) | not) or ($mode != "bash" and ($p | qual_risk)))));
def hidden_code: . as $w | any(range(0; .Parts | length); . as $i | $w | bad_group($i));
def has_backslash: any(.. | objects | select(.Type? | IN("Lit", "SglQuoted")); (.Value // "") | contains("\\"));
def print_raw:
  (.Args // []) as $a
  | (first(range(1; $a | length) | select(($a[.] | word_text // "") as $t | ($t == "--" or $t == "-" or ($t | startswith("-") | not)))) // ($a | length)) as $end
  | any($a[1:$end][]; word_text // "" | test("^-[A-Za-z]*r"));
def problems:
  (if .Type == "ParamExp" and .Flags and (flags_valid | not) then "the parameter flags (\(.Flags.Value)), which the guards do not read" else empty end),
  (if .Type == "ParamExp" and (flags | test("[eP%]")) then "the parameter flags (\(.Flags.Value)), which evaluate the value" else empty end),
  (if .Type == "ParamExp" and (.GlobSubst // 0) > 0 then "glob substitution (${~...}), which expands glob qualifiers" else empty end),
  (if .Type == "ParamExp" and .NestedParam and (.Index or .Repl or .Slice or .Length or .IsSet or (.Exp and .Exp.Op != ":#")) then "a nested expansion with an outer operator" else empty end),
  (if isword and hidden_code then "a glob qualifier that runs code" else empty end),
  (if isword and any(.Parts[] | select(group); .Value | test("[$`]|[<>=]\\(")) then "a substitution inside a glob group" else empty end),
  (if isword and moves and any(.Parts[]; .Type != "Lit") then "a glob qualifier that changes the path" else empty end),
  (if .Type == "CallExpr" then
      (.Args // []) as $a
      | (if ($a[0].Parts // []) | length > 0 and ($a[0] | qualified or moves or any(range(0; .Parts | length) as $i | unread_part($i) or (.Parts[$i] | group); .)) then "a pattern in place of a command name" else empty end),
        (if $a[0] | static == "foreach" then "a foreach loop" else empty end),
        (if any($a[1:][]; static // "" | special) and ($a[0] | static // "" | IN("set", "read", "print", "printf", "vared", "typeset", "getln")) then "a change to a name that zsh gives a meaning" else empty end)
    else empty end),
  (if (.Name | type) == "object" and .Type == null and (.Name.Value + (if .Index then "[" else "" end) | special) then "a change to \(.Name.Value), which zsh gives a meaning" else empty end),
  (if .Type == "BinaryCmd" and (.Op | IN("|", "|&")) and (.Y | stmt_is_shell)
      and ((.X | last_stage | output) or any(.Y.Redirs[]?; .Op == "<")) then "a redirect of a pipe into a shell, which zsh joins," else empty end),
  (if .Type == "BinaryCmd" and (.Op | IN("|", "|&")) and (.Y | stmt_is_shell)
      and any(.X | .. | objects; .Type == "CallExpr" and ((.Args[0] | word_text) == "echo" or ((.Args[0] | word_text) == "print" and (print_raw | not))) and any(.Args[1:][]; has_backslash))
    then "an escape in the text that echo prints into a shell" else empty end),
  (if any(.Redirs[]?.Word.Parts[]?; .Type == "ProcSubst" and .Op == ">(" and any(.Stmts[] | .. | objects; .Type == "CallExpr" and cmd_is_shell))
    then "output into a shell" else empty end);
def switches: .Flags or .Split or .RcExpand or .IsSet or .GlobSubst or .Modifiers or .NestedParam or .Exp.Op == ":#" or (.Short and (.Index or .Length));
def innermost: if .NestedParam then (.NestedParam | if .Type == "DblQuoted" and (.Parts | length) == 1 then .Parts[0] else . end | if .Type == "ParamExp" then innermost else . end) else . end;
def step:
  flags as $f
  | ([flag_tokens[] | select(length > 1) | {(.[0:1]): .[2:-1]}] | add // {}) as $text
  | {m: ([$f | scan("[LU]") | if . == "L" then "l" else "u" end] + [.Modifiers[]?.Value | select(test("^[aAehlrtu]$"))])}
  + (if $text.j != null then {j: $text.j} elif $f | contains("F") then {j: "\n"} else {} end)
  + (if $text.s != null then {s: ([$text.s | scan("(?s).") | if test("[A-Za-z0-9 ]") then . else "\\" + . end] | join("")) } elif $f | contains("f") then {s: "\n"}
     elif $f | contains("z") then {s: "[ \t\n]+"}
     elif .Split then {s: "IFS"} else {} end)
  + (if ($f | test("[^LUFfzsj@kMc]")) or .IsSet or .Exp.Op == ":#" or any(.Modifiers[]?; .Value | test("^[aAehlrtu]$") | not) then {x: true} else {} end)
  | if .m == [] then del(.m) else . end;
def changes: .m or .j != null or .x;
def decimals:
  (if .Type | IN("ArithmExp", "ArithmCmd") then .. | objects | select(.Type == "Lit" and (.Value | test("^[0-9]*\\.[0-9]*(?:[eE][-+]?[0-9]+)?$"))) | [.Pos.Offset, .End.Offset, "1"] else empty end),
  (if .Parts then .Parts as $p | range(0; $p | length) as $i | $p[$i] | select(.Type == "Lit") | .Pos.Offset as $o
      | .Value + (if $p[$i + 1].Type? == "Lit" then $p[$i + 1].Value[:1] else "" end) | match("(?<!\\\\)(?:\\\\\\\\)*\\$\\["; "g") as $m
      | $o + (.[:$m.offset + $m.length - 2] | utf8bytelength) | [., ., "\\"] else empty end);
def edits($changed):
  .Pos.Offset as $from | .End.Offset as $to | .End.Line as $line
  | (if isword then
      (. as $w | qualified as $q
       | if moves or any(range(0; .Parts | length) | select(($q and . == ($w.Parts | length) - 1) | not); . as $i | ($w | bash_group($i)) or ($w | unread_part($i))) then [$from, $to, "${_zsh}"] else
           (if $q then .Parts[-1] | [.Pos.Offset, .End.Offset, ""] else empty end),
           (range(0; .Parts | length) as $i | select(($q and $i == ($w.Parts | length) - 1) | not)
             | if $w.Parts[$i] | group then $w.Parts[$i] | [.Pos.Offset, .End.Offset, alternatives] else empty end) end)
    else empty end),
    (if .Type == "ProcSubst" and .Op == "=(" then [$from, $from + 2, "<("] else empty end),
    (if .Disown then .Semicolon.Offset | [., . + 2, "&"] else empty end),
    (if .Type == "Block" and (.Stmts | length) > 0 and (.Stmts[-1] | .Semicolon == null and .End.Line == $line) then .Rbrace.Offset | [., ., ";"] else empty end),
    (if .Type == "FuncDecl" and .Name == null then [$from, .Body.Pos.Offset, ""] else empty end),
    (if .Type == null and has("OpPos") and .Word != null then .OpPos.Offset as $o | if .Op == ">|" then [$o, $o + 2, ">|"] elif .Op == ">>|" then [$o, $o + 3, ">>"] else empty end else empty end),
    (if .Type == "CallExpr" and (.Args[0]? | static) == "print" then
        .Args as $a | (first(range(1; $a | length) | select($a[.] | static // "" | startswith("-") | not)) // ($a | length)) as $i
        | if $i < ($a | length) and all($a[1:$i][]; static | test("^-([rlnN]*|-)$")) then [$a[0].Pos.Offset, $a[$i - 1].End.Offset, "printf '%s\\n'"] else empty end
      else empty end),
    (if .Type != "ParamExp" then empty
     elif .NestedParam then innermost as $i | [$from, $i.Pos.Offset, ""], [$i.End.Offset, $to, ""]
     elif switches or IN($from; $changed[]) then
       (IN($from; $changed[]) or (step | changes)) as $new
       | (if .Index then .Index.End.Offset + 1 else .Param.End.Offset end) as $end
       | [$from, .Param.Pos.Offset, (if .Length then "${#" else "${" end)],
         (if $new and (.Exp == null or .Exp.Op == ":#") and .Repl == null and .Slice == null and (.Length | not) then [$end, $to, ":0}"]
          elif .Modifiers or .Exp.Op == ":#" then [$end, $to, "}"]
          elif .Short then [$to, $to, "}"] else empty end)
     else empty end);
def rewrite:
  (.. | objects | select(.Hdoc) | .Hdoc.Type) |= "DblQuoted"
  | [.. | objects] as $all
  | [$all[] | problems][0] as $problem
  | if $mode == "decimals" then "{}", ([$all[] | decimals] | unique | reverse | .[] | "\(.[0]) \(.[1]) \(.[2])") elif $problem then "!" + $problem else
    [$all[] | select(.Type == "ParamExp" and switches) | {o: (innermost | .Pos.Offset), at: .Pos.Offset, nested: (.NestedParam != null), step: step}] as $steps
    | [$steps[] | select(.nested and (.step | changes)) | .o] as $changed
    | ([$all[] | edits($changed), decimals] | unique_by(.[0], .[1])) as $edits
    | [$all[] | select(.Type? | IN("CmdSubst", "ProcSubst", "ArithmExp", "ArithmCmd")) | [.Pos.Offset, .End.Offset]] as $live
    | if any($edits[]; . as $e | any($live[]; .[0] >= $e[0] and .[1] <= $e[1])) then "!a substitution inside a rewritten zsh construct"
      elif any(range(1; $edits | length); ($edits[:.] | map(.[1]) | max) > $edits[.][0]) then "!overlapping zsh constructs"
      else
    ([$steps[] | select(.step != {})] | group_by(.o) | map(.[0].o as $o
        | {"\($o + ([$edits[] | select(.[1] <= $o) | (.[2] | length) - .[1] + .[0]] | add // 0))": (sort_by(-.at) | map(.step))}) | add // {} | tojson),
      ($edits | reverse | .[] | "\(.[0]) \(.[1]) \(.[2])") end end;
def span: ["S", "\(.Pos.Offset):\(.End.Offset)"];
def zsh: $mode != "bash";
def onelit: if (.Parts // [] | length) == 1 and .Parts[0].Type == "Lit" then .Parts[0].Value | lit_text else null end;
def without_first($n): .Pos.Offset += $n | .Parts[0].Pos.Offset += $n | .Parts[0].Value |= .[$n:];
def without_modifiers: (.[0] // {} | onelit // "") as $t
  | if $t | IN("noglob", "nocorrect", "-") then .[1:] | without_modifiers
    elif ($t | IN("repeat", "sched")) and length > 2 then .[2:] | without_modifiers
    elif $t == "zf_rm" then .[0] |= without_first(3)
    elif $t | test("^=[A-Za-z_]") then .[0] |= without_first(1)
    else . end;
def suffix($next): if zsh and .Type == "ParamExp" and .Short and $next.Type? == "Lit"
  then [$next.Value | match("^(:[aAehlrtu])+(?![A-Za-z0-9_])|^\\[(-?[0-9]+|[@*])\\]").string][0] else null end;
def suffixed: . as $p | [range(0; length) as $i | $p[$i] | suffix($p[$i + 1]) as $s
  | (if $i > 0 then ($p[$i - 1] | suffix($p[$i])) else null end) as $taken
  | (if $s then .Suffix = $s else . end) | if $taken then .Value |= .[$taken | length:] else . end];
def parts: .Parts // [] | if zsh and any(.[]; .Suffix == null and .Short) then suffixed else . end;
def known($t): {p: [["L", $t]]};
def as_text: if all(.p[]; .[0] == "L") then [.p[][1]] | join("") else null end;
def glue($b): {p: (.p + $b.p)} + (. + $b | del(.p));
def few: unique | if length > 64 then null else . end;
def few_words: unique | if length > 64 then [{done: [], last: {p: [["L", ""]], open: true}}] else . end;
def join_env($b): reduce ((keys_unsorted + ($b | keys_unsorted)) | unique[]) as $k (.;
  if .[$k] == $b[$k] then .
  elif (has($k) and .[$k] == null) or (($b | has($k)) and $b[$k] == null) then .[$k] = null
  elif has($k) | not then .[$k] = (([{u: true}] + $b[$k]) | few)
  elif ($b | has($k)) | not then .[$k] = ((.[$k] + [{u: true}]) | few)
  else .[$k] = ((.[$k] + $b[$k]) | few) end);
def ansi: if test("\\\\[^ntr\\\\'\"0]|\\\\0[0-7]") then null
  else gsub("(?s)\\\\(?<c>.)"; {n: "\n", t: "\t", r: "\r", "0": ""}[.c] // .c) end;
def modified($m):
  if $m == "h" then (if test("/") then sub("/+$"; "") | sub("/+[^/]*$"; "") | if . == "" then "/" else . end else "." end)
  elif $m == "t" then sub("/+$"; "") | sub("(?s).*/"; "")
  elif $m == "r" then sub("\\.[^./]*$"; "")
  elif $m == "e" then (if test("\\.[^./]*$") then sub("(?s).*\\."; "") else "" end)
  elif $m == "l" then ascii_downcase
  elif $m == "u" then ascii_upcase
  elif ($m | ascii_downcase) == "a" and startswith("/") then .
  else null end;
def cut($re): if all(.p[]; .[0] != "L" or (.[1] | test($re) | not)) then [select(any(.p[]; .[1] != ""))]
  else reduce .p[] as $x ([null];
    (if $x[0] == "L" then [$x[1] | splits($re)] else [$x[1]] end) as $s
    | (if $s[0] == "" and $x[0] == "L" then . else .[-1] = ((.[-1] // {p: []}) | glue({p: [[$x[0], $s[0]]]})) end)
    + [$s[1:][] | if . == "" then null else known(.) end]) | map(select(. != null)) end;
def steps($l; $ifs): reduce $l[] as $k (.;
  if . == null then . else
    (if $k.m then map(as_text | if . == null then null else reduce $k.m[] as $m (.; if . == null then . else modified($m) end) | if . == null then null else known(.) end end) else . end)
    | if $k.x or any(.[]; . == null) then null
      elif $k.j != null then [reduce .[1:][] as $f (.[0] // known(""); glue(known($k.j)) | glue($f))]
      else . end
    | if . == null or $k.s == null then .
      elif $k.s == "IFS" and $ifs == null then null
      else [.[] | cut($k.s | if . == "IFS" then $ifs else . end) | .[]
        | if .p[0][0] == "S" and (.p[1][1] // "" | startswith("/") | not) then .open = true else . end] end end);
def param($st; $quoted):
  . as $p | ($marks["\(.Pos.Offset)"]) as $k
  | (.Param.Value | if test("^[1-9][0-9]*$") then {n: "@", i: tonumber} elif IN("*", "argv", "@") then {n: "@", all: true} else {n: .} end) as $r
  | (.Suffix // (.Index | if . == null then "" else "[\(onelit // "?")]" end)) as $sub
  | (if $sub | startswith(":") then [{m: [$sub | scan("[A-Za-z]")]}] else [] end + ($k // [])) as $steps
  | (if .Excl or .Length or .Width or .Repl or .Names or (.Slice and $k == null) or (.Exp and (.Exp.Op | IN(":-", "-", "?", ":?") | not)) then null
     elif .Exp and (.Exp.Op | IN(":-", ":?")) and ($st.env[$r.n] == null or any($st.env[$r.n][]; .u or (.f | length) == 0 or any(.f[]; as_text == ""))) then null
     else $st.env[$r.n] end) as $values
  | ($p.Param.Value == "*" or $sub == "[*]" or ($p.Param.Value != "@" and $sub != "[@]")) as $joins
  | if $values == null then null else [$values[] |
      if .u then [{p: [$p | span]} + (if any($k[]?; .s != null) or (zsh and ($sub | startswith("[")) and any($st.env[$r.n][]?; .a)) then {open: true} else {} end) + (if $sub | startswith(":") then {new: true} else {} end)]
      else $st.ifs[] as $ifs |
      .a as $list | (if $r.i then [.f[$r.i - 1] // empty]
       elif $r.all or ($sub | IN("[@]", "[*]")) or (.a and zsh and ($sub | startswith("[") | not)) then .f | if $quoted and $joins then steps([{j: " "}]; "") else . end
       elif $sub | test("^\\[-?[0-9]+\\]$") then ($sub[1:-1] | tonumber) as $i | if .a then [.f[if zsh and $i > 0 then $i - 1 else $i end] // empty] elif zsh then null else .f end
       elif $sub | startswith("[") then null
       elif .a then .f[:1]
       else .f end)
      | if . == null then null else steps($steps; $ifs)
          | if . == null then [{p: [$p | span], open: true}]
            elif any($steps[]; .m or .j != null) then map(.new = true) else . end
          | if $list then map(.listed = true) else . end
          | if $quoted or ($mode == "zsh") then .
            elif $ifs == null then [{p: [$p | span], open: true}]
            else [.[] | cut($ifs) | .[]] end end end] end
  | if . == null or any(.[]; . == null) then [[{p: [$p | span]} + (if any($k[]?; .s != null) or (zsh and ($sub | startswith("[")) and any($st.env[$r.n][]?; .a)) then {open: true} else {} end) + (if $sub | startswith(":") then {new: true} else {} end)]] else . end;
def feed($pieces; $st; $quoted): reduce $pieces[] as $p (.;
  (if $p.Type == "Lit" then [[known($p.Value | if $quoted then dq_text else lit_text end)]]
   elif $p.Type == "SglQuoted" then [[$p.Value // "" | (if $p.Dollar then ansi else . end) as $t | if $t == null then {p: [["A", .]]} else known($t) end]]
   elif $p.Type == "ParamExp" then $p | param($st; $quoted)
   elif $p.Type == "DblQuoted" then null
   else [[{p: [$p | span]} + (if any($marks["\($p.Pos.Offset)"][]?; .s != null) then {open: true} else {} end)]] end) as $values
  | if $p.Type == "DblQuoted" then map(if ($p.Parts // [] | length) == 0 then .last = (.last // known("")) else . end) | feed($p | parts; $st; true)
    else [.[] as $w | $values[] as $u | $w
        | (if $quoted and any(.last.p[0:1][]?; .[0] == "L" and .[1] != "") then $u | map(del(.open)) else $u end) as $v
        | if $v == [] then . else
        reduce $v[1:][] as $f (.last = (if .last then .last | glue($v[0]) else $v[0] end); .done += [.last] | .last = $f) end]
      | if length > 1 then few_words else . end end);
def readings($st; $quoted): . as $w | [{done: []}] | feed($w | parts; $st; $quoted) | map(.done + [.last // empty]);
def scalar($st): readings($st; true) | map({f: [reduce .[1:][] as $f (.[0] // known(""); glue(known(" ")) | glue($f)) | {p}]}) | few;
def set($n; $v): .env[$n] = $v;
def regex_of_ifs: if . == "" then "(?!)" else "[" + ([scan("(?s).") | if test("[A-Za-z0-9 \n\t]") then . else "\\" + . end] | join("")) + "]+" end;
def product($l): reduce $l[] as $a ([[]]; [.[] as $h | $a[] as $t | $h + [$t]] | .[:65]);
def assigned($x): . as $st | $x.Name.Value as $n
  | (if $x.Array then (product([$x.Array.Elems[]? | .Value // {} | readings($st; false)]) | if length > 64 then null else map({a: true, f: (add // [])}) end) else ($x.Value // {}) | scalar($st) end) as $v
  | if $n == "IFS" then .ifs = (if $x.Append or $v == null or ($v | length) == 0 then [null] else ([$v[].f[0] | as_text | if . == null then null else regex_of_ifs end] | unique) end)
    elif $v == null or .attrs[$n] then set($n; null)
    elif $x.Index then
      ($x.Index | onelit // "" | if test("^[0-9]+$") then tonumber else null end) as $raw_idx
      | (if $raw_idx == null then null elif zsh then $raw_idx - 1 else $raw_idx end) as $idx
      | if $idx != null and $idx >= 0 and $idx < 64 and ($v | length) == 1 and (($v[0].f | length) == 1) and all((.env[$n] // [{a: true, f: []}])[]; (.u | not) and $idx <= (.f | length)) then
          .env[$n] = ((.env[$n] // [{a: true, f: []}])
            | map(.a = true | if $x.Append then .f[$idx] = ((.f[$idx] // known("")) | glue($v[0].f[0])) else .f[$idx] = $v[0].f[0] end))
        else set($n; null) end
    elif $x.Append then
      if .env[$n] == null or any(.env[$n][]; .u) then set($n; null)
      else set($n; [.env[$n][] as $o | $v[] as $nv
        | if $nv.a or $o.a then {a: true, f: ($o.f + $nv.f)} else {f: [($o.f[0] // known("")) | glue($nv.f[0])]} end] | few) end
    else set(if $n == "argv" then "@" else $n end; $v) end;
def reads_only: IN("echo", "print", "printf", "ls", "cat", "head", "tail", "wc", "grep", "stat", "basename", "dirname", "test", "[", ":", "true", "cd", "mkdir", "sleep");
def guarded_subcommand: IN("push", "reset", "clean", "checkout", "switch", "restore", "worktree", "commit", "merge", "rebase", "am", "cherry-pick", "revert", "config", "clone", "branch", "stash");
def hides: map(as_text) as $t | if zsh and ($t[0] | IN("read", "print", "printf", "vared")) and any($t[1:][]; . != null and test("^(dis_)?(functions|[gs]?aliases)\\[")) then "a name that holds code" else (map(.open == true) | index(true)) as $at
  | if $at == null then null else ($t | program_at) as $p | ($t[$p] // "" | split("/") | last // "") as $name
    | if $at <= $p then "the program"
      elif $t[$p + 1:$at] | index("--") then null
      elif $name == "git" then
        ([foreach range($p + 1; $at) as $i ({}; if .skip then {} elif $t[$i] == null then {word: ""} elif $t[$i] | IN("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env") then {skip: true}
          elif $t[$i] | startswith("-") then {} else {word: $t[$i]} end; .word // empty)][0]) as $sub
        | if $sub == null then "a subcommand of git" elif $sub | guarded_subcommand then "an option of git \($sub)" else null end
      elif $name == "gh" and (($t[$p + 1:$at] | map(select(. == null or (startswith("-") | not)))) as $w | ($w | length) < 2 or ($w[:2] | IN(["pr", "merge"], ["pr", "edit"]))) then "a subcommand or an option of gh"
      elif $name | IN("rm", "rmdir", "shred", "truncate", "sh", "bash", "zsh", "dash", "ksh", "eval") then "an option or an operand of \($name)"
      else null end end end;
def quoting: (.Parts // []) as $p | if any($p[]; .Type | IN("SglQuoted", "DblQuoted")) then (if all($p[]; .Type | IN("SglQuoted", "DblQuoted")) then 2 else 1 end) else 0 end;
def emitted_word($q): (.p | map(select(.[1] != ""))) as $p
  | (if ($p | length) == 0 then [["L", ""]] else $p end) as $p
  | [(if any($p[]; .[0] == "L" and (.[1] | test("[$`]"))) then 2 else $q end), ($p | length)] + ($p | add);
def led_by_value: .Parts[0] // {} | if .Type == "DblQuoted" then led_by_value else .Type == "ParamExp" end;
def shown($s; $t):
  if $t[0] == "U" then .out["\($s.Pos.Offset)"] |= (. // [] | if index([$t]) then . else . + [$t] end)
  elif .left <= 0 then
    if .left == 0 then .left = -1 | .out["\($s.Pos.Offset)"] |= (. // [] | . + [["U", "too many expanded words to check"]]) else . end
  else .left -= 1 | .out["\($s.Pos.Offset)"] |= (. // [] | if index([$t]) then . else . + [$t] end) end;
def nested: if type == "object" and (.Type? | IN("CmdSubst", "ProcSubst")) then . elif type == "object" or type == "array" then .[] | nested else empty end;
def join_fn($b): reduce (($b | keys_unsorted)[]) as $k (.;
  if has($k) then .[$k] = ((.[$k] + $b[$k]) | unique | .[:4]) else .[$k] = $b[$k] end);
def exp_assigned: if type == "object" and (.Type? | IN("CmdSubst", "ProcSubst")) then empty
  elif type == "object" then
    (if .Type? == "ParamExp" and (.Exp.Op? | IN("=", ":=")) and .Param.Value then [.Exp.Op, .Param.Value]
     elif (.Type? == "BinaryArithm" and (.Op? | IN("=", "+=", "-=", "*=", "/=", "%=", "<<=", ">>=", "&=", "^=", "|="))) or (.Type? == "UnaryArithm" and (.Op? | IN("++", "--"))) then
       (.X | select(.Type? == "Word") | .Parts[0]? | select(.Type? == "Lit") | .Value | split("[")[0] | select(length > 0) | ["a", .])
     else empty end),
    (.[] | exp_assigned)
  elif type == "array" then .[] | exp_assigned else empty end;
def forget_exp($node): reduce ([$node | exp_assigned] | unique)[] as $e (.;
  $e[0] as $op | $e[1] as $n
  | if $n == "IFS" then .ifs = [null]
    elif $op != "a" and .env[$n] != null and (any(.env[$n][]; .u) | not)
      and ($op == "=" or (any(.env[$n][]; (.f | length) == 0 or any(.f[]; as_text == "" or as_text == null)) | not))
    then .
    else set($n; null) end);
def says_merge: any(.. | objects | (.Value? // empty | strings), (.Args? // empty | arrays | map(onelit // "$") | join(" ")); test("(^|[^a-z])pr[[:space:]]+(-[^[:space:]]+[[:space:]]+)*merge($|[^a-z])"));
def apart(f): .env as $e | .ifs as $i | .fn as $fn | .aliases as $al | .galiases as $gal | .ret as $r | .ret_env as $re | .ret_ifs as $ri | .brk as $b | .brk_lvl as $bl | .brk_env as $be | .brk_ifs as $bi | f | .env = $e | .ifs = $i | .fn = $fn | .aliases = $al | .galiases = $gal | .ret = $r | .ret_env = $re | .ret_ifs = $ri | .brk = $b | .brk_lvl = $bl | .brk_env = $be | .brk_ifs = $bi;
def merge_brk($e; $fi):
  (if .brk_env != null then
     if .brk then .env = .brk_env | .ifs = .brk_ifs
     else .brk_env as $be | .env = (.env | join_env($be)) | .ifs = ((.ifs + .brk_ifs) | unique) end
   else . end)
  | .env = (.env | join_env($e)) | .ifs = ((.ifs + $fi) | unique) | .ret = false | .brk = false | .brk_lvl = 0 | .brk_env = null | .brk_ifs = [];
def without_builtin:
  if (.[0] // {} | word_text) == "builtin" then (if (.[1] // {} | word_text) == "--" then .[2:] else .[1:] end) | without_builtin
  else . end;
def run_stmt($kind; $arg):
  if $kind == "l" then reduce $arg[]? as $x (.; if .ret or .brk then . else run_stmt("s"; $x) end)
  elif $kind == "i" then reduce ([$arg | nested][]) as $c (.; apart(run_stmt("l"; $c.Stmts))) | forget_exp($arg)
  elif $kind == "b" then
    .env as $e | .ifs as $fi | .fn as $ffn | .brk as $ob | .brk_lvl as $obl | .brk_env as $obe | .brk_ifs as $obi
    | .in_loop += 1 | .brk = false | .brk_lvl = 0 | .brk_env = null | .brk_ifs = []
    | run_stmt("l"; $arg[0])
    | (.brk_lvl - 1) as $p1_lvl | .brk_env as $p1_env | .brk_ifs as $p1_ifs
    | merge_brk($e; $fi) | .fn = (.fn | join_fn($ffn))
    | (if $arg[2] then run_stmt("l"; $arg[2]) else . end)
    | (if $arg[1] and (.env != $e or .ifs != $fi or .fn != $ffn) and .loops < 2 then
         .loops += 1 | run_stmt("l"; $arg[0])
         | (.brk_lvl - 1) as $p2_lvl | .brk_env as $p2_env | .brk_ifs as $p2_ifs
         | merge_brk($e; $fi) | .fn = (.fn | join_fn($ffn)) | (if $arg[2] then run_stmt("l"; $arg[2]) else . end) | .loops -= 1
         | {st: ., lvl: (if $p2_lvl > $p1_lvl then $p2_lvl else $p1_lvl end),
            benv: (if $p1_lvl > 0 and $p2_lvl > 0 then ($p1_env | join_env($p2_env)) elif $p2_lvl > 0 then $p2_env elif $p1_lvl > 0 then $p1_env else null end),
            bifs: ((if $p1_lvl > 0 then $p1_ifs else [] end) + (if $p2_lvl > 0 then $p2_ifs else [] end) | unique)}
       else {st: ., lvl: $p1_lvl, benv: (if $p1_lvl > 0 then $p1_env else null end), bifs: (if $p1_lvl > 0 then $p1_ifs else [] end)} end) as $r
    | $r.st
    | .in_loop -= 1 | .brk = $ob
    | if $r.lvl > 0 then
        .brk_lvl = (if $r.lvl > $obl then $r.lvl else $obl end)
        | .brk_env = (if $obe == null then $r.benv else ($obe | join_env($r.benv)) end)
        | .brk_ifs = (($obi + $r.bifs) | unique)
      else .brk_lvl = $obl | .brk_env = $obe | .brk_ifs = $obi end
  elif $kind == "if" then
    run_stmt("l"; $arg.Cond) | .env as $e | .ifs as $fi | .fn as $ffn | run_stmt("l"; $arg.Then) | .env as $y | .ifs as $yi | .fn as $yfn | .ret = false | .brk = false | .env = $e | .ifs = $fi | .fn = $ffn
    | (if $arg.Else then run_stmt("if"; $arg.Else) else . end) | .env = (.env | join_env($y)) | .ifs = ((.ifs + $yi) | unique) | .fn = (.fn | join_fn($yfn)) | .ret = false | .brk = false
  elif $kind == "fn" then
    $arg[0] as $name | $arg[1] as $args | $arg[2] as $assigns | (.fn[$name] // []) as $bodies
    | if ($bodies | length) == 0 or ((.stack[$name] or .deep > 3) and .used_open[$name]) then .
      else
        (if .stack[$name] or .deep > 3 then .used_open[$name] = true | {st: ., a: [range(0; $args | length) | {p: [["L", ""]], open: true}]}
         else .used[$name] = true | {st: ., a: $args} end) as $prep
        | $prep.st as $base
        | reduce range(0; $bodies | length) as $bi (null;
            . as $acc
            | ($base
               | (if $acc != null then .out = $acc.out | .left = $acc.left | .steps = $acc.steps | .hit_limit = $acc.hit_limit | .used = $acc.used | .used_open = $acc.used_open else . end)
               | .deep += 1 | .stack[$name] = true | (.env | has("@")) as $had_at | .env["@"] as $old | .locals as $old_locals | .ret as $old_ret | .ret_env as $old_ret_env | .ret_ifs as $old_ret_ifs | .brk as $old_brk | .brk_lvl as $old_brk_lvl | .brk_env as $old_brk_env | .brk_ifs as $old_brk_ifs | .in_loop as $old_in_loop
               | .env["@"] = [{a: true, f: $prep.a}] | .locals = {} | .ret = false | .ret_env = null | .ret_ifs = [] | .brk = false | .brk_lvl = 0 | .brk_env = null | .brk_ifs = [] | .in_loop = 0
               | reduce ($assigns[]? | select(.Name)) as $ax (.;
                   (if (.locals | has($ax.Name.Value)) | not then
                      .locals[$ax.Name.Value] = (if $ax.Name.Value == "IFS" then {had_ifs: true, ifs: .ifs} else {had: (.env | has($ax.Name.Value)), val: .env[$ax.Name.Value], had_attr: (.attrs | has($ax.Name.Value))} end)
                    else . end)
                   | assigned($ax))
               | run_stmt("s"; $bodies[$bi])
               | (if .ret_env != null then
                    if .ret then .env = .ret_env | .ifs = .ret_ifs
                    else .ret_env as $re | .env = (.env | join_env($re)) | .ifs = ((.ifs + .ret_ifs) | unique) end
                  else . end)
               | reduce (.locals | to_entries[]) as $e (.;
                   if $e.value.had_ifs then .ifs = $e.value.ifs
                   else (if $e.value.had then .env[$e.key] = $e.value.val else .env |= del(.[$e.key]) end)
                        | (if $e.value.had_attr then .attrs[$e.key] = true else .attrs |= del(.[$e.key]) end) end)
               | .locals = $old_locals | (if $had_at then .env["@"] = $old else .env |= del(.["@"]) end) | .ret = $old_ret | .ret_env = $old_ret_env | .ret_ifs = $old_ret_ifs | .brk = $old_brk | .brk_lvl = $old_brk_lvl | .brk_env = $old_brk_env | .brk_ifs = $old_brk_ifs | .in_loop = $old_in_loop | .stack |= del(.[$name]) | .deep -= 1)
            | if $acc == null then .
              else .env = (.env | join_env($acc.env)) | .ifs = ((.ifs + $acc.ifs) | unique) | .fn = (.fn | join_fn($acc.fn)) end) end
  elif $kind == "call" then
    $arg[0] as $s | $arg[1] as $c
    | run_stmt("i"; [$c.Args, $c.Assigns]) | . as $st
    | ($c.Args // [] | if zsh then without_modifiers else . end) as $a
    | if ($a | length) == 0 then reduce $c.Assigns[]? as $x (.; assigned($x))
      else ($a | without_builtin) as $bargs | ($bargs[0] // {} | word_text) as $bname | ($a[0] | onelit) as $name
        | if $bname == "return" then
            if .deep == 0 then .
            else .env as $ce | .ret = true | .ret_env = (if .ret_env == null then $ce else (.ret_env | join_env($ce)) end) | .ret_ifs = ((.ret_ifs + .ifs) | unique) end
          elif $bname | IN("break", "continue") then
            if .in_loop == 0 then .
            else
              (if ($bargs | length) < 2 then 1
               else ($bargs[1] | word_text // "" | if test("^[1-9][0-9]*$") then (tonumber | if . > 64 then 64 else . end) else null end) // .in_loop end) as $lvl
              | .env as $ce | .brk = true
              | .brk_lvl = (if $lvl > .brk_lvl then $lvl else .brk_lvl end)
              | .brk_env = (if .brk_env == null then $ce else (.brk_env | join_env($ce)) end)
              | .brk_ifs = ((.brk_ifs + .ifs) | unique) end
          elif $bname == "exit" then .ret = true
          elif ($name // "" | reads_only) and .fn[$name // ""] == null and .aliases[$name // ""] == null and (.galiases | length) == 0 and $name != "print" and $name != "printf" then . else
        ($a | map(readings($st; false))) as $r
        | ($r | product(.)) as $all
        | (if .fn[$name // ""] then 16 else 64 end) as $limit
        | (if ($all | length) > $limit then
            ([range(0; $r | length) as $i | if ($r[$i] | length) > 1 then [{p: [$a[$i] | span], open: true}] else $r[$i][0] end] | add // []) as $fb
            | ($fb | hides) as $fb_hides
            | (if $fb_hides then shown($s; ["U", "too many expanded words to check"]) else . end)
            | if $name != null and .fn[$name] != null then run_stmt("fn"; [$name, $fb[1:], $c.Assigns]) else . end
          else
        reduce ($all[]) as $w (.;
            ($w | add // []) as $f | ($f | map(as_text)) as $t
            | ($f | hides) as $hides
            | (if $hides then shown($s; ["U", $hides]) else . end)
            | ($t | program_at) as $at
            | (if zsh and $at > 0 and ($t[$at] // "" | test("^=[A-Za-z_]")) then shown($s; ["W", 1 + ($f | length) - $at] + ([known($t[$at][1:]), $f[$at + 1:][]] | map(emitted_word(0)) | [["0", "1", "L", "command"]] + . | add)) else . end)
            | (if ($t[$at] // "" | split("/") | last) == "gh" and ($t | index("merge")) and (.merges or any($a[] | onelit; IN("pr", "merge"))) then .
                elif ($a | length) != ($c.Args | length) or $a[0].Pos != $c.Args[0].Pos or any(range(0; $w | length); . as $i | ($a[$i] | any(.. | objects; .Type? == "ParamExp"))
                  and (($w[$i] | length) != 1 or any($w[$i][]; .new or (($a[$i] | led_by_value) and (.p[0] | .[0] == "L" and (.[1] | startswith("-")))))
                    or ($t[$at] != null and ([$w[:$i + 1][] | length] | add) > $at and ([$w[:$i][] | length] | add // 0) <= $at)
                    or (($t[$at] // "" | split("/") | last | IN("sh", "bash", "zsh", "dash", "ksh")) and all($w[$i][]; as_text != null))
                    or any($w[$i][]; as_text as $x | $x != null and (($x | guarded_subcommand) or (.listed and ($t[$at] // "" | split("/") | last // "" | IN("rm", "find", "mv", "rsync"))))))) and ($f | length) > 0
                then shown($s; ["W", ($f | length) + ($c.Assigns // [] | length)] + ([$c.Assigns[]? | {p: [["S", "\(.Pos.Offset):\(.End.Offset)"]]} | emitted_word(0)] | add // [])
                  + ([$w | to_entries[] | (if (.value | length) == 1 then ($a[.key] | quoting) else 0 end) as $q | .value[] | emitted_word($q)] | add))
                else . end)
            | (if $t[$at] == "eval" then $t[$at + 1:] elif $t[$at] == "emulate" and ($t | index("-c")) then $t[($t | index("-c")) + 1:][:1] else [null] end) as $text
            | (if any($text[]; . == null) or $text == [] then .
               else ($text | join(" ")) as $ev
                 | shown($s; ["T", "eval", $ev])
                 | if $t[$at] == "eval" and .aliases[$text[0]] != null then shown($s; ["T", "eval", (.aliases[$text[0]].val + (if ($text | length) > 1 then " " + ($text[1:] | join(" ")) else "" end))]) else . end end)
            | (if ($t[$at] // "") | IN("eval", "source", ".") then .env |= map_values(null) | (if zsh or .ifs != ["[ \t\n]+"] or any($text[]; . != null and contains("IFS")) then .ifs = [null] else . end) else . end)
            | . as $cur
            | (if ($cur.galiases | length) > 0 and any($t[]; . != null and ($cur.galiases[.].line? // 999999999) < $s.Pos.Line) then
                 shown($s; ["T", "eval", ($t | map(if . != null and ($cur.galiases[.].line? // 999999999) < $s.Pos.Line then $cur.galiases[.].val else (. // "") end) | join(" "))])
                 | .env |= map_values(null)
               else . end)
            | if $t[$at] == "trap" and ($t | length) > $at + 2 and $t[$at + 1] != null then shown($s; ["T", "trap", $t[$at + 1]])
              elif $t[$at] == "alias" then
                (any($t[$at + 1:][]; . != null and test("^-[A-Za-z]*[gs]"))) as $glob_alias
                | reduce ($t[$at + 1:][] | select(. != null and test("^[^=-][^=]*="))) as $x (.;
                    ($x | index("=")) as $eq
                    | ($x[:$eq]) as $ak | ($x[$eq + 1:]) as $av
                    | if $glob_alias then .galiases[$ak] = {val: $av, line: $s.Pos.Line} | shown($s; ["T", "eval", $av])
                      else .aliases[$ak] = {val: $av, line: $s.Pos.Line} end)
              elif $t[$at] == "unalias" then
                if any($t[$at + 1:][]; . != null and test("^-[A-Za-z]*a")) then .aliases = {} | .galiases = {}
                else reduce ($t[$at + 1:][] | select(. != null and (startswith("-") | not))) as $k (.; .aliases |= del(.[$k]) | .galiases |= del(.[$k])) end
              elif $t[0] != null and .aliases[$t[0]] != null and .aliases[$t[0]].line < $s.Pos.Line then
                shown($s; ["T", "eval", (.aliases[$t[0]].val + (if ($t | length) > 1 then " " + ($t[1:] | map(. // "") | join(" ")) else "" end))])
                | .env |= map_values(null)
              elif $t[0] != null and .fn[$t[0]] != null then run_stmt("fn"; [$t[0], $f[1:], $c.Assigns])
              else . end) end)
        | (if $bname == "set" then
             if ($all | length) > $limit then set("@"; null)
             else ($all | map(add[($a | length) - ($bargs | length) + 1:])) as $l
               | ($l[0] | map(as_text)) as $t
               | if $t[0] == "-A" and $t[1] != null then set($t[1]; $l | map({a: true, f: .[2:]}))
                 elif $t[0] == "--" then set("@"; $l | map({a: true, f: .[1:]}))
                 elif ($t | length) > 0 and ($t[0] == null or ($t[0] | test("^[-+]") | not)) then set("@"; $l | map({a: true, f: .}))
                 else . end end
           elif $bname == "shift" and .env["@"] then .env["@"] |= map(.f |= .[($bargs[1] // {} | onelit // "1" | tonumber? // 1):])
           elif $bname | IN("read", "unset", "mapfile", "readarray", "getopts", "vared", "print", "printf") then
             if ($bname | IN("print", "printf")) and (any($bargs[1:][]; word_text // "" | test("^-[A-Za-z]*v")) | not) then .
             else reduce ($bargs[1:][] | word_text // empty | if ($bname | IN("print", "printf")) and test("^-[A-Za-z]*v.+") then sub("^-[A-Za-z]*v"; "") else . end) as $n (.;
               if $n == "IFS" then .ifs = (if $bname == "unset" then ["[ \t\n]+"] else [null] end)
               else set($n; null) end) end
           else . end) end end
  elif $kind == "body" then
    $arg[0] as $s | $arg[1] as $c | ($c.Type // "") as $t
    | if $t == "" then .
      elif $t == "CallExpr" then run_stmt("call"; [$s, $c])
      elif $t == "DeclClause" then
        (.deep > 0 and (($c.Variant.Value // "") | IN("local", "typeset", "declare", "integer", "float", "readonly")) and (any($c.Args[]?; (.Naked // false) and (.Value? | onelit // "" | test("^-[A-Za-z]*g"))) | not)) as $is_local
        | ((($c.Variant.Value // "") | IN("integer", "float")) or any($c.Args[]?; (.Naked // false) and (.Value? | onelit // "" | test("^[-+][^-]") and (test("^-[gxrap]+$") | not)))) as $has_attr
        | run_stmt("i"; $c.Args)
        | reduce ($c.Args[]? | select(.Name)) as $x (.;
            (if $is_local and ((.locals | has($x.Name.Value)) | not) then
               .locals[$x.Name.Value] = (if $x.Name.Value == "IFS" then {had_ifs: true, ifs: .ifs} else {had: (.env | has($x.Name.Value)), val: .env[$x.Name.Value], had_attr: (.attrs | has($x.Name.Value))} end)
             else . end)
            | (if $has_attr then .attrs[$x.Name.Value] = true | set($x.Name.Value; null)
               elif $x.Naked then (if $x.Name.Value == "IFS" then . else set($x.Name.Value; null) end)
               else assigned($x) end))
      elif $t == "Block" then run_stmt("l"; $c.Stmts)
      elif $t == "Subshell" then apart(run_stmt("l"; $c.Stmts))
      elif $t == "BinaryCmd" then
        if $c.Op | IN("&&", "||") then run_stmt("s"; $c.X) | .env as $e | .ifs as $fi | .fn as $ffn | .ret = false | .brk = false | run_stmt("s"; $c.Y) | .env = (.env | join_env($e)) | .ifs = ((.ifs + $fi) | unique) | .fn = (.fn | join_fn($ffn)) | .ret = false | .brk = false
        else apart(run_stmt("s"; $c.X)) | .env as $e | .ifs as $fi | .fn as $ffn | run_stmt("s"; $c.Y) | .env = (.env | join_env($e)) | .ifs = ((.ifs + $fi) | unique) | .fn = (.fn | join_fn($ffn)) | .ret = false | .brk = false end
      elif $t == "IfClause" then run_stmt("if"; $c)
      elif $t == "WhileClause" then run_stmt("l"; $c.Cond) | run_stmt("b"; [$c.Do, true, $c.Cond])
      elif $t == "ForClause" and $c.Loop.Type == "WordIter" then run_stmt("i"; $c.Loop.Items) | . as $st
        | ([$c.Loop.Items[]? | readings($st; false)[][]] | map(select(.open | not) | {f: [.]}) | few) as $v
        | set($c.Loop.Name.Value; if $v == null or $v == [] then null else $v end) | run_stmt("b"; [$c.Do, true])
      elif $t == "ForClause" then run_stmt("i"; $c.Loop) | run_stmt("b"; [$c.Do, true])
      elif $t == "CaseClause" then run_stmt("i"; [$c.Word, [$c.Items[]?.Patterns]]) | .env as $e | .ifs as $fi | .fn as $ffn
        | reduce $c.Items[]? as $i ({st: ., fe: $e, ffi: $fi, ffn: $ffn, fall: false};
            .st as $prev | .fe as $fe | .ffi as $ffi | .ffn as $pfn | .fall as $fall
            | ($prev | .env as $o | .ifs as $oi | .fn as $ofn
               | .env = (if $fall then ($e | join_env($fe)) else $e end)
               | .ifs = (if $fall then (($fi + $ffi) | unique) else $fi end)
               | .fn = (if $fall then ($ffn | join_fn($pfn)) else $ffn end)
               | .ret = false | .brk = false
               | run_stmt("l"; $i.Stmts)
               | .env as $end_e | .ifs as $end_fi | .fn as $end_fn
               | .env = (.env | join_env($o)) | .ifs = ((.ifs + $oi) | unique) | .fn = (.fn | join_fn($ofn)) | .ret = false | .brk = false
               | {st: ., fe: $end_e, ffi: $end_fi, ffn: $end_fn, fall: ($i.Op // "" | IN(";&", ";;&", ";|"))}))
        | .st
      elif $t == "FuncDecl" then (if $c.Name then .fn[$c.Name.Value] = [$c.Body] else run_stmt("s"; $c.Body) end)
      elif $t == "TimeClause" then if $c.Stmt then run_stmt("s"; $c.Stmt | if .Cmd.Type == "CallExpr" and ((.Cmd.Args[0]? | word_text // "") | startswith("-")) then .Cmd.Args = [{Parts: [{Type: "Lit", Value: "time"}], Pos: .Pos, End: .Pos}] + .Cmd.Args else . end) else . end
      elif $t == "CoprocClause" then if $c.Stmt then apart(run_stmt("s"; $c.Stmt)) else . end
      else run_stmt("i"; $c) end
  else
    $arg as $s | run_stmt("i"; $s.Redirs) | ($s.Cmd // {}) as $c
    | .steps -= 1
    | if .steps == 0 then .hit_limit = true | shown($s; ["U", "a command past the reader step limit"])
      elif .steps < 0 then .
      elif $s.Background then apart(run_stmt("body"; [$s, $c]))
      else run_stmt("body"; [$s, $c]) end end;
def readings_of_all: says_merge as $merges | {merges: $merges, env: {}, attrs: {}, aliases: {}, galiases: {}, locals: {}, stack: {}, used_open: {}, fn: {}, used: {}, ifs: ["[ \t\n]+"], ret: false, ret_env: null, ret_ifs: [], brk: false, brk_lvl: 0, brk_env: null, brk_ifs: [], in_loop: 0, out: {}, hit_limit: false, left: 512, steps: 4000, deep: 0, loops: 0} as $start
  | reduce .Stmts[]? as $s ($start; if .ret then . else run_stmt("s"; $s) end)
  | reduce (.fn | keys_unsorted[]) as $n (.; if .used[$n] then . else reduce (.fn[$n][]) as $body (.; .env |= del(.["@"]) | .ret = false | .brk = false | .deep = 1 | run_stmt("s"; $body) | .deep = 0) end)
  | {out, hit_limit};
def bash_words:
  readings_of_all as $res | $res.out as $out
  | [.. | objects] as $all
  | [$all[] | .Hdoc.Pos.Offset? as $from | select($from != null) | [$from, .Hdoc.End.Offset]] as $bodies
  | [$all[] | select((has("Cmd") or has("Redirs")) and (has("Type") | not)) | .Pos.Offset as $o | (.Cmd // {}) as $c
      | select(($c.Type == "CallExpr" and ($c.Assigns or $c.Args)) or ($c.Type | IN("DeclClause", "LetClause", "TestClause", "CaseClause"))
          or ($c.Type == "ForClause" and $c.Loop.Type == "WordIter") or ($c.Type and (.Redirs // [] | length) > 0))
      | [any($bodies[]; $o >= .[0] and $o < .[1]), $o]] | sort
  | ([to_entries[] | .key as $at | $out["\(.value[1])"] // [] | .[] | [.[0], $at] + .[1:]] + (if $res.hit_limit then [["U", 0, "a command past the reader step limit"]] else [] end))
  | add // [] | map(tostring | @sh | gsub("\n"; "\u0027$\u0027\\n\u0027\u0027") | gsub("\r"; "\u0027$\u0027\\r\u0027\u0027")) | join(" ");
