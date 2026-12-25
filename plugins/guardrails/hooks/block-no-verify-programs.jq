def stat: [.Parts[]?
    | if .Type == "Lit" then (.Value | gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; "\(.c)"))
      elif .Type == "SglQuoted" then (if .Dollar and ((.Value // "") | contains("\\")) then "\u0001" else (.Value // "") end)
      elif .Type == "DblQuoted" then ([.Parts[]?
        | if .Type == "Lit" then (.Value | gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; "\(.c)")) else "\u0001" end] | join(""))
      else "\u0001" end] | join("");
def nodes: ., ((objects | to_entries[] | select(.key != "Hdoc") | .value), arrays[] | nodes);
def calls: nodes | objects | select(.Type? == "CallExpr") | .Args // [];
def heredoc: [.Parts[]? | if .Type == "Lit" then .Value else "\u0001" end] | join("");
def text: [.Parts[]? | if .Type == "SglQuoted" and .Dollar then .Value // "" | gsub("\\\\n"; "\n") | gsub("\\\\(?<c>.)"; "\(.c)") else {Parts: [.]} | stat end] | join("");
def said: (nodes | objects | select(.Parts? != null and .Type? == null) | text), (.. | objects | .Hdoc? // empty | heredoc);
def feeds(f): (nodes | objects) as $o
  | if $o.Cmd? != null and any($o.Redirs[]?; .Op | IN("<<", "<<-", "<<<")) and any($o.Cmd | calls; f) then $o.Redirs[]
    elif $o.Type? == "BinaryCmd" and ($o.Op | IN("|", "|&")) and any($o.Y | calls; f) then $o.X
    else empty end;
def program: stat | ascii_downcase | sub("^.*[/\\\\]"; "") | sub("\\.exe$"; "");

def shell: IN("bash", "sh", "zsh", "dash", "ksh", "mksh");
def path_name: stat | sub("^(\\./)+"; "");
def written($files): (nodes | objects | select(any(.Redirs[]?; (.Op | IN(">", ">>", ">|", "&>", "&>>")) and (.Word | path_name | IN($files[]))))),
  feeds(any(.[]; program == "tee") and any(.[]; path_name | IN($files[])));

def mentions: gsub("[\\\\\\[\\]]"; "") as $t | ($t | test("\\.git/+[^/]*hooks|\\.(githooks|husky)(?![\\w-])"; "i")) # portability-ok: jq Oniguruma regex, not GNU grep or sed
  or ("/" + ($t | ascii_downcase | gsub("[^\\w./-]"; "/")) + "/" | . as $p | any($hooks | split("\n")[] | select(. != "") | ltrimstr("/"); . as $d | $p | contains("/" + $d + "/"))); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def hinted: select(test("^:[!^(]|^--?(exclude|ignore)") | not) | select(mentions) | ".git/hooks/x";

# https://www.gnu.org/software/grep/manual/grep.html#Command_002dline-Options and https://github.com/BurntSushi/ripgrep/blob/master/GUIDE.md
def searched($c): . as $a
  | [range($a | length) as $i | select(($a[$i] | startswith("-") | not) and ($i == 0 or ($a[$i - 1] | test("^-[A-Za-z]*[ef]$|^--(regexp|file)$") | not))) | $a[$i]] as $rest
  | (if any($a[]; test("^-[A-Za-z]*[ef]|^--(regexp|files?)(=|$)")) then $rest else $rest[1:] end)[],
    (if any($a[]; test("^-[^-efmABCdDgjtT]*[vlcq]|^--(invert-match|files-with|count|quiet|silent)") or ($c != "rg" and test("^-[^-efmABCdD]*L"))) then empty
     else $a[] | hinted end);

# https://www.gnu.org/software/findutils/manual/html_node/find_html/Finding-Files.html
def reached($not): .[] | if .group then (.not != $not) as $n | .group[] | reached($n) elif .path then select(.not == $not) | .path else empty end;
def passed_over: if .[-1].prune then empty else .[] | if .group and (.not | not) then .group[] | passed_over else [.] | reached(false) end end;
def reachable: [.open[] | (.now | reached(false)), (.before[] | passed_over)];
def found(output): (.[0] // "") as $w
  | if $w | test("^-([HLP]|O.*)$") then .[1:] | found(output) elif $w == "-D" then .[2:] | found(output)
    else ((map(test("^[-(!]")) | index(true)) // length) as $n
      | (.[:$n][] | ., . + "/x", (select(test("(^|/)\\.git/*$"; "i")) | . + "/hooks/x")),
        (reduce .[$n:][] as $w ({open: [{before: [], now: []}], not: false, want: "", run: [], out: null};
            def add($e): .open[-1].now += [$e + {not: .not}] | .not = false;
            if .want == "run" then
              if $w | IN(";", "+") then .out = (.out // []) + reachable + [.run | output] | .want = "" | .run = [] | add({}) else .run += [$w] end
            elif .want != "" then .want as $p | .want = ""
              | if $p | test("path$|wholename$") then add({path: $w}) elif $p | test("regex$") then add({path: ([$w | hinted] | first)})
                elif $p == "-printf" then .out = (.out // []) + reachable + [$w | hinted] | add({}) else add({}) end
            elif $w == "(" then .open += [{before: [], now: [], not: .not}] | .not = false
            elif $w == ")" and (.open | length) > 1 then .open[-1] as $g | .open |= .[:-1] | .not = $g.not | add({group: ($g.before + [$g.now])})
            elif $w | IN("-o", "-or", ",") then .open[-1] |= (.before += [.now + if $w == "," then [{}] else [] end] | .now = []) | .not = false
            elif $w | IN("!", "-not") then .not |= not
            elif $w | IN("-a", "-and") then .
            elif $w == "-prune" then add({prune: (.not | not)})
            elif $w | test("^-(exec|ok)(dir)?$") then .want = "run"
            elif $w | IN("-print", "-print0", "-ls") then .out = (.out // []) + reachable | add({})
            elif $w | test("^-(i?(path|wholename|regex|l?name)|x?type|size|newer.*|[acm](min|time)|perm|user|group|[ug]id|m(ax|in)depth|fstype|inum|links|samefile|regextype|printf|fprint0?|fls|context|used|files0-from)$") then .want = $w
            else add({}) end)
          | if $mode == "find" then reachable[] elif .out then .out[] else .open[] | (.before + [.now])[] | reached(false) end) end;

def listed: (.[0] // "" | sub("^.*/"; "")) as $c
  | if $c | test("^([ef]?grep|rg)$") then .[1:] | searched($c)
    elif $c == "ls" then .[1:] as $a
      | if any($a[]; test("^-[A-Za-z0-9]*[dR]|^--(dir|rec)")) then $a[]
        else $a[] | sub("/+$"; "") | if test("(^|/)\\.git$"; "i") then "hooks", "hooks/x", "config"
          elif test("(^|/)(hooks|\\.githooks|\\.husky)$"; "i") then "x" else . end end
    elif $c == "find" then .[1:] | found(listed)
    elif $c | IN("cat", "tac", "head", "tail") then .[1:][] | ., (select(test("^-|^[0-9]+$") | not) | ".git/hooks/x")
    else (join(" ") | if test("--git-path\\s+hooks") then ".git/hooks" elif test("--git-path\\s+config") then ".git/config" # portability-ok: jq Oniguruma regex, not GNU grep or sed
        elif test("--git-(common-)?dir") then ".git" else empty end), (.[1:][] | ., hinted) end;
def items(f): . as $all | [feeds(f)] as $from | [$from[] | calls[] | path_name | select(. != "")] as $files
  | [($from[], ($all | written($files))) | (calls | map(text) | listed), (.. | objects | (.Hdoc? // empty | heredoc), (select(.Op? == "<<<") | .Word | text))]
  | if any(.[]; contains("\u0001")) then . + [$all | nodes | objects | (.Value? | objects | select(.Parts?)), (.Items? | arrays[]) | text | hinted] else . end
  | [.[] | splits("\\s+") | gsub("[\"\u0027\\\\]"; "") | select(. != "")] | reduce .[] as $item ({}; .[$item] //= length) | keys_unsorted[]; # portability-ok: jq Oniguruma regex, not GNU grep or sed

def runs_xargs: any(.[]; program == "xargs") and (.[0] | program | IN("grep", "egrep", "fgrep", "rg", "git", "echo", "printf", "sed", "awk", "which", "type", "man") | not);
def unfed: [nodes | objects | (select(.Type? == "BinaryCmd" and (.Op | IN("|", "|&"))) | .Y), (select(.Cmd? != null and any(.Redirs[]?; .Op | IN("<<", "<<-", "<<<"))) | .Cmd)
    | nodes | objects | select(.Type? == "CallExpr") | .Pos.Offset] as $fed
  | any(nodes | objects | select(.Type? == "CallExpr" and (.Args // [] | runs_xargs)); .Pos.Offset as $at | any($fed[]; . == $at) | not)
    or any(nodes | objects | select(.Cmd? != null and any(.Redirs[]?; .Op == "<" and (.N.Value? // "0") == "0" and (.Word | stat) != "/dev/null")) | .Cmd | calls; runs_xargs);

def lang: test("^(python[0-9.]*|node|nodejs|deno|bun|ruby|perl|[gmn]?awk|php|pwsh|powershell)$");
def after_lang: (map(program | lang) | index(true)) as $i | if $i == null then empty else {name: (.[$i] | program), args: .[$i + 1:]} end;
def is_awk: .name | endswith("awk");
def options: .args | (map(stat | test("\\.([cm]?[jt]s|py|rb|pl|php)$")) | index(true)) as $i | .[:$i];
def code_flag: stat | test("^-[A-Za-z0-9]*[cerpE]|^--(eval|print|command)|^eval$");
def inline: if is_awk then .args[]
  else options as $a | range($a | length) as $i
    | if ($a[$i] | code_flag) then $a[$i:$i + 2][] elif any($a[$i].Parts[]?; .Type == "ProcSubst") then $a[$i] else empty end end;
def reads_code: after_lang | (is_awk | not) and (any(.args[]; code_flag) | not)
  and (any(.args[]; stat | IN("-", "/dev/stdin")) or all(.args[]; stat | startswith("-")));
def written_scripts: written([calls | after_lang | .args[] | path_name]) | said;
def shell_input(f): if any(calls; f) then feeds(any(.[]; program | shell)) | said else empty end;
def programs: if $mode == "scripts" then written_scripts, shell_input(reads_code) elif type == "string" then ., (match("\"((?:[^\"`\\\\]|[`\\\\].)*)\"|\u0027([^\u0027]*)\u0027"; "g") | .captures[] | .string // empty | gsub("[`\\\\](?<q>[\"\u0027])"; "\(.q)"))
  else (calls | after_lang | inline | said), (feeds(reads_code) | said), written_scripts end;

def in_hooks($dirs): test("^([^\n]*/)?(\\.git/hooks|\\.githooks|\\.husky)(/[^\n]*)?$"; "i")
  or (ascii_downcase | sub("^(\\./)+"; "") | . as $p | any($dirs[]; . as $d | $p == $d or ($p | startswith($d + "/"))));
def literal($dirs): (gsub("[\\\\/]+"; "/")) as $p
  | if $p | in_hooks($dirs) then "\u0002"
    elif ($p | test("^\\s*>")) and ($p | sub("^\\s*>+\\s*"; "") | in_hooks($dirs)) then "\u0003,\u0002" # portability-ok: jq Oniguruma regex, not GNU grep or sed
    elif test("^(?=.*[wax+])[rwxabt+]{1,4}(:[^\n]*)?$|^\\s*(\\+?>{1,2}|\\+<)") then "\u0003" # portability-ok: jq Oniguruma regex, not GNU grep or sed
    elif test("^(cp|mv|ln|install|rsync|tee)$") then "\u0005"
    else "\u0004" end;
def tokens: match("\"{3}.*?\"{3}|\u0027{3}.*?\u0027{3}|(?:\\A|(?<=[\\s;{}(),]))(?:#|//)[^\n]*|/\\*.*?\\*/|\"(?:[^\"\\\\\n]|\\\\.)*\"|\u0027(?:[^\u0027\\\\\n]|\\\\.)*\u0027|`(?:[^`\\\\]|\\\\.)*`|[^\"\u0027`#/]+|."; "gp") | .string; # portability-ok: jq Oniguruma regex, not GNU grep or sed
def outline($dirs): [tokens
  | if test("^(\"{3}|\u0027{3})") and length > 5 then .[3:-3] | literal($dirs)
    elif test("^[\"\u0027`]") and length > 1 then .[1:-1] | literal($dirs)
    elif test("^(#|//|/\\*)") then " "
    else gsub("[\u0002-\u0005]"; " ") | ascii_downcase end] | join("");

def args: "(?:[^()\u0002]|\\([^()]*\\))*";
def names: [match("(?:\\A|[\n;{])[ \t]*(?:(?:const|let|var|my|our|export)\\s+)*([$@]?[a-z_]\\w*)(?:\\s*:\\s*[\\w.]+)?\\s*=(?![=>~])\\s*([^\n;]*)"; "g") | .captures | map(.string)] # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | group_by(.[0])[] | select(all(.[]; .[1] | test("^\u0002\\s*$"))) | .[0][0]; # portability-ok: jq Oniguruma regex, not GNU grep or sed
def fold: gsub("\\b[rfbu]{1,2}(?=\u0002)"; "") # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | gsub("\u0002\\s*\\.\\s*(?:joinpath|resolve|absolute|expanduser|with_name|with_suffix|as_posix|tostring)\\((?:[^()]|\\([^()]*\\))*\\)"; "\u0002") # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | gsub("(?<![\\w.])(?:new\\s+)?(?:\\w+(?:\\([^()]*\\))?\\.)*(?:pathname\\.new|(?:pure)?(?:posix|windows)?path|join|joinpath|resolve|abspath|realpath|expanduser|expand_path|normpath|normalize|fspath|str|catfile)\\(" + args + "\u0002(?!\\s*\\.\\s*\\w)(?:[^()]|\\([^()]*\\))*\\)"; "\u0002") # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | gsub("\u0002\\s*(?:[/+]\\s*(?:[\u0003-\u0005]|[\\w.$]+(?:\\([^()]*\\))?)|\\.\\s*(?:[\u0003-\u0005]|\\$\\w+))"; "\u0002") # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | gsub("(?:(?:(?<![\\w.$])[\\w.$]+(?:\\([^()]*\\)|\\[[^\\[\\]]*\\])*|[\u0003-\u0005])\\s*[/+]|(?:\\$\\w+|[\\w.]+\\([^()]*\\)|[\u0003-\u0005])\\s*\\.)\\s*\u0002(?!\\s*\\.\\s*\\w)"; "\u0002") # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | gsub("(?<![\\w\\])])\\(\\s*\u0002\\s*\\)"; "\u0002") # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | reduce names as $n (.; gsub("(?<![\\w.$@])" + ($n | gsub("\\$"; "\\$")) + "(?!\\w|\\s*=(?!=))"; "\u0002")); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def folded($left): . as $was | fold | if . == $was or $left == 0 then . else folded($left - 1) end;

def writes:
  "(?:\\s*\\(\\s*|[ \t]+)" as $open | "(?:[^(),;]|\\((?:[^()]|\\([^()]*\\))*\\))*,\\s*" as $first | "\\s*(?:[,)\n;}]|$)" as $end # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | test([
      "(?<!\\w)f?open(?:sync)?" + $open + "(?:\\w+\\s*=\\s*)?\u0002\\s*,(?:[^();]|\\([^()]*\\))*?(?:\u0003|\\bo_(?:wr|rdwr|creat|append|trunc))", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "(?<!\\w)open\\b[^;\n]*?\u0003\\s*,\\s*\u0002", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "\u0002\\s*\\.\\s*open\\((?:[^()]|\\([^()]*\\))*?\u0003", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "\u0002\\s*\\.\\s*(?:write|binwrite|write_text|write_bytes|touch|symlink_to|hardlink_to|link_to)\\(", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "\\.\\s*(?:rename|replace|copy|copy_into|move|move_into|symlink_to|hardlink_to|link_to)\\(\\s*(?:target\\s*=\\s*)?\u0002\\s*\\)", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "(?<!\\w)(?:(?:write|append|output)(?:text)?file|createwritestream|file_put_contents|touch|(?:write|append)all(?:text|lines|bytes))(?:sync)?" + $open + "\u0002" + $end, # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "(?<!\\w)(?:file|io|bun)\\.(?:bin)?write" + $open + "\u0002\\s*,", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "(?<!\\w)(?:copy(?:2|file|tree|_file|_entry)?|cp(?:_r)?|mv|move|renames?|install|(?:sym|hard)?link|ln(?:_sf?)?|os\\.replace)(?:sync)?" + $open + $first + "(?:\\w+\\s*=\\s*)?\u0002" + $end, # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "(?<!\\w)(?:(?:sym|hard)?link|ln_sf?)(?:sync)?" + $open + "\u0002\\s*,", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "\\bprintf?\\b[^;\n}]*>\\s*\u0002", # portability-ok: jq Oniguruma regex, not GNU grep or sed
      "\u0005\\s*,(?:\\s*\\[)?[^\\[\\]]*\u0002\\s*\\]" # portability-ok: jq Oniguruma regex, not GNU grep or sed
    ] | join("|"));
def shell_strings: [tokens] as $t | range($t | length) as $i | $t[$i]
  | select(test("^[\"\u0027`]") and length > 1)
  | (if $i == 0 then "" else $t[$i - 1] end) as $before
  | select(startswith("`") or ($i > 1 and ($t[$i - 2] | test("^[\"\u0027]-[a-z]*c[\"\u0027]$")) and ($before | test("^\\s*,\\s*$"))) # portability-ok: jq Oniguruma regex, not GNU grep or sed
    or ($before | test("(?<!\\w)(?:system|popen[234]?|exec|execsync|spawn|spawnsync|run|call|check_call|check_output|getoutput|getstatusoutput|create_subprocess_shell|shell_exec|passthru|proc_open)(?:\\s*\\(\\s*|[ \t]+)(?:(?:args|cmd)\\s*=\\s*)?[rfbu]{0,2}$|(?<![|])[|]&?\\s*$"; "i"))) # portability-ok: jq Oniguruma regex, not GNU grep or sed
  | if test("^(\"{3}|\u0027{3})") and length > 5 then .[3:-3] else .[1:-1] end
  | gsub("\\\\n|\n"; "; ") | gsub("\\\\(?<c>.)"; "\(.c)"); # portability-ok: jq Oniguruma regex, not GNU grep or sed
def program_writes_hooks: ($hooks | split("\n") | map(select(. != ""))) as $dirs | any(programs; outline($dirs) | contains("\u0002") and (folded(30) | writes));

if $mode == "find" then "read", ([$ARGS.positional | listed] | unique[])
elif $mode == "xargs" then (if unfed then "unfed" else "read" end), items(any(.[]; program == "xargs"))
elif $mode == "outer" then (if any(feeds(any(.[]; program | shell)); true) then "read" else "unfed" end), items(any(.[]; program | shell))
elif $mode == "powershell" then def ps: any(.[]; program | IN("pwsh", "powershell")); "read", (feeds(ps) | said), shell_input(ps), written_scripts
else program_writes_hooks, ([programs | shell_strings] | unique[]) end
