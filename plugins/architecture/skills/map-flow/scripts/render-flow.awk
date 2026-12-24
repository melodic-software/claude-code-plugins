function jstr(line, key,    pat, i, rest, out, c, n) {
  pat = "\"" key "\""
  i = index(line, pat)
  if (i == 0) return ""
  rest = substr(line, i + length(pat))
  if (!sub(/^[[:space:]]*:[[:space:]]*"/, "", rest)) return ""
  out = ""
  n = length(rest)
  i = 1
  while (i <= n) {
    c = substr(rest, i, 1)
    if (c == "\\") {
      c = substr(rest, i + 1, 1)
      if (c == "") break
      out = out c
      i += 2
      continue
    }
    if (c == "\"") break
    out = out c
    i++
  }
  return out
}
function q(s) {
  gsub(/\\/, "/", s)
  gsub(/"/, "'", s)
  return s
}
function emit(s) { print s > out }
BEGIN { out = ENVIRON["OUT_FILE"] }
/"entry"[[:space:]]*:[[:space:]]*\{"name":/ {
  entry = jstr($0, "name")
  entry_file = jstr($0, "file")
  entry_line = jstr($0, "line")
}
/"truncated"[[:space:]]*:[[:space:]]*"/ {
  truncated = jstr($0, "truncated")
}
match($0, /"depth"[[:space:]]*:[[:space:]]*[0-9]+/) {
  depth = substr($0, RSTART, RLENGTH)
  sub(/.*:[[:space:]]*/, "", depth)
}
/^[[:space:]]*[{]"from_role":/ {
  n++
  from[n] = jstr($0, "from_role")
  to[n] = jstr($0, "to_role")
  call[n] = jstr($0, "call")
  file[n] = jstr($0, "file")
  line[n] = jstr($0, "line")
  sync[n] = jstr($0, "sync")
  res[n] = jstr($0, "resolution")
  mech[n] = jstr($0, "mechanism")
  hand[n] = jstr($0, "handoff")
  if (res[n] == "unresolved") {
    unresolved++
    if (mech[n] ~ /^(external-call|receiver-type-unknown|callee-not-in-tree)$/) external++
    else if (mech[n] ~ /^(interface|dependency-injection)$/) di++
  }
  if (hand[n] == "yes") handoffs++
}
END {
  m = 0
  collapsed = 0
  for (i = 1; i <= n; i = j + 1) {
    j = i
    while (j < n && from[j + 1] == from[i] && to[j + 1] == to[i] && sync[j + 1] == sync[i] && res[j + 1] == res[i] && mech[j + 1] == mech[i] && hand[j + 1] == hand[i])
      j++
    first[++m] = i
    count[m] = j - i + 1
    if (count[m] > 1) collapsed += count[m]
  }
  emit("# Flow")
  emit("")
  emit("A mermaid sequence diagram of architectural roles. No dialect key applies.")
  emit("")
  emit("Entry: `" entry "` at " entry_file ":" entry_line ".")
  emit("")
  if (truncated == "yes")
    emit("Depth truncated at " depth ". The trace stopped before entering further callees. This sequence is not the whole path.")
  else
    emit("Depth " depth " covered every followed callee. truncated=no.")
  emit("")
  emit("```mermaid")
  emit("sequenceDiagram")
  pcount = 0
  for (i = 1; i <= n; i++) {
    if (!(from[i] in printed)) { printed[from[i]] = 1; order[++pcount] = from[i] }
    if (!(to[i] in printed)) { printed[to[i]] = 1; order[++pcount] = to[i] }
  }
  for (i = 1; i <= pcount; i++)
    emit("  participant " order[i] " as " order[i])
  for (k = 1; k <= m; k++) {
    i = first[k]
    arrow = (sync[i] == "asynchronous" ? "-->>" : "->>")
    label = call[i] " " file[i] ":" line[i] " " res[i]
    if (mech[i] != "") label = label " " mech[i]
    if (hand[i] == "yes") label = label " handoff"
    if (count[k] > 1) label = label " (" count[k] " hops collapsed)"
    emit("  " from[i] arrow to[i] ": " q(label))
  }
  emit("```")
  emit("")
  emit("## Hops")
  emit("")
  emit("| from | to | call | cite | sync | resolution | mechanism | handoff |")
  emit("| --- | --- | --- | --- | --- | --- | --- | --- |")
  for (i = 1; i <= n; i++)
    emit("| " from[i] " | " to[i] " | " call[i] " | " file[i] ":" line[i] " | " sync[i] " | " res[i] " | " mech[i] " | " hand[i] " |")
  emit("")
  if (collapsed > 0)
    emit("Collapsed " collapsed " hops that shared a role pair, sync, resolution, mechanism, and handoff. The table above keeps every cited call.")
  else
    emit("No consecutive hops were collapsed.")
  printf "flow: entry=%s hops=%d truncated=%s unresolved=%d external=%d di=%d handoffs=%d\n", entry, n + 0, (truncated == "" ? "no" : truncated), unresolved + 0, external + 0, di + 0, handoffs + 0
}
