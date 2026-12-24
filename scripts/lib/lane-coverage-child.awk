BEGIN { injobs = 0; job = ""; step = 0 }
in_scalar() { next }
!injobs && /^jobs:[[:blank:]]*$/ { injobs = 1; next }
!injobs { next }
/^[^[:blank:]#]/ { injobs = 0; next }
/^  [A-Za-z_][A-Za-z0-9_-]*:[[:blank:]]*(#.*)?$/ {
  job = $0; sub(/:.*$/, "", job); sub(/^  /, "", job); step = 0; next
}
/^    [^[:blank:]]/ {
  open_scalar()
  next
}
{
  if ($0 ~ /^      - /) { step = step + 1 }
  step_facts("      ")
}
