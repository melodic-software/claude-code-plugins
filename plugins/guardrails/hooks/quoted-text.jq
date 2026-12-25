def hole: "\u0001";
def text:
  [.Parts[]? |
    if .Type == "Lit" then (.Value | gsub("(?s)\\\\(?<c>.)|[*?{\\[]"; .c // hole))
    elif .Type == "SglQuoted" then (if .Dollar then hole else .Value // "" end)
    elif .Type == "DblQuoted" then
      (.Parts[]? | if .Type == "Lit" then (.Value | gsub("\\\\(?<c>[\"\\\\$`\n])"; "\(.c)")) else hole end)
    else hole end] | join("");
def literal: contains(hole) | not;
def tail: split(hole) | last // "";
def base: split("/") | last // "";
def kind: base | ascii_downcase | sub("\\.exe$"; "");
def quoted: any(.Parts[]?; .Type == "SglQuoted" or .Type == "DblQuoted" or (.Type == "Lit" and (.Value | contains("\\"))));
def is_stmt: (has("Cmd") or has("Redirs")) and (has("Type") | not);
def is_heredoc: .Op == "<<" or .Op == "<<-";
def on_stdin: (.N.Value // "0") == "0";

def is_shell: IN("bash", "sh", "zsh", "dash", "ksh", "mksh", "ash", "yash", "csh", "tcsh", "rbash", "fish", "busybox", "eval");
def is_launcher: IN("sudo", "doas", "env", "timeout", "nice", "ionice", "nohup", "setsid", "stdbuf", "time", "command", "builtin", "exec");
def is_python: test("^(python|pypy)[0-9.]*$");
def is_node: IN("node", "nodejs");
def is_reader: IN("cat", "tee", "wc", "grep", "egrep", "fgrep", "rg", "head", "tail", "sort", "uniq", "jq", "yq", "cut", "tr", "column", "nl", "tac", "fold", "fmt", "md5sum", "sha1sum", "sha256sum", "shasum");
def takes_text: IN("gh", "git", "curl", "pbcopy", "xclip");
def only_reads: is_reader or IN("git", "gh", "ls", "stat", "file", "test", "[", "diff", "cmp", "echo", "printf", "mkdir", "touch", "less", "find", "which", "type", "du", "date", "rm", "rmdir", "cd");
def runs_program: IN("perl", "ruby", "php", "lua", "osascript", "tclsh");
def runs_local_text: IN("make", "just", "su", "runuser", "chroot", "script", "tmux", "screen", "flock", "watch", "awk", "gawk", "mawk", "nawk", "sed", "gsed", "expect", "m4", "pwsh", "powershell", "sqlite3", "psql");
def runs_remote_text: IN("ssh", "docker", "podman", "kubectl");
def copies: IN("cp", "mv", "ln", "install", "rsync");

def env_split_words:
  [splits("([[:space:]]|\\\\[tnvfr_])+") | select(. != "") | gsub("^['\"]|['\"]$"; "")];
def launcher_valued($k):
  if $k == "env" then test("^(-[uC]|--(unset|chdir))$")
  elif $k | IN("sudo", "doas") then test("^-[ugCDhprtTU]$|^--(user|group|close-from|chdir|host|prompt|role|type|other-user)$")
  elif $k == "timeout" then test("^(-[ks]|--(kill-after|signal))$")
  elif $k == "nice" then test("^(-n|--adjustment)$")
  elif $k == "ionice" then test("^-[cnpPu]$|^--(class|classdata|pid|pgid|uid)$")
  elif $k == "stdbuf" then test("^(-[ioe]|--(input|output|error))$")
  elif $k == "exec" then . == "-a"
  else false end;
def past_launcher:
  (.[0] // "" | kind) as $k
  | if ($k | is_launcher) then
      .[1:]
      | until(length == 0
          or .[0] == "--"
          or ($k == "env" and (.[0] | test("^-[a-z0]*S|^--split-string(=|$)")))
          or (.[0] | test("^(-|[0-9.]+[smhd]?$|[A-Za-z_][A-Za-z0-9_]*=)") | not);
          if (.[0] | launcher_valued($k)) then .[2:] else .[1:] end)
      | if .[0] == "--" then .[1:] | past_launcher
        elif $k == "env" and length > 0 and (.[0] | test("^-[a-z0]*S|^--split-string(=|$)")) then
          (if (.[0] | test("^--split-string=")) then
             ((.[0] | sub("^--split-string="; "")) | env_split_words) + .[1:]
           elif (.[0] | test("^-[a-z0]*S.+")) then
             ((.[0] | sub("^-[a-z0]*S"; "")) | env_split_words) + .[1:]
           else
             ((.[1] // "") | env_split_words) + .[2:]
           end)
          | until(length == 0 or .[0] == "--" or (.[0] | test("^(-|[A-Za-z_][A-Za-z0-9_]*=)") | not);
              if (.[0] | launcher_valued("env")) then .[2:] else .[1:] end)
          | if .[0] == "--" then .[1:] else . end
          | past_launcher
        else past_launcher end
    else . end;
def words: [(.Args // [])[] | text] | past_launcher;
def shell_at:
  if (.[0] // "" | IN("source", ".", "trap", "crontab", "at", "batch")) then 0 else map(kind | is_shell) | index(true) end;
def runs_shell: shell_at != null;

def risk:
  base as $n
  | if test("(^|/)(\\.git|\\.githooks|\\.husky|init\\.d|profile\\.d|cron[a-z.]*|autostart|LaunchAgents|LaunchDaemons)/")
      or ($n | test("^\\.(profile|bashrc|bash_profile|bash_login|bash_logout|bash_aliases|zshrc|zshenv|zprofile|zlogin|zlogout|kshrc|xprofile|xinitrc|xsession|envrc|gitconfig)$"))
    then 3
    elif ($n | test("\\.(sh|bash|zsh|ksh|fish|bats|command|pl|rb|php|lua)$")
        or (test("\\.") | not) and (IN("Dockerfile", "Containerfile", "LICENSE", "README", "CHANGELOG", "CODEOWNERS") | not))
    then 2
    else 0 end;

def config:
  test("\\.github/(workflows|actions)/")
  or (base | test("^(package|tasks|settings(\\.local)?)\\.json$|\\.(service|timer|plist|desktop|mk)$|^(Makefile|makefile|crontab.*)$|lefthook|^\\.pre-commit"));

def names($n):
  if literal or (tail | contains("/")) then
    ($n | gsub("(?<c>[^A-Za-z0-9_])"; "\\\(.c)")) as $e
    | tail | test("(^|[^A-Za-z0-9_.-])" + $e + "($|[^A-Za-z0-9_-])")
  else tail as $t | $n | endswith($t) end;
def stem_lead: split(hole) | .[-2] // "" | base;
def mentions($n):
  if literal then names($n)
  else stem_lead as $s | (tail != "" and names($n)) or ($s != "" and ($n | startswith($s))) end;
def mentions_or_var($n):
  mentions($n) or ((literal | not) and tail == "" and stem_lead == "");
def mentions_var_arg($n):
  mentions_or_var($n) or ((literal | not) and test("(^|[@=/:])" + hole));

def sinks($to):
  if type == "array" then .[] | sinks($to)
  elif type != "object" then empty
  elif is_stmt then
    ([(.Redirs // [])[] | select(((.N.Value // "1") == "1") and (.Op | startswith(">") or startswith("&>")))] | last) as $out
    | (if $out == null then $to elif $out.Op == ">&" then [{lost: true}] else [{file: ($out.Word | text)}] end) as $to
    | {stmt: ., to: $to}, (.Cmd | sinks($to)), (.Redirs | sinks([{lost: true}]))
  elif .Type == "BinaryCmd" and (.Op | startswith("|") and . != "||") then
    (.Y | sinks($to)), (.Y as $y | .X | sinks([{pipe: $y}] + $to))
  elif .Type == "CallExpr" then
    (.Assigns | sinks([{name: true}])), (words as $w | .Args | sinks([{word: $w}] + $to))
  elif .Type == "DeclClause" then .Args | sinks([{name: true}])
  elif .Type == "FuncDecl" or .Type == "ProcSubst" then .[] | sinks([{lost: true}])
  else .[] | sinks($to) end;

def first_operand($valued; $code):
  .[1:] | until(length == 0 or .[0] == "-" or (.[0] | startswith("-") | not) or (.[0] | test($code));
    if (.[0] | test($valued)) then .[2:] else .[1:] end) | .[0] // "-";
def from_runner:
  if (.[0] // "" | kind | IN("uv", "uvx", "poetry", "pipenv", "pdm", "hatch", "rye", "mise", "npm", "npx", "pnpm", "yarn", "bun", "bunx", "deno")) then
    (map(kind | is_python or is_node) | index(true)) as $i | if $i then .[$i:] else . end
  else . end;
def language: .[0] // "" | kind | if is_python then "py" elif is_node then "js" else null end;
def program:
  if language == "py" then first_operand("^-[BbdEhiIOPqRsSuVvx]*[WX]$|^--check-hash-based-pycs$"; "^-[BbdEhiIOPqRsSuVvx]*[cm]")
  elif language == "js" then first_operand("^(-r|-C|--(require|import|loader|experimental-loader|conditions|input-type|env-file|title))$"; "^(-e|-p|-pe|-ep|--eval|--print)")
  else "" end;
def reads_program: program | IN("-", "/dev/stdin", "/dev/fd/0", "/proc/self/fd/0");
def file_language: ascii_downcase | if test("\\.pyw?$") then "py" elif test("\\.[cm]?[jt]sx?$") then "js" else null end;
def stem: sub("\\.(pyw?|[cm]?[jt]sx?)$"; ""; "i");
def py_mod:
  from_runner
  | if language == "py" then
      .[1:] | until(length == 0 or (.[0] | test("^-[BbdEhiIOPqRsSuVvx]*m")) or (.[0] | startswith("-") | not);
        if (.[0] | test("^-[BbdEhiIOPqRsSuVvx]*[WX]$|^--check-hash-based-pycs$")) then .[2:] else .[1:] end)
      | if length > 0 and (.[0] | test("^-[BbdEhiIOPqRsSuVvx]*m")) then
          (.[0] | sub("^-[BbdEhiIOPqRsSuVvx]*m"; "")) as $r | if $r != "" then $r else .[1] // "" end
        else null end
    else null end;
def mod_matches($n):
  . != null and (
    ($n | stem | ascii_downcase) as $s
    | ($s | IN("__init__", "__main__"))
      or (. == hole)
      or (split(".") | any(ascii_downcase == $s))
  );
def git_message:
  .[1:] | until(.[0] != "-C"; .[2:])
  | (.[0] | IN("commit", "tag", "notes"))
    and ((. as $a | [range(length) | select($a[.] == "--" or $a[.] == "--file=-" or ($a[.] | IN("-F", "--file")) and $a[. + 1] == "-") | $a[.]] | .[0]) // "--") != "--";
def git_execs:
  (.[0] // "" | kind) == "git"
  and (. as $a
    | any($a[1:][]; test("^(-c|-x|--exec(=|$)|alias\\.)"))
      or any(range(1; ($a | length) - 1); ($a[.] == "bisect" and $a[. + 1] == "run") or ($a[.] == "submodule" and $a[. + 1] == "foreach")));
def git_sub:
  .[1:] | until(length == 0 or (.[0] | startswith("-") | not);
    if (.[0] | IN("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--super-prefix", "--config-env")) then .[2:] else .[1:] end)
  | .[0] // "";
def git_inert: (git_execs | not) and (git_sub | IN("add", "commit", "diff", "status", "log"));
def writer_flag:
  (.k == "yq" and any(.w[1:][]; test("^-[^-]*[if]|^--in-?place(=|$)|^--from-file(=|$)")))
  or (.k == "jq" and any(.w[1:][]; test("^-[^-]*f|^--from-file(=|$)")))
  or (.k == "sort" and any(.w[1:][]; test("^-[^-]*o|^--output(=|$)|^--compress-program(=|$)")))
  or (.k == "uniq" and ([.w[1:][] | select(startswith("-") and . != "-" | not)] | length) >= 2)
  or (.k == "rg" and any(.w[1:][]; test("^--pre(=|$)")));
def raw_text: [.. | objects | select(.Type? == "Lit" or .Type? == "SglQuoted") | .Value // ""] | join("");
def is_prog_call: (.w | from_runner | language != null) or (.k | runs_program) or (.k | runs_local_text) or (.k | IN("bun", "deno"));
def inline_code:
  (.w | from_runner) as $w
  | if ($w | language) == "py" then
      [range(1; $w | length) | select($w[.] | test("^-[BbdEhiIOPqRsSuVvx]*c"))
        | ($w[.] | sub("^-[BbdEhiIOPqRsSuVvx]*c"; "")) as $r | if $r != "" then $r else $w[. + 1] // empty end]
    elif ($w | language) == "js" then
      [range(1; $w | length) | select($w[.] | test("^(-e|-p|-pe|-ep|--eval|--print)"))
        | if ($w[.] | test("^--(eval|print)=")) then ($w[.] | sub("^--(eval|print)="; "")) else $w[. + 1] // empty end]
    elif (.k | runs_program) then
      [range(1; .w | length) | select(.w[.] | test("^-[A-Za-z]*e")) | .w[. + 1] // empty]
    else [] end;
def exec_env_re:
  "PATH|BASH_ENV|ENV|ZDOTDIR|CDPATH|PROMPT_COMMAND|PS4|FPATH|BASH_FUNC_[^[:space:]'\"=]*|PYTHONSTARTUP|PYTHONPATH|NODE_OPTIONS|NODE_PATH|PERL5OPT|PERL5LIB|RUBYOPT|RUBYLIB|LD_PRELOAD|DYLD_INSERT_LIBRARIES|GIT_(SSH|SSH_COMMAND|EDITOR|SEQUENCE_EDITOR|PAGER|EXEC_PATH|EXTERNAL_DIFF|ASKPASS|CONFIG_[^[:space:]'\"=]*)|MAKEFLAGS|GNUMAKEFLAGS";
def exec_env_name:
  test("^(" + exec_env_re + ")$");
def env_words:
  if test("^--split-string=") then sub("^--split-string="; "") | env_split_words
  elif test("^-[a-z0]*S.+") then sub("^-[a-z0]*S"; "") | env_split_words
  else env_split_words end;
def gh_text: .[1] | IN("pr", "issue", "api", "release", "gist", "label", "run", "workflow", "repo", "search", "project");

[.. | objects] as $all
| [sinks([]) | .cmd = .stmt.Cmd | .w = (if .cmd.Type? == "CallExpr" then .cmd | words else [] end) | .k = (.w[0] // "" | kind)] as $calls
| if ($calls | length) > 128 then empty else
any($calls[]; is_prog_call) as $has_prog
| [$calls[] | select(is_prog_call)
    | ((.stmt.Redirs // [])[] | select(is_heredoc) | .Hdoc // empty | raw_text),
      ((.stmt.Redirs // [])[] | select(.Op == "<<<") | .Word | raw_text),
      (inline_code[])] as $prog_text
| [$all[] | select(.Type? == "FuncDecl") | .Name.Value] as $functions
| [$all[] | select(.Name?.Value? != null and .Value?.Parts? != null)] as $assigned
| [$all[] | select(.Type? == "WordIter") | .Items[]?] as $loop_items
| [$calls[] | .stmt.Redirs[]? | select(.Op == "<") | .Word | text] as $read_files
| [$calls[] as $r | $r.w as $w
    | if ($w | length) == 0 then empty
      elif $r.k == "chmod" then $w[1:][] | select(tail != "")
      elif $w | git_execs then hole
      elif $r.k == "find" and any($w[1:][]; IN("-exec", "-execdir", "-ok", "-okdir")) then hole
      elif $r.k | IN("xargs", "parallel") then hole
      elif ($w | runs_shell) and ($r.k | only_reads | not) or $r.k == "find" and ($w | runs_shell) then
        ($w | shell_at) as $i
        | [$w[$i + 1:][] | select(test("^[-+]") | not)] as $o
        | if $r.k | IN("xargs", "find", "parallel") then hole
          elif ($o | length) > 0 then $o[0], ($o[1:][] | select(literal))
          elif any($r.stmt.Redirs[]?; is_heredoc or .Op == "<<<") then
            if any($r.stmt.Redirs[]?; (.Op == "<<<" and (.Word | text | literal | not))
                or (is_heredoc and (.Word | quoted | not) and ((.Hdoc // null) == null or (.Hdoc | text | literal | not))))
            then hole else empty end
          else [$r.stmt.Redirs[]? | select(.Op == "<") | .Word | text] | .[0] // hole end
      elif $w[0] | contains("/") then $w[0]
      elif $w[0] | literal | not then ($w[1:][] | select(tail != "")), (if ($w | length) == 1 then hole else empty end)
      else empty end
    | if (literal | not) and test("[[:space:]\\]}]") then hole else . end] as $run
| any($run[]; . == hole) as $runs_unknown
| any($calls[]; .k | IN("alias", "hash", "enable")) as $renamed
| ($renamed
    or any($assigned[]; .Name.Value | exec_env_name)
    or any($calls[]; any((.cmd.Args // [])[]; text | kind == "env")
        and any((.cmd.Args // [])[] | text;
            any(env_words[]; test("^[A-Za-z_][A-Za-z0-9_]*=") and (split("=")[0] | exec_env_name))))) as $rebound
| any($calls[]; .k == "" and any(.stmt.Redirs[]?; .Op | startswith(">")) and any(.cmd.Args[]?; text | kind == "exec")) as $moved
| ($rebound or $moved or ($run | length) > 0
    or any($calls[]; (.k | copies) and any(.w[1:][]; kind | is_python or is_node))) as $doubtful
| def runs($n): any($run[]; names($n)) or any($calls[]; .w[0] == $n) or $runs_unknown and (any($assigned[]; .Value | text | mentions($n)) or any($loop_items[]; text | mentions($n)));
  def used($n):
    $has_prog
    or any($calls[];
        ((.k | IN("echo", "printf")) | not) as $reads_arg
        | ((.k | only_reads | not) or (.k | IN("gh", "curl")) or (.k == "git" and (.w | git_inert | not)) or writer_flag or any(.to[]; .file or .word or .name or .pipe or .lost))
          and any(.w[1:][]; if $reads_arg then mentions_var_arg($n) else mentions($n) end))
    or any($read_files[]; mentions_var_arg($n))
    or any($assigned[]; .Value | text | mentions($n))
    or any($loop_items[]; text | mentions($n));
  def reads_in($n):
    ((.k | IN("echo", "printf")) | not) as $reads_arg
    | ((.k | only_reads | not) or (.k | IN("gh", "curl")) or (.k == "git" and (.w | git_inert | not)) or writer_flag or any(.to[]; .file or .word or .name or .pipe or .lost)) as $wild
    | any(.w[1:][]; if $wild and $reads_arg then mentions_var_arg($n) else mentions($n) end)
      or any(.stmt.Redirs[]?; .Op == "<" and (.Word | text | mentions_var_arg($n)));
  def imports_file($n):
    ($n | file_language) as $fl
    | $fl != null
      and (.w | from_runner | language) == $fl
      and (($n | stem) as $s
        | ($s | ascii_downcase | IN("__init__", "__main__", "index"))
          or (.w | py_mod | mod_matches($n))
          or any(.w[]; mentions($s)));
  def pipe_to($n): [$calls[] | select(reads_in($n)) | .to[] | .pipe // empty] as $ps | $calls[] | select(.stmt as $st | any($ps[]; . == $st));
  def written($f):
    ($f | tail) as $t | ($t | base) as $n
    | if $f == "/dev/null" then 0
      elif $f == "" or ($f | test("^/(dev/(?!shm/)|proc/)")) then 4
      elif $n == "" then (if $runs_unknown then 3 else 2 end)
      else
        ([($t | risk), (if $renamed or runs($n) then 3 else 0 end),
          ([$calls[] | select(((.k | copies) or writer_flag or .k != "tee" and any(.to[]; .file // "/dev/null" | . != "/dev/null")) and reads_in($n))
            | if ($run | length) > 0 then 3 else 2, (.w[1:][], (.to[] | .file // empty) | risk) end] | max // 0),
          (if any($calls[]; (.w | from_runner | language != null and (reads_program | not)) and any(.stmt.Redirs[]?; .Op == "<" and (.Word | text | mentions($n))))
              or any(pipe_to($n); .w | from_runner | language != null and (reads_program | not)) then 4
            elif any($calls[]; ((.k | runs_program) or (.k | runs_local_text)) and reads_in($n)
                or .k == "make" and ($n | IN("Makefile", "makefile", "GNUmakefile"))
                or .k == "just" and ($n | IN("justfile", "Justfile", ".justfile")))
              or any(pipe_to($n); (.k | runs_program) or (.k | runs_local_text) or writer_flag or (.w | git_execs)
                or (.k == "git" and (.w | git_message | not)) or (.k == "gh" and (.w | gh_text | not)))
              or any($prog_text[]; contains($n) or test("(^|[^A-Za-z0-9_$.])(system|popen|subprocess|exec|spawn|child_process|eval|bash|sh)([^A-Za-z0-9_$]|$)")) then 3
            elif any($calls[]; (.k | runs_remote_text) and reads_in($n)) or any(pipe_to($n); .k | runs_remote_text) then 2
            else 0 end)] | max) as $l
        | ([$calls[] | (.w | from_runner) as $w
              | select(($w | program | . != "-" and mentions($n))
                  or (($w | reads_program) and any(.stmt.Redirs[]?; .Op == "<" and (.Word | text | mentions($n)))))
              | $w | language]
            + [$calls[] | select(imports_file($n)) | .w | from_runner | language]
            + [pipe_to($n) | .w | from_runner | select(reads_program) | language]
            + [$calls[] | select((.k == "find" and any(.w[1:][]; IN("-exec", "-execdir", "-ok", "-okdir"))) or (.k | IN("xargs", "parallel")))
                | .w[1:][] | kind | if is_python then "py" elif is_node then "js" else empty end]
          | map(select(. != null)) | unique) as $ps
        | if ($ps | length) > 1 then 4
          else ($ps[0] // ($n | file_language)) as $p
          | if $l == 0 and $p != null and (any($calls[]; ((.k | only_reads | not) and reads_in($n)) or imports_file($n)) or any(pipe_to($n); .w | from_runner | reads_program)) then $p + "f"
            elif $l < 4 and $l > 0 and $p != null and (runs($n) or any($calls[]; ((.k | only_reads | not) and reads_in($n)) or imports_file($n)) or any(pipe_to($n); .w | from_runner | reads_program)) then $p + "2"
            elif $l < 3 and ($t | config) then "k"
            elif $l > 0 then $l
            elif ($f | literal | not) or used($n) then 1
            else 0 end
          end
      end;
  def worst: max_by(if type == "number" then . else 2.5 end);
  def flow($to):
    def reads($y): [flow($y.to), (select($y.k == "tee") | $y.w[1:][] | select(startswith("-") | not) | written(.))] | worst;
    $to[0] as $s
    | if $s == null then (if $moved then 3 else 1 end)
      elif $s.lost then (if ($run | length) > 0 then 3 else 2 end)
      elif $s.name then (if $runs_unknown then 3 else 1 end)
      elif $s.file then written($s.file)
      elif $s.word then
        ($s.word[0] // "" | kind) as $k
        | if $rebound or ($s.word | runs_shell) or ($s.word | git_execs) then 4
          elif $k == "git" then (if ($s.word[1:] | until(.[0] != "-C"; .[2:]) | .[0] | IN("commit", "tag", "notes")) then 1 else 4 end)
          elif $k == "gh" then (if $s.word | gh_text then 1 else 4 end)
          elif $k | takes_text then 1
          elif $k | IN("echo", "printf") then flow($to[1:])
          elif $s.word | language then ($s.word | language) + "f"
          else 4 end
      else
        ([$calls[] | select(.stmt == $s.pipe)] | .[0]) as $y
        | if $rebound or ($y.k as $k | any($functions[]; . == $k) or ($y.w | runs_shell) or ($y.w | git_execs)) then 4
          elif $y.k | is_reader then (if $y | writer_flag then 4 else reads($y) end)
          elif $y.k == "git" then (if $y.w | git_message then 1 else 4 end)
          elif $y.k == "gh" then (if $y.w | gh_text then 1 else 4 end)
          elif $y.k | takes_text then 1
          elif $y.w | from_runner | language then (if $y.w | from_runner | reads_program then ($y.w | from_runner | language) + "f" else 4 end)
          else 4 end
      end;
  [$calls[] as $r | $r.stmt.Redirs[]? | select(is_heredoc)
    | ($r.w | from_runner) as $w
    | {o: .OpPos.Offset, c:
        (if .Word | quoted | not then 4
         elif $rebound or ($r.w | length) == 0 or any($functions[]; . == $r.k) then 4
         elif on_stdin | not then 4
         elif $r.k == "tee" then [flow($r.to), ($r.w[1:][] | select(startswith("-") | not) | written(.))] | worst
         elif $r.k | is_reader then (if $r | writer_flag then 4 else flow($r.to) end)
         elif $r.k | IN("read", "mapfile", "readarray") then flow([{name: true}])
         elif ($r.k | takes_text) and ($r.to[0].pipe // {} | [sinks([])] | any(.stmt.Cmd | select(.Type? == "CallExpr") | words | runs_shell)) then 4
         elif $r.k == "gh" then (if $r.w | gh_text then 1 else 4 end)
         elif $r.k == "git" then (if ($r.w | git_execs) then 4 elif $r.w | git_message then 1 else 4 end)
         elif $r.k == "curl" then 1
         elif $r.k | takes_text then 2
         elif $w | reads_program then
           if $r.w != $w then
             if $doubtful or (flow($r.to) | . != 0 and . != 1) then 4 else ($w | language) + "f" end
           else ($w | language) + (if $doubtful or (flow($r.to) | . != 0 and . != 1) then "x" else "" end) end
         elif $w | language then 4
         else 4 end | if type == "number" then ["d", "t0", "t1", "t2", "s"][.] else . end)}]
| sort_by(.o) | map("\(.o) \(.c)") | .[]
end
