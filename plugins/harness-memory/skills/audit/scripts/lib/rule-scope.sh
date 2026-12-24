#!/usr/bin/env bash
rule_frontmatter_declares() {
  local file="$1" key="$2" line opened=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    if ((! opened)); then
      [[ "$line" == "---" ]] || return 1
      opened=1
      continue
    fi
    [[ "$line" != "---" ]] || return 1
    [[ "$line" != "$key:"* ]] || return 0
  done <"$file"
  return 1
}

rule_files() { find -L "$1" -name '*.md' -type f 2>/dev/null | LC_ALL=C sort; }

route_for() {
  local owner signal upstream
  IFS=$'\t' read -r owner signal upstream < <(bash "${BASH_SOURCE[0]%/*}/../file-provenance.sh" "$1")
  if [[ "$owner" == "synced" ]]; then
    printf "synced (%s, upstream: %s): fix at the sync's source, not here; a downstream edit is overwritten by the next sync" "$signal" "$upstream"
  else
    printf 'local: %s' "$2"
  fi
}
