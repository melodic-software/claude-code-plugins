def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; .c);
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
| length > 0 and all
