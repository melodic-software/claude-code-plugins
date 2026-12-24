# GENERATED from lib/hook-bash-parse.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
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
def lost_backslash_newline: (.End.Offset - .Pos.Offset) != (.Value | utf8bytelength);
def has_esc: any(.Parts[]?; .Type == "Lit" and ((.Value | contains("\\")) or lost_backslash_newline));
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
| [$all[] | select(.Pos.Line? != null and .End.Line? != null and .End.Line > .Pos.Line)
   | select((((has("Cmd") or has("Redirs")) and (has("Type") | not))
             or .Type == "BinaryCmd" or ((.Op == "<<" or .Op == "<<-") and .Word != null)
             or (has("Patterns") and (has("Type") | not))
             or (.Type | IN("Block", "Subshell", "IfClause", "WhileClause", "ForClause", "CaseClause",
                  "FuncDecl", "TimeClause", "CoprocClause"))) | not)
   | [.Pos.Offset, .Pos.Line]] as $multiline_without_heredoc_or_list
| ([$all[] | select(has("Cmd") or has("Redirs")) | select(has("Type") | not) | stmt
    | .in_heredoc_body = (.o as $o | if any($hb[]; $o >= .[0] and $o < .[1]) then 1 else 0 end)]
   | sort_by([.in_heredoc_body, .o]) | map(.t) | add // [])
  + ([$all[] | select((.Op == "<<" or .Op == "<<-") and .Word != null)
     | .OpPos.Offset as $op
     | .OpPos.Line as $ln
     | {o: $op,
        t: ["H", (.Hdoc.Pos.Offset // -1), $op,
            (if (.Word | has_quoted or has_esc) then 1 else 0 end),
            (if .Op == "<<-" then 1 else 0 end), (.Word | strip_q),
            ([$subs[] | select(.[0] < $op and $op < .[1]) | .[1]] | min // -1),
            (if (.Word | dq_esc) then 1 else 0 end),
            (if any($multiline_without_heredoc_or_list[]; .[0] > $op and .[1] == $ln) then 1 else 0 end)]}]
     | sort_by(.o) | map(.t) | add // [])
  + (if any($all[]; .Type == "ExtGlob") then ["E"] else [] end)
  + ([$all[] | select(.Array != null) | ["Y", .End.Offset]] | sort_by(.[1]) | add // [])
  + ([$all[] | select(.Type == "CmdSubst" and .Backquotes)
      | ["B", .Pos.Offset, .End.Offset,
         (if any(.. | objects; .Op == "<<" or .Op == "<<-") then 1 else 0 end)]] | add // [])
| map(tostring | q) | join(" ")
