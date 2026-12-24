def fail($m): error({bcd: $m});
def oneline: explode | map(if . < 32 or . == 127 then 63 else . end) | implode;
def line($what):
  if type == "string" and length > 0 and (explode | all(. >= 32 and . != 127)) then .
  else fail("\($what) is not a non-empty one-line string") end;
def list($what):
  if type != "array" then fail("\($what) is not an array")
  else range(length) as $i | .[$i] | line("\($what)[\($i)]") end;
def object($what): if type == "object" then . else fail("\($what) is not an object") end;
def only($what; $allowed):
  object($what)
  | if (keys - $allowed) != [] then fail("\($what) has an unknown key, \((keys - $allowed)[0])") else . end;
def optional($key; f): if has($key) then .[$key] | f else empty end;
def absolute($os):
  if $os == "windows"
  then test("^[A-Za-z]:[\\\\/]+[^\\\\/]") or (test("^/[^/]") and (test("^/[A-Za-z][\\\\/]*$") | not))
  else test("^/[^/]") end;
def domain($d; $os; $owner_roots):
  if ($d | test("\\A[A-Za-z0-9_.-]+\\z")) | not
  then fail("a domain name holds a character other than a letter, digit, dot, underscore or hyphen")
  else . end
  | only("domains.\($d)"; ["roots", "owners", "identity_markers", "gh_config_dir", "az_config_dir"])
  | if has("roots") | not then fail("domains.\($d) has no roots") else . end
  | [optional("owners"; list("domains.\($d).owners"))] as $owners
  | [optional("gh_config_dir"; line("domains.\($d).gh_config_dir"))] as $gh
  | [optional("az_config_dir"; line("domains.\($d).az_config_dir"))] as $az
  | [optional("identity_markers"; list("domains.\($d).identity_markers"))] as $markers
  | [.roots | only("domains.\($d).roots"; ["linux", "macos", "windows"])
      | to_entries[] | .key as $o | .value
      | list("domains.\($d).roots.\($o)")
      | if absolute($o) then select($o == $os)
        else fail("domains.\($d).roots.\($o) holds a path that is not absolute below a filesystem root") end] as $roots
  | ($roots[] | {kind: "root", d: $d, v: .}), ($markers[] | {kind: "marker", d: $d, v: .}),
    ($gh[] | {kind: "gh", d: $d, v: .}), ($az[] | {kind: "az", d: $d, v: .}),
    ($owners[] as $o | $owner_roots[] | {kind: "owner", d: $d, v: "\(sub("[\\\\/]+$"; ""))/\($o)"});
def owner_roots($os; $home):
  [optional("owner_roots"; only("owner_roots"; ["linux", "macos", "windows"])
      | to_entries[] | .key as $o | .value
      | list("owner_roots.\($o)")
      | if absolute($o) then select($o == $os)
        else fail("owner_roots.\($o) holds a path that is not absolute below a filesystem root") end)] as $given
  | if .owner_roots[$os]? != null then $given
    elif $home == "" then []
    else ["\($home)/src/github.com", "\($home)/worktrees/github.com"] end;
def fold($os):
  gsub("[\\\\/]+"; "/") | sub("(?<=.)/$"; "")
  | if $os == "windows" then ascii_downcase | sub("^/(cygdrive/|mnt/)?(?<d>[a-z])(?=/|$)"; "\(.d):")
    else sub("^/(cygdrive|mnt)/(?<d>[A-Za-z])(?=/|$)"; "\(.d | ascii_downcase):")
      | sub("^(?<d>[A-Z]):"; "\(.d | ascii_downcase):") end;
def shared($names; $paths; $os):
  if type != "array" then fail("shared_exceptions is not an array") else . end
  | range(length) as $i | .[$i] | "shared_exceptions[\($i)]" as $w
  | if type == "string" then line($w) | {kind: "legacy", d: "", v: "\($i)"}
    else only($w; ["path", "from", "to"])
    | if (has("path") and has("from") and has("to")) | not then fail("\($w) needs path, from and to") else . end
    | (.path | line("\($w).path")) as $p
    | (.to | line("\($w).to")) as $to
    | [.from | list("\($w).from")] as $from
    | if any($names[]; . == $to) | not then fail("\($w).to names no domain of the map")
      elif $from == [] then fail("\($w).from is empty")
      elif any($from[]; . as $f | any($names[]; . == $f) | not) then fail("\($w).from names no domain of the map")
      elif any($from[]; . == $to) then fail("\($w).from holds its to")
      elif ($p | fold($os)) as $q
        | [$paths[] | (.v | fold($os)) as $r | select($q == $r or ($q | startswith($r + "/"))) | {d, n: ($r | length)}]
        | max_by(.n) | .d == $to
      then {kind: "shared", d: "\($to)\t\($from | join(" "))", v: $p}
      else {kind: "outside", d: $to, v: "\($i)"} end
    end;
def compile($os; $home):
  only("the map"; ["domains", "owner_roots", "identity_files", "shared_exceptions", "messages"])
  | if has("domains") | not then fail("the map has no domains") else . end
  | [optional("identity_files"; list("identity_files"))] as $files
  | [optional("messages"; object("messages") | to_entries[] | .key as $k | .value | line("messages.\($k)"))] as $messages
  | owner_roots($os; $home) as $owner_roots
  | (.domains | object("domains") | [to_entries[] | .key as $d | .value | domain($d; $os; $owner_roots)]) as $records
  | ($records | map(select(.kind == "root" or .kind == "owner"))) as $paths
  | (.domains | keys) as $names
  | [optional("shared_exceptions"; shared($names; $paths; $os))] as $shared
  | $records
  | map(select(.kind != "root" and .kind != "owner"))
    + [$files[] | {kind: "idfile", d: "", v: .}]
    + ($shared | map(select(.kind != "shared")))
    + ($paths + ($shared | map(select(.kind == "shared")))
      | sort_by(.v | gsub("[\\\\/]+"; "/") | sub("/$"; "") | sub("^/(cygdrive|mnt)/"; "/") | length) | reverse)
  | map("\(.kind)\t\(.d)\t\(.v)");
(try [fromjson] catch null) as $doc
| if $doc == null then ["invalid\tit is not valid JSON"]
  else try ($doc[0] | compile($os; $home))
    catch (if type == "object" and has("bcd") then ["invalid\t" + (.bcd | oneline | .[0:300])]
      else ["invalid\tit cannot be read"] end)
  end
| .[]
