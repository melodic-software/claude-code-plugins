def static:
  if type != "object" or ((.Parts // null) | type) != "array" or (.Parts | length) != 1 then null
  else
    .Parts[0] as $p
    | if $p.Type == "Lit" then $p.Value
      elif $p.Type == "SglQuoted" then $p.Value
      elif $p.Type == "DblQuoted"
        and (($p.Parts // []) | length) == 1
        and ($p.Parts[0].Type == "Lit")
      then $p.Parts[0].Value
      else null
      end
  end;

def is_emit_name: test("^emit[^[:space:]]*$");

def pure_param_at_star:
  type == "object"
  and .Type == "ParamExp"
  and (.Param.Value == "@" or .Param.Value == "*")
  and (.Exp == null)
  and (.Repl == null)
  and (.Length == null)
  and (.Index == null)
  and (.Slice == null)
  and (.Excl != true);

def is_forward:
  ((.Parts // null) | type) == "array" and (.Parts | length) == 1 and (
    (.Parts[0] | pure_param_at_star)
    or (
      .Parts[0].Type == "DblQuoted"
      and ((.Parts[0].Parts // []) | length) == 1
      and (.Parts[0].Parts[0] | pure_param_at_star)
    )
  );

def forwards:
  (length == 1 and (.[0] | is_forward)) or (length == 2 and (.[1] | is_forward));

def emit_words:
  . as $c
  | ($c.Args[0] | static) as $w0
  | ($c.Args[1] | static) as $w1
  | if (($w0 == "command") or ($w0 == "builtin") or ($w0 == "exec") or ($w0 == "nohup") or ($w0 == "eval"))
      and ($w1 != null)
      and ($w1 | is_emit_name)
    then $c.Args[1:]
    else $c.Args
    end;

def hidden_wrapped_emit:
  (.Args[0] | static) as $w0
  | if ($w0 == "command" or $w0 == "builtin" or $w0 == "exec" or $w0 == "nohup"
        or $w0 == "eval" or $w0 == "env" or $w0 == "xargs")
    then
      [.Args[1:][] | static] as $ws
      | ($ws | map(. != null and is_emit_name) | index(true)) as $i
      | if $i == null then null
        else
          (.Args[1:][$i + 1:]) as $after
          | if ($w0 == "command" and ($ws[:$i] | any(. != null and test("^-[pvV]*[vV][pvV]*$"))))
              or ($after | length) == 0
              or ($after | forwards)
            then null
            else $w0 + " ... " + $ws[$i]
            end
        end
    else null
    end;

[
  .. | objects | select(.Type == "CallExpr" and ((.Args // []) | length) > 0)
] as $calls
| reduce $calls[] as $c (
    {candidates: 0, lines: []};
    ($c | emit_words) as $args
    | ($args[0] | static) as $cmd
    | if ($cmd == null) or (($cmd | is_emit_name) | not) then
        ($c | hidden_wrapped_emit) as $hidden
        | if $hidden == null then .
          else
            .candidates += 1
            | .lines += ["UNRESOLVED line " + ($c.Pos.Line | tostring) + ": " + $hidden]
          end
      else
        ($args[1:] | map(select(. != null))) as $rest
        | if ($rest | length) == 0 then .
          elif ($rest | forwards) then .
          else
            .candidates += 1
            | ($rest[0] | static) as $sev
            | ($rest[1] // null | static) as $id
            | if ($sev != null and $id != null
                  and ($sev | test("^[A-Za-z][A-Za-z0-9_]*$"))
                  and ($id | test("\\A(" + $idre + ")\\z")))
              then .lines += ["ID " + $id]
              else .lines += ["UNRESOLVED line " + ($c.Pos.Line | tostring) + ": " + $cmd]
              end
          end
      end
  )
| .lines[], "CANDIDATES \(.candidates)"
