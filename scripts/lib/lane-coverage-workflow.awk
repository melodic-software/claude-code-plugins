function reset_ann() { ann = 0; reason = "" }

BEGIN {
  injobs = 0; seen_jobs = 0; job = ""; needs_state = 0; reset_ann()
  step = 0
}

in_scalar() { next }

!injobs && /^jobs:[[:blank:]]*$/ { injobs = 1; seen_jobs = 1; next }
!injobs { next }
/^[^[:blank:]#]/ { injobs = 0; needs_state = 0; next }

needs_state == 1 {
  if ($0 ~ /^[[:blank:]]*$/ || $0 ~ /^      #/) { next }
  if ($0 ~ /^      - [A-Za-z_][A-Za-z0-9_-]*[[:blank:]]*$/) {
    item = $0
    sub(/^      - /, "", item)
    sub(/[[:blank:]]+$/, "", item)
    print "NEED " item
    next
  }
  if ($0 ~ /^      /) {
    print "ERR unsupported needs entry under " agg ": " $0
    next
  }
  needs_state = 0
}

/^  [^[:blank:]]/ {
  if ($0 ~ /^  #/) {
    line = $0
    sub(/^  #[[:blank:]]*/, "", line)
    if (line ~ /^lane-coverage-ok:/) {
      ann = 1
      reason = line
      sub(/^lane-coverage-ok:[[:blank:]]*/, "", reason)
      sub(/[[:blank:]]+$/, "", reason)
    }
    next
  }
  if ($0 ~ /^  [A-Za-z_][A-Za-z0-9_-]*:[[:blank:]]*(#.*)?$/) {
    job = $0
    sub(/:.*$/, "", job)
    sub(/^  /, "", job)
    step = 0
    trail = $0
    if (trail ~ /#[[:blank:]]*lane-coverage-ok:/) {
      sub(/^.*#[[:blank:]]*lane-coverage-ok:[[:blank:]]*/, "", trail)
      sub(/[[:blank:]]+$/, "", trail)
      ann = 1
      reason = trail
    }
    print "JOB " job " " (ann ? "A" : "N") " " reason
    reset_ann()
    next
  }
  print "ERR unrecognized key under jobs: " $0
  reset_ann()
  next
}

/^    [^[:blank:]]/ {
  reset_ann()
  if (job == agg && $0 ~ /^    needs:/) {
    if ($0 ~ /^    needs:[[:blank:]]*$/) { needs_state = 1; print "NEEDSBLOCK"; next }
    print "ERR " agg " needs: is not a block sequence: " $0
    next
  }
  open_scalar()
  next
}

{
  reset_ann()
  if ($0 ~ /^      - /) { step = step + 1 }
  step_facts("      ")
}

END { if (!seen_jobs) print "ERR no jobs: mapping found" }
