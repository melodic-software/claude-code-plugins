# Backslash in a URL authority: https://url.spec.whatwg.org/#authority-state
def url_parts($prefix; $schemes; $tail):
  if contains("\\") then null else
  (capture("^(?<s>" + $prefix + "(" + $schemes + ")://)([^/?#@]*@)?(?<h>[A-Za-z0-9.-]+|\\[[0-9A-Fa-f:.]+\\])(?<p>:[0-9]+)?(?<path>/[A-Za-z0-9._~/+-]*)?(?<c>" + $tail + ")?$")
   | {scheme: .s, host: .h, port: (.p // ""), path: (.path // ""), commit: (.c // "")}) // null
  end;
def url_spec:
  url_parts("(git\\+)?"; "https?|ssh|git"; "#[0-9a-f]{40}") as $m
  | if $m == null then null
    else ($m.path | split("/") | map(select(length > 0))) as $segs
    | ($m.scheme + $m.host + $m.port) as $origin
    | if ($m.scheme | test("^https?://$")) and ($m.path | test("\\.(tgz|tar\\.gz)$")) then
        {package: ($origin + (if ($segs | length) > 1 then "/.../" else "/" end) + ($segs | last)), pub: $m.host,
         pin: (if $m.host == "registry.npmjs.org" and ($m.path | test("-[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?\\.tgz$"))
               then "exact" else "tarball" end)}
      else {package: ($origin + ($segs[:2] | map("/" + .) | join("")) + $m.commit), pub: $m.host,
            pin: (if $m.commit != "" then "git-commit" else "git-ref" end)} end
    end;
def path_spec:
  if test("^(\\./|\\.\\./|~/|/|file:(\\./|\\.\\./|/)?)[A-Za-z0-9._~/+-]*$")
  then {package: ., pin: "local-path", pub: "local"} else null end;
def gh_spec:
  ((capture("^(github:)?(?<o>[A-Za-z0-9._-]+)/[A-Za-z0-9._-]+(?<c>#[0-9a-f]{40})?$")) // null) as $m
  | if $m == null then null
    else {package: ., pin: (if $m.c != null then "git-commit" else "git-ref" end), pub: ("github:" + $m.o)} end;
def ref_spec: path_spec // url_spec // gh_spec;
def NPM_NAME: "(@[a-z0-9][a-z0-9._~-]*/)?[a-z0-9][a-z0-9._~-]*";
def NPM_VER: "[A-Za-z0-9._+~^*<>=|-]*";
def npm_ver:
  if . == "" then "floating-unversioned"
  elif test("^v?[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$") then "exact"
  elif test("[\\^~*<>=| ]") or test("(^|\\.)[xX](\\.|$)") or test("^v?[0-9]+(\\.[0-9]+)?$") then "floating-range"
  else "floating-tag" end;
def npm_plain:
  capture("^(?<n>" + NPM_NAME + ")(@(?<v>.*))?$") as $c
  | {pin: (($c.v // "") | npm_ver), pub: (if startswith("@") then (split("/") | .[0]) else "unscoped" end)};
def npm_spec:
  . as $s
  | if test("^" + NPM_NAME + "(@" + NPM_VER + ")?$") then {package: $s} + npm_plain
    elif test("^" + NPM_NAME + "@npm:" + NPM_NAME + "(@" + NPM_VER + ")?$") then
      {package: $s} + (sub("^" + NPM_NAME + "@npm:"; "") | npm_plain)
    elif ref_spec != null then ref_spec
    else
      ((capture("^(?<n>" + NPM_NAME + ")@(?<u>.+)$")) // null) as $c
      | if $c == null then null
        else ($c.u | url_spec) as $k | if $k == null then null else $k + {package: ($c.n + "@" + $k.package)} end end
    end;
def PY_NAME: "[A-Za-z0-9._-]+(\\[[A-Za-z0-9._,-]+\\])?";
def py_pin:
  gsub("\\[[^\\]]*\\]"; "") as $s
  | if ($s | contains("@")) then
      (($s | sub("^[^@]*@"; "")) | if test("^[0-9][0-9A-Za-z.+!-]*$") then "exact" else "floating-tag" end)
    elif ($s | test("===?")) and ($s | test("[<>!~*,]") | not) then "exact"
    elif ($s | test("[<>!~=*,]")) then "floating-range"
    else "floating-unversioned" end;
def py_spec:
  . as $s
  | if test("^" + PY_NAME + "((==|===|>=|<=|~=|!=|<|>|@)[A-Za-z0-9.*+!_-]+(,(==|>=|<=|~=|!=|<|>)[A-Za-z0-9.*+!_-]+)*)?$")
    then {package: $s, pin: py_pin, pub: "pypi"}
    elif ref_spec != null then ref_spec
    else
      ((capture("^(?<n>" + PY_NAME + ") *@ *(?<u>.+)$")) // null) as $c
      | if $c == null then null
        else ($c.u | url_spec) as $k | if $k == null then null else $k + {package: ($c.n + " @ " + $k.package)} end end
    end;
def img_spec:
  if test("^([a-z0-9.-]+(:[0-9]+)?/)?[a-z0-9._-]+(/[a-z0-9._-]+)*(:[A-Za-z0-9._-]{1,128})?(@sha256:[0-9a-f]{64})?$") then
    (sub("@.*$"; "") | split("/")) as $p
    | {package: .,
       pub: (if ($p | length) <= 1 then "library" else ($p[:-1] | join("/")) end),
       pin: (if test("@sha256:") then "digest"
             elif ($p | last | contains(":")) then
               (if ($p | last | split(":") | .[1]) == "latest" then "floating-tag" else "mutable-tag" end)
             else "floating-unversioned" end)}
  else null end;
