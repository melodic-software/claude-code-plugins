def oneline: type == "string" and length > 0 and (explode | all(. >= 32 and . != 127));
def oskey:
  if test("^Darwin") then "macos"
  elif test("^(MINGW|MSYS|CYGWIN)") then "windows"
  else "linux" end;
def absolute($os):
  if $os == "windows"
  then test("^[A-Za-z]:[\\\\/]+[^\\\\/]") or (test("^/[^/]") and (test("^/[A-Za-z][\\\\/]*$") | not))
  else test("^/[^/]") end;
def base: sub("[\\\\/]+$"; "") | split("/") | last | split("\\") | last
  | gsub("[^A-Za-z0-9_.-]"; "-") | if . == "" then "domain" else . end;
def fresh($taken):
  . as $b
  | if $taken[$b] then first(range(2; infinite) | "\($b)-\(.)" | select($taken[.] | not)) else $b end;
def fold($os):
  gsub("[\\\\/]+"; "/") | sub("(?<=.)/$"; "")
  | if $os == "windows" then ascii_downcase | sub("^/(cygdrive/|mnt/)?(?<d>[a-z])(?=/|$)"; "\(.d):")
    else sub("^/(cygdrive|mnt)/(?<d>[A-Za-z])(?=/|$)"; "\(.d | ascii_downcase):")
      | sub("^(?<d>[A-Z]):"; "\(.d | ascii_downcase):") end;
def innermost($paths; $os):
  fold($os) as $q
  | [$paths[] | (.v | fold($os)) as $r | select($q == $r or ($q | startswith($r + "/"))) | {d, n: ($r | length)}]
  | max_by(.n) | .d;
($ARGS.positional | [range(0; length; 3) as $i | {k: .[$i][1:], n: .[$i + 1][1:], v: .[$i + 2][1:]}]) as $extra
| (try fromjson catch null) as $doc
| if ($doc | type) != "object" then {refused: ["the profile is not a JSON object"]}
  elif ($doc.domains | type) != "object" then {refused: ["the profile has no domains object"]}
  else
    ([$doc | .machine? | .facts? // [] | .[]? | objects | select(.key == "os" and (.value | oneline)) | .value][0]) as $osval
    | if $osval == null then {refused: ["the profile records no os fact, so the roots have no os key"]}
      else ($osval | oskey) as $os
      | [$doc.domains | to_entries[] | .key as $tree | .value
          | if ($tree | oneline | not) then {note: "skipped a tree that is not a one-line string"}
            elif ($tree | test("[*?\\[]")) then {note: "skipped tree \($tree): it holds a wildcard"}
            elif ($tree | absolute($os) | not) then {note: "skipped tree \($tree): it is not absolute below a filesystem root"}
            else {tree: $tree, base: ($tree | base), gh: ((.identity? | .gh_config_dir? | objects) // {})} end] as $rows
      | [$rows[] | .note // empty] as $notes
      | (reduce ($rows[] | select(has("tree"))) as $r ({taken: {}, out: []};
          .taken as $t | ($r.base | fresh($t)) as $n | .taken[$n] = true | .out += [$r + {name: $n}])
        | .out) as $kept
      | ($kept | map(.name)) as $names
      | ([$extra[] | select(.k == "owner-root") | .v]) as $owner_roots
      | ([$extra[] | select(.k != "shared-exception" and .k != "owner-root" and (.n | IN($names[]) | not))
          | "--\(.k) names domain \(.n), which the profile does not yield; its domains are \($names | join(", "))"]
        + [$extra[] | select(.v | oneline | not) | "a --\(.k) value is not a non-empty one-line string"]
        + [$owner_roots[] | select(oneline and (absolute($os) | not)) | "--owner-root \(.) is not absolute below a filesystem root"]
        + [$extra[] | select(.k == "shared-exception") | .n as $n | .v as $p | ($n | split(":")) as $s
            | if ($s | length) != 2 or $s[0] == "" or $s[1] == "" then "--shared-exception takes FROM[,FROM...]:TO=PATH, not \($n)=\($p)"
              else ($s[0] | split(",")) as $from | $s[1] as $to
              | [$from[], $to | select(IN($names[]) | not)] as $unknown
              | if $unknown != [] then "--shared-exception names domain \($unknown[0]), which the profile does not yield; its domains are \($names | join(", "))"
                elif ($to | IN($from[])) then "--shared-exception \($n): FROM lists TO"
                elif ($p | oneline) and ($p | innermost([$kept[] | {d: .name, v: .tree}]
                    + [$extra[] | select(.k == "owner") | .n as $d | .v as $o
                        | (if $owner_roots != [] then $owner_roots[]
                           else $home | select(. != "") | "\(.)/src/github.com", "\(.)/worktrees/github.com" end)
                        | {d: $d, v: "\(sub("[\\\\/]+$"; ""))/\($o)"}]; $os) != $to)
                then "--shared-exception \($n): \($p) is not the tree of domain \($to), below it, or below one of its owner directories, outside every domain nested there"
                else empty end
              end]) as $bad
      | def given($k; $n): [$extra[] | select(.k == $k and .n == $n) | .v];
        def opt(f): if length > 0 then f else {} end;
        def ghset: .gh.verdict == "set" and (.gh.value | oneline);
        if ($kept | length) == 0 then {refused: (["no identity domain in the profile has an absolute tree with no wildcard"] + $bad), notes: $notes}
        elif ($bad | length) > 0 then {refused: $bad, notes: $notes}
        else
          ($kept | map(
              .name as $n
              | {key: $n, value: (
                  {roots: {($os): [.tree]}}
                  + (given("owner"; $n) | opt({owners: .}))
                  + (given("marker"; $n) | opt({identity_markers: .}))
                  + (if ghset then {gh_config_dir: .gh.value} else {} end)
                  + (given("az-config-dir"; $n) | opt({az_config_dir: last})))})
            | from_entries) as $domains
          | ([$extra[] | select(.k == "shared-exception") | (.n | split(":")) as $s
                | {path: .v, from: ($s[0] | split(",")), to: $s[1]}]
              | opt({shared_exceptions: .})) as $shared
          | {map: ({domains: $domains}
               + (if $owner_roots != [] then {owner_roots: {($os): $owner_roots}} else {} end)
               + $shared),
             notes: ($notes
               + [$kept[] | select(ghset | not)
                   | "domain \(.name): gh_config_dir left out; the profile records it \(.gh.verdict // "nowhere")"]
               + [$kept[] | "domain \(.name) is tree \(.tree)"]
               + [$kept[] | .name as $n
                   | [["owner", "owners"], ["marker", "identity_markers"], ["az-config-dir", "az_config_dir"]]
                   | map(select(given(.[0]; $n) | length == 0) | .[1])
                   | select(length > 0)
                   | "domain \($n): \(join(", ")) not in the profile and not supplied, so left out"]
               + (if $shared == {} then ["shared_exceptions were not supplied, so they are left out"] else [] end))}
        end
      end
  end
