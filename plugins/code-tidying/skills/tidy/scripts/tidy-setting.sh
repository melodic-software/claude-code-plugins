#!/usr/bin/env bash
set -uo pipefail

_plugin_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
while [[ "$_plugin_root" != "/" && ! -f "$_plugin_root/.claude-plugin/plugin.json" ]]; do
  _plugin_root="$(dirname "$_plugin_root")"
done
LIB="$_plugin_root/lib"

key="${1:-}"
case "$key" in
  tidy_max_open)
    default=3
    valid='^[1-9][0-9]{0,3}$'
    ;;
  *)
    echo "tidy-setting: usage: tidy-setting.sh tidy_max_open" >&2
    exit 2
    ;;
esac

resolve() {
  printf '%s\t%s\n' "$default" "default${1:+ ($1)}"
  exit 0
}

root="$(git -C "${CLAUDE_PROJECT_DIR:-.}" rev-parse --show-toplevel 2>/dev/null)" || resolve

home="$(bash "$LIB/resolve-convention-home.sh" --root "$root" 2>/dev/null)"
case $? in
  0) ;;
  1 | 4) home=docs/conventions ;;
  3) resolve "the convention-home pointer is broken" ;;
  *) resolve ;;
esac

rel="$home/code-tidying.yaml"
[[ -f "$root/$rel" ]] || resolve

value="$(bash "$LIB/parse-concern-value.sh" --strict "$root/$rel" "$key" 2>/dev/null)"
(($? == 3)) && resolve "$rel does not parse"
[[ -n "$value" ]] || resolve
[[ "$value" =~ $valid ]] || resolve "$rel $key: ${value:0:40} is not valid"
printf '%s\tteam\n' "$value"
