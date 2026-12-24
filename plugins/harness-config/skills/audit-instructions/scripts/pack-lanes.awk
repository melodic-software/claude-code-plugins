{
  g = $1; u = $2
  if (!(g in gbytes)) { gorder[++ng] = g }
  gbytes[g] += $4
  key = g SUBSEP u
  if (!(key in ubytes)) { uorder[g, ++nu[g]] = u }
  ubytes[key] += $4
}
function close_lane() {
  if (cur_members != "") { print "L\t" cur_bytes "\t" cur_members; nl++ }
  cur_members = ""; cur_bytes = 0
}
function add_member(name, bytes) {
  if (cur_members != "" && cur_bytes + bytes > budget) close_lane()
  cur_members = (cur_members == "" ? name : cur_members "," name)
  cur_bytes += bytes
}
END {
  for (i = 1; i <= ng; i++) {
    g = gorder[i]
    if (gbytes[g] <= budget) {
      add_member(g, gbytes[g])
      continue
    }
    close_lane()
    before = nl
    for (j = 1; j <= nu[g]; j++) {
      u = uorder[g, j]; b = ubytes[g SUBSEP u]
      if (b > budget) print "O\t" g "/" u
      add_member(g "/" u, b)
    }
    close_lane()
    print "S\t" g "\t" (nl - before)
  }
  close_lane()
}
