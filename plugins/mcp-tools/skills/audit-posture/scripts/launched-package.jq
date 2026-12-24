def parse_args($pkgflags; $vals; $bools; $strict):
  def go($p):
    if length == 0 then $p
    else .[0] as $t
    | if IN($t; $pkgflags[]) then (.[1] as $v | .[2:] | go($v))
      elif any($pkgflags[]; . as $f | $t | startswith($f + "=")) then (($t | sub("^[^=]*="; "")) as $v | .[1:] | go($v))
      elif IN($t; $vals[]) then (.[2:] | go($p))
      elif $t == "--" or IN($t; $bools[]) then (.[1:] | go($p))
      elif ($t | test("^--[^=]+=")) and ($t | sub("=.*$"; "") | IN($vals[])) then (.[1:] | go($p))
      elif ($t | test("^-[A-Za-z].")) and any($vals[]; test("^-[A-Za-z]$") and (. as $v | $t | startswith($v)))
        then (.[1:] | go($p))
      elif ($t | startswith("-")) then
        (if $strict and $p == null then unparsed_mark
         elif ($t | test("^--[^=]+=")) or ((.[1] // "-") | startswith("-")) then (.[1:] | go($p))
         elif $p != null then $p
         else unparsed_mark end)
      else ($p // $t) end
    end;
  go(null);
def npm_pkg:
  parse_args(["-p", "--package"];
    ["--registry", "--cache", "--userconfig", "-c", "--call", "-w", "--workspace", "--node-options", "--script-shell"];
    ["-y", "--yes", "-q", "--quiet", "--no-install", "--prefer-offline", "--prefer-online", "--ignore-existing",
     "--silent", "--no", "--offline", "--workspaces", "--include-workspace-root"]; true);
def py_pkg:
  parse_args(["--from"];
    ["--with", "--python", "-p", "--index-url", "-i", "--extra-index-url", "--index", "--default-index",
     "--with-requirements", "--with-editable", "-w", "--find-links", "-f", "--constraints", "-c", "--overrides",
     "--cache-dir", "--directory", "--project", "--config-file", "--prerelease", "--resolution"];
    ["--isolated", "--offline", "--no-cache", "-n", "-q", "--quiet", "-v", "--verbose", "--refresh",
     "--no-progress", "--native-tls", "--no-config", "--no-python-downloads", "--managed-python",
     "--no-managed-python"]; true);
def pipx_pkg:
  parse_args(["--spec"];
    ["--python", "--index-url", "--pip-args", "--suffix"];
    ["--verbose", "--quiet", "--no-cache", "--include-deps", "--system-site-packages", "-v", "-q"]; true);
def img_of:
  parse_args([];
    ["-e", "--env", "--env-file", "-v", "--volume", "--mount", "--name", "--network", "-p", "--publish",
     "-w", "--workdir", "-u", "--user", "--entrypoint", "-l", "--label", "--label-file", "--platform", "--pull",
     "--add-host", "--device", "--cap-add", "--cap-drop", "--log-opt", "--log-driver", "--memory", "-m",
     "--memory-swap", "--memory-reservation", "--cpus", "--cpu-shares", "-c", "--cpuset-cpus", "--tmpfs",
     "--security-opt", "--ulimit", "--restart", "--hostname", "-h", "--ipc", "--pid", "--gpus", "--runtime",
     "--shm-size", "--dns", "--expose", "--health-cmd", "--group-add", "--stop-signal", "--stop-timeout",
     "--network-alias", "--cidfile", "--userns", "--uts", "--cgroupns", "--mac-address", "--ip", "--ip6",
     "--link", "--volumes-from", "--isolation", "--storage-opt", "--sysctl", "--attach", "-a",
     "--detach-keys", "--pids-limit", "--oom-score-adj", "--blkio-weight"];
    ["-i", "-t", "-d", "-it", "-ti", "-itd", "-dit", "--rm", "--init", "--privileged", "--read-only",
     "--interactive", "--tty", "--detach", "-P", "--publish-all", "--no-healthcheck", "--oom-kill-disable",
     "-q", "--quiet"]; false);
def no_package($launcher; $pin): {launcher: $launcher, package: "-", pin: $pin, publisher: "-"};
def pkgrow($l; $spec; allow):
  if $spec == null or $spec == "" then no_package($l; "not-a-package")
  elif ($spec | length) > 4096 then no_package($l; "unparsed")
  else ($spec | allow) as $k
  | if $k == null then no_package($l; "unparsed")
    else {launcher: $l, package: $k.package, pin: $k.pin, publisher: $k.pub} end
  end;
def py_index_url:
  . as $a
  | [range(0; length) as $i | $a[$i] as $t
     | if IN($t; "--index-url", "-i", "--index", "--extra-index-url", "--default-index") then ($a[$i + 1] // empty)
       elif ($t | test("^--(index-url|index|extra-index-url|default-index)=")) then ($t | sub("^[^=]*="; ""))
       elif $t == "--pip-args" or ($t | startswith("--pip-args=")) then
         ((if $t == "--pip-args" then ($a[$i + 1] // "") else ($t | sub("^--pip-args="; "")) end)
          | (capture("(^|[[:space:]])(--index-url|--extra-index-url|--index|-i)[= ]+(?<u>[^[:space:]]+)") | .u) // empty)
       else empty end
     | if test("^[A-Za-z0-9_.-]+=") then sub("^[^=]*="; "") else . end]
  | first;
def with_index($args):
  ($args | py_index_url) as $u
  | if $u == null or .package == "-" then .
    else . + {publisher: (($u | url_parts(""; "https?"; "[?#].*")) as $m
                          | if $m == null then "-" else "index:" + $m.host end)} end;
def stdio_row:
  . as $t
  | (($t[0] // "") | lc_base) as $b
  | ($t[1] // "") as $a1
  | if ($t[0] // "") == unparsed_mark then no_package("local"; "unparsed")
    elif $b == "npx" then pkgrow("npx"; $t[1:] | npm_pkg; npm_spec)
    elif $b == "npm" and ($a1 == "exec" or $a1 == "x") then pkgrow("npm-exec"; $t[2:] | npm_pkg; npm_spec)
    elif $b == "pnpm" and $a1 == "dlx" then pkgrow("pnpm-dlx"; $t[2:] | npm_pkg; npm_spec)
    elif $b == "pnpx" then pkgrow("pnpx"; $t[1:] | npm_pkg; npm_spec)
    elif $b == "yarn" and $a1 == "dlx" then pkgrow("yarn-dlx"; $t[2:] | npm_pkg; npm_spec)
    elif $b == "bunx" then pkgrow("bunx"; $t[1:] | npm_pkg; npm_spec)
    elif $b == "bun" and $a1 == "x" then pkgrow("bunx"; $t[2:] | npm_pkg; npm_spec)
    elif $b == "uvx" then pkgrow("uvx"; $t[1:] | py_pkg; py_spec) | with_index($t[1:])
    elif $b == "uv" and $a1 == "tool" and ($t[2] // "") == "run" then
      pkgrow("uv-tool-run"; $t[3:] | py_pkg; py_spec) | with_index($t[3:])
    elif $b == "pipx" and $a1 == "run" then pkgrow("pipx"; $t[2:] | pipx_pkg; py_spec) | with_index($t[2:])
    elif IN($b; "docker", "podman", "nerdctl") then
      pkgrow($b; ($t[1:] | (indices("run") | first) as $i | if $i == null then null else .[$i + 1:] | img_of end);
        img_spec)
    else
      ($t[1:] | map(shell_split[] | lc_base) | any(.[]; IN(.; runners[]))) as $wrapped
      | (($t[0] // "") | basename_of) as $n
      | if $n == "" then {launcher: "local", package: "-", pin: "not-a-package", publisher: "local"}
        elif ($n | test("^[A-Za-z0-9._+-]+$") | not) then no_package("local"; "unparsed")
        elif $wrapped then {launcher: "local", package: "-", pin: "wrapped", publisher: "local"}
        else {launcher: "local", package: $n, pin: "not-a-package", publisher: "local"} end
    end;
def classify:
  (.cfg | if type == "object" then . else {} end) as $c
  | (if $c.type == null then (if ($c.url | type) == "string" then "http" else "stdio" end)
     elif $c.type == "streamable-http" then "http"
     elif IN($c.type; "stdio", "http", "sse", "sdk") then $c.type
     else "unknown" end) as $transport
  | if $transport == "unknown" then
      no_package("-"; "unparsed")
    elif $transport == "sdk" then
      no_package("sdk"; "n/a")
    elif $transport != "stdio" then
      ((if ($c.url | type) == "string" then $c.url else "" end) | url_parts(""; "https?"; "[?#].*")) as $m
      | if $m == null then no_package("remote"; "unparsed")
        else {launcher: "remote", package: ($m.scheme + $m.host + $m.port), pin: "n/a",
              publisher: $m.host} end
    else
      ($c.command // "") as $cmd0
      | ($c.args // []) as $args
      | ($cmd0 | if type == "string" then sub("^[[:space:]]+"; "") | sub("[[:space:]]+$"; "") else "" end) as $cmd
      | if ($cmd | test("[[:cntrl:]]")) or ($cmd | basename_of | test("[[:space:]]")) or ($cmd | contains("=")) then
          no_package("local"; "unparsed")
        elif ($cmd0 | type) != "string" or ($args | type) != "array" or ($args | length) > 256
          or any($args[]; type != "string") then
          no_package([$cmd] | stdio_row | .launcher; "unparsed")
        else ([$cmd] + $args) | unwrap | stdio_row
        end
    end
  | . + {transport: $transport, sandboxed: (if $transport == "stdio" then "no" else "n/a" end)};
