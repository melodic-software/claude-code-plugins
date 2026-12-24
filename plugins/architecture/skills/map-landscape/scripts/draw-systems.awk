function system_line(row, ind, ext,   f) {
  split(row, f, "\t")
  if (dialect == "mermaid") printf "%sSystem%s(%s, \"%s\", \"%s\")\n", ind, (ext ? "_Ext" : ""), f[2], f[4], f[6]
  else printf "%s%s = softwareSystem \"%s\" \"%s\"%s\n", ind, f[2], f[4], f[6], (ext ? " \"External\"" : "")
}
function open_owner(owner) {
  if (dialect == "mermaid") printf "%sEnterprise_Boundary(b%d, \"%s\") {\n", outer, b++, owner
  else printf "%sgroup \"%s\" {\n", outer, owner
  cur = owner
}
function close_owner() {
  if (cur != "") print outer "}"
  cur = ""
}
BEGIN { outer = (dialect == "mermaid" ? "  " : "    "); b = 0 }
$1 == "node" && $5 == "internal" { io[++n] = $0; own[n] = $7 }
$1 == "node" && $5 == "external" { eo[++m] = $0 }
END {
  for (i = 1; i <= n; i++) {
    if (own[i] == "unknown") {
      close_owner()
      system_line(io[i], outer, 0)
      continue
    }
    if (own[i] != cur) { close_owner(); open_owner(own[i]) }
    system_line(io[i], outer "  ", 0)
  }
  close_owner()
  for (i = 1; i <= m; i++) system_line(eo[i], outer, 1)
}
