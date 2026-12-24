function shape_for(k) {
  if (k == "files") return "ts-unused-file"
  if (k == "exports") return "ts-unused-export"
  if (k == "types") return "ts-unused-type"
  if (k == "enumMembers") return "ts-unused-enum-member"
  return ""
}
function emit(k, nm, ln,   sh, f) {
  sh = shape_for(k)
  if (sh == "" || nm == "") return
  f = (k == "files") ? nm : (curfile == "" ? "-" : curfile)
  if (ln == "") ln = "0"
  printf "%s\t%s\t%s\t%s\n", f, ln, sh, nm
  emitted++
}
function elemstr(k, s) {
  if (k == "types") return
  emit(k, s, "")
}
function setfield(k, s) {
  if (k == "file") curfile = s
  else if (k == "name" || k == "symbol") oname[depth] = s
}
{
  L = length($0)
  for (i = 1; i <= L; i++) {
    c = substr($0, i, 1)
    if (instr) {
      if (esc) { buf = buf c; esc = 0; continue }
      if (c == "\\") { esc = 1; continue }
      if (c == "\"") { instr = 0; str = buf; have = 1; continue }
      buf = buf c
      continue
    }
    if (c ~ /^[0-9]$/) { num = num c; continue }
    if (num != "") {
      if (stack[depth] == "o" && key == "line") oline[depth] = num
      num = ""
    }
    if (c == "\"") { instr = 1; buf = ""; continue }
    if (c == ":") { if (have) { key = str; have = 0 } ; continue }
    if (c == "[") { have = 0; depth++; stack[depth] = "a"; skey[depth] = key; key = ""; continue }
    if (c == "]") {
      if (have) { if (stack[depth] == "a") elemstr(skey[depth], str); have = 0 }
      if (depth > 0) depth--
      continue
    }
    if (c == "{") {
      depth++; stack[depth] = "o"; skey[depth] = key; key = ""
      oname[depth] = ""; oline[depth] = ""
      continue
    }
    if (c == "}") {
      if (have) { setfield(key, str); have = 0 }
      if (depth > 1 && stack[depth] == "o" && stack[depth - 1] == "a" && oname[depth] != "")
        emit(skey[depth - 1], oname[depth], oline[depth])
      if (depth > 0) depth--
      continue
    }
    if (c == ",") {
      if (have) {
        if (stack[depth] == "a") elemstr(skey[depth], str)
        else setfield(key, str)
        have = 0
      }
      continue
    }
  }
}
END { exit(emitted > 0 ? 0 : 1) }
