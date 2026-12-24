def clean: tostring | gsub("[[:cntrl:]]"; "");
def rank: {managed: 5, "managed-settings": 4, local: 3, project: 2, user: 1}[.] // 0;
def overridable: IN(.; "user", "local", "project", "file");
def opt_out: IN(.; "user", "local", "file", "managed-settings");
def secret_name:
  test("^(sk-|sk_|ghp_|gho_|ghs_|ghu_|github_pat_|xox[abprs]-|akia|asia|aiza|glpat-|eyj)"; "i")
  or test("[A-Za-z0-9_-]{32,}")
  or test("^[A-Za-z0-9_-]+([.][A-Za-z0-9_-]+){2,}$");
def shown_name:
  if test("^[A-Za-z0-9._ -]{1,64}$") and (secret_name | not) and vf then . else "redacted-name(\(length))" end;
def withhold:
  if (.package != "-" and (.package | vf | not))
     or ((.publisher | IN("-", "local", "unscoped", "pypi", "library") | not) and (.publisher | vf | not))
  then . + {package: "-", pin: "unparsed", publisher: "-"} else . end;
# Default-ignorable code points, plus DEL, C1 and the line separators: https://www.unicode.org/Public/UCD/latest/ucd/DerivedCoreProperties.txt
def invisible_re:
  [[127, 159], [173, 173], [847, 847], [1564, 1564], [4447, 4448], [6068, 6069], [6155, 6159],
   [8203, 8207], [8232, 8238], [8288, 8303], [12644, 12644], [65024, 65039], [65279, 65279],
   [65440, 65440], [65520, 65528], [113824, 113827], [119155, 119162], [917504, 921599]]
  | map(([.[0]] | implode) + "-" + ([.[1]] | implode))
  | "[[:cntrl:]" + join("") + "]";
def ms_valid:
  if (.cfg | type) != "object" then false
  else (.name | test("^[A-Za-z0-9_-]+$"))
    and IN(.cfg.type; "http", "sse", "streamable-http")
    and (any((.cfg | .. | strings), (.cfg | .. | objects | keys[]); test(invisible_re)) | not)
    and ((.cfg.url | type) == "string")
    and ((.cfg.url // "") | tostring | startswith("https://"))
    and (any(.cfg | keys[]; IN(.; "command", "args", "env", "headersHelper")) | not)
    and (any(.cfg | .. | strings; contains("${")) | not)
  end;
def is_sdk: (.cfg | if type == "object" then .type else null end) == "sdk";
def approved: . as $n | $meta.enableAll or any($meta.enabledJson[]; . == $n);

[
  ([.[] | select(.scope != "managed-settings")]
   + (reduce (.[] | select(.scope == "managed-settings")) as $r ({}; .[$r.name] = $r) | [.[]]))
  | map(. + {rejected: (.scope == "managed-settings" and (ms_valid | not))}) as $rows
  | $rows[]
  | . as $r
  | ($r.scope | rank) as $rk
  | (if $r.scope == "file" then null
     else [$rows[] | select((.rejected | not) and .name == $r.name and (.scope | rank) > $rk)] | max_by(.scope | rank)
     end) as $w
  | (if $r.rejected then "rejected-by-client"
     elif ($r | is_sdk) then "skipped-by-client"
     elif $managed and ($r.scope | overridable) then "suppressed-by-managed"
     elif ($r.scope | opt_out) and any($meta.disabled[]; . == $r.name) then "disabled"
     elif $r.scope == "project" and any($meta.disabledJson[]; . == $r.name) then "disabled"
     elif $w != null then
       (if $w.scope == "project" and ($w.name | approved | not) and (any($meta.disabledJson[]; . == $w.name) | not)
        then "shadowed-by:project-if-approved" else "shadowed-by:" + $w.scope end)
     elif $r.scope == "project" and ($r.name | approved | not) then "approval-unknown"
     else "yes" end) as $effective
  | ($r | classify | withhold) as $k
  | (if $r.scope == "managed-settings" then "organization"
     elif $r.scope == "managed" then "managed-mcp.json"
     else "-" end) as $provided_by
  | [$r.scope, ($r.name | shown_name), $effective, $k.transport, $k.launcher, $k.package, $k.pin, $k.publisher, $k.sandboxed, $provided_by]
  | map(clean)
]
| sort_by(.[0], .[1])
| .[]
| @tsv
