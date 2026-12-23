# shellcheck shell=bash

run_checks_excludes::list() {
  local option="$1" base="$2" file=automation.json head_settings base_settings listed
  command -v jq >/dev/null 2>&1 || {
    echo "$file: jq not installed, so checks.runChecks.${option}Exclude cannot be read. Fix: install jq. Not a fix: skipping the check." >&2
    return 1
  }
  head_settings="$(git show "HEAD:$file" 2>/dev/null)" || {
    echo "$file: HEAD has no such file, so the paths the CI check $option leaves out cannot be read. Fix: restore the file. Not a fix: an empty one." >&2
    return 1
  }
  base_settings="$(git show "$base:$file" 2>/dev/null)" || base_settings='{}'
  listed="$(jq -rs --arg option "$option" '
    def exclusions: [(.[$option + "Exclude"] // "") | splits("[[:space:]]+") | select(. != "")];
    def tree: capture("^(?<path>:\\(exclude\\)[^*?\\[\\\\]+?)(/(\\*\\*)?)?$").path;
    def excludes_no_more_than($known):
      . == $known
      or ($option == "machineSpecificPaths" or $option == "commentHygiene")
        and (split("/") | index("..") | not)
        and startswith(($known | tree // empty) + "/");
    map(.checks.runChecks // {}) as [$head, $base]
    | ($base | exclusions) as $known
    | $head | exclusions[]
    | select($base[$option] == false or any($known[] as $entry | excludes_no_more_than($entry); .))
  ' <<<"$head_settings"$'\n'"$base_settings")" || {
    echo "$file at HEAD or at $base: checks.runChecks.${option}Exclude cannot be read. Fix: correct the JSON there; the value is one string of entries with spaces between them. Not a fix: deleting the option." >&2
    return 1
  }
  printf '%s\n' "${listed//$'\r'/}"
}
