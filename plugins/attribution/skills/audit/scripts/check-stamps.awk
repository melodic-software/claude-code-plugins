function days_from_civil(y, m, d,   era, yoe, doy, doe) {
  if (m <= 2) y -= 1
  era = int((y >= 0 ? y : y - 399) / 400)
  yoe = y - era * 400
  doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
  doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
  return era * 146097 + doe - 719468
}

function valid_date(y, m, d,   md) {
  if (m < 1 || m > 12 || d < 1) return 0
  md = 31
  if (m == 4 || m == 6 || m == 9 || m == 11) md = 30
  if (m == 2) md = ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28
  return d <= md
}

function tsv(s) {
  gsub(/[\t\r]/, " ", s)
  return s
}

function flush(   i) {
  if (current == "") return
  for (i = 1; i <= n_par; i++)
    printf("P\t%s\t%d\t%s\t%d\t%d\n", current, p_line[i], p_date[i], p_days[i], has_trigger)
  for (i = 1; i <= n_dec; i++)
    printf("D\t%s\t%d\t%s\t%s\n", current, d_line[i], d_reason[i], d_text[i])
}

function reset(name) {
  current = name
  n_par = 0; n_dec = 0; has_trigger = 0
  delete p_line; delete p_date; delete p_days
  delete d_line; delete d_reason; delete d_text
}

function stamp_iso(line,   low, pos, w, off, s, d, p, best, future) {
  low = tolower(line)
  pos = 0; best = ""; future = ""
  while ((pos = next_keyword(low, pos)) > 0) {
    w = substr(low, pos, kwlen + 9)
    off = 0
    while (bmatch(substr(w, off + 1), ISO_RE, ISO_EDGE) && off + RSTART <= kwlen) {
      s = off + RSTART
      if (s > 1 && substr(w, s - 1, 1) !~ ("^" ISO_EDGE "$")) { off = s; continue }
      d = substr(w, s, 10)
      split(d, p, "-")
      if (valid_date(p[1] + 0, p[2] + 0, p[3] + 0)) {
        if (d <= as_of) { if (d > best) best = d }
        else if (d > future) future = d
      }
      off = s + 9
    }
  }
  return (best != "") ? best : future
}

BEGIN {
  split(as_of, a, "-")
  today = days_from_civil(a[1] + 0, a[2] + 0, a[3] + 0)
  max_year = a[1] + 0
  stamp_init()
  guard_operands()
}

FNR == 1 { flush(); reset(operand_name(FILENAME)) }

tolower($0) ~ /((recheck|re-check|revisit|re-derivation|reopening|re-trigger)[^a-z]*trigger)|(trigger[^a-z]*(for|is|:))|(what would reopen)/ {
  has_trigger = 1
}

tolower($0) ~ /recheck[ \t]+when[ \t]+[^ \t]|recheck\**:\**[ \t]*[^ \t*]/ {
  has_trigger = 1
}

{
  win = keyword_window($0)
  if (win == "") next

  iso = stamp_iso($0)
  if (iso != "") {
    split(iso, p, "-")
    n_par++
    p_line[n_par] = FNR
    p_date[n_par] = iso
    p_days[n_par] = today - days_from_civil(p[1] + 0, p[2] + 0, p[3] + 0) - window
    next
  }

  n_dec++
  d_line[n_dec] = FNR
  d_text[n_dec] = tsv($0)
  if (bmatch(win, ISO_RE, ISO_EDGE)) d_reason[n_dec] = "invalid"
  else if (bmatch(win, SLASH_RE, SLASH_EDGE)) d_reason[n_dec] = "slash"
  else if (bmatch(win, MONTH_RE, WORD_EDGE)) d_reason[n_dec] = "month"
  else if (may_form(win, substr(win_orig, 1, length(win)))) d_reason[n_dec] = "month"
  else if (bmatch(win, ABBR_RE, WORD_EDGE)) d_reason[n_dec] = "month"
  else if (win ~ /(19|20)[0-9][0-9]-[0-9][0-9]$/) d_reason[n_dec] = "yearmonth"
  else d_reason[n_dec] = "year"
}

END { flush() }
