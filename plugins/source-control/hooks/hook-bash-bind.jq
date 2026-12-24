# GENERATED from lib/hook-bash-bind.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
def plain: ((.Parts // []) | length == 1) and .Parts[0].Type == "Lit" and (.Parts[0].Value | test("^[A-Za-z0-9_./:@%+,=#-]+$"));
def lit: .Parts[0].Value;
def cds: .Type == "CallExpr" and (.Args[0]? // {} | plain and lit == "cd");
def uses: [.. | objects | select(.Type? == "ParamExp" and .Param.Value == $n) | .Pos.Offset];
def sure: select(.Background | not) | ((.Redirs // []) | length > 0) as $r
  | {s: ., reached: null, proven_by_success: false, redirect_may_skip: false},
    (.Cmd | if .Type == "Block" then (.Stmts[]? | sure | .proven_by_success = false)
      elif .Type == "BinaryCmd" and (.Op == "&&" or .Op == "||") then .Op as $op | (.Y | uses) as $inside
        | (.X | sure | if .proven_by_success and $op == "&&" then .reached += $inside else .proven_by_success = false end),
          (select($op == "&&" and (.X.Cmd | cds)) | .Y | sure | if .reached == null then .reached = $inside | .proven_by_success = true else . end)
      else empty end
      | .redirect_may_skip = (.redirect_may_skip or $r));
def mk($tmp):
  (.Cmd.Args | map(lit)) as $a
  | select($a[0] == "mktemp" and all($a[1:][]; IN("-d", "--directory", "-q", "--quiet", "-t")
      or ((startswith("-") | not) and contains("XXX") and (contains("/") | not))))
  | [$a[1:][] | select(startswith("-") | not)] as $t
  | select(($t | length) <= 1)
  | if ($t | length) == 0 or ($a | index("-t")) then "\($tmp)/\($t[0] // "tmp.XXXXXXXXXX")" else $t[0] end;
def data_cmd: .Cmd.Type? == "CallExpr" and ((.Cmd.Args // [])
  | if length > 2 and (.[0] | plain and lit == "timeout") and (.[1] | plain and (lit | test("^[0-9.]+[smhd]?$"))) then .[2:] else . end
  | length > 0 and (.[0] | plain) and (.[0] | lit | test("^(cat|tee|wc|grep|head|tail|sort|uniq|tr|sed|jq|awk|patch|diff|gh|curl|sqlite3|psql|python(3(\\.[0-9]+)?)?|node|nodejs|perl|ruby)$"))
    or (length > 1 and all(.[:2][]; plain) and (.[0] | lit) == "git" and (.[1] | lit | IN("commit", "tag", "apply", "notes", "hash-object"))));
def data_doc: any(.Word.Parts[]?; .Type == "SglQuoted" or .Type == "DblQuoted" or (.Type == "Lit" and (.Value | contains("\\"))))
  and all(.Hdoc.Parts[]?; .Type == "Lit" and (.Value | (contains("`") or contains("$(")) | not));
def docs: [.. | objects | select(.Hdoc? != null)] | length;
def docs_are_data($all): docs == ([$all[] | select(any(.Redirs[]?; .Hdoc != null) and data_cmd) | .Redirs[] | select(.Hdoc != null and data_doc)] | length)
  and all($all[] | select(.Type? == "BinaryCmd" and (.Op | IN("|", "|&"))); (.X | docs) == 0 or (.Y | data_cmd));
def risky:
  ((.Type | type) == "string" and (.Type | IN("File", "Word", "Lit", "SglQuoted", "DblQuoted", "ParamExp", "CallExpr",
    "BinaryCmd", "Block", "ForClause", "WordIter", "CmdSubst") | not))
  or (.Type == "ForClause" and .Select)
  or (.Type == "ParamExp" and .Param.Value == $n and (.Exp.Op? // "" | IN("=", ":=")))
  or ((.Assigns? // []) | any(.[]; .Name.Value | IN("IFS", "PATH", "TMPDIR", "BASH_ENV", "ENV")))
  or (.Type == "CallExpr" and ((.Args // []) | length) > 0 and (.Args[0] as $w
    | ($w | plain | not)
      or ($w | lit | IN("eval", "source", ".", "read", "mapfile", "readarray", "getopts", "unset", "let", "declare", "typeset",
        "local", "export", "readonly", "alias", "hash", "enable", "builtin", "command", "trap", "wait", "shopt", "compgen", "exec",
        "pushd", "popd"))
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
  then .Pos.Offset as $at | .Cmd.Assigns[0].Value.Parts[0].Stmts[0] as $mk | [$mk | mk($tmp)] | select(length == 1) | {k: "mktemp", at: $at, v: .}
    + {abs: (($tmp | startswith("/")) and all($mk.Cmd.Args[]; lit | IN("mktemp", "-d", "--directory", "-q", "--quiet")))}
  else empty end;
[.. | objects] as $all
| ("(^|[^A-Za-z0-9_])" + $n + "([^A-Za-z0-9_]|$)") as $tok
| ([paths(objects and .Type? == "Lit") as $p | select((($p[-1] | IN("Param", "Name")) or any($p[]; . == "Hdoc")) | not)
    | select(($p | length) >= 5 and $p[-4] == "Args" and ($p[-3] | IN(1, 2)) and $p[-2] == "Parts" and $p[-1] == 0
        and (getpath($p[:-2]) | plain) and (getpath($p[:-4]) | .Args[0] | plain and lit == "gh") | not)
    | getpath($p).Value | select(test($tok))] | length) as $nlit
| ([$all[] | .Assigns? // empty | .[] | select(.Name.Value == $n)] | length) as $na
| ([$all[] | select(.Type == "ForClause" and .Loop.Name.Value? == $n)] | length) as $nf
| uses as $uses
| [.Stmts[]? | sure | . as $i | .s | bind | . + {reached: $i.reached, redirect_may_skip: $i.redirect_may_skip}] as $b
| if any($all[]; risky) or $nlit > 0 or ($na + $nf) != 1 or ($b | length) != 1 or any($uses[]; . <= $b[0].at)
    or (docs > 0 and ($b[0].k != "mktemp" or (docs_are_data($all) | not)))
    or (any($all[]; cds) and ($b[0].abs | not))
    or ($b[0].k == "mktemp" and ($b[0].redirect_may_skip or ($b[0].reached != null and ($uses - $b[0].reached) != []))) then empty
  else ($b[0].k, $b[0].v[]) end
