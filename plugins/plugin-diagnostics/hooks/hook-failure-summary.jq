def whole_words($max):
  if length > $max then .[:$max] | sub("[^[:space:]]*$"; "...") else . end;
def stale:
  ((.stderr // "") | sub("[\\r\\n]+$"; "")) as $e
  | (.command // "") as $c
  | if .exitCode != 127 or ($e | test(": line [0-9]+: ")) then false
    else ([$e | capture("^(?:Failed with non-blocking status code: )?(?:bash|sh|/[^:\\n]*/(?:bash|sh)): (?<p>[^\\n]+): No such file or directory$")?
           | .p | split("/") | last | split("\\") | last] | first) as $b
      | if $b == null or $b == "" then false
        elif ($c | test("\\$\\{CLAUDE_PLUGIN_ROOT\\}|\\.(sh|bash|mjs|cjs|js|py|ps1)\\b")) # portability-ok: jq Oniguruma regex, not GNU grep or sed
        then ($c | [splits("[\\s\"'/\\\\]+")] | any(. == $b)) # portability-ok: jq Oniguruma regex, not GNU grep or sed
        else true end
    end;
[
  split("\n")[] | fromjson?
  | select(.type? == "attachment") | .attachment
  | select(.type? == "hook_non_blocking_error")
  | {hookName: (.hookName // "unknown"),
     command: (.command // ""),
     exitCode: (.exitCode // null),
     class: (if ((.stderr // "")
                 | test("execvpe|execve\\(|exec format error|executing hook command: Executable not found in \\$PATH"; "i"))
             then "launch"
             elif stale then "stale"
             elif (.exitCode == 126 or .exitCode == 127) then "ambiguous"
             else "completed" end),
     stderr: (.stderr // "")}
]
| group_by(.hookName + "	" + .command[0:120])
| map({hookName: .[0].hookName, command: (.[0].command | whole_words(4096)),
       count: length,
       launchCount: (map(select(.class == "launch")) | length),
       staleCount: (map(select(.class == "stale")) | length),
       ambiguousCount: (map(select(.class == "ambiguous")) | length),
       completedCount: (map(select(.class == "completed")) | length),
       exitCode: last.exitCode, stderr: (last.stderr | whole_words(4096))})
