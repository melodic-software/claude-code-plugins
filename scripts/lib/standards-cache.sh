#!/usr/bin/env bash

_standards_cache_dir="$(CDPATH='' cd -- "${BASH_SOURCE[0]%/*}" && pwd)" || return 1
for _standards_cache_program in remotes hook-jobs glob-to-ere; do
  [[ -f "$_standards_cache_dir/standards-cache-$_standards_cache_program.awk" ]] || {
    echo "standards-cache.sh: standards-cache-$_standards_cache_program.awk is missing beside it. Fix: restore the file from Git. Not a fix: skipping the check that reads it." >&2
    return 1
  }
done

standards_cache::has_path() {
  local dir="$1" req="${2:-}"
  [[ -n "$dir" && -d "$dir" ]] || return 1
  [[ -z "$req" || -e "$dir/$req" ]]
}

standards_cache::dir() {
  local root="$1" req="${2:-}" cand common_dir
  if [[ -n "${STANDARDS_DIR+x}" ]]; then
    standards_cache::has_path "$STANDARDS_DIR" "$req" && {
      printf '%s\n' "$STANDARDS_DIR"
      return 0
    }
    return 1
  fi
  if [[ -f "$root/lib/org-standards.sh" ]]; then
    cand="$(bash "$root/lib/org-standards.sh" dir --cached --root "$root" 2>/dev/null || true)"
    if standards_cache::has_path "$cand" "$req"; then
      printf '%s\n' "$cand"
      return 0
    fi
  fi
  if common_dir="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
    for cand in "$common_dir"/info/lefthook-remotes/standards-main "$common_dir"/info/lefthook-remotes/standards-*; do
      if standards_cache::has_path "$cand" "$req"; then
        printf '%s\n' "$cand"
        return 0
      fi
    done
  fi
  return 1
}

standards_cache::remotes() {
  local yml="$1"
  [[ -f "$yml" ]] || return 0
  awk -f "$_standards_cache_dir/standards-cache-remotes.awk" "$yml"
}

_standards_cache_repo='melodic-software/standards'

standards_cache::remote_configs() {
  standards_cache::remotes "$1" | awk -F $'\037' -v std="$_standards_cache_repo" 'index($1, std) && $2 != "" { print $2 }'
}

standards_cache::other_remotes() {
  standards_cache::remotes "$1" | awk -F $'\037' -v std="$_standards_cache_repo" '$1 != "" && !index($1, std) && !seen[$1]++ { print $1 }'
}

standards_cache::unread_remotes() {
  standards_cache::remotes "$1" | awk -F $'\037' -v std="$_standards_cache_repo" '$2 == "" && ($1 == "" || index($1, std)) { print ($1 == "" ? "a remote with no readable git_url" : $1) }'
}

standards_cache::exclude_tags() {
  awk '
    function emit(v, a, n, i) {
      sub(/[ \t]+#.*/, "", v); gsub(/[][\042\047]/, "", v)
      n = split(v, a, /[ \t]*,[ \t]*|[ \t]+/)
      for (i = 1; i <= n; i++) if (a[i] != "") print ev "\t" a[i]
    }
    /^[^ #]/ { ev = $0; sub(/:.*/, "", ev); on = 0; next }
    /^[ \t]+exclude_tags:/ { v = $0; sub(/^[^:]*:[ \t]*/, "", v); on = (v == "" || v ~ /^#/); if (!on) emit(v); next }
    on && /^[ \t]+-[ \t]/ { v = $0; sub(/^[ \t]+-[ \t]+/, "", v); emit(v); next }
    on && /^[ \t]+[^ \t#]/ { on = 0 }
  ' "$1"
}

standards_cache::_extends() {
  awk '
    function emit(v, a, n, i) {
      sub(/(^|[ \t]+)#.*/, "", v); gsub(/[][\042\047]/, "", v)
      n = split(v, a, /[ \t]*,[ \t]*/)
      for (i = 1; i <= n; i++) { gsub(/^[ \t]+|[ \t]+$/, "", a[i]); if (a[i] != "") print a[i] }
    }
    /^[ \t]*(#|$)/ { next }
    /^[^ \t#-]/ && !unclosed {
      on = sub(/^["\047]?extends["\047]?[ \t]*:[ \t]*/, "")
      if (!on) next
      list = $0; sub(/(^|[ \t]+)#.*/, "", list)
      unclosed = (list ~ /^\[/ && list !~ /\][ \t]*$/)
      if (!unclosed) { emit($0); next }
    }
    on && !unclosed && sub(/^[ \t]*-[ \t]+/, "") { emit($0); next }
    on {
      print FILENAME ":" FNR ": this extends list is in a form that cannot be read here, so the hook jobs cannot be listed. Fix: put each file on its own line under extends:, as \"  - name.yaml\". Not a fix: taking a file out of extends." >"/dev/stderr"
      exit 1
    }
  ' "$1"
}

standards_cache::hook_jobs() {
  local cfg="$1" root="${2%/*}" all="" own names name file matches
  local -a pending=("$2") matched extended
  local -A read_files=()
  while ((${#pending[@]})); do
    file="${pending[0]}"
    pending=("${pending[@]:1}")
    if [[ -n "${read_files[$file]:-}" ]]; then
      echo "$2: extends loads $file more than once, which Lefthook refuses, so the hook jobs cannot be listed. Fix: name each file in one extends list only. Not a fix: a copy of the file under another name." >&2
      return 1
    fi
    read_files[$file]=1
    own="$(standards_cache::_own_jobs "$cfg" "$file")" || return 1
    all+="${own:+$own$'\n'}"
    names="$(standards_cache::_extends "$file")" || return 1
    extended=()
    while IFS= read -r name; do
      [[ -n "$name" ]] || continue
      if ! matches="$(standards_cache::_extended_files "$root" "$name")"; then
        echo "$file: extends names $name, but no file under $root matches it, so the hook jobs cannot be listed. Lefthook reads every name from that folder, also in a nested file. Fix: correct the name if the file moved, or use a checkout that has it. Not a fix: taking a file that still exists out of extends." >&2
        return 1
      fi
      mapfile -t matched <<<"$matches"
      extended+=("${matched[@]}")
    done <<<"$names"
    pending=("${extended[@]}" "${pending[@]}")
  done
  printf '%s' "$all"
}

standards_cache::_extended_files() (
  shopt -s dotglob nullglob
  IFS=""
  pattern="$2"
  [[ "$pattern" == /* ]] || pattern="$1/$pattern"
  matched_none=1
  for match in $pattern; do
    [[ -f "$match" ]] || continue
    printf '%s\n' "$match"
    matched_none=0
  done
  return "$matched_none"
)

standards_cache::_own_jobs() {
  awk -v cfg="$1" -f "$_standards_cache_dir/standards-cache-hook-jobs.awk" "$2"
}

standards_cache::glob_to_ere() {
  awk -v g="$1" -f "$_standards_cache_dir/standards-cache-glob-to-ere.awk"
}

standards_cache::_globs_to_res() {
  local -n _sc_res_out="$1"
  local _sc_glob
  local -a _sc_globs=()
  _sc_res_out=()
  [[ -n "$2" ]] || return 0
  IFS=$'\036' read -ra _sc_globs <<<"$2"
  for _sc_glob in "${_sc_globs[@]}"; do
    if [[ -n "$_sc_glob" ]]; then
      _sc_res_out+=("$(standards_cache::glob_to_ere "$_sc_glob")")
    fi
  done
}

standards_cache::_matches_any() {
  local path="$1" re
  shift
  for re in "$@"; do
    [[ "$path" =~ $re ]] && return 0
  done
  return 1
}

standards_cache::filter_paths() {
  local p
  local -a inc_res exc_res
  standards_cache::_globs_to_res inc_res "${1:-}"
  standards_cache::_globs_to_res exc_res "${2:-}"
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    if ((${#inc_res[@]} > 0)); then
      standards_cache::_matches_any "$p" "${inc_res[@]}" || continue
    fi
    standards_cache::_matches_any "$p" "${exc_res[@]}" && continue
    printf '%s\n' "$p"
  done
}
