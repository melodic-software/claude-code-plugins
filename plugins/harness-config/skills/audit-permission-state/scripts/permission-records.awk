function text_of(start,   i, s) {
  s = $start
  for (i = start + 1; i <= NF; i++) s = s " " $i
  return s
}

function tool_of(t,   p) { p = index(t, "("); return p ? substr(t, 1, p - 1) : t }

$1 == "conf" && $2 == "managed" && $4 == "allowManagedPermissionRulesOnly" && $5 != "null" {
  if ($5 != "false" && $5 != "\"false\"") managed_rules_only = 1
  else if ($3 != "registry") managed_rules_only = 0
}
