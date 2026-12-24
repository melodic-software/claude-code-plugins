def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; .c);
def dq_text: gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; .c);
def plain_param: .Type == "ParamExp" and ([.Excl, .Length, .Width, .IsSet, .Index, .Slice, .Repl, .Names, .Exp] | any | not);
def flat: .Parts[]? | if .Type == "DblQuoted" and (.Dollar | not) then .Parts[]? | if .Type == "Lit" then .Value |= dq_text else . end
  elif .Type == "Lit" then .Value |= lit_text else . end;
def literal_parts: all(flat; IN(.Type; "Lit", "SglQuoted") or plain_param);
def text: [flat | if .Type == "ParamExp" then (if .Short then "$\(.Param.Value)" else "${\(.Param.Value)}" end) else .Value // "" end] | join("");
def static: if all(flat; IN(.Type; "Lit", "SglQuoted")) then text else null end;
def tokens: [.. | objects | select(IN(.Type?; "Lit", "SglQuoted")) | .Value // "" | scan("[A-Za-z_][A-Za-z0-9_]*")];
def catch_all: any(.Items[]?.Patterns[]?; .Parts | length == 1 and .[0].Type == "Lit" and .[0].Value == "*");
def shared: if length == 0 then empty else (reduce .[1:][] as $x (.[0]; . - (. - $x)))[] end;
# A loop word that yields at least one item: an unquoted expansion, a glob or empty braces ({,}) can yield none.
def one_item: (.Parts | length) > 0 and all(.Parts[]; IN(.Type; "SglQuoted", "DblQuoted") or (.Type == "Lit" and (.Value | lit_text | test("^[{},]*$|[*?\\[]") | not)));
# A failed redirection skips the command, but not a bare assignment. Only a standard descriptor is taken to be open.
def may_skip: (.Cmd.Type == "CallExpr" and ((.Cmd.Args // []) | length) == 0 | not)
  and any(.Redirs[]?; (.N.Value // "" | test("^[0-9]?$") | not) or (.Op | startswith("<<") | not)
    and ((.Word | static // "") as $w | if IN(.Op; ">&", "<&") then $w | test("^[012-]$") else $w == "/dev/null" end | not));
# Names that are always assigned once this node has run; $ok: it also succeeded.
def sure($ok):
  def arms: [(.Cond // [] | sure(true)), (.Then | sure($ok))], (.Else | if . == null then [] elif (.Cond // []) == [] then [.Then | sure($ok)] else arms end);
  if type == "array" then (.[:-1][] | sure(false)), (.[-1:][] | sure($ok))
  elif type != "object" or .Background or .Coprocess then empty
  elif has("Cmd") then ($ok and (.Negated | not)) as $ok | select($ok or (may_skip | not)) | .Cmd | sure($ok)
  elif .Type == "CallExpr" and ((.Args // []) | length) == 0 then .Assigns[]? | select(.Append | not) | .Name.Value
  elif .Type == "DeclClause" then .Args[]? | select(.Name != null and (.Naked or .Append | not)) | .Name.Value
  elif .Type == "Block" then .Stmts | sure($ok)
  elif .Type == "TimeClause" then .Stmt | sure($ok)
  elif .Type == "BinaryCmd" and .Op == "&&" then (.X | sure($ok)), (select($ok) | .Y | sure(true))
  elif .Type == "BinaryCmd" and .Op == "||" then .X | sure(false)
  elif .Type == "IfClause" then (.Cond | sure(false)), ([arms] | shared)
  elif .Type == "CaseClause" and catch_all then [.Items[] | [.Stmts // [] | sure($ok)]] | shared
  elif .Type == "WhileClause" then .Cond | sure(false)
  elif .Type == "ForClause" and .Loop.Type == "WordIter" and (.Select | not) and any(.Loop.Items[]?; one_item) then .Loop.Name.Value
  else empty end;
def assigned($at; $ok; $pos): [sure($ok)] | unique[] | $at + {set: ., words: [], odd: false, pos: $pos};
def own($at):
  if .Type == "CallExpr" and ((.Args // []) | length) == 0 then .Assigns[]? | $at + {set: .Name.Value, words: [.Value // {Parts: []}], odd: (.Array != null or .Index != null), add: .Append, pos: .Pos.Offset}
  elif .Type == "CallExpr" then (.Args[0] | static) as $c | $at + {call: ($c // ""), args: .Args, pos: .Pos.Offset},
    if $c | IN("eval", "source", ".", "trap", "alias") then {spoil_all: true}
    elif ($c | IN("read", "mapfile", "readarray", "unset", "getopts", "vared", "let")) or ($c == "printf" and (.Args[1] // {} | static // "-v" | startswith("-v"))) then {spoil: (.Args[1:] | tokens)}
    else empty end
  elif .Type == "DeclClause" then IN(.Variant.Value; "export", "readonly") as $no_flags | (.Variant.Value == "local" and $at.fn == []) as $fails
    | any(.Args[]?; .Naked and .Name == null and ($no_flags or (.Value | static // "-n" | test("^-[xgr]+$") | not))) as $odd
    | .Args[]? | select(.Name != null) | if .Naked or $fails then {spoil: [.Name.Value]} else $at + {set: .Name.Value, words: [.Value // {Parts: []}], odd: ($odd or .Array != null or .Index != null), add: .Append, pos: .Pos.Offset} end
  elif .Type == "ForClause" then .Loop | if .Type == "WordIter" then $at + {set: .Name.Value, words: (.Items // []), odd: ((.Items // []) == []), pos: .Name.Pos.Offset} else {spoil: tokens} end
  elif (.Type == "BinaryArithm" and (.Op | test("^([-+*/%&|^]|<<|>>)?=$"))) or (.Type == "UnaryArithm" and IN(.Op; "++", "--")) then {spoil: (.X | tokens)}
  elif .Type == "ParamExp" and (.Exp.Op? | IN("=", ":=")) then {spoil: [.Param.Value]}
  else empty end;
def events($at):
  def when($i): $at | .cond += [$i];
  def branches($at): "\(.Pos.Offset)" as $i | (.Cond // [] | events($at)), ($at | .cond += [$i + "then"]) as $then
    | (.Cond // [] | select(length > 0) | assigned($then; true; .[-1].End.Offset)), (.Then | events($then)), (.Else // empty | branches($at | .cond += [$i + "else"]));
  if type == "array" then .[] | events($at)
  elif type != "object" then empty
  elif .Type? == "FuncDecl" then .Name.Value as $n | .Body | events($at | .fn += [$n])
  elif IN(.Type?; "Subshell", "CmdSubst", "ProcSubst") or .Background or .Coprocess then "\(.Pos.Offset)\(.Type?)" as $i | (.Stmts, .Cmd, .Redirs) | events($at | .iso += [$i])
  elif has("Cmd") and may_skip then "\(.Pos.Offset)redir" as $i | (.Cmd | events(when($i))), (.Redirs | events($at))
  elif .Type? == "BinaryCmd" and (.Op | IN("|", "|&")) then (.X, .Y) | "\(.Pos.Offset)|" as $i | events($at | .iso += [$i])
  elif .Type? == "BinaryCmd" and (.Op | IN("&&", "||")) then "\(.OpPos.Offset)\(.Op)" as $i
    | (.X | events($at)), (select(.Op == "&&") | .X | assigned(when($i); true; .End.Offset)), (.Y | events(when($i)))
  elif .Type? == "IfClause" then branches($at), assigned($at; false; .End.Offset)
  elif .Type? == "CaseClause" then (.Word | events($at)), (.Items[]? | "\(.Pos.Offset)case" as $i | events(when($i))), assigned($at; false; .End.Offset)
  elif .Type? == "WhileClause" then "\(.Pos.Offset)do" as $i | (.Cond | events($at)), (.Do | events(when($i)))
  elif .Type? == "ForClause" then "\(.Pos.Offset)do" as $i | own(when($i)), (.Loop | events($at)), (.Do | events(when($i))), assigned($at; false; .End.Offset)
  else own($at), (.[] | events($at)) end;
[events({fn: [], iso: [], cond: []})] as $all
| [$all[] | select(.call != null)] as $calls
# A command word that holds an expansion has the call name "" and can call any function.
| def calls_to($f): [$calls[] | select(.call == $f or .call == "")];
[$all[] | .spoil[]?] as $spoiled
| any($all[]; .spoil_all) as $spoiled_all
| def visible($s; $u; $d): ($s.fn | length) as $n | ($s.iso | length) as $i
    | if $d > 8 or $u.iso[0:$i] != $s.iso then false
      elif $s.fn == $u.fn then $s.pos < $u.pos and $u.cond[0:($s.cond | length)] == $s.cond
      elif $s.fn == $u.fn[0:$n] then calls_to($u.fn[$n]) as $c | ($c | length) > 0 and all($c[]; . as $c | visible($s; $c; $d + 1))
      else false end;
def known($u; $d): . as $n | def literal($at): literal_parts and all(flat | select(.Type == "ParamExp") | .Param.Value; known($at; $d + 1));
  if $d > 8 then false
  elif test("^[1-9]$") then ($u.fn[-1] // "") as $f | calls_to($f) as $c
    | $f != "" and ($c | length) > 0 and (any($calls[]; (.call | IN("shift", "set", "")) and .fn[-1] == $f) | not)
      and all($c[]; . as $c | $c.args[$n | tonumber] // null | . != null and literal($c))
  else [$all[] | select(.set == $n)] as $s
    | ($spoiled_all or ($spoiled | index([$n])) != null | not) and any($s[]; (.add | not) and visible(.; $u; 0))
      and all($s[]; . as $x | (.odd | not) and all(.words[]; literal($x))) end;
[$calls[] | select(any(.args[]; static == "commit")) | . as $u | .args[] | select(text | . == $v or (startswith("-") and endswith($v)))
  | literal_parts and all(flat | select(.Type == "ParamExp") | .Param.Value; known($u; 0))]
| length > 0 and all
