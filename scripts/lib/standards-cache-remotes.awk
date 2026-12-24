function scalar(v) {
  sub(/(^|[ \t]+)#.*/, "", v)
  gsub(/^["\047]|["\047][ \t]*$/, "", v)
  return v
}
function value(line) { sub(/^[^:]*:[ \t]*/, "", line); return scalar(line) }
function flush(i) {
  if (in_item && !n) print url "\037"
  for (i = 1; i <= n; i++) print url "\037" cfg[i]
  in_item = 0; in_cfgs = 0; url = ""; n = 0
}
/^[ \t]*(#|$)/ { next }
/^[^ \t-]/ {
  flush()
  in_remotes = /^remotes:/
  item_ind = -1
  if (in_remotes && value($0) != "") print "\037"
  next
}
!in_remotes { next }
/^[ \t]*-[ \t]/ {
  match($0, /^[ \t]*/)
  if (item_ind >= 0 && RLENGTH > item_ind) {
    if (!in_cfgs) next
    v = $0
    sub(/^[ \t]*-[ \t]+/, "", v)
    cfg[++n] = scalar(v)
    next
  }
  flush()
  in_item = 1
  item_ind = RLENGTH
  sub(/-/, " ")
}
/^[ \t]+git_url:/ { url = value($0) }
/^[ \t]+[a-z_]+:/ { in_cfgs = /^[ \t]+configs:/ }
END { flush() }
