function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function emit_tokens(tag, text, lno, re,   token) {
  while (match(text, re)) {
    token = substr(text, RSTART + 1, RLENGTH - 2)
    printf "%s\t%s\t%d\n", tag, token, lno
    text = substr(text, RSTART + RLENGTH)
  }
}
BEGIN {
  YML = "`[A-Za-z0-9._-]+[.]ya?ml`"
  NAME = "`[A-Za-z0-9][A-Za-z0-9._-]*`"
  section = "tasks"
  subsection = ""
  saw_plugins = 0
  saw_on_map = 0
  saw_not_auto = 0
  in_fence = 0
}
{ sub(/\r$/, "") }
/^[ \t]*(```|~~~)/ { in_fence = !in_fence; next }
in_fence { next }
/^##[ \t]+/ {
  if ($0 ~ /^##[ \t]+Plugins[ \t]*$/) {
    section = "plugins"
    subsection = ""
    saw_plugins = 1
  } else if (section == "plugins") {
    section = "after_plugins"
    subsection = ""
  }
  next
}
section == "plugins" && /^###[ \t]+/ {
  if ($0 ~ /^###[ \t]+On the map[ \t]*$/) {
    subsection = "on_map"
    saw_on_map = 1
  } else if ($0 ~ /^###[ \t]+Not an automated task[ \t]*$/) {
    subsection = "not_auto"
    saw_not_auto = 1
  } else {
    subsection = "other"
  }
  next
}
section == "tasks" && /^\|/ {
  n = split($0, cols, "|")
  if (n < 4) next
  task = trim(cols[2])
  shape = trim(cols[3])
  if (task == "" || task == "Task" || task ~ /^[-: ]+$/) next
  if (match(task, /`[A-Za-z0-9._-]+\.ya?ml`/)) {
    emit_tokens("WF_TASK", task, NR, YML)
    emit_tokens("WF_REF", shape, NR, YML)
  } else {
    if (match(shape, /step in `[A-Za-z0-9._-]+\.ya?ml`/)) {
      wf = substr(shape, RSTART + 9, RLENGTH - 10)
      printf "WF_STEP\t%s\t%d\t%s\n", wf, NR, task
    }
    emit_tokens("WF_REF", shape, NR, YML)
  }
  next
}
section == "plugins" && subsection == "on_map" && /^\|/ {
  n = split($0, cols, "|")
  if (n < 3) next
  p = trim(cols[2])
  if (p == "" || p == "Plugin" || p ~ /^[-: ]+$/) next
  if (p ~ /^`[A-Za-z0-9][A-Za-z0-9._-]*`$/) {
    printf "PLUGIN\t%s\t%d\ton_map\n", substr(p, 2, length(p) - 2), NR
  }
  next
}
section == "plugins" && subsection == "not_auto" {
  emit_tokens("PLUGIN_NOT_AUTO", $0, NR, NAME)
  next
}
END {
  if (!saw_plugins) print "ERR\tmissing ## Plugins heading"
  if (!saw_on_map) print "ERR\tmissing ### On the map heading"
  if (!saw_not_auto) print "ERR\tmissing ### Not an automated task heading"
}
