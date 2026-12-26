function flush() {
  if (kind != "") printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\n", cfg, ev, (name == "" ? val : name), runner, kind, val, (gind >= 0 ? cfg ":" gname : ""), piped, gpar, args, globs, excludes, (pind >= 0 && ppiped == 1 ? cfg ":" pname : "")
  name = ""; runner = ""; kind = ""; val = ""; args = ""; globs = ""; excludes = ""
}
function value(line) { sub(/^[^:]*:[ \t]*/, "", line); sub(/[ \t]+#.*/, "", line); gsub(/^["\047]|["\047][ \t]*$/, "", line); return line }
BEGIN { gind = -1; piped = 0; gpar = 0; pind = -1; pname = ""; ppiped = 0; in_list = "" }
/^[^ #]/ { flush(); ev = $0; sub(/:.*/, "", ev); gind = -1; piped = 0; gpar = 0; pind = -1; pname = ""; ppiped = 0; in_list = ""; next }
ev != "pre-commit" && ev != "pre-push" { next }
/^[ \t]*(#|$)/ { next }
in_list != "" {
  match($0, /^[ \t]*/)
  if (RLENGTH >= list_ind && $0 ~ /^[ \t]*-[ \t]+/) {
    v = $0
    sub(/^[ \t]*-[ \t]+/, "", v)
    sub(/[ \t]+#.*/, "", v)
    gsub(/^["\047]|["\047][ \t]*$/, "", v)
    if (in_list == "glob" && v != "") globs = (globs == "" ? v : globs "\036" v)
    else if (in_list == "exclude" && v != "") excludes = (excludes == "" ? v : excludes "\036" v)
    next
  }
  in_list = ""
}
/^[ \t]*-[ \t]/ {
  flush(); match($0, /^[ \t]*/); item = RLENGTH
  if (gind >= 0 && item <= gind) { gind = -1; piped = 0; gpar = 0 }
  if (pind >= 0 && item <= pind) { pind = -1; pname = ""; ppiped = 0 }
  sub(/-/, " ")
}
/^[ \t]+group:/ {
  if (gind >= 0 && item > gind && pind < 0) { pind = gind; pname = gname; ppiped = piped }
  gname = name; gind = item; piped = 0; gpar = 0; name = ""; next
}
/^[ \t]+piped:[ \t]*true/ { if (gind >= 0) piped = 1; next }
/^[ \t]+parallel:[ \t]*true/ { if (gind >= 0) gpar = 1; next }
/^[ \t]+(tags|glob|exclude|skip):/ {
  match($0, /^[ \t]*/); list_ind = RLENGTH
  k = $0; sub(/^[ \t]+/, "", k); sub(/:.*/, "", k)
  v = value($0)
  if (v == "") { in_list = k }
  else if (k == "glob") { globs = (globs == "" ? v : globs "\036" v) }
  else if (k == "exclude") { excludes = (excludes == "" ? v : excludes "\036" v) }
  next
}
/^[ \t]+name:/ { name = value($0); next }
/^[ \t]+runner:/ { runner = value($0); next }
/^[ \t]+args:/ { args = value($0); next }
/^[ \t]+(script|run):/ { kind = ($0 ~ /^[ \t]+script:/ ? "script" : "run"); val = value($0); next }
END { flush() }
