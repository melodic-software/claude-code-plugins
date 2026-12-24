. as $jobs
| def titled($id): $id | split("-") | map(if . == "ci" then "CI" else (.[:1] | ascii_upcase) + .[1:] end) | join(" ");
def job($n): ($n | split(" / ")) as $p
  | first($jobs[] | select(.name == "\(titled($p[0])) / \(titled($p[1]))")) // first($jobs[] | select(.name == $n)) // null;
def step($j; $s): first(($j.steps // [])[] | select(.name == $s)) // null;
def by_step($j; $s): step($j; $s) as $st
  | if $st.conclusion == "success" then "true"
    elif ($st.conclusion // "") != "" then "false"
    elif $st == null and (($j.steps // []) | length) > 0 then "false"
    elif $st == null then "missing: \($j.name) has no steps listed"
    else "missing: \($j.name) step \"\($s)\" has no conclusion" end;
def allowed($c): (job("\($c) / broker-check") // job("\($c) / check-broker")) as $b
  | (job("\($c) / broker-allowed") // job("\($c) / record-broker-allow")) as $m
  | if $m.conclusion == "success" then "true"
    elif $b == null then "false"
    elif ($b.conclusion // "") == "" then "missing: \($b.name) has no conclusion"
    elif $b.conclusion != "success" then "false"
    elif $m.conclusion == "skipped" then "false"
    else by_step($b; "Ask the broker whether the lane may run") end;
def job_step($n; $s): job($n) as $j
  | if $j == null or $j.conclusion == "skipped" then "false"
    elif ($j.conclusion // "") == "" then "missing: \($j.name) has no conclusion"
    else by_step($j; $s) end;
def handed_off($c): allowed($c) as $a | job("\($c) / run") as $r | job("\($c) / scan") as $s
  | if $a != "true" then $a
    elif $r == null then "false"
    elif ($r.conclusion // "") == "" then "missing: \($r.name) has no conclusion"
    elif $r.conclusion != "success" then "false"
    elif $s == null or $s.conclusion == "skipped" then "true"
    elif ($s.conclusion // "") == "" then "missing: \($s.name) has no conclusion"
    else "false" end;
def fact($f; $c): if $f == "allowed" then allowed($c)
  elif $f == "posted" then job_step("\($c) / report"; "Post the check run")
  elif $f == "stale" then job_step("\($c) / run"; "Stop on stale workflow files")
  elif $f == "credit-stop" then job_step("\($c) / run"; "Mark a key credit stop")
  else handed_off($c) end;
def any_of($vals): if any($vals[]; . == "true") then "true"
  elif any($vals[]; startswith("missing")) then ([$vals[] | select(startswith("missing"))] | join("; "))
  else "false" end;
($calls | split(" ") | map(select(. != ""))) as $cs
| $facts | split(" ")[]
| . as $f
| "\($f)\t\(any_of([$cs[] | fact($f; .)]))"
