function wf_note(path, k, v) {
  if (!JS_FOUND) {
    if (k == "description") printf "Note: workflow %s: its meta block has no description; it measures as 0 chars\n", path > "/dev/stderr"
    return
  }
  if (JS_PARTIAL) printf "Note: workflow %s: meta %s is not only string literals; only its leading literal parts are counted\n", path, k > "/dev/stderr"
  else if (v == "") printf "Note: workflow %s: meta %s reads as empty\n", path, k > "/dev/stderr"
  if (JS_TPL) printf "Note: workflow %s: meta %s is a template literal with ${}; its source text is counted\n", path, k > "/dev/stderr"
}
function measure_workflow(root, path,   ln, found, end, wname, desc, wtu, raw, entry_len) {
  WN = 0; found = 0; MS_DEPTH = 0; MS_Q = ""; MS_BC = 0
  while ((getline ln < path) > 0) {
    if (!found) {
      if (ln !~ /export[[:space:]]+const[[:space:]]+meta[[:space:]]*=[[:space:]]*\{/) continue
      found = 1
      sub(/^.*export[[:space:]]+const[[:space:]]+meta[[:space:]]*=[[:space:]]*\{/, "", ln)
    } else if (MS_Q != "`" && !MS_BC && ln ~ /^\}/) {
      break
    }
    end = meta_close(ln)
    if (end) { WL[++WN] = substr(ln, 1, end - 1); break }
    WL[++WN] = ln
  }
  close(path)
  if (!found) return
  desc = js_field("description"); wf_note(path, "description", desc)
  wtu = js_field("whenToUse"); wf_note(path, "whenToUse", wtu)
  wname = js_field("name")
  if (wname == "") {
    wname = path
    sub(/^.*\//, "", wname)
    sub(/\.js$/, "", wname)
  }
  raw = cp_len(desc) + (wtu != "" ? joiner_chars : 0) + cp_len(wtu)
  entry_len = (raw > max) ? max : raw
  total += entry_len; workflows++
  printf "%d\t%s (workflow)\t%s\n", entry_len, wname, root > out
  printf "%d\t%s\t%s\n", raw, wname, path > wf_out
}
