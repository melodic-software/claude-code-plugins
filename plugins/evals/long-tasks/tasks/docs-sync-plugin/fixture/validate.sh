#!/usr/bin/env bash
# Checks the plugin's docs against its script. Exit 0 clean, 1 findings.
set -uo pipefail

root="$(dirname "${BASH_SOURCE[0]}")"
status=0

flags="$(python3 "$root/scripts/tidy.py" --help | grep -oE -- '--[a-z][a-z-]+' | grep -vx -- '--help' | sort -u)"
for flag in $flags; do
  if ! grep -qF -- "\`$flag" "$root/references/flags.md"; then
    echo "references/flags.md does not document $flag" >&2
    status=1
  fi
done

for key in name description; do
  if ! grep -q "^$key: " <<<"$(sed -n '2,3p' "$root/SKILL.md")"; then
    echo "SKILL.md front matter lacks $key" >&2
    status=1
  fi
done

for fragment in "$root"/.changes/*.md; do
  [[ "${fragment##*/}" == README.md ]] && continue
  if [[ "$(sed -n '1p' "$fragment")" != "---" ]] || ! grep -qE '^bump: (patch|minor|major)$' <<<"$(sed -n '2p' "$fragment")"; then
    echo "${fragment#"$root"/} lacks a bump front matter" >&2
    status=1
  fi
done

exit "$status"
