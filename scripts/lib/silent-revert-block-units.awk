BEGIN { md = f ~ /\.md$/ }
/^[[:space:]]*$/ { start = 0; next }
{
  if (!start) start = FNR
  run_of[FNR] = start
  run_end[start] = FNR
  lines[++n] = FNR
  match($0, /^[ \t]*/)
  ind = RLENGTH
  while (depth > 0 && indent[depth] >= ind) depth--
  h = depth > 0 ? line[depth] : 0
  if (h) has_child[h] = 1
  lvl = 0
  if (md) {
    if (/^</) lt = 1
    lt_at[FNR] = lt
    match($0, /^ ? ? ?/)
    rest = substr($0, RLENGTH + 1)
    mark = ""
    if (match(rest, /^(`+|~+)/)) mark = substr(rest, 1, RLENGTH)
    if (fence) {
      h = fence
      if (mark == fence_mark && rest ~ /^(```|~~~)[ \t\r]*$/) fence = 0
      else if (length(mark) >= 3) poison = 1
    } else if (length(mark) >= 3) {
      fence = FNR
      fence_mark = mark
      if (length(mark) > 3) poison = 1
    } else if (/^#+([ \t\r]|$)/) { match($0, /^#+/); lvl = RLENGTH > 6 ? 0 : RLENGTH }
    if (h == 0)
      for (k = (lvl ? lvl - 1 : 6); k > 0; k--) if (at[k] > h) h = at[k]
    if (lvl) at[lvl] = FNR
  }
  heading[FNR] = lvl > 0
  up[FNR] = h
  atx[FNR] = lvl > 0 || (h && atx[h])
  bad[FNR] = md && (poison || !atx[FNR])
  indent[++depth] = ind
  line[depth] = FNR
}
END {
  for (k = 1; k <= n; k++)
    for (a = lines[k]; a; a = up[a]) last[a] = lines[k]
  for (k = 1; k <= n; k++) {
    ln = lines[k]
    if (ln > reach) unit = ln
    unit_of[ln] = unit
    hi = run_end[run_of[ln]]
    if (last[ln] > hi) hi = last[ln]
    if (hi > reach) reach = hi
  }
  for (k = 1; k <= n; k++) {
    ln = lines[k]
    unit = unit_of[ln]
    printf "%s\t%d\t%d\t%d\t%d\n", f, ln, unit, bad[ln],
      (md ? heading[unit] && !lt_at[unit] : has_child[unit] + 0)
  }
}
