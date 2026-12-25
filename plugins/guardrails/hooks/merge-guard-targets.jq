def params: [.. | objects | select(.Type? == "ParamExp") | .Param.Value];
def bare: (.Negated or .Background or .Coprocess or .Redirs) | not;
def sets_only: bare and (.Cmd | if .Type == "CallExpr" then ((.Args // []) | length) == 0 and (any(.. | objects; .Type? == "CmdSubst") | not)
  elif .Type == "BinaryCmd" and .Op == "&&" then (.X | sets_only) and (.Y | sets_only) else false end);
def always: if bare | not then empty
  elif .Cmd.Type == "CallExpr" and ((.Cmd.Args // []) | length) == 0 then .Cmd.Assigns[]
  elif .Cmd.Type == "BinaryCmd" and .Cmd.Op == "&&" then (.Cmd.X | always), (.Cmd | select(.X | sets_only) | .Y | always)
  else empty end;
. as $file
| [.Stmts[] | always] as $always
| [.. | objects | (.Assigns[]?, (select(.Type? == "DeclClause") | .Args[]?), (select(.Type? == "ForClause") | .Loop | select(.Name != null))) | select(.Name != null)] as $sets
| def once($d): . as $n | [$sets[] | select(.Name.Value == $n)] as $s
    | $d < 9 and ($s | length) == 1 and ($s[0] | .Type? == "WordIter" or any($always[]; .Name.Pos == $s[0].Name.Pos)) and all($s[0] | (.Value, .Items) | params[]; once($d + 1));
[$w | scan("\\$\\{?([A-Za-z_][A-Za-z0-9_]*|[^A-Za-z{])")[0]] | length > 0 and all(.[]; once(0))
