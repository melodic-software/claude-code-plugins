def esc: gsub("(?<c>[^A-Za-z0-9_])"; "\\\(.c)");
def tokens: [match("(?s)#[^\\n]*|[rbfuRBFU]{0,2}(?:'''(?:\\\\.|.)*?'''|\"\"\"(?:\\\\.|.)*?\"\"\"|'(?:\\\\.|[^'\\\\\\n])*'|\"(?:\\\\.|[^\"\\\\\\n])*\")"; "g") | {o: .offset, e: (.offset + .length), s: .string}];
def is_path: test("^[rbfRBF]{0,2}(['\"])(?:/(?:home|Users)/|[A-Za-z]:[\\\\/])[^'\"\\s]*\\1$"); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def splice($toks; f): . as $t | reduce range($toks | length) as $i ({at: 0, out: ""}; .out += $t[.at:$toks[$i].o] + ({i: $i, s: $toks[$i].s} | f) | .at = $toks[$i].e) | .out + $t[.at:];
def mark: "\u0001\(.)\u0001";
def open_expr($e): "(?:\\bopen\\(\\s*" + $e + "[^()\\n]*\\)|(?:\\bPath\\(\\s*" + $e + "\\s*\\)|(?<![\\w.])" + $e + ")\\.open\\([^()\\n]*\\))"; # portability-ok: jq Oniguruma regex, not GNU grep or sed
def file_uses($e): gsub("(?m)(?:^|;)[ \\t]*" + open_expr($e) + "[ \\t]*(?=;|$)|\\bjson\\.load\\(\\s*" + open_expr($e) + "\\s*\\)|" + open_expr($e) + "\\.(?:read|readline|readlines|write|writelines|close)\\(|\\bPath\\(\\s*" + $e + "\\s*\\)\\.(?:read_text|write_text|read_bytes|write_bytes|exists)\\(|(?<![\\w.])" + $e + "\\.(?:read_text|write_text|read_bytes|write_bytes|exists)\\("; ""); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def unused($e): test("(?<!\\w)" + $e + "(?!\\w)") | not; # portability-ok: jq Oniguruma regex, not GNU grep or sed
def only_a_file($n): ($n | esc) as $e | . as $code
  | reduce match("\\bdef\\s+(\\w+)\\(\\s*(\\w+)"; "g") as $m (.; # portability-ok: jq Oniguruma regex, not GNU grep or sed
      $m.captures[0].string as $f | $m.captures[1].string as $p
      | if $code | gsub("\\bdef\\s+\\w+\\(\\s*" + $p + "\\b"; "") | file_uses($p) | unused($p) # portability-ok: jq Oniguruma regex, not GNU grep or sed
        then gsub("(?<![\\w.])" + $f + "\\(\\s*" + $e + "(?=\\s*[,/)])"; "") else . end) # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | file_uses($e) | unused($e);
def depth_zero($c; $off): ($c[0:$off] | test("\\\\[ \\t]*\\n?$") | not) and (reduce ($c[0:$off] | scan("[(\\[{\\)\\]}]")) as $x (0; if . < 0 then . elif ($x | IN("(", "[", "{")) then . + 1 else . - 1 end)) == 0;
def bad_fstr: test("^[rbRB]?[fF]") and (gsub("\\{\\{|\\}\\}"; "") | ([match("\\{"; "g")] | length) != ([match("\\}"; "g")] | length));
def strip_assert_msg: gsub("(?m)(?<h>(?:^|;)[ \\t]*assert\\b[^;\\n'\"{}]*?)(?<m>[ \\t]*,[ \\t]*(?:\\([ \\t]*(?:\\w+|'')(?:[ \\t]*,[ \\t]*(?:\\w+|''))*[ \\t]*,?[ \\t]*\\)|\\w+))[ \\t]*(?=;|$)"; .h + (" " * (.m | length))); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def python_paths($safe_stderr): . as $text | tokens as $toks
  | splice($toks; if .s[0:1] == "#" then "" elif .s | is_path then .i | mark elif .s | test("^[rbRB]?[fF]") then .s else "''" end) as $raw
  | if ($safe_stderr | not) or any($toks[]; .s | bad_fstr) or ($raw | test("\\b(?:locals|globals|vars|eval|exec|inspect|try|except|excepthook|__exit__|suppress|stderr|redirect_stderr|__file__|argv|__spec__|linecache|__loader__)\\b|\\.name\\b")) then $text # portability-ok: jq Oniguruma regex, not GNU grep or sed
    else ($raw | strip_assert_msg) as $code
    | ($text | splice($toks; if .s[0:1] == "#" then "" elif .s | is_path then .i | mark elif .s | test("^[rbRB]?[fF]") then (" " * (.s | length)) else "''" end)) as $flat
    | ([$code | match("(?m)(?:^|;)[ \\t]*open\\(\\s*\u0001([0-9]+)\u0001\\s*(?:,[^()\\n]*)?\\)[ \\t]*(?=;|$)"; "g") | select(depth_zero($flat; .offset)) | .captures[0].string | tonumber] # portability-ok: jq Oniguruma regex, not GNU grep or sed
      + [$code | match("\\bjson\\.load\\(\\s*open\\(\\s*\u0001([0-9]+)\u0001\\s*(?:,[^()\\n]*)?\\)\\s*\\)|\\bopen\\(\\s*\u0001([0-9]+)\u0001[^()\\n]*\\)\\.(?:read|readline|readlines|write|writelines|close)\\(|\\bPath\\(\\s*\u0001([0-9]+)\u0001\\s*\\)\\.(?:read|write)_(?:text|bytes)\\("; "g").captures[].string | select(. != null) | tonumber]) as $direct # portability-ok: jq Oniguruma regex, not GNU grep or sed
    | [$code | match("(?m)(?:^|;)[ \\t]*(\\w+)[ \\t]*=[ \\t]*(?:\u0001([0-9]+)\u0001|(?:pathlib\\.)?Path\\([ \\t]*\u0001([0-9]+)\u0001[ \\t]*\\))[ \\t]*(?=;|$)"; "g") | select(depth_zero($flat; .offset)) | {n: .captures[0].string, i: ((.captures[1].string // .captures[2].string) | tonumber), all: .string}] as $sets # portability-ok: jq Oniguruma regex, not GNU grep or sed
    | ($direct + [$sets[] | . as $s | select($code | split($s.all) | join("\n") | only_a_file($s.n)) | .i]) as $ok
    | $text | splice($toks; .i as $i | if any($ok[]; . == $i) then "0" else .s end)
    end;
def word_text(unquoted; double_quoted):
  [.Parts[]? |
    if .Dollar then null
    elif .Type == "Lit" then .Value | unquoted
    elif .Type == "SglQuoted" then .Value // ""
    elif .Type == "DblQuoted" then .Parts[]? | if .Type == "Lit" then .Value | double_quoted else null end
    else null end]
  | if any(.[]; . == null) then null else join("") end;
def lit: word_text(.; .);
def decoded: word_text(gsub("\\\\(?<c>.)"; .c); gsub("\\\\(?<c>[\"\\\\$`])"; .c));
def words: [.Cmd.Args[]? | lit];
def decoded_words: [.Cmd.Args[]? | decoded];
def python: . != null and test("^(.*/)?python[0-9.]*$");
def operand: [.[1:][] | select(. == null or (test("^-[IuBSEsO]+$") | not))] | if length == 0 then "-" else .[0] end;
def target: [.Redirs[] | select(.Op == ">" or .Op == ">|")] | if length == 1 then .[0].Word | lit else null end;
def last_part: sub("^.*/"; "");
def times($s): split($s) | length - 1;
def only_run($command; $stmts): last_part as $name
  | test("\\.py$") and ($command | times($name)) == 1 + ([$stmts[] | words | select((.[0] | python) and ((operand // "") | last_part) == $name)] | length);
def has_glob_meta: test("[*?\\[{]");
def has_unquoted_glob:
  any(.Parts[]?; .Type == "Lit" and (.Value | gsub("\\\\."; "") | has_glob_meta));
def input_redir: .Op == "<" or .Op == "<>";
def script_reread($stmts; $all): (target | last_part) as $name
  | any($stmts[].Cmd.Args[1:][]?, ($all[].Redirs[]? | select(input_redir) | .Word);
      has_unquoted_glob or (lit as $raw | decoded as $d | $d != null and $raw != $d and ($d | contains($name))));
def is_code($command; $stmts; $all): words as $w
  | (($w[0] | python) and ($w | operand) == "-")
    or ($w == ["cat"] and (target | . != null and only_run($command; $stmts))
        and (script_reread($stmts; $all) | not));
def chain: recurse(select(.Cmd.Type == "BinaryCmd" and (.Cmd.Op == "&&" or .Cmd.Op == "||")) | .Cmd.X, .Cmd.Y);
def fd: .N.Value | if . == null then null else sub("^0+(?=[0-9])"; "") end;
def to_terminal: all(.Redirs[]?; fd == "2" or ((.Op == ">" or .Op == ">>" or .Op == "&>") and (.Word | lit) == "/dev/null"));
def parent_of($p): . as $d | ($d == "." or $d == "./" or ($p | startswith(($d | sub("/+$"; "")) + "/")));
def stdout_file: (.Op | IN(">", ">>", ">|")) and (fd // "1") == "1";
def write_target: [.Redirs[] | select(stdout_file) | .Word] | if length == 1 then .[0] else null end;
def write_only_redirs: all(.Redirs[]?; .Hdoc != null or fd == "2" or stdout_file);
def names_stdin: IN("-", "/dev/stdin", "/dev/fd/0");
def gh_call: .[1] as $group
  | if $group == "api" then {form: "gh-api", args: .[2:]}
    else .[2:] | until(.[0] | IN("-R", "--repo") | not; .[2:])
      | if .[0] // "" | test("^(?:-R|--repo=).") then .[1:] else . end
      | {form: "gh-\($group)-\(.[0])", args: .[1:]} end;
def file_operands($form; $values):
  def field_file: if $form == "gh-api" then sub("^[^=]*=@"; "") else . end;
  (if $values == null then "^-" else "^-[A-Za-z]*?" end + "(?<flag>[" + ($values // "FABHLRSalmqst") + "])(?:=(?=.))?(?<val>.*)$") as $short_flag # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | reduce .[] as $a ({files: []};
    if .next then (if .next == "file" then .files += [$a] elif .next == "field" then .files += [$a | field_file] else . end) | .next = null
    elif .ended or $a == "-" or ($a | startswith("-") | not) then .files += [$a]
    elif $a == "--" then .ended = true
    elif $a | startswith("--") then
      if $a | test("^--(?:body-file|notes-file|input)=") then .files += [$a | sub("^[^=]*="; "")]
      elif $a | startswith("--field=") then .files += [$a[8:] | field_file]
      elif $a | IN("--body-file", "--notes-file", "--input") then .next = "file"
      elif $a == "--field" then .next = "field"
      elif ($a | test($long_values)) or ($a == "--comment" and ($form | test("-(?:close|reopen)$"))) then .next = "other"
      else . end
    else ([$a | capture("(?s)" + $short_flag)][0]) as $short
      | if $short == null then .
        elif $short.val == "" then .next = (if $short.flag == "F" then "field" else "other" end)
        elif $short.flag == "F" then .files += [$short.val | field_file]
        else . end
    end)
  | .files[];
def reads_stdin_gh: decoded_words as $w
  | ($w[0] | type == "string" and test("^(.*/)?gh(\\.exe)?$"))
    and (any($w[1:][]; . == null) or ($w | gh_call | .form as $form
      | ([$short_values | split(" ")[] | split(":") | select(.[0] as $re | $form | test($re)) | .[1]][0]) as $values
      | any((if $values == null then $w[1:] else .args end) | file_operands($form; $values); names_stdin)));
def is_procsub: (.Parts | length) > 0 and all(.Parts[]; .Type == "ProcSubst");
def ambiguous_input_redir:
  any(.Redirs[]?; input_redir and (.Word | (is_procsub | not) and (lit == null or has_unquoted_glob)));
def redir_references:
  .Redirs[]? | select(.Hdoc == null)
  | select((.Op | test("^&?>") | not) or (.Word | decoded != null))
  | .Word | select(is_procsub | not);
def referenced_elsewhere($target; $all):
  ($target | decoded | last_part) as $name
  | any($all[] | (.Cmd.Args[]?, redir_references) | select(.Pos.Offset != $target.Pos.Offset);
        decoded as $word | $word == null or ($word | contains($name)));
def ambiguous_args_outside($excluded):
  .Pos.Offset as $pos | (any($excluded[]; .Pos.Offset == $pos) | not)
  and ((.Cmd.Args[0] | lit) as $cmd
       | any(.Cmd.Args[1:][]?; lit as $arg | $arg == null or ($cmd != "gh" and ($arg | has_glob_meta))));
def bad_stderr_redir: fd as $fd | (.Word | decoded) as $dest
  | $dest != "/dev/null" and
    ($fd == "2" or .Op == "&>" or .Op == "&>>"
     or (.Op == ">&" and ($fd // "1") == "1" and ($dest == null or ($dest | test("^[0-9]+$|^-$") | not))));
def runs_text: decoded_words as $args
  | ($args | length) > 0 and ($args[0] == null or $args[0] == "."
    or ($args[0] | startswith("{"))
    or (any($args[1:][]; . == null) and ($args[0] | last_part
        | IN("command", "builtin", "env", "timeout", "nohup", "nice", "setsid", "stdbuf", "sudo", "xargs", "exec")))
    or any($args[]; . != null and (last_part | sub("\\.exe$"; "")
        | IN("eval", "trap", "source", "mapfile", "readarray", "compgen", "bash", "sh", "zsh", "dash", "ksh"))));
def captures_stderr: .Op? == "|&" or any(.Redirs[]?; bad_stderr_redir);
def moves_stderr: decoded_words as $args
  | (any($args[]; . == "exec") and captures_stderr)
    or (any($args[]; . == "eval") and any($args[]; . == null or test("\\bexec\\b"))); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def wraps_stderr($stmt; $all):
  any($all[]; ((.Pos.Offset? // -1) as $p | (.End.Offset? // -1) as $e | $p >= 0 and $p <= $stmt.Pos.Offset and $e >= ($stmt.Cmd.End.Offset // $stmt.End.Offset))
    and captures_stderr);
def safe_stderr_for($s; $stmts; $all):
  if any($all[]; .Type? == "FuncDecl") then
    (any($all[]; captures_stderr) or any($stmts[]; runs_text)) | not
  else
    (any($stmts[]; moves_stderr)
     or wraps_stderr($s; $all)
     or (($s | words == ["cat"]) and (($s | target) as $t | $t != null and ($t | last_part) as $name
         | any($stmts[]; (words as $rw | ($rw[0] | python) and (($rw | operand // "") | last_part) == $name) and wraps_stderr(.; $all))))) | not
  end;
. as $file
| [.. | objects] as $all
| [$all[] | select(.Cmd?.Type == "CallExpr")] as $stmts
| ($stmts[] | . as $s | .Redirs[]? | select(.Hdoc != null and any(.Word.Parts[]; .Type != "Lit"))
  | select($s | is_code($command; $stmts; $all)) | "H\u001f\(.Hdoc.Pos.Offset)\u001f\([.Hdoc.Parts[].Value] | join("") | python_paths(safe_stderr_for($s; $stmts; $all)))\u001e"),
  ([$file.Stmts[] | chain | select(.Cmd.Type == "CallExpr" and words == ["cat"] and write_only_redirs and (write_target | . != null and lit != null) and any(.Redirs[]?; .Hdoc != null and any(.Word.Parts[]; .Type != "Lit")))] as $local_hdocs
   | if ($local_hdocs | length) == 0
        or any($stmts[] | words; IN(.[]; "exec", "eval", "source") or .[0] == ".")
        or any($stmts[]; reads_stdin_gh)
        or any($stmts[]; (.Cmd.Args[0] | lit) == "gh" and any(.Cmd.Args[1:][]?; has_unquoted_glob))
        or any($all[]; ambiguous_input_redir)
        or any($stmts[]; ambiguous_args_outside($local_hdocs)) then empty
     else $local_hdocs[] | . as $s | write_target as $out | ($out | lit) as $dst
       | select(($dst | startswith("/dev/") or has_glob_meta | not)
         and ($command | times($dst)) == 1
         and ($dst | last_part | . as $b | ($command | times($b)) == 1)
         and (referenced_elsewhere($out; $all) | not)
         and (any($stmts[]; (.Pos.Offset as $po | $po != $s.Pos.Offset) and (words[0] as $c | ($c | IN("gh", "cd", "true", "false") | not) and any(.Cmd.Args[1:][]?; lit as $a | $a != null and ($a | startswith("-") | not) and ($a | parent_of($dst))))) | not))
       | .Redirs[] | select(.Hdoc != null and any(.Word.Parts[]; .Type != "Lit"))
       | "H\u001f\(.Hdoc.Pos.Offset)\u001f\u001e" end),
  ([$file.Stmts[] | chain | select(.Cmd.Type == "CallExpr" and words[0] == "cat" and to_terminal)] as $top_cats
   | if any($stmts[] | words; IN(.[]; "exec", "eval", "source") or .[0] == ".")
        or any($stmts[]; ambiguous_args_outside($top_cats)) then empty
     else [$top_cats[] | words[1:][] | select(. != null and (startswith("-") | not))] as $shown
       | $shown[] | . as $op
       | select(($command | times($op)) == ([$shown[] | select(. == $op)] | length)
         and ($op | last_part | . as $b | ($command | times($b)) == ([$shown[] | select(last_part == $b)] | length))
         and (any($stmts[]; (.Pos.Offset as $po | any($top_cats[]; .Pos.Offset == $po) | not) and (words[0] as $c | ($c | IN("gh", "cd", "true", "false") | not) and any(.Cmd.Args[1:][]?; lit as $a | $a != null and ($a | startswith("-") | not) and ($a | parent_of($op))))) | not))
       | "S\u001f\(.)\u001f\u001e" end)
