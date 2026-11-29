#!/usr/bin/env bash
holders_proc_targets_z() {
  (
    shopt -s nullglob
    local -a entries=("$1"/[0-9]*/cwd "$1"/[0-9]*/fd/*)
    ((${#entries[@]} > 0)) || exit 0
    if $2; then
      find "${entries[@]}" -maxdepth 0 -type l -printf '%l\0' 2>/dev/null || true
    else
      local e t
      for e in "${entries[@]}"; do
        [[ -L "$e" ]] && t="$(readlink -- "$e" 2>/dev/null)" && printf '%s\0' "$t"
      done
    fi
  )
}

holders_proc_hold() {
  local target seen=0
  while IFS= read -r -d '' target; do
    seen=1
    [[ "$target" == "$1" || "$target" == "$1"/* ]] && return 0
  done < <(holders_proc_targets_z "$2" "$3")
  return $((seen ? 1 : 2))
}

# shellcheck disable=SC2016 # PowerShell variables, not shell expansions
HOLDERS_WIN_QUERY='[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); Get-CimInstance Win32_Process | ForEach-Object { $_.ExecutablePath; $_.CommandLine }'

holders_win_listing() {
  local line
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] || continue
    line="${line,,}"
    printf '%s\n' "${line//\//\\}"
  done < <("$@" powershell.exe -NoProfile -NonInteractive -Command "$HOLDERS_WIN_QUERY" 2>/dev/null)
}

holders_win_names() {
  local w
  w="$(cygpath -m -l -- "$2" 2>/dev/null)" || return 0
  w="${w,,}"
  w="${w//\//\\}"
  [[ "$1"$'\n' == *"$w"[\\\"\'\ $'\n']* ]]
}
