#!/usr/bin/env bash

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

standards_cache::remote_configs() {
  local yml="$1"
  [[ -f "$yml" ]] || return 0
  awk '
    /^[^ #]/ {
      in_remotes = ($0 ~ /^remotes:/)
      in_std = 0
      in_cfgs = 0
      next
    }
    !in_remotes { next }
    /^[ \t]*-[ \t]*git_url:/ {
      in_std = ($0 ~ /standards/)
      in_cfgs = 0
      next
    }
    /^[ \t]+git_url:/ {
      in_std = ($0 ~ /standards/)
      next
    }
    in_std && /^[ \t]+configs:/ {
      in_cfgs = 1
      match($0, /^[ \t]*/)
      cfg_ind = RLENGTH
      next
    }
    in_std && in_cfgs && /^[ \t]+-[ \t]+/ {
      v = $0
      sub(/^[ \t]+-[ \t]+/, "", v)
      sub(/[ \t]+#.*/, "", v)
      gsub(/^["\047]|["\047][ \t]*$/, "", v)
      if (v != "") print v
      next
    }
    in_std && in_cfgs && /^[ \t]*[^ \t#]/ {
      match($0, /^[ \t]*/)
      if (RLENGTH <= cfg_ind) in_cfgs = 0
    }
  ' "$yml"
}

standards_cache::other_remotes() {
  sed -n -E '/^remotes:/,/^[^ #]/ s/^[[:space:]]*(-[[:space:]]*)?git_url:[[:space:]]*["'"'"']?([^"'"'"'[:space:]]+).*/\2/p' "$1" |
    grep -v standards || true
}

standards_cache::glob_to_ere() {
  awk -v g="$1" 'BEGIN {
    out = "^"
    n = length(g)
    i = 1
    while (i <= n) {
      if (substr(g, i, 3) == "**/") {
        out = out "(.*/)?"
        i += 3
      } else if (substr(g, i, 2) == "**") {
        out = out ".*"
        i += 2
      } else {
        c = substr(g, i, 1)
        if (c == "*") out = out "[^/]*"
        else if (c == "?") out = out "[^/]"
        else if (c == "{") {
          depth = 1
          j = i + 1
          inner = ""
          while (j <= n && depth > 0) {
            ch = substr(g, j, 1)
            if (ch == "{") depth++
            else if (ch == "}") depth--
            if (depth > 0) inner = inner ch
            j++
          }
          if (depth == 0) {
            gsub(/[.()+^$|\\\[\]]/, "\\\\&", inner)
            gsub(/,/, "|", inner)
            out = out "(" inner ")"
            i = j
            continue
          }
          out = out "\\{"
        } else if (index(".()+^$|\\[]", c) > 0) {
          out = out "\\" c
        } else {
          out = out c
        }
        i++
      }
    }
    print out "$"
  }'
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
