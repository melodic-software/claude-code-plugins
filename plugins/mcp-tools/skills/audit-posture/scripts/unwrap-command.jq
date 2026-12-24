def SQ: [39] | implode;
def DQ: "\"";
def unparsed_mark: "\u0000unparsed";
def runners: ["npx", "npm", "pnpm", "pnpx", "yarn", "bunx", "bun", "uvx", "uv", "pipx", "docker", "podman", "nerdctl"];
def basename_of: gsub("\\\\"; "/") | (split("/") | last) // "";
def lc_base: basename_of | ascii_downcase | sub("\\.(cmd|exe)$"; "");
def is_assign: test("^[A-Za-z_][A-Za-z0-9_]*=([^=]|$)");
def shell_split: [splits("[ \t\r\n]+")] | map(select(length > 0));
def odd_programs: ["exec", "eval", "set", "export", "source", ".", "command", "builtin", "unset", "alias",
  "declare", "typeset", "local", "readonly", "let", "time", "nohup", "sudo", "doas", "xargs", "call",
  "start", "cd", "trap", "shift", "read", "test", "[", "true", "false", ":"];
def program_ok:
  (startswith("-") | not) and (contains("=") | not) and (lc_base | IN(odd_programs[]) | not)
  and ((lc_base | IN(runners[])) or (basename_of | test("^[A-Za-z0-9._+-]+$")));
def VALUE_CHARS: "[A-Za-z0-9._/:+~@,-]";
def posix_prefix: "^[A-Za-z_][A-Za-z0-9_]*=" + VALUE_CHARS + "*[ \t]+";
def pwsh_prefix: "^\\$env:[A-Za-z_][A-Za-z0-9_]*=" + SQ + "(" + VALUE_CHARS + "| )*" + SQ + ";[ \t]*";
def cmd_prefix: "^set[ \t]+[A-Za-z_][A-Za-z0-9_]*=" + VALUE_CHARS + "*[ \t]?&&[ \t]*";
def drop_prefix($re; $flags): sub($re; ""; $flags) as $n | if $n == . then . else ($n | drop_prefix($re; $flags)) end;
# PowerShell expression mode: https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing#expression-mode
def wrap_tokens($kind):
  if length > 4096 or contains("\\") or test("[^ -~\t]") then [unparsed_mark]
  else sub("^[ \t]+"; "")
  | (if $kind == "pwsh" then drop_prefix(pwsh_prefix; "i")
     elif $kind == "cmd" then drop_prefix(cmd_prefix; "i")
     else drop_prefix(posix_prefix; "") end)
  | if (test("^[A-Za-z0-9 \t._/@:=+~,-]*$") | not) then [unparsed_mark]
    else [splits("[ \t]+")] | map(select(length > 0))
    | if length > 0 and (.[0] | program_ok)
         and ($kind != "pwsh" or (.[0] | test("^[A-Za-z./][^+]*$"))) then . else [unparsed_mark] end
    end
  end;
def shell_c_string:
  if length == 0 then null
  elif (.[0] | test("^-[A-Za-z]*c$")) then (.[1] // null)
  elif (.[0] | startswith("-")) then (.[1:] | shell_c_string)
  else null end;
def env_program: if length == 0 then . elif (.[0] | program_ok) then . else [unparsed_mark] end;
def env_after_assign:
  if length == 0 then .
  elif (.[0] | is_assign) then (.[1:] | env_after_assign)
  else env_program end;
def env_rest:
  if length == 0 then .
  elif (.[0] | is_assign) then (.[1:] | env_after_assign)
  elif IN(.[0]; "-u", "--unset", "-C", "--chdir", "-P", "-a", "--argv0") then (.[2:] | env_rest)
  elif (.[0] | test("^--(unset|chdir|argv0)=")) then (.[1:] | env_rest)
  elif IN(.[0]; "-S", "--split-string") then (((.[1] // "") | wrap_tokens("sh")) + .[2:])
  elif (.[0] | startswith("--split-string=")) then ((.[0] | sub("^--split-string="; "") | wrap_tokens("sh")) + .[1:])
  elif IN(.[0]; "-i", "--ignore-environment", "-0", "--null", "-v", "--debug", "-", "--") then (.[1:] | env_rest)
  elif (.[0] | startswith("-")) then [unparsed_mark]
  else env_program end;
def cmd_rest:
  if length == 0 then null
  elif (.[0] | ascii_downcase | IN(.; "/c", "/k")) then (.[1:] | join(" "))
  elif (.[0] | ascii_downcase | IN(.; "/d", "/s", "/q", "/v:off")) then (.[1:] | cmd_rest)
  else unparsed_mark end;
def pwsh_rest:
  if length == 0 then null
  elif (.[0] | ascii_downcase | IN(.; "-command", "-c")) then (.[1:] | join(" "))
  elif (.[0] | ascii_downcase | IN(.; "-noprofile", "-noninteractive", "-nologo")) then (.[1:] | pwsh_rest)
  elif (.[0] | ascii_downcase) == "-executionpolicy" and ((.[1] // "") | test("^[A-Za-z]+$")) then (.[2:] | pwsh_rest)
  else unparsed_mark end;
def unwrap:
  if length == 0 or .[0] == unparsed_mark then .
  else (.[0] | lc_base) as $b
  | .[1:] as $a
  | if IN($b; "cmd", "pwsh", "powershell") then
      (($a | if $b == "cmd" then cmd_rest else pwsh_rest end) as $r
       | if $r == null then .
         elif $r == unparsed_mark then [unparsed_mark]
         else ($r | wrap_tokens(if $b == "cmd" then "cmd" else "pwsh" end) | unwrap) end)
    elif IN($b; "bash", "sh", "zsh", "dash", "ash", "ksh") then
      (($a | shell_c_string) as $s | if $s == null then . else ($s | wrap_tokens("sh") | unwrap) end)
    elif $b == "env" then ($a | env_rest | unwrap)
    else . end
  end;
