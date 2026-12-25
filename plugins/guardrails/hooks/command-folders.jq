def lit_text: gsub("\\\\\n"; "") | gsub("(?s)\\\\(?<c>.)"; .c);
def dq_text: gsub("\\\\\n"; "") | gsub("\\\\(?<c>[\"\\\\$`])"; .c);
def variable: if (keys - ["Type", "Pos", "End", "Dollar", "Rbrace", "Short", "Param"]) == [] then {n: .Param.Value} else {} end;
def pieces: [.Parts[]?
  | if .Type == "Lit" then {t: (.Value | lit_text)}
    elif (.Type == "SglQuoted") and (.Dollar | not) then {t: (.Value // ""), q: true}
    elif (.Type == "DblQuoted") and (.Dollar | not) then
      (if (.Parts // []) == [] then {t: "", q: true} else .Parts[] | if .Type == "Lit" then {t: (.Value | dq_text), q: true} elif .Type == "ParamExp" then variable else {} end end)
    elif .Type == "ParamExp" then variable
    else {} end];
def static: all(pieces[]; has("t"));
def text: [pieces[] | if has("t") then .t elif has("n") then "${\(.n)}" else "\u0001" end] | join("");
def globs: any(.Parts[]?; .Type == "Lit" and (.Value | test("(^|[^\\\\])[*?\\[{]")));
def home_text: text as $t
  | if .Parts[0].Type? == "Lit" and (.Parts[0].Value | startswith("~"))
    then (if $t | test("^~(/|$)") then $home + $t[1:] else "\u0001" end) else $t end;
def key_word: [label $end | pieces[] | if has("t") then .t else "$", break $end end] | join("") | sub("(?s)[$`<>(].*"; "");
def key_assign: .Name.Value + (if .Append then "+=" else "=" end) + (if .Array != null then "" else (.Value // {} | key_word) end);
def key: [(.Assigns[]? | key_assign), (.Args[]? | key_word)] | map(. + "\u001f") | join("");
def unreadable_beside_git: any(.Args[]?.Parts[]?; .Dollar == true) and any(.Args[]?; static | not or (text | test("git")))
  or any(.Assigns[]?; .Index != null) and (.Args // []) != [];

def absolute: test("^(/|[A-Za-z]:[/\\\\])");
def lexical:
  if startswith("/") then "/" + (reduce (split("/")[] | select(. != "" and . != ".")) as $p ([]; if $p == ".." then .[:-1] else . + [$p] end) | join("/")) else . end;
def at_or_under($p): . == $p or startswith(if $p == "/" then $p else $p + "/" end);
def all_strings: if any(.[]; . == null) then null else . end;

def union($a; $b): if $a == null or $b == null then null else ($a + $b | unique) end;
def both($a; $b): $a - ($a - $b);
def join($a; $b):
  if $a == null then $b elif $b == null or $a == $b then $a else {
    d: union($a.d; $b.d), old: union($a.old; $b.old), id: (if $a.id == $b.id then $a.id else null end),
    saved: both($a.saved; $b.saved), added: both($a.added; $b.added),
    made: both($a.made; $b.made), fresh: both($a.fresh; $b.fresh), repos: both($a.repos; $b.repos),
    gone: union($a.gone; $b.gone), index: union($a.index; $b.index), ign_index: union($a.ign_index; $b.ign_index), committed: union($a.committed; $b.committed), wrote: union($a.wrote; $b.wrote), head: union($a.head; $b.head),
    moves: union($a.moves; $b.moves), applied: union($a.applied; $b.applied), env: union($a.env; $b.env),
    refs: ($a.refs or $b.refs), new_ref: ($a.new_ref or $b.new_ref), fetched: ($a.fetched or $b.fetched),
    lists: ((($a.lists + $b.lists) | keys_unsorted) as $k | reduce $k[] as $p ({}; .[$p] = (if $a.lists[$p] == $b.lists[$p] then $a.lists[$p] else "other" end)))
  } end;
def settled($s): .ok = $s | .no = $s | .now = $s;
def meet: .now = join(.ok; .no);
def change(f): .now |= (if . == null then null else f end) | settled(.now);
def shell_of($s): if . == null then null else .d = $s.d | .old = $s.old | .id = $s.id end;

. as $file
| def in_functions_read: [.. | objects | select(.Type? == "CallExpr") | .Args | select((.[0] // {} | text) | IN("read", "mapfile", "readarray", "getopts", "vared", "printf", "unset")) | .[1:][] | text];
def assignments: [.. | objects | (.Assigns[]?, (select(.Type? == "DeclClause") | .Args[]? | select(.Name != null)))];
(in_functions_read) as $read
| ([.. | objects | select(.Type? == "ForClause") | .Loop.Name.Value?]) as $looped
| (assignments) as $assigns
| def set_once($n): [$assigns[] | select(.Name.Value == $n)]
  | if length != 1 or .[0].Append or .[0].Array != null or .[0].Index != null or .[0].Naked or any($read[], $looped[]; . == $n) then null else .[0].Value // {Parts: []} end;
def once_text($n): set_once($n) | if . == null or (static | not) then null else home_text end;
def word_values($now):
  if globs then null
  else home_text as $t
    | if static then [$t]
      elif $t | contains("\u0001") then null
      elif ($t | test("^\\$\\{PWD\\}(/[^$]*)?$")) then (if $now.d == null then null else [$now.d[] + ($t | ltrimstr("${PWD}"))] end)
      else $values[$t] end end;
def asks: (globs | not) and (static | not) and (home_text | (contains("\u0001") or test("^\\$\\{PWD\\}")) | not) and (home_text as $t | $values | has($t) | not);
def paths_in($dirs; $now; f): word_values($now)
  | if . == null then null else [.[] | if absolute then f elif . == "" then $dirs[]? elif $dirs == null then null else (. as $v | $dirs[] + "/" + $v | f) end] | all_strings end;
def paths_from($dirs; $now): paths_in($dirs; $now; lexical);
def paths($now): paths_from($now.d; $now);
def glob_paths($now):
  home_text as $t
  | if ($t | test("[\u0001$]")) or ($t | startswith("{")) or ($t | test("^[^*?\\[{]*[*?\\[{].*(^|[/,{])\\.\\.(/|[,}]|$)")) then ["*"]
    elif $t | test("^[^*?\\[{]*/") then
      ($t | sub("[*?\\[{].*"; "")) as $pre
      | ($pre | endswith("/")) as $dir
      | (if $pre | absolute then [$pre] elif $now.d == null then null else [$now.d[] + "/" + $pre] end)
      | if . == null then ["*"]
        else map(lexical | if $dir then (if . == "/" then "/*" else . + "/*" end) else . + "*" end) end
    else ($now.d // ["*"]) | map(if . == "*" then "*" elif . == "/" then "/*" else . + "/*" end) end;
def ask_words($ws): reduce ($ws[] | select(asks) | home_text) as $t (.; .ask.values[$t] = true);
def ask_paths($ps): reduce ($ps // [])[] as $p (.; if $folders | has($p) then . else .ask.folders[$p] = true end);

def was_removed($p): any(.gone[]; . == "*" or (. as $g | $p | if $g | endswith("*") then startswith($g[:-1]) else at_or_under($g) end));
def is_there($p): ($folders[$p] == "here" and (was_removed($p) | not))
  or ($folders[$p] | IN("here", "can")) and any(.made[]; at_or_under($p));

def operands: . as $w | reduce range(0; length) as $i ({out: [], rest: false}; ($w[$i] | text) as $t
  | if .rest then .out += [$w[$i]] elif $t == "--" then .rest = true elif ($t | startswith("-")) and $t != "-" then . else .out += [$w[$i]] end) | .out;
def options: [.[] | text] | (index("--") // length) as $e | [.[:$e][] | select(startswith("-"))];
def has_option($long; $short): any(options[]; . as $o | (startswith("--") and length > 2 and ($long | startswith($o))) or ($short != "" and test("^-[^-mFCct]*" + $short)));
def relocates: test("^GIT_(DIR|WORK_TREE|INDEX_FILE|COMMON_DIR|OBJECT_DIRECTORY|NAMESPACE|CONFIG_(COUNT|KEY|VALUE|PARAMETERS)|CEILING|ALTERNATE)");

def git_call($now):
  . as $w | {i: 1, at: $now.d, keys: [], elsewhere: ($now.env != [])}
  | until(.i >= ($w | length) or ($w[.i] | text | startswith("-") | not);
      ($w[.i] | text) as $t
      | if $t == "-C" then .at = (if $w[.i + 1] == null then null else .at as $d | $w[.i + 1] | paths_in($d; $now; if test("(^|/)\\.\\.(/|$)") then . else lexical end) end) | .i += 2
        elif $t == "-c" or $t == "--config-env" then .keys += [$w[.i + 1] // {} | text] | .i += 2
        elif $t | IN("--git-dir", "--work-tree", "--namespace") then .elsewhere = true | .i += 2
        elif $t | IN("--exec-path", "--super-prefix", "--attr-source") then .i += 2
        else (if $t | test("^--(git-dir|work-tree|namespace)=") then .elsewhere = true else . end) | .i += 1 end)
  | (if any(.keys[]; test("^core\\.worktree"; "i")) then .elsewhere = true else . end)
  | {sub: ($w[.i] // {} | text), args: $w[.i + 1:], at, elsewhere, keys};

def reads_only: IN("archive", "blame", "bundle", "cat-file", "check-attr", "check-ignore", "clean", "clone", "commit-tree", "config", "count-objects", "describe", "diff", "diff-files", "diff-index", "diff-tree", "for-each-ref", "format-patch", "fsck", "gc", "grep", "hash-object", "help", "init", "log", "ls-files", "ls-remote", "ls-tree", "maintenance", "merge-base", "merge-tree", "name-rev", "notes", "push", "range-diff", "reflog", "rev-list", "rev-parse", "shortlog", "show", "show-ref", "status", "var", "verify-commit", "version", "worktree", "write-tree");
def places: if . == null then ["*"] else . end;
def save($k; $at; $by): .id as $id | .saved += [{k: $k, at: $at, by: $by, id: $id}];
def drop_stash: .saved |= map(select(.by != "stash"));
def drop_patch($ps): .saved |= map(if .by != "patch" then . elif any((.to // [])[]; . as $t | any($ps[]; . == "*" or (. as $g | $t | if $g | endswith("*") then startswith($g[:-1]) else at_or_under($g) end))) then empty else . end);
def drop_patch_git($g; $now):
  ([$g.args | operands[] | if (static | not) or (text | test("^:|\\*|\\?|\\[")) then "*" else (paths_from($g.at; $now) // ["*"])[] end]) as $ops
  | .saved |= map(if .by != "patch" then .
      elif $g.elsewhere or .at != $g.at or $g.at == null then empty
      elif any((.to // [])[]; . as $t | any(($g.at + $ops)[]; . == "*" or (. as $d | $t | at_or_under($d)))) then empty
      else . end);
def drop_writes: .added = [] | .saved |= map(select(.by == "abort"));
def file_write_redir: ((.Op | IN(">", ">>", ">|", "&>", "&>>", "<>")) or (.Op == ">&" and (.Word | text | test("^([12]|-)$") | not))) and (.Word | text | test("^/dev/") | not);
def redir_paths($now): if .Op == ">&" and (.Word | text | test("^[0-9]+$")) then ["*"] else (.Word | paths($now)) // ["*"] end;

def git_effect($g; $c):
  $g.at as $at | $g.args as $a | ($at | places) as $p | (.now.id) as $id
  | def note_head($t): change(.head += [{at: $p, t: $t}] | .head |= unique);
    def note_index: change(.index = union(.index; $p) | .ign_index = union(.ign_index; $p) | .added = []);
    def first_operand: ($a | operands | .[0]) as $o | if $o == null then "HEAD" else (.now as $now | $o | word_values($now) | if . == null or length != 1 then "?" else .[0] end) end;
    if $g.sub | IN("add", "stage") then
      if ($g.elsewhere | not) and ($a | length) > 0 and all($a[]; text | test("^(-[Av]+|--all|--verbose)$")) and ($a | has_option("--all"; "A"))
      then .no = (.now | .index = union(.index; $p) | .added = []) | .ok = (.now | .index = union(.index; $p) | .added = [{at: $at, id: $id}]) | meet
      else note_index end
    elif $g.sub == "commit" then
      (reduce $a[] as $w ({ok: true, take: false, all: false};
        ($w | text) as $t
        | if .ok | not then .
          elif ($w | all(.Parts[]?; .Type | IN("Lit", "SglQuoted", "DblQuoted")) | not) then .ok = false
          elif .take then .take = false
          elif $t | test("^--(message|file|author|date|template|cleanup|trailer|reuse-message|reedit-message)$") then .take = true
          elif $t | test("^--(message|file|author|date|template|cleanup|trailer|reuse-message|reedit-message|gpg-sign)=") then .
          elif $t == "--all" then .all = true
          elif $t | IN("--quiet", "--verbose", "--signoff", "--no-signoff", "--amend", "--no-amend", "--edit", "--no-edit", "--allow-empty", "--no-allow-empty", "--allow-empty-message", "--no-allow-empty-message", "--reset-author", "--no-verify", "--verify", "--no-post-rewrite", "--post-rewrite", "--no-status", "--gpg-sign", "--no-gpg-sign") then .
          elif $t | test("^-[aqvsne]*[mFCct]$") then .take = true | (if $t | test("a") then .all = true else . end)
          elif $t | test("^-[aqvsne]*[mFCct].") then (if ($t | sub("[mFCct].*$"; "")) | test("a") then .all = true else . end)
          elif $t | test("^-[aqvsne]+$") then (if $t | test("a") then .all = true else . end)
          elif $t | test("^-[aqvsne]*S") then (if ($t | sub("S.*$"; "")) | test("a") then .all = true else . end)
          else .ok = false end) | {whole: (.ok and (.take | not)), all: .all}) as $cm
      | .no = (.now | .added = []) | .ok = (.now
        | (if ($g.elsewhere | not) and $cm.whole and any(.added[]; .at == $at) then save("all"; $at; "commit") elif ($g.elsewhere | not) and $cm.whole and $cm.all then save("tracked"; $at; "commit") else . end)
        | .added = [] | .committed = union(.committed; $p)) | meet
    elif $g.sub == "stash" then ($a[0] // {} | text) as $verb
      | if $verb | IN("list", "show", "create", "store") then .
        elif $verb == "apply" then change(.applied = union(.applied; $p)) | note_index
        elif $verb | IN("drop", "clear") then change((if .applied == [] then . else .moves += [{by: "stash", from: null, to: .applied}] end) | drop_stash)
        elif $verb | IN("pop", "branch") then change(.moves += [{by: "stash", from: null, to: (if $at == null then null else $at end)}] | drop_stash) | note_index
        elif ($verb == "" or ($verb | startswith("-")) or $verb == "push" or $verb == "save") then
          (if $verb == "push" or $verb == "save" then $a[1:] else $a end) as $r
          | (reduce $r[] as $w ({ok: true, take: false, msg: false, mode: "tracked"};
              ($w | text) as $t
              | if (.ok | not) or .msg then .
                elif ($w | all(.Parts[]?; .Type | IN("Lit", "SglQuoted", "DblQuoted")) | not) then .ok = false
                elif .take then .take = false
                elif $verb != "save" and ($t | IN("-m", "--message")) then .take = true
                elif $verb != "save" and ($t | startswith("--message=")) then .
                elif $t | IN("-q", "--quiet", "--no-quiet") then .
                elif $t | IN("-u", "--include-untracked") then .mode = "all"
                elif $t | IN("-a", "--all") then .mode = "everything"
                elif $verb != "save" and ($t | test("^-[qua]*m$")) then .take = true | .mode = (reduce ($t[1:-1] | split("")[]) as $ch (.mode; if $ch == "a" then "everything" elif $ch == "u" then "all" else . end))
                elif $verb != "save" and ($t | test("^-[qua]*m.")) then .mode = (reduce (($t | sub("m.*$"; ""))[1:] | split("")[]) as $ch (.mode; if $ch == "a" then "everything" elif $ch == "u" then "all" else . end))
                elif $t | test("^-[qua]+$") then .mode = (reduce ($t[1:] | split("")[]) as $ch (.mode; if $ch == "a" then "everything" elif $ch == "u" then "all" else . end))
                elif $verb == "save" and ($w | static) and ($t | startswith("-") | not) then .msg = true
                else .ok = false end) | {whole: (.ok and (.take | not)), mode: .mode}) as $st
          | change(.added = [])
          | if ($g.elsewhere | not) and $st.whole
            then .no = .now | .ok = (.now | save($st.mode; $at; "stash")) | meet else . end
        else note_index end
    elif $g.sub == "reset" then (if $a | (has_option("--hard"; "") or has_option("--soft"; "")) then change(.added = []) else note_index end) | first_operand as $t | note_head($t) | .now as $n2 | change(drop_patch_git($g; $n2) | .refs = true)
    elif $g.sub | IN("checkout", "switch") then
      .now as $n2 | change(drop_patch_git($g; $n2) | .added = [])
      | ($a[:([$a[] | text] | index("--")) // length]) as $a
      | ([range(0; $a | length) as $i | select($i == 0 or ($a[$i - 1] | text | test("^(-[A-Za-z]*[bBcC]|--(orphan|create|force-create|conflict))$") | not)) | $a[$i]] | operands[:1] | map(select(text | test("^[.:/*]") | not))) as $o
      | (if $o == [] then . else (.now as $now | $o[0] | word_values($now) | if . == null or length != 1 then "?" else .[0] end) as $t | note_head($t) end)
      | if any($a | options[]; test("^-[A-Za-z]*[bBcC]|^--(cr|force-|or)")) then change(.refs = true | .new_ref = true) else . end
    elif $g.sub | IN("rebase", "merge") and ($a | (has_option("--abort"; "") or has_option("--continue"; "") or has_option("--quit"; "") or has_option("--skip"; ""))) then
      note_head("?") | change(.added = [] | .moves += [{by: "autostash", from: null, to: $at}])
      | if ($g.elsewhere | not) and $g.sub == "rebase" and ($a | has_option("--abort"; "")) then .no = .now | .ok = (.now | save("abort"; $at; "abort")) | meet else . end
    elif $g.sub | IN("merge", "pull", "rebase", "cherry-pick", "revert", "am") then note_head("?") | change(.added = [] | .refs = true | .fetched = (.fetched or $g.sub == "pull"))
    elif $g.sub == "fetch" or ($g.sub == "remote" and ($a[0] // {} | text) == "update") then change(.refs = true | .fetched = true)
    elif $g.sub == "update-ref" then note_head("?") | change(.added = [] | .refs = true)
    elif $g.sub == "symbolic-ref" then
      if ($a | operands | length) > 1 or ($a | has_option("--delete"; "d")) then note_head("?") | change(.added = [] | .refs = true) else . end
    elif $g.sub | IN("tag", "remote") then change(.refs = true)
    elif $g.sub == "branch" then
      if ($a | length) == 0 or all($a[]; static and (text | IN("-a", "-r", "-v", "-vv", "-q", "--all", "--remotes", "--list", "--show-current", "--verbose", "--quiet", "--no-color", "--color"))) then .
      elif all($a[]; static) and (($a | operands | length) == 1) and all($a | options[]; IN("-q", "--quiet")) and (.now.head == []) and (.now.committed == []) and (.now.refs | not) then change(.new_ref = true)
      else change(.refs = true | .new_ref = true) end
    elif $g.sub == "restore" then .now as $n2 | change(drop_patch_git($g; $n2)) | if $a | has_option("--staged"; "S") then note_index else . end
    elif $g.sub == "apply" then
      if ($a | (has_option("--check"; "") or has_option("--stat"; "") or has_option("--numstat"; "") or has_option("--summary"; "")))
        and all($a[]; static and ((text | startswith("-") | not) or (text | IN("--check", "--stat", "--numstat", "--summary", "-q", "--quiet", "-v", "--verbose"))))
      then .
      else
        (if $a | (has_option("--index"; "") or has_option("--cached"; "") or has_option("--3way"; "3") or has_option("--intent-to-add"; "N")) then note_index else . end)
        | change(drop_writes | .wrote = union(.wrote; $p))
      end
    elif ($g.elsewhere | not) and $g.sub == "diff" and ($a | (has_option("--cached"; "") or has_option("--staged"; "")) and has_option("--binary"; "")) and all($a[]; text | test("^--(cached|staged|binary|full-index|no-color|no-ext-diff|no-textconv)$")) and all($g.keys[]; test("^diff\\."; "i") | not) and all($c.Assigns[]?; .Name.Value != "GIT_EXTERNAL_DIFF") and (any(.now.moves[]; .by == "ln") | not) then
      .now as $now
      | [$c.Redirs[]? | select((.Op | IN("&>", "&>>")) or ((.Op | IN(">", ">|", ">>", "<>", ">&")) and ((.N.Value? // "1") == "1")))] as $out_redirs
      | (if ($out_redirs | length) == 1 and ($out_redirs[0].Op | IN(">", ">|")) and (any($c.Redirs[]?; .Op == ">&" and (.Word | text) == "1") | not) then ($out_redirs[0].Word | paths($now)) else null end) as $f
      | if $f != null and ($f | length) > 0 and all($f[]; . as $p | ($p | startswith("/dev/") | not) and all(($at // [])[]; . as $d | $p | at_or_under($d) | not)) and any(.now.added[]; .at == $at)
        then .ok = (.now | .saved += [{k: "all", at: $at, by: "patch", id: $id, to: $f}] | .wrote = union(.wrote; $f) | .added = []) | .no = (.now | .wrote = union(.wrote; $f) | .added = []) | meet
        elif any($c.Redirs[]?; file_write_redir) then
          .now as $n2 | ([$c.Redirs[]? | select(file_write_redir) | .Word | paths($n2) // ["*"] | .[]]) as $wp
          | change(drop_writes | .wrote = union(.wrote; $wp))
        else . end
    elif ($g.sub | IN("diff", "diff-files", "diff-index", "diff-tree", "log", "show", "range-diff", "whatchanged")) and any($a[:([$a[] | text] | index("--")) // ($a | length)][]; text | test("^--output($|=)")) then
      change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
    elif $g.sub == "diff" and any($c.Redirs[]?; file_write_redir) then
      .now as $n2 | ([$c.Redirs[]? | select(file_write_redir) | .Word | paths($n2) // ["*"] | .[]]) as $wp
      | change(drop_writes | .wrote = union(.wrote; $wp))
    elif ($g.elsewhere | not) and ($g.sub == "init" or $g.sub == "clone" or ($g.sub == "worktree" and ($a[0] // {} | text | IN("add", "move", "remove")))) then
      .now as $now | (if $g.sub == "worktree" then $a[0] | text else $g.sub end) as $verb
      | (if $g.sub == "worktree" then $a[1:] else $a end
          | [range(0; length) as $i | select($i == 0 or (.[$i - 1] | text | IN("-b", "-B", "--reason", "--reference", "--branch", "--origin", "-o", "--depth", "-j", "--filter", "--template", "-c", "--config", "--separate-git-dir", "--initial-branch", "--shallow-since") | not)) | .[$i]] | operands) as $o
      | (if $verb == "init" then (if $o == [] then $at else $o[0] | paths_from($at; $now) end)
         elif $verb == "clone" then (if $o[1] != null then $o[1] | paths_from($at; $now)
           elif $o[0] == null then null else $o[0] | word_values($now) | if . == null or $at == null then null else [$at[] + "/" + (.[] | sub("/+$"; "") | sub("(/?\\.git)$"; "") | sub(".*[/:]"; ""))] end end)
         elif $verb == "move" then ($o[1] // {} | paths_from($at; $now)) else ($o[0] // {} | paths_from($at; $now)) end) as $to
      | if $verb == "move" then change(.moves += [{by: "move", from: ($o[0] // {} | paths_from($at; $now)), to: $to}] | .gone = union(.gone; $o[0] // {} | paths_from($at; $now) | places))
        elif $verb == "remove" then change(.gone = union(.gone; $to | places))
        elif $to == null then if $verb == "init" then change(.env = union(.env; ["?"])) else . end
        else (if $verb == "init" then change(.made = union(.made; $to) | .moves += [{by: "init", from: null, to: $to}]) else . end)
          | .no = .now | .ok = (.now | .repos = union(.repos; $to) | .made = union(.made; $to)) | meet end
    elif $g.sub == "config" and any($a[]; text | test("worktree|bare|diff\\.|^[^-].*\u0001|\\$\\{"; "i")) then change(.env = union(.env; ["?"]))
    elif ($g.sub | IN("diff", "diff-files", "diff-index", "diff-tree", "log", "show", "range-diff", "whatchanged")) and any($a[:([$a[] | text] | index("--")) // ($a | length)][]; static | not) then
      change(drop_writes)
    elif $g.sub == "archive" and any($a[:([$a[] | text] | index("--")) // ($a | length)][]; (static | not) or (text | test("^(--o|-[^-]*o)"))) then
      change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
    elif $g.sub == "bundle" and (($a[0] // {} | static and (text | IN("verify", "list-heads"))) | not) then
      change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
    elif $g.sub == "format-patch" and ((($a | has_option("--stdout"; "")) and all($a[]; static and (text | test("^(-[^-]*o|--output)") | not))) | not) then
      change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
    elif $g.sub == "config" and any($a[:([$a[] | text] | index("--")) // ($a | length)][]; text | test("^(-[^-]*f|--fil(e)?($|=))")) then
      change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
    elif $g.sub == "clean" then .now as $n2 | change(drop_patch_git($g; $n2))
    elif $g.sub | reads_only then .
    else note_index end;

def known_program: IN("git", "mv", "ln", "mount", "rsync", "cp", "install", "rm", "rmdir", "unlink", "mkdir", "bash", "sh", "zsh", "tee", "dd", "truncate", "touch", "patch", "tar", "unzip", "curl", "wget", "sed");
def base_name: text | sub("^.*[/\\\\]"; "") | sub("\\.(exe|cmd)$"; "");
def program($now): if static then base_name else word_values($now) as $v | if $v != null and ($v | length) == 1 then $v[0] | sub("^.*[/\\\\]"; "") else
  (if (.Parts | length) == 1 and (.Parts[0] | .Type == "ParamExp" and variable != {}) then once_text(.Parts[0].Param.Value) else null end)
  | if . != null and test("^([^ ]*/)?git ") and (test(" (-C|--git-dir|--work-tree|--namespace)|worktree") | not) then "git" else "\u0001" end end end;
def unwrapped($now):
  if length == 0 then .
  elif (.[0] | text) | IN("command", "builtin", "exec", "noglob", "nocorrect") then .[1:] | until(length == 0 or (.[0] | text | startswith("-") | not); .[1:]) | unwrapped($now)
  elif (.[0] | base_name) | IN("env", "sudo", "doas", "nice", "ionice", "nohup", "timeout", "time", "xargs", "setsid", "stdbuf", "find", "parallel") then
    . as $w | [range(1; length) | select($w[.] | static and (base_name | known_program))][0] as $i | if $i == null then . else .[$i:] end
  else . end;
def stays_in_folder($w): .[:length - ($w | length)] as $before | ($before[0] // {} | base_name) as $name
  | $before == []
    or ($name | IN("command", "builtin", "exec", "noglob", "nocorrect", "nice", "nohup", "timeout", "time", "stdbuf"))
    or ($name == "env" and all($before[1:][]; text | (startswith("-") or relocates) | not));

def mover($by; $from; $to): change(.moves += [{by: $by, from: $from, to: $to}] | .moves |= unique);
def target_of($now; $name): . as $a
  | (reduce $a[] as $w ({ok: true, rest: false, seen_op: false, ops: []};
      if .ok | not then .
      elif .rest then .ops += [$w]
      elif ($w | text) == "--" then .rest = true
      elif ($w | static | not) then
        if ($w | globs | not) and all($w.Parts[]?; .Type | IN("Lit", "SglQuoted", "DblQuoted")) and (($w | word_values($now)) as $v | $v != null and ($v | length) > 0 and all($v[]; startswith("-") | not))
        then .seen_op = true | .ops += [$w]
        else .ok = false end
      else
        ($w | text) as $t
        | if ($t | startswith("-")) and $t != "-" then
            if .seen_op then .ok = false
            elif (($name | IN("mv", "cp", "ln", "install")) and (($t | test("^-[afHiLnpPrRsuvxT]+$")) or ($t | IN("--force", "--interactive", "--no-clobber", "--verbose", "--recursive", "--archive", "--update", "--symbolic", "--no-target-directory", "--preserve", "--dereference", "--no-dereference", "--one-file-system", "--strip"))))
              or ($name == "rsync" and (($t | test("^-[aHiLnpPrRsuvx]+$")) or ($t | IN("--verbose", "--recursive", "--archive", "--update", "--remove-source-files", "--one-file-system")))) then .
            else .ok = false end
          else .seen_op = true | .ops += [$w] end
      end)) as $st
  | if ($st.ok | not) or ($st.ops | length) < 2 then {to: null, from: null}
    else {to: ($st.ops[-1] | paths($now)), from: ($st.ops[:-1] | map(if globs then [null] else paths($now) // [null] end) | add // [] | all_strings)} end;

def stmt($s):
def stmts($l): reduce $l[]? as $s (.; stmt($s));
def isolated(f): .now as $s | .exits_ok as $xo | .exits_no as $xn | .exec_out as $eo_in | .exits_ok = null | .exits_no = null
  | f | .exits_ok as $eo | .exits_no as $en | .exits_ok = $xo | .exits_no = $xn | .exec_out = $eo_in
  | (.ok = join(.ok | shell_of($s); $eo | shell_of($s)))
  | (.no = join(.no | shell_of($s); $en | shell_of($s)))
  | meet;
def substitutions: if type == "object" and (.Type? | IN("CmdSubst", "ProcSubst")) then . elif type == "object" or type == "array" then .[] | substitutions else empty end;
def inner($x): reduce ([$x | substitutions][]) as $c (.; isolated(settled(.now) | stmts($c.Stmts)));
def again(f): def go($i): .now as $a | f | (.now = join($a; .now)) | if .now == $a then . elif $i == 0 then change(.d = null) | f | change(.d = null) else go($i - 1) end; .now as $a | go(4) | settled(.now);

def folder_change($c; $a):
  .now as $now | ($a[1:] | operands) as $o
  | ($a[0] | text) as $name
  | if $name == "popd" or ($name == "pushd" and $o == []) then change(.d = null | .old = null)
    else (if $o == [] then [$home]
          elif ($o | length) > 1 then null
          elif ($o[0] | text) == "-" then $now.old
          elif ($o[0] | text | test("^[-+][0-9]")) then null
          elif $cdpath and ($o[0] | word_values($now) | . == null or any(.[]; test("^(/|\\.\\.?(/|$)|[A-Za-z]:)") | not)) then null
          else $o[0] | paths($now) end) as $to
      | ask_words($o[:1]) | ask_paths($to) | .n += 1 | .n as $n
      | .ok = ($now | .d = $to | .old = $now.d | .id = $n)
      | .no = (if $to != null and all($to[]; . as $p | $now | is_there($p)) then null else $now end) | meet end;

def evaluated($a): .now as $now | .pos as $pos
  | [$a[] | pieces[] | if has("t") then .t elif has("n") then (.n as $n | if $n | IN("@", "*") then (if $pos == null or any($pos[]; . == null) then null else $pos | join(" ") end) elif $n | test("^[1-9]$") then $pos[($n | tonumber) - 1] else once_text($n) end) else null end] as $t
  | if any($t[]; . == null) or ($t | map(. // "") | join("") | test("(^|[ \t\r\n;&|({])(cd|chdir|pushd|popd|eval|source|\\.|mv|ln|mount|rsync|exec|sh|bash|zsh|dash)[ \t\r\n]")) or ($t | map(. // "") | join("") | test("GIT_|stash")) then change(drop_writes | .d = null | .index = ["*"] | .ign_index = ["*"] | .fetched = true)
    elif $t | join("") | test("(^|[^A-Za-z0-9_])git($|[^A-Za-z0-9_])") then change(drop_writes | .index = ["*"] | .ign_index = ["*"] | .head = [{at: ["*"], t: "?"}] | .refs = true | .fetched = true)
    else change(drop_writes | .fetched = true) end;

def run($c; $a):
  .now as $now | ($a | unwrapped($now)) as $w | ($w[0] // {Parts: []} | program($now)) as $name | $w[1:] as $r
  | if $w == [] then
      if ($a[0] // {} | text) == "exec" then
        (.now as $now | [$c.Redirs[]? | select(file_write_redir) | redir_paths($now)[]] | unique) as $ew
        | if ($ew | length) > 0 then .exec_out = union(.exec_out; $ew) else . end
      else . end
    elif ($w[0] | static) and .fn[$name] != null and .depth < 5 then
      .fn[$name] as $body | .pos as $pos | .returns as $ret | .open_out as $oo
      | (.now as $now | [$c.Redirs[]? | select(file_write_redir) | redir_paths($now)[]] | unique) as $fw
      | (if ($fw | length) > 0 then change(drop_writes | .wrote = union(.wrote; $fw)) | .open_out = union(.open_out; $fw) else . end)
      | .pos = [$r[] | if static then text else null end] | .depth += 1 | .returns = null
      | stmt($body) | .now = join(.now; .returns) | settled(.now) | .pos = $pos | .returns = $ret | .open_out = $oo | .depth -= 1
    elif ($w[0] | static) and .fn[$name] != null then change(.d = null | .index = ["*"] | .ign_index = ["*"])
    elif $name | IN("cd", "chdir", "pushd", "popd") then folder_change($c; $w)
    elif $name == "exit" then
      if ($r | length) == 1 and ($r[0] | static) and ($r[0] | text | test("^[0-9]+$")) then
        if (($r[0] | text | tonumber) % 256) == 0 then .exits_ok = join(.exits_ok; .now) | settled(null)
        else .exits_no = join(.exits_no; .now) | settled(null) end
      else .exits_ok = join(.exits_ok; .now) | .exits_no = join(.exits_no; .now) | settled(null) end
    elif $name == "return" then .returns = join(.returns; .now) | settled(null)
    elif $name | IN("break", "continue") then .breaks = join(.breaks; .now) | settled(null)
    elif $name | IN("source", ".") then change(drop_writes | .wrote = union(.wrote; ["*"]) | .d = null | .index = ["*"] | .ign_index = ["*"] | .fetched = true)
    elif $name == "eval" then if ($r | length) > 1 and all($r[]; static and (text | test("[ \t\r\n;&|]") | not)) then run($c; $r) else evaluated($r) end
    elif $name == "git" then ($w | git_call($now) | .elsewhere = (.elsewhere or ($c.Reloc // false))) as $g | ask_words([$r[] | select(text | test("^[^ \n]{1,200}$"))]) | git_effect($g; $c)
    elif $name | IN("mkdir") then [$r | operands[] | paths($now)] as $p | ask_words($r | operands)
      | .no = .now | .ok = (.now | .made = union(.made; [$p[] | select(. != null and length == 1) | .[]])) | meet
    elif $name | IN("rm", "rmdir", "unlink") then ask_words($r | operands)
      | [$r | operands[] | if globs then glob_paths($now) else paths($now) // ["*"] end | .[]] as $p
      | change(drop_patch($p) | .gone = union(.gone; $p) | .made |= map(select(. as $m | any($p[]; . as $g | $m | at_or_under($g)) | not))
          | if $r | has_option("--recursive"; "[rR]") then ([$r | operands[] | select(globs | not) | paths($now) | select(. != null and length == 1) | .[]] as $f | .fresh = union(.fresh; $f)) else . end)
    elif $name | IN("mv", "ln") or ($name == "rsync" and ($r | has_option("--remove-source-files"; ""))) or ($name == "mount") then
      if ($a[:($a | length) - ($w | length)] | any(.[]; base_name | IN("find", "xargs", "parallel"))) then
        mover($name; null; null) | change(drop_writes | .wrote = union(.wrote; ["*"]) | if $name == "mv" then .gone = union(.gone; ["*"]) else . end)
      else
        ask_words($r | operands) | ($r | target_of($now; $name)) as $m | mover($name; $m.from; $m.to)
        | change(drop_writes | if $name == "mv" then .gone = union(.gone; $m.from | places) else . end)
      end
    elif $name | IN("cp", "install", "rsync") then
      if ($a[:($a | length) - ($w | length)] | any(.[]; base_name | IN("find", "xargs", "parallel"))) then
        change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
      else
        ask_words($r | operands) | ($r | target_of($now; $name)) as $m
        | change(drop_writes | .wrote = union(.wrote; $m.to | places) | .fetched = true)
      end
    elif ($name | IN("bash", "sh", "zsh", "dash", "ksh")) and any($r | options[]; test("^-[A-Za-z]*c")) then
      if any($r[]; text | test("(^|[^A-Za-z0-9_])git($|[^A-Za-z0-9_])|(^|[ \t\r\n;&|(])(mv|ln|mount)[ \t\r\n]")) then change(drop_writes | .wrote = union(.wrote; ["*"]) | .index = ["*"] | .ign_index = ["*"] | .head = [{at: ["*"], t: "?"}] | .refs = true | .fetched = true | .moves += [{by: "shell", from: null, to: null}]) else change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true) end
    elif ($w[0] | static) then
      if $name | IN("echo", "true", "false", ":", "test", "[", "pwd", "ls", "cat", "head", "tail", "wc", "grep", "cut", "tr", "date", "basename", "dirname", "realpath", "readlink", "stat") then .
      elif $name == "printf" then
        if ($r | length) == 0 or (($r[0] | static) and ($r[0] | text | . == "--" or (startswith("-") | not))) then .
        else change(drop_writes | .env = union(.env; ["?"])) end
      elif $name == "sort" then
        if all($r[:([$r[] | text] | index("--")) // ($r | length)][]; static and (text | test("^(--(o|co)|-[^-]*o)") | not)) then .
        else change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true) end
      elif $name == "uniq" then
        if all($r[]; static) and ($r | operands | length) <= 1 then .
        else change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true) end
      elif $name | IN("tee", "dd", "truncate", "touch", "patch", "tar", "unzip", "gunzip", "bunzip2", "unxz", "zstd", "curl", "wget", "sed", "gsed", "awk", "gawk", "mawk", "nawk", "perl", "ruby", "python", "python3", "bash", "sh", "zsh", "dash", "ksh") then change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true)
      else change(drop_writes | .fetched = true) end
    elif $name == "\u0001" then if $w[0] | text | contains("/") then change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true) else change(drop_writes | .wrote = union(.wrote; ["*"]) | .index = ["*"] | .ign_index = ["*"] | .fetched = true) end
    else change(drop_writes | .wrote = union(.wrote; ["*"]) | .fetched = true) end;

def call($c; $stmt):
  ($c.Args // []) as $a
  | inner([$a, $c.Assigns])
  | if .now == null then settled(null)
    else .now as $now
    | ([$c.Assigns[]?.Name.Value | select(relocates)]) as $names
    | .visited["\($c.Pos.Offset)"] = true
    | if $a == [] then
        change(.env = union(.env; $names))
        | ([$c.Assigns[]? | select((.Value.Parts // []) | length == 1) | .Name.Value as $n | .Value.Parts[0] | if .Type == "DblQuoted" and ((.Parts // []) | length == 1) then .Parts[0] else . end
            | select(.Type == "CmdSubst" and (.Stmts | length) == 1 and .Stmts[0].Cmd.Type? == "CallExpr") | {n: $n, o: $c.Pos.Offset, w: .Stmts[0].Cmd.Args}
            | select((.w[0] | base_name) == "git") | .g = (.w | git_call($now)) | select(.g.sub == "write-tree")
            | select(.o as $o | .n as $n | any($file | .. | objects | select(.Type? == "ParamExp" and .Param.Value == $n); .Pos.Offset > $o))][0]) as $t
        | if $t != null and $names == [] and (.now.env == []) and ($t.g.elsewhere | not) and any(.now.added[]; .at == $t.g.at) then change(save("all"; $t.g.at; "tree")) else . end
        | ([$c.Assigns[]? | select((.Value.Parts // []) | length == 1) | .Name.Value as $n | select(set_once($n) != null) | .Value.Parts[0] | if .Type == "DblQuoted" and ((.Parts // []) | length) == 1 then .Parts[0] else . end
            | select(.Type == "CmdSubst" and (.Stmts | length) == 1 and .Stmts[0].Cmd.Type? == "CallExpr" and ((.Stmts[0] | .Background or .Negated) | not) and ((.Stmts[0].Cmd.Assigns // []) | length) == 0)
            | .Stmts[0].Cmd.Args | select(length > 0 and (.[0] | base_name) == "mktemp" and any(.[1:][]; text | test("^(-[A-Za-z]*d|--directory)$"))) | $values["${\($n)}"] // empty | .[]
            | if absolute then lexical elif $now.d == null then empty else ($now.d[] + "/" + . | lexical) end]) as $mk
        | if $mk != [] and .fn.mktemp == null then .no = .now | .ok = (.now | .made = union(.made; $mk)) | meet else . end
      else
        ($a | unwrapped($now)) as $w
        | ($w[0] // {Parts: []} | program($now)) as $name
        | (if $name == "git" then ($w | git_call($now)) else {at: $now.d, elsewhere: ($now.env != [] or $name == "\u0001"), keys: []} end) as $g
        | ask_words($w[:1])
        | .events += [$now + {k: ($c | key), at: (if ($name | IN("git", "bash", "sh", "zsh", "dash", "ksh")) and ($a | stays_in_folder($w)) and .fn[$name] == null then $g.at else null end), d: $now.d, elsewhere: ($g.elsewhere or $names != []), keys: $g.keys}]
        | if .fn[$name] != null then change(.env = union(.env; $names)) else . end
        | settled(.now) | run($c + {Redirs: $stmt.Redirs, Reloc: ($g.elsewhere or $names != [] or ($a | stays_in_folder($w) | not))}; $a)
        | (union(.open_out; .exec_out)) as $out
        | if ($out | length) > 0 then
            (.ok |= (if . == null then null else drop_writes | .wrote = union(.wrote; $out) end))
            | (.no |= (if . == null then null else drop_writes | .wrote = union(.wrote; $out) end))
            | meet
          else . end end end;

def pipeline($c): if $c.Type? == "BinaryCmd" and ($c.Op | IN("|", "|&")) then pipeline($c.X.Cmd) + [$c.Y] else [{Cmd: $c}] end;
def keeps_whole_names: (.[0] | base_name) as $name | [.[1:][] | text] as $w | [$w[] | select(startswith("-") | not)] as $o
  | if $name == "grep" then all($w[]; (startswith("-") | not) or test("^-([vxEFiqsw]+|e)$")) and ($o | length) == ([1, ([$w[] | select(. == "-e")] | length)] | max) and all($o[]; test("[A-Za-z0-9_]{2}"))
    elif $name | IN("head", "tail") then all($w[]; test("^(-n|-?[0-9]+)$"))
    else ($name | IN("sort", "uniq")) and all($w[]; . == "-u") end;
def listed_names($c): pipeline($c) as $p | ($p[0].Cmd.Args // []) as $g
  | ($g[0] // {} | base_name) == "git" and ($g | git_call({d: [], env: []}) as $x | ($x.sub == "diff" and ($x.args | has_option("--name-only"; "")) and ($x.args | (has_option("--cached"; "") or has_option("--staged"; "") or has_option("--relative"; "")) | not)) or $x.sub == "ls-files")
  and all($p[1:][]; .Cmd.Type? == "CallExpr" and (.Cmd.Args | keeps_whole_names) and all(.Redirs[]?; .Op | IN(">", ">|", ">&")))
  and any($p[1:][]; .Cmd.Args[0] | base_name == "grep");
def written($s): .now as $now
  | reduce ($s.Redirs[]? | select(file_write_redir)) as $r (.;
      ask_words([$r.Word]) | ($r | redir_paths($now)) as $p
      | change(drop_patch($p)
        | reduce $p[] as $x (.; .lists[$x] = "other" | if $x | test("/\\.git(/|$)") then .env = union(.env; ["?"]) else . end)));
def written_after($s): .now as $now
  | (if $s.Cmd.Type? == "CallExpr" then ((($s.Cmd.Args // []) | unwrapped($now)) as $uw | if ($uw[0] // {} | base_name) == "git" then ($uw | git_call($now)).sub else "" end) else "" end) as $gsub
  | reduce ($s.Redirs[]? | select(file_write_redir)) as $r (.;
      ($r | redir_paths($now)) as $p
      | if $gsub == "diff" then .
        else (.ok |= (if . == null then null else drop_writes | if $gsub | IN("show", "cat-file") then . else .wrote = union(.wrote; $p) end end))
          | (.no |= (if . == null then null else drop_writes | if $gsub | IN("show", "cat-file") then . else .wrote = union(.wrote; $p) end end))
          | meet end);

def cmd($c; $s):
  ($c.Type? // "") as $t
  | if $t == "" then settled(.now)
    elif $t == "CallExpr" then call($c; $s)
    elif $t == "Block" then .ok = .now | .no = null | stmts($c.Stmts)
    elif $t == "Subshell" then isolated(settled(.now) | stmts($c.Stmts))
    elif $t == "BinaryCmd" and $c.Op == "&&" then stmt($c.X) | .no as $no | .now = .ok | stmt($c.Y) | .no = join($no; .no) | meet
    elif $t == "BinaryCmd" and $c.Op == "||" then stmt($c.X) | .ok as $ok | .now = .no | stmt($c.Y) | .ok = join($ok; .ok) | meet
    elif $t == "BinaryCmd" then .now as $s0
      | ([($c.Y | .. | objects | select(has("Redirs")) | .Redirs[]? | select(file_write_redir) | redir_paths($s0)[]),
          (if any($c.Y | .. | objects | select(.Type? == "CallExpr"); (.Args[0] // {} | base_name) | IN("tee", "dd", "sponge", "sed", "gsed", "awk", "gawk", "mawk", "nawk", "perl", "ruby", "python", "python3", "bash", "sh", "zsh", "dash", "ksh")) then "*" else empty end)] | unique) as $pw
      | .open_out as $poo
      | isolated((if ($pw | length) > 0 then change(drop_writes | .wrote = union(.wrote; $pw)) | .open_out = union(.open_out; $pw) else . end) | stmt($c.X)) | .open_out = $poo | .now as $x | stmt($c.Y) | .now = join($x; .now)
      | (if listed_names($c) then (.now as $now | pipeline($c)[-1].Redirs // [] | map(select(.Op | IN(">", ">|")) | .Word | paths($now)) | if length == 1 then .[0] else null end) as $f | if .now != null and $f != null and ($f | length) == 1 then .now.lists[$f[0]] = "names" else . end else . end)
      | settled(.now)
    elif $t == "IfClause" then
      (if ($c.Cond // []) == [] then settled(.now) | .no = null else stmts($c.Cond) end) | .no as $no | .now = .ok | stmts($c.Then) | .now as $then
      | .now = $no | (if $c.Else == null then . else cmd($c.Else + {Type: "IfClause"}; {}) end) | .now = join($then; .now) | settled(.now)
    elif $t == "WhileClause" then .breaks as $b | .breaks = null | again(stmts($c.Cond) | stmts($c.Do) | .now = join(.now; .breaks)) | .breaks = $b
    elif $t == "ForClause" then inner($c.Loop) | .breaks as $b | .breaks = null | again(stmts($c.Do) | .now = join(.now; .breaks)) | .breaks = $b
    elif $t == "CaseClause" then inner([$c.Word, [$c.Items[]?.Patterns]]) | .now as $e
      | reduce $c.Items[]? as $i ({s: ., out: $e}; .out as $out | .s |= (.now = join($e; $out) | stmts($i.Stmts)) | .out = join($out; .s.now)) | .out as $o | .s | settled($o)
    elif $t == "FuncDecl" then .fn[$c.Name.Value] = $c.Body | settled(.now)
    elif $t == "TimeClause" then if $c.Stmt == null then settled(.now) else stmt($c.Stmt) end
    elif $t == "DeclClause" then inner($c.Args)
      | ([$c.Args[]? | select(.Name != null) | .Name.Value | select(relocates)]
          + (if any($c.Args[]?; .Naked and .Name == null and (.Value | static | not)) then ["?"] else [] end)) as $names
      | change(.env = union(.env; $names))
    elif $t | IN("TestClause", "ArithmCmd", "LetClause") then inner($c) | settled(.now)
    else change(.d = null | .index = ["*"] | .ign_index = ["*"]) end;

  inner($s.Redirs) | written($s)
  | (.now as $now | [$s.Redirs[]? | select(file_write_redir) | redir_paths($now)[]] | unique) as $wpaths
  | .open_out as $oo
  | (if ($s.Cmd.Type? // "") != "CallExpr" and ($wpaths | length) > 0 then
       change(drop_writes | .wrote = union(.wrote; $wpaths)) | .open_out = union(.open_out; $wpaths)
     else . end)
  | (if $s.Background or $s.Coprocess then .now as $before | isolated(cmd($s.Cmd; $s)) | written_after($s)
       | change(.saved = $before.saved | .added = [] | .made = $before.made | .fresh = $before.fresh)
     else cmd($s.Cmd; $s) | written_after($s) | if $s.Negated then .ok as $ok | .ok = .no | .no = $ok else . end end)
  | .open_out = (if ($s.Cmd.Type? // "") != "CallExpr" and ($wpaths | length) > 0 then $oo else .open_out end);

{now: $start, ok: null, no: null, exits_ok: null, exits_no: null, returns: null, breaks: null, open_out: [], exec_out: [], fn: {}, pos: null, depth: 0, n: 0, events: [], visited: {}, ask: {values: {}, folders: {}}}
| reduce $file.Stmts[]? as $s (.; stmt($s))
| .visited as $visited
| {
    events: (.events | unique),
    unread: [$file | .. | objects | select(.Type? == "CallExpr" and (.Args // []) != []) | select($visited["\(.Pos.Offset)"] | not) | key],
    blind: any($file | .. | objects | select(.Type? == "CallExpr"); unreadable_beside_git),
    values: (.ask.values | keys_unsorted),
    folders: (.ask.folders | keys_unsorted),
    writers: [$file | .. | objects | select(.Type? == "CallExpr") | .Args // [] | select(length > 0 and (.[0] | base_name | IN("cat", "head", "tail", "wc", "grep", "ls", "test", "[", "echo", "printf") | not)) | . as $a | range(1; length) | select(($a[. - 1] | text) != "--pathspec-from-file") | $a[.] | text | select(startswith("--pathspec-from-file=") | not)],
    commits: ([$assigns[].Name.Value // empty] | unique | map(. as $n | set_once($n) | select(. != null) | .Parts | if length == 1 and .[0].Type == "DblQuoted" then .[0].Parts // [] else . end
      | select(length == 1 and .[0].Type == "CmdSubst" and (.[0].Stmts | length) == 1 and .[0].Stmts[0].Cmd.Type? == "CallExpr") | .[0].Stmts[0].Cmd.Args
      | select((.[0] | base_name) == "git" and all(.[]; static)) | {key: $n, value: [.[] | text]}) | from_entries)
  } | tojson, "\u0000"
