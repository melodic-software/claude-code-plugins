function unquote(s) {
  gsub(/^[ \t]+|[ \t]+$/, "", s)
  if ((s ~ /^\042.*\042$/) || (s ~ /^\047.*\047$/)) {
    s = substr(s, 2, length(s) - 2)
  }
  return s
}

function emit(v, is_flow, a, n, i, item) {
  sub(/(^|[ \t]+)#.*/, "", v)
  gsub(/^[ \t]+|[ \t]+$/, "", v)
  if (is_flow && v ~ /^\[.*\]$/) {
    sub(/^\[/, "", v)
    sub(/\]$/, "", v)
    n = split(v, a, /[ \t]*,[ \t]*/)
    for (i = 1; i <= n; i++) {
      item = unquote(a[i])
      if (item != "") print item
    }
  } else {
    item = unquote(v)
    if (item != "") print item
  }
}

/^[ \t]*(#|$)/ { next }

/^[^ \t#-]/ && !unclosed {
  on = sub(/^["\047]?extends["\047]?[ \t]*:[ \t]*/, "")
  if (!on) next
  list = $0
  sub(/(^|[ \t]+)#.*/, "", list)
  unclosed = (list ~ /^\[/ && list !~ /\][ \t]*$/)
  if (!unclosed) {
    emit($0, list ~ /^\[/)
    next
  }
}

on && !unclosed && sub(/^[ \t]*-[ \t]+/, "") {
  emit($0, 0)
  next
}

on {
  print FILENAME ":" FNR ": this extends list is in a form that cannot be read here, so the hook jobs cannot be listed. Fix: put each file on its own line under extends:, as \"  - name.yaml\". Not a fix: taking a file out of extends." >"/dev/stderr"
  exit 1
}
