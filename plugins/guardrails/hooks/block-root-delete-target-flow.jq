def outermost_substitutions:
  if type == "object" then (if .Type == "CmdSubst" or .Type == "ProcSubst" then . else .[] | outermost_substitutions end)
  elif type == "array" then .[] | outermost_substitutions
  else empty end;
def words:
  if .Cmd == null then 0
  elif .Cmd.Type == "CallExpr" then (.Cmd.Assigns // [] | length) + (.Cmd.Args // [] | length)
  elif .Cmd.Type == "DeclClause" then 1 + (.Cmd.Args // [] | length)
  elif .Cmd.Type == "LetClause" then 1 + (.Cmd.Exprs // [] | length)
  elif .Cmd.Type == "TestClause" or .Cmd.Type == "CaseClause" then 3
  elif .Cmd.Type == "ForClause" and .Cmd.Loop.Type == "WordIter" then 3 + (.Cmd.Loop.Items // [] | length)
  elif (.Redirs // [] | length) > 0 then 1
  else 0 end;
def lit: if (.Parts | length) == 1 and .Parts[0].Type == "Lit" then .Parts[0].Value else null end;
def ends_the_shell:
  .Cmd.Type == "CallExpr" and (.Cmd.Assigns // [] | length) == 0 and (.Redirs // [] | length) == 0
  and ([.Cmd.Args[] | lit] | .[0] == "exit" and (length == 1 or (length == 2 and (.[1] // "" | test("^[0-9]+$")))));
def stmt($in; $g):
  def run($i; $scope): reduce .[]? as $x ({s: $i, f: $i, r: []};
    .r as $r | (.s + .f | unique) as $at | ($x | stmt($at; $scope)) | .r = $r + .r);
  def seq($i): run($i; $g);
  def scope($i; $at): run($i; $at) | .r;
  def subs($i): [outermost_substitutions | .Pos.Offset as $at | .Stmts | scope($i; $at)] | add // [];
  def branch($i):
    if (.Cond // [] | length) == 0 then .Then | seq($i)
    else (.Cond | seq($i)) as $c
      | (.Then | seq($c.s)) as $t
      | (if .Else == null then {s: $c.f, f: [], r: []} else .Else | branch($c.f) end) as $e
      | {s: ($t.s + $e.s | unique), f: ($t.f + $e.f | unique), r: ($c.r + $t.r + $e.r)} end;
  . as $st
  | .Pos.Offset as $o
  | (.Cmd // {}) as $c
  | {o: $o, g: $g, i: $in} as $me
  | ($c.Type // "") as $type
  | (if $type == "BinaryCmd" then
      ($c.X | stmt($in; $g)) as $x
      | if $c.Op == "&&" then ($c.Y | stmt($x.s; $g)) as $y
          | {s: $y.s, f: ($x.f + $y.f | unique), r: ($x.r + $y.r)}
        elif $c.Op == "||" then ($c.Y | stmt($x.f; $g)) as $y
          | {s: ($x.s + $y.s | unique), f: $y.f, r: ($x.r + $y.r)}
        else ($c.Y | stmt($in; $g)) as $y
          | ($in + $y.s + $y.f | unique) as $out
          | {s: $out, f: $out, r: ($x.r + $y.r)} end
    elif $type == "Subshell" then {s: $in, f: $in, r: ($c.Stmts | scope($in; $o))}
    elif $type == "Block" then $c.Stmts | seq($in)
    elif $type == "TimeClause" and $c.Stmt != null then $c.Stmt | stmt($in; $g)
    elif $type == "CoprocClause" then {s: $in, f: $in, r: ([$c.Stmt] | scope($in; $o))}
    elif $type == "IfClause" then $c | branch($in)
    elif $type == "WhileClause" then
      ($in + ["@\($o)"] | unique) as $e
      | ($c.Cond | seq($e)) as $q
      | ($c.Do | seq(if $c.Until then $q.f else $q.s end)) as $b
      | ($e + $q.s + $q.f + $b.s + $b.f | unique) as $out
      | {s: $out, f: $out, r: ($q.r + $b.r)}
    elif $type == "ForClause" then
      ($in + ["@\($o)"] | unique) as $e
      | ($c.Do | seq($e)) as $b
      | ($e + $b.s + $b.f | unique) as $out
      | {s: $out, f: $out, r: ([$me] + ($c.Loop | subs($e)) + $b.r)}
    elif $type == "CaseClause" then
      (reduce $c.Items[]? as $x ({s: [], f: [], r: []};
        .r as $r | (.s + .f) as $before | ($in + $before | unique) as $at
        | ($x.Patterns | subs($at)) as $p
        | ($x.Stmts | seq($at)) | .s += $before | .r = $r + $p + .r)) as $b
      | ($in + $b.s + $b.f | unique) as $out
      | {s: $out, f: $out, r: ([$me] + ($c.Word | subs($in)) + $b.r)}
    elif ($st | ends_the_shell) then {s: [], f: [], r: [$me]}
    elif ($st | words) == 0 then {s: $in, f: $in, r: ($c | subs($in))}
    else {s: ["S\($o)"], f: ["F\($o)"], r: ([$me] + ($c | subs($in)))} end)
  | .r += ($st.Redirs // [] | subs($in))
  | if ($st.Redirs // [] | length) > 0 then .f = (.f + $in | unique) else . end
  | if $st.Negated then {s: .f, f: .s, r} else . end
  | if $st.Background or $st.Coprocess then {s: $in, f: $in, r} else . end;
[.. | objects] as $all
| [$all[] | select((has("Cmd") or has("Redirs")) and (has("Type") | not)) | {o: .Pos.Offset, n: words} | select(.n > 0)] as $segs
| if ($segs | length) > 256
     or any($all[]; .Type == "FuncDecl" or (.Type == "CmdSubst" and (.TempFile or .ReplyVar)))
  then empty else . end
| [$all[] | select(.Hdoc.Pos? != null) | [.Hdoc.Pos.Offset, .Hdoc.End.Offset]] as $hb
| ({Pos: {Offset: 0}, Cmd: {Type: "Block", Stmts}} | stmt(["I"]; 0)
  | .r | map({key: "\(.o)", value: .}) | from_entries) as $flow
| $segs
| sort_by([(.o as $o | if any($hb[]; $o >= .[0] and $o < .[1]) then 1 else 0 end), .o])[]
| $flow["\(.o)"] as $f
| "\(.o) \($f.g // 0) \(.n) \($f.i // [] | join(" "))"
