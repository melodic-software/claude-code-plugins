#!/usr/bin/env bash
# Shared helper to resolve a cached melodic-software/standards checkout and parse
# standards remote config entries from lefthook.yml.

standards_cache::has_path() {
  local dir="$1" req="${2:-}"
  [[ -n "$dir" && -d "$dir" ]] || return 1
  [[ -z "$req" || -e "$dir/$req" ]]
}

# Print the directory of a cached standards checkout, or return 1 if unavailable.
# Honors STANDARDS_DIR strictly when set; otherwise checks lib/org-standards.sh --cached
# and the git common dir's lefthook-remotes/standards-* cache.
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

# Print each config path listed under remotes: for a standards remote in lefthook.yml.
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

# Convert a single doublestar/brace glob (e.g. "**/*.{sh,bash}") to an ERE.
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

# Filter newline-delimited repo-relative paths on stdin by comma-separated globs and excludes.
# Empty globs matches all paths (subject to excludes).
standards_cache::filter_paths() {
  local globs_csv="${1:-}" excludes_csv="${2:-}" p g matched excluded
  local -a inc_res=() exc_res=() parts=()
  if [[ -n "$globs_csv" ]]; then
    IFS=$'\036' read -ra parts <<<"$globs_csv"
    for g in "${parts[@]}"; do
      [[ -n "$g" ]] && inc_res+=("$(standards_cache::glob_to_ere "$g")")
    done
  fi
  if [[ -n "$excludes_csv" ]]; then
    IFS=$'\036' read -ra parts <<<"$excludes_csv"
    for g in "${parts[@]}"; do
      [[ -n "$g" ]] && exc_res+=("$(standards_cache::glob_to_ere "$g")")
    done
  fi
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    if ((${#inc_res[@]} > 0)); then
      matched=0
      for g in "${inc_res[@]}"; do
        if [[ "$p" =~ $g ]]; then
          matched=1
          break
        fi
      done
      ((matched)) || continue
    fi
    excluded=0
    for g in "${exc_res[@]}"; do
      if [[ "$p" =~ $g ]]; then
        excluded=1
        break
      fi
    done
    ((excluded)) && continue
    printf '%s\n' "$p"
  done
}
