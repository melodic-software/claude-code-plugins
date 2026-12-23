# shellcheck shell=bash

run_checks_excludes::list() {
  local option="$1" base="$2" file=automation.json head_settings base_settings
  head_settings="$(git show "HEAD:$file" 2>/dev/null)" || {
    echo "$file: HEAD has no such file, so the paths the CI check $option leaves out cannot be read. Fix: restore the file. Not a fix: an empty one." >&2
    return 1
  }
  base_settings="$(git show "$base:$file" 2>/dev/null)" || base_settings='{}'
  jq -rs --arg option "$option" '
    def exclusions: [(.[$option + "Exclude"] // "") | splits("\\s+") | select(. != "")];
    map(.checks.runChecks // {}) as [$head, $base]
    | ($head | exclusions) as $wanted
    | if $base[$option] == false then $wanted else $wanted - ($wanted - ($base | exclusions)) end
    | .[]
  ' <<<"$head_settings"$'\n'"$base_settings"
}
