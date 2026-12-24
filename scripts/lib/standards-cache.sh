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

standards_cache::remotes() {
  local yml="$1"
  [[ -f "$yml" ]] || return 0
  awk '
    function scalar(v) {
      sub(/(^|[ \t]+)#.*/, "", v)
      gsub(/^["\047]|["\047][ \t]*$/, "", v)
      return v
    }
    function value(line) { sub(/^[^:]*:[ \t]*/, "", line); return scalar(line) }
    function flush(i) {
      if (in_item && !n) print url "\037"
      for (i = 1; i <= n; i++) print url "\037" cfg[i]
      in_item = 0; in_cfgs = 0; url = ""; n = 0
    }
    /^[ \t]*(#|$)/ { next }
    /^[^ \t-]/ {
      flush()
      in_remotes = /^remotes:/
      item_ind = -1
      if (in_remotes && value($0) != "") print "\037"
      next
    }
    !in_remotes { next }
    /^[ \t]*-[ \t]/ {
      match($0, /^[ \t]*/)
      if (item_ind >= 0 && RLENGTH > item_ind) {
        if (!in_cfgs) next
        v = $0
        sub(/^[ \t]*-[ \t]+/, "", v)
        cfg[++n] = scalar(v)
        next
      }
      flush()
      in_item = 1
      item_ind = RLENGTH
      sub(/-/, " ")
    }
    /^[ \t]+git_url:/ { url = value($0) }
    /^[ \t]+[a-z_]+:/ { in_cfgs = /^[ \t]+configs:/ }
    END { flush() }
  ' "$yml"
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

standards_cache::hook_jobs() {
  awk -v cfg="$1" '
    function flush() {
      if (kind != "") printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\n", cfg, ev, (name == "" ? val : name), runner, kind, val, (gind >= 0 ? cfg ":" gname : ""), piped, gpar, args, globs, excludes
      name = ""; runner = ""; kind = ""; val = ""; args = ""; globs = ""; excludes = ""
    }
    function value(line) { sub(/^[^:]*:[ \t]*/, "", line); sub(/[ \t]+#.*/, "", line); gsub(/^["\047]|["\047][ \t]*$/, "", line); return line }
    BEGIN { gind = -1; piped = 0; gpar = 0; in_list = "" }
    /^[^ #]/ { flush(); ev = $0; sub(/:.*/, "", ev); gind = -1; piped = 0; gpar = 0; in_list = ""; next }
    ev != "pre-commit" && ev != "pre-push" { next }
    /^[ \t]*(#|$)/ { next }
    in_list != "" {
      match($0, /^[ \t]*/)
      if (RLENGTH >= list_ind && $0 ~ /^[ \t]*-[ \t]+/) {
        v = $0
        sub(/^[ \t]*-[ \t]+/, "", v)
        sub(/[ \t]+#.*/, "", v)
        gsub(/^["\047]|["\047][ \t]*$/, "", v)
        if (in_list == "glob" && v != "") globs = (globs == "" ? v : globs "\036" v)
        else if (in_list == "exclude" && v != "") excludes = (excludes == "" ? v : excludes "\036" v)
        next
      }
      in_list = ""
    }
    /^[ \t]*-[ \t]/ {
      flush(); match($0, /^[ \t]*/); item = RLENGTH
      if (gind >= 0 && item <= gind) { gind = -1; piped = 0; gpar = 0 }
      sub(/-/, " ")
    }
    /^[ \t]+group:/ { gname = name; gind = item; piped = 0; gpar = 0; name = ""; next }
    /^[ \t]+piped:[ \t]*true/ { if (gind >= 0) piped = 1; next }
    /^[ \t]+parallel:[ \t]*true/ { if (gind >= 0) gpar = 1; next }
    /^[ \t]+(tags|glob|exclude|skip):/ {
      match($0, /^[ \t]*/); list_ind = RLENGTH
      k = $0; sub(/^[ \t]+/, "", k); sub(/:.*/, "", k)
      v = value($0)
      if (v == "") { in_list = k }
      else if (k == "glob") { globs = (globs == "" ? v : globs "\036" v) }
      else if (k == "exclude") { excludes = (excludes == "" ? v : excludes "\036" v) }
      next
    }
    /^[ \t]+name:/ { name = value($0); next }
    /^[ \t]+runner:/ { runner = value($0); next }
    /^[ \t]+args:/ { args = value($0); next }
    /^[ \t]+(script|run):/ { kind = ($0 ~ /^[ \t]+script:/ ? "script" : "run"); val = value($0); next }
    END { flush() }
  ' "$2"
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
