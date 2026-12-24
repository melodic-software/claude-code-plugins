function open_array(key,   rest) {
  if (!match($0, "\"" key "\"[[:space:]]*:[[:space:]]*\\[")) return
  rest = substr($0, RSTART + RLENGTH)
  if (rest ~ /^[[:space:]]*\]/) { seen[key] = 1; return }
  if (substr($0, 1, RSTART - 1) ~ /^[[:space:]]*$/ && rest ~ /^[[:space:]]*$/) { open = key; return }
  problem = "the " key " array does not start on a line of its own"
}
BEGIN {
  nparts = split(layout, parts, " ")
  for (i = 1; i <= nparts; i++) {
    split(parts[i], pair, /[:{]/)
    name = pair[1]
    optional = sub(/[?]$/, "", name)
    if (parts[i] ~ /:/) {
      arrays[++narrays] = name
      shape[name] = "^[[:space:]]*[{]\"" pair[2] "\":"
      kind = "array"
    } else if (parts[i] ~ /[{]/) {
      sign[name] = "\"" name "\"[[:space:]]*:[[:space:]]*[{]\"" pair[2] "\":"
      kind = "object"
    } else {
      sign[name] = "\"" name "\"[[:space:]]*:"
      kind = "field"
    }
    if (!optional) { required[++nrequired] = name; kinds[name] = kind }
  }
}
{ for (name in sign) if ($0 ~ sign[name]) seen[name] = 1 }
open != "" {
  if ($0 ~ /^[[:space:]]*\][[:space:]]*,?[[:space:]]*$/) { seen[open] = 1; open = ""; next }
  if ($0 !~ shape[open]) { problem = "line " NR " is not one " open " object"; exit }
  next
}
{
  for (i = 1; i <= narrays && problem == "" && open == ""; i++) open_array(arrays[i])
  if (problem != "") exit
}
END {
  if (problem == "" && open != "") problem = "the " open " array never closes"
  for (i = 1; i <= nrequired && problem == ""; i++)
    if (!(required[i] in seen)) problem = "no " required[i] " " kinds[required[i]] " was found"
  print problem
}
