function trim(s) { sub(/^[[:blank:]]+/, "", s); sub(/[[:blank:]]+$/, "", s); return s }
function indent_of(s,   t) { t = s; sub(/[^[:blank:]].*$/, "", t); return length(t) }

function uncommented(line,   l) {
  l = trim(line)
  if (substr(l, 1, 1) == "#") { return "" }
  sub(/[[:blank:]]+#.*$/, "", l)
  return l
}

function mentions_output(line,   l, i) {
  l = tolower(line)
  for (i = 1; i <= n_outnames; i++) {
    if (index(l, outnames[i]) > 0) { return 1 }
  }
  if (index(l, "needs") > 0 && index(l, resolver_lc) > 0 && index(l, "outputs") > 0) { return 1 }
  return 0
}

function scan_content(   live) {
  live = uncommented($0)
  if (live == "") { return }
  if (live ~ /check-docs-only\.test\.sh/) { print "SELFTEST\t" job "\t" step }
  else if (live ~ /check-docs-only\.sh/) { print "INVOKE\t" job "\t" step }
  if (live ~ /steps\.[A-Za-z_][A-Za-z0-9_-]*\.outputs\.docs_only/) { print "STEPOUT\t" job }
  if (mentions_output(live)) { print "REF\t" job "\t" step "\tother\t" live }
}

BEGIN {
  injobs = 0; seen_jobs = 0; job = ""; step = 0
  needs_state = 0; outputs_state = 0; scalar = -1
  pending_laneok = 0; carried_laneok = 0
  laneok_re = "#[[:blank:]]*" lane_opt_out "[[:blank:]]*[^[:blank:]]"
  resolver_lc = tolower(resolver)
  n_outnames = split(tolower(output_names), outnames, " ")
  if (resolver_lc == "" || n_outnames == 0) {
    print "ERR\tinternal: resolver job or output names were not supplied to the parser"
    exit 1
  }
}

scalar >= 0 {
  if ($0 ~ /^[[:blank:]]*$/) { next }
  if (indent_of($0) > scalar) { scan_content(); next }
  scalar = -1
}

!injobs && /^jobs:[[:blank:]]*$/ { injobs = 1; seen_jobs = 1; next }
!injobs { next }

/^[^[:blank:]#]/ { injobs = 0; needs_state = 0; outputs_state = 0; next }

/^[[:blank:]]*$/ { pending_laneok = 0 }

{ probe = trim($0) }
probe ~ /^#/ {
  if (probe ~ laneok_re) { pending_laneok = 1 }
  next
}

{ carried_laneok = pending_laneok; pending_laneok = 0 }

needs_state == 1 {
  if ($0 ~ /^[[:blank:]]+- [A-Za-z_][A-Za-z0-9_-]*[[:blank:]]*(#.*)?$/ && indent_of($0) >= 4) {
    item = $0
    sub(/^[[:blank:]]*- /, "", item)
    sub(/[[:blank:]]*#.*$/, "", item)
    print "NEEDSITEM\t" job "\t" trim(item)
    next
  }
  if ($0 !~ /^    [A-Za-z_][A-Za-z0-9_-]*:/ && indent_of($0) >= 4) {
    print "ERR\tunsupported needs entry in job " job ": " $0
    next
  }
  needs_state = 0
}

outputs_state == 1 {
  if ($0 ~ /^      [A-Za-z_][A-Za-z0-9_-]*:/) {
    name = $0
    sub(/^      /, "", name)
    sub(/:.*$/, "", name)
    expr = $0
    sub(/^      [A-Za-z_][A-Za-z0-9_-]*:[[:blank:]]*/, "", expr)
    print "OUTPUT\t" job "\t" name "\t" trim(expr)
    next
  }
  if ($0 ~ /^      /) {
    print "ERR\tunsupported outputs entry in job " job ": " $0
    next
  }
  outputs_state = 0
}

/^  [^[:blank:]]/ {
  if ($0 ~ /^  [A-Za-z_][A-Za-z0-9_-]*:[[:blank:]]*(#.*)?$/) {
    job = $0
    sub(/:.*$/, "", job)
    sub(/^  /, "", job)
    step = 0
    needs_state = 0
    outputs_state = 0
    print "JOB\t" job
    if (carried_laneok || $0 ~ laneok_re) { print "LANEOK\t" job }
    next
  }
  print "ERR\tunrecognized key under jobs: " $0
  next
}

/^    [^[:blank:]]/ {
  needs_state = 0
  outputs_state = 0
  if ($0 ~ /^    needs:[[:blank:]]*$/) { needs_state = 1; next }
  if ($0 ~ /^    needs:/) {
    rest = $0
    sub(/^    needs:[[:blank:]]*/, "", rest)
    print "NEEDSFLOW\t" job "\t" trim(rest)
    next
  }
  if ($0 ~ /^    outputs:[[:blank:]]*$/) { outputs_state = 1; next }
  if ($0 ~ /^    uses:/) { print "USES\t" job; next }
  if ($0 ~ /^    if:/) {
    rest = $0
    sub(/^    if:[[:blank:]]*/, "", rest)
    rest = uncommented(rest)
    print "JOBIF\t" job "\t" rest
    if (mentions_output(rest)) { print "REF\t" job "\t-\tjobif\t" rest }
    next
  }
  if ($0 ~ /:[[:blank:]]*[|>][-+0-9]*[[:blank:]]*$/) { scalar = 4 }
  next
}

/^      - / { step = step + 1 }

{
  if ($0 ~ /^        continue-on-error:/) {
    coe = $0
    sub(/^        continue-on-error:[[:blank:]]*/, "", coe)
    coe = uncommented(coe)
    if (coe == "true") { print "COE\t" job "\t" step }
    else if (coe != "false") {
      print "ERR\tcontinue-on-error in job " job " step " step " is not a literal true/false: " coe
    }
  }

  if ($0 ~ /^        id:/) {
    sid = $0
    sub(/^        id:[[:blank:]]*/, "", sid)
    print "STEPID\t" job "\t" step "\t" trim(sid)
  }

  if ($0 ~ /^[[:blank:]]+treat-skipped-as:/) {
    sk = $0
    sub(/^[[:blank:]]+treat-skipped-as:[[:blank:]]*/, "", sk)
    print "SKIPAS\t" job "\t" uncommented(sk)
  }
  if ($0 ~ /^[[:blank:]]+options-json:/ && index($0, "\"treat-skipped-as\"") > 0) {
    oj = $0
    sub(/^[[:blank:]]+options-json:[[:blank:]]*/, "", oj)
    oj = uncommented(oj)
    if (match(oj, /"treat-skipped-as"[[:blank:]]*:[[:blank:]]*"[^"]*"/)) {
      sk = substr(oj, RSTART, RLENGTH)
      sub(/^"treat-skipped-as"[[:blank:]]*:[[:blank:]]*"/, "", sk)
      sub(/"$/, "", sk)
      print "SKIPAS\t" job "\t" sk
    } else if (match(oj, /"treat-skipped-as"[[:blank:]]*:[[:blank:]]*\{0\}/) && match(oj, /\}\}'?,[[:blank:]]*toJSON\([^)]+\)/)) {
      sk = substr(oj, RSTART, RLENGTH)
      sub(/^.*toJSON\(/, "", sk)
      sub(/\)$/, "", sk)
      print "SKIPAS\t" job "\t${{ " trim(sk) " }}"
    } else {
      print "SKIPAS\t" job "\t" oj
    }
    if (index(oj, "\"needs-status\"") > 0 && index(oj, "\"scope-outputs\"") > 0 && index(oj, "\"scope-map\"") > 0) {
      print "SCOPEREPORT\t" job "\t" oj
    }
  }
  if ($0 ~ /^[[:blank:]]+results:/) {
    rv = $0
    sub(/^[[:blank:]]+results:[[:blank:]]*/, "", rv)
    print "RESULTSIN\t" job "\t" uncommented(rv)
  }

  if ($0 ~ /^        if:/ && mentions_output(uncommented($0))) {
    rest = $0
    sub(/^        if:[[:blank:]]*/, "", rest)
    print "REF\t" job "\t" step "\tstepif\t" uncommented(rest)
  } else {
    scan_content()
  }

  if ($0 ~ /:[[:blank:]]*[|>][-+0-9]*[[:blank:]]*$/) { scalar = indent_of($0) }
}

END { if (!seen_jobs) print "ERR\tno jobs: mapping found" }
