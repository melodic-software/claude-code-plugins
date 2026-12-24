BEGIN {
  shape["repositories"] = "^[[:space:]]*[{]\"name\":"
  shape["edges"] = "^[[:space:]]*[{]\"from\":"
}
open != "" {
  if ($0 ~ /^[[:space:]]*\][[:space:]]*,?[[:space:]]*$/) { seen[open] = 1; open = ""; next }
  if ($0 !~ shape[open]) { problem = "line " NR " is not one " open " object"; exit }
  next
}
{
  open_array("repositories")
  if (problem == "" && open == "") open_array("edges")
  if (problem != "") exit
}
END {
  if (problem == "" && open != "") problem = "the " open " array never closes"
  if (problem == "" && !("repositories" in seen)) problem = "no repositories array was found"
  if (problem == "" && !("edges" in seen)) problem = "no edges array was found"
  print problem
}
