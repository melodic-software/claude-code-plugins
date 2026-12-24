BEGIN {
  apos = sprintf("%c", 39)
  cue = "(^|[^a-z0-9])(not|never|without|excludes?|omits?|ignores?|neither|nor|no)([^a-z0-9]|$)"
  ncue = "[a-z]n" apos "t([^a-z0-9]|$)"
}
{
  rest = $0
  done = ""
  while (match(rest, idre)) {
    s = RSTART
    l = RLENGTH
    before = (s > 1) ? substr(rest, s - 1, 1) : substr(done, length(done), 1)
    after = substr(rest, s + l, 1)
    id = substr(rest, s, l)
    if ((before == "" || before !~ /[A-Za-z0-9_]/) && (after == "" || after !~ /[A-Za-z0-9_]/)) {
      print "NAMED " id
      clause = done substr(rest, 1, s - 1)
      if (match(clause, /^.*[.;:,]/)) clause = substr(clause, RSTART + RLENGTH)
      w = clause
      sub(/[[:space:]]+$/, "", w)
      win = ""
      cnt = 0
      while (cnt < 2 && match(w, /[^[:space:]]+$/)) {
        win = substr(w, RSTART) " " win
        w = substr(w, 1, RSTART - 1)
        sub(/[[:space:]]+$/, "", w)
        cnt++
      }
      win = tolower(win)
      if (win ~ cue || win ~ ncue) print "DISCLAIMED " id
      else print "COVERING " id
    }
    done = done substr(rest, 1, s + l - 1)
    rest = substr(rest, s + l)
  }
}
