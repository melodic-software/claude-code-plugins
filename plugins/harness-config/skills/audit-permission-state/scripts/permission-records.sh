# shellcheck shell=bash
# shellcheck disable=SC2034,SC2016 # the sourcing stages read both names, and the $ fields belong to awk

PERMISSION_RECORDS_AWK='
function text_of(start,   i, s) {
  s = $start
  for (i = start + 1; i <= NF; i++) s = s " " $i
  return s
}

# The tool token is everything before the first "(" — "Bash(rm *)" is a rule
# about Bash. A rule that IS its bare tool token is the whole-tool form, and
# whole-tool rules reach every call of that tool, which is decidable here with
# no pattern matcher.
function tool_of(t,   p) { p = index(t, "("); return p ? substr(t, 1, p - 1) : t }

$1 == "conf" && $2 == "managed" && $4 == "allowManagedPermissionRulesOnly" && $5 != "null" {
  if ($5 != "false" && $5 != "\"false\"") managed_rules_only = 1
  else if ($3 != "registry") managed_rules_only = 0
}
'

read_records() {
  local upstream="$1" purpose="$2"
  if [[ ! -t 0 ]]; then
    records="$(cat)"
    return 0
  fi
  if [[ ! -r "$upstream" ]]; then
    echo "ERROR: cannot read $upstream — nothing to $purpose" >&2
    exit 2
  fi
  records="$(bash "$upstream")" || exit $?
}
