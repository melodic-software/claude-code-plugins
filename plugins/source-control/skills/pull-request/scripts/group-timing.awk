function ms_since_utc_midnight(ts,    parts, n, time, hh, mm, ss, frac, ms_digits) {
  if (ts !~ /T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/) return 0
  n = split(ts, parts, "T")
  if (n < 2) return 0
  time = parts[2]
  hh = substr(time, 1, 2) + 0
  mm = substr(time, 4, 2) + 0
  ss = substr(time, 7, 2) + 0
  frac = 0
  if (substr(time, 9, 1) == ".") {
    ms_digits = substr(time, 10, 3)
    gsub(/[^0-9]/, "", ms_digits)
    if (length(ms_digits) > 0) frac = ms_digits + 0
  }
  return ((hh * 3600 + mm * 60 + ss) * 1000) + frac
}
{
  if (match($0, /^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]+Z/)) {
    ts = substr($0, 1, RLENGTH)
    msg = substr($0, RLENGTH + 2)
  } else {
    next
  }
  if (match(msg, /##\[group\]/)) {
    gname = substr(msg, RSTART + RLENGTH)
    gstart = ms_since_utc_midnight(ts)
    in_group = 1
    next
  }
  if (in_group && match(msg, /##\[endgroup\]/)) {
    gend = ms_since_utc_midnight(ts)
    dur = gend - gstart
    crossed_utc_midnight = dur < 0
    if (crossed_utc_midnight) dur = dur + 86400000
    printf "%6d ms  %s\n", dur, gname
    in_group = 0
  }
}
