#!/usr/bin/env bash
ip_realpath() {
  local _ip_real
  _ip_realpath_into "${1:-}"
  printf '%s' "$_ip_real"
}

_ip_realpath_into() {
  local p="$1" dir base target hops=0 back="$PWD"
  _ip_real="$p"
  [[ -n "$p" && -e "$p" ]] || return 0
  if [[ -d "$p" ]]; then
    CDPATH='' cd -P -- "$p" 2>/dev/null || return 0
    _ip_real="$PWD"
    cd -- "$back" || return 0
    return 0
  fi

  case "$p" in
    */*) dir="${p%/*}" ;;
    *) dir=. ;;
  esac
  CDPATH='' cd -P -- "${dir:-/}" 2>/dev/null || return 0
  dir="$PWD"
  cd -- "$back" || return 0
  base="${p##*/}"

  while [[ -L "$dir/$base" ]] && ((hops < 32)); do
    target="$(readlink "$dir/$base" 2>/dev/null)" || break
    [[ -n "$target" ]] || break
    case "$target" in
      /*)
        dir="$(cd -P "$(dirname "$target")" 2>/dev/null && pwd -P)" || break
        ;;
      *)
        dir="$(cd -P "$dir/$(dirname "$target")" 2>/dev/null && pwd -P)" || break
        ;;
    esac
    base="$(basename "$target")"
    hops=$((hops + 1))
  done

  _ip_real="$dir/$base"
}

ip_parse_paths() {
  local file="${1:-}"
  [[ -f "$file" ]] || return 0
  _ip_parse_paths_run 0 "$file"
}

ip_parse_paths_each() {
  (($#)) || return 0
  _ip_parse_paths_run 1 "$@"
}

_ip_parse_paths_run() {
  local each="$1"
  shift
  awk -v each="$each" -f "$IP_RULE_PATHS_AWK" -- "$@" 2>/dev/null
}

IP_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IP_FRONTMATTER_AWK="$IP_LIB_DIR/rule-frontmatter.awk"
IP_RULE_PATHS_AWK="$IP_LIB_DIR/rule-paths.awk"

ip_require_rule_parser() {
  [[ -f "$IP_RULE_PATHS_AWK" ]] && return 0
  printf 'discover.sh: rule path parser not found at %s\n' "$IP_RULE_PATHS_AWK" >&2
  printf 'Without it every path-scoped rule reads as unscoped. This copy is incomplete: reinstall the instruction-placement plugin, or its git hooks if this is a hook copy. Editing the rules or the index does not fix it.\n' >&2
  return 2
}

# rule-frontmatter.awk rows for front matter Claude Code ignores, so the rule loads unscoped
# (https://code.claude.com/docs/en/memory#rules-frontmatter-reference).
ip_frontmatter_findings() {
  local file="${1:-}"
  [[ -f "$file" ]] || return 0
  [[ -f "$IP_FRONTMATTER_AWK" ]] || {
    printf 'discover.sh: front matter screen not found at %s\n' "$IP_FRONTMATTER_AWK" >&2
    return 2
  }
  awk -f "$IP_FRONTMATTER_AWK" -- "$file" 2>/dev/null
}

ip_frontmatter_problem() {
  ip_frontmatter_findings "${1:-}" | awk -F'\t' '$2 == "unparsable" { print $1 "\t" $3; exit }'
}

_ip_rules_under() {
  local rules_dir
  while IFS= read -r rules_dir; do
    [[ -n "$rules_dir" ]] && find -L "$rules_dir" -type f -name '*.md' 2>/dev/null
  done < <(find -L "$1" \( -name .git -o -name node_modules \) -prune -o \
    -type d -path '*/.claude/rules' -print 2>/dev/null)
}

_ip_rule_files() {
  local root="$1" entry path
  if ! git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    _ip_rules_under "$root"
    return 0
  fi
  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    path="$root/$entry"
    case "/$entry/" in
      */.claude/rules/*)
        if [[ -L "$path" && -d "$path" ]]; then
          find -L "$path" -type f -name '*.md' 2>/dev/null
        elif [[ "$entry" == *.md && -f "$path" ]]; then
          printf '%s\n' "$path"
        fi
        ;;
      *) [[ -L "$path" && -d "$path" ]] && _ip_rules_under "$path" ;;
    esac
  done < <(
    git -C "$root" ls-files -z --stage 2>/dev/null | tr '\0' '\n' |
      awk -F'\t' '{
        p = substr($0, length($1) + 2)
        if ($1 ~ /^120000 / || index("/" p "/", "/.claude/rules/")) print p
      }'
    git -C "$root" ls-files -z --others --exclude-standard 2>/dev/null | tr '\0' '\n'
  )
}

ip_discover_rules() {
  local root="${1:-.}"
  [[ -d "$root" ]] || return 0

  local found_file seen_file _ip_real
  seen_file="$(mktemp)" || return 1

  while IFS= read -r found_file; do
    [[ -z "$found_file" ]] && continue
    _ip_realpath_into "$found_file"
    printf '%s\t%s\n' "$_ip_real" "${found_file#"$root"/}" >>"$seen_file"
  done < <(_ip_rule_files "$root")

  LC_ALL=C sort "$seen_file" | awk -F'\t' -v fixture="$IP_FIXTURE_ERE" '
    $2 ~ fixture { next }
    {
      depth = gsub(/\//, "/", $2)
      if (!($1 in best) || depth < bestdepth[$1] ||
          (depth == bestdepth[$1] && $2 < best[$1])) {
        best[$1] = $2
        bestdepth[$1] = depth
      }
    }
    END { for (k in best) print best[k] }
  ' | LC_ALL=C sort

  rm -f "$seen_file"
}

IP_EXCLUDED_TREES=".claude node_modules vendor .git"
IP_FOREIGN_AGENT_TREES=".codex .cursor .gemini .github dot_codex dot_cursor dot_gemini"

IP_FIXTURE_ERE='(^|/)((evals|tests)/fixtures|fixture)/'

_ip_instruction_files() {
  awk -v min="$1" -v fixture="$2" -v excluded="$IP_EXCLUDED_TREES" -v foreign="$IP_FOREIGN_AGENT_TREES" '
    BEGIN {
      split(excluded, ex, " "); for (k in ex) skip[ex[k]] = 1
      split(foreign, others, " "); for (k in others) theirs[others[k]] = 1
    }
    $0 == "" { next }
    fixture != "" && $0 ~ fixture { next }
    {
      n = split($0, seg, "/")
      if (n < min) next
      base = seg[n]
      if (base != "CLAUDE.md" && base != "AGENTS.md") next
      for (i = 1; i < n; i++) {
        if (seg[i] in skip) next
        if (base == "AGENTS.md" && seg[i] in theirs) next
      }
      print
    }
  '
}

ip_discover_nested_instructions() {
  local root="${1:-.}"
  [[ -d "$root" ]] || return 0

  local listing
  if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    listing="$(git -C "$root" ls-files -z 2>/dev/null | tr '\0' '\n')"
  else
    listing="$(cd "$root" && find . -name .git -prune -o -type f \
      \( -name 'CLAUDE.md' -o -name 'AGENTS.md' \) -print 2>/dev/null | sed 's|^\./||')"
  fi

  printf '%s\n' "$listing" | _ip_instruction_files 2 "$IP_FIXTURE_ERE" | LC_ALL=C sort
}

ip_entry_points_on_path() {
  local root="${1:-.}" dir="${2:-.}" base entry
  while :; do
    if [[ "$dir" == "." ]]; then base="$root"; else base="$root/$dir"; fi
    for entry in "$base/CLAUDE.md" "$base/.claude/CLAUDE.md" "$base/CLAUDE.local.md"; do
      [[ -f "$entry" ]] && printf '%s\n' "$entry"
    done
    [[ "$dir" == "." ]] && break
    dir="$(dirname "$dir")"
  done
}

# Claude Code's import parsing skips code spans and fenced code blocks.
# https://code.claude.com/docs/en/memory
_ip_imports_of() {
  local file="$1" dir
  dir="$(cd "$(dirname "$file")" && pwd)"
  awk '
    /^[[:space:]]*```/ { fence = !fence; next }
    fence { next }
    {
      line = $0
      gsub(/`[^`]*`/, "", line)          # drop inline code spans
      gsub(/\\ /, "\001", line)          # an escaped space does not split the token
      n = split(line, tok, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        if (substr(tok[i], 1, 1) == "@" && length(tok[i]) > 1) {
          t = substr(tok[i], 2)
          c = substr(t, 1, 1)
          if (c == "\"" || c == "'"'"'") continue
          sub(/[.,;:)]+$/, "", t)
          gsub(/\001/, " ", t)
          if (t != "") print t
        }
      }
    }
  ' "$file" 2>/dev/null | while IFS= read -r target; do
    case "$target" in
      /*) printf '%s\n' "$target" ;;
      "~"/*) printf '%s\n' "${HOME}/${target#\~/}" ;;
      *) printf '%s\n' "$dir/$target" ;;
    esac
  done
}

_ip_reaches() {
  local from="$1" want="$2" depth="${3:-0}"
  [[ -f "$from" ]] || return 1

  local resolved import_real
  resolved="$(ip_realpath "$from")"
  [[ "$resolved" == "$want" ]] && return 0
  ((depth >= 4)) && return 1

  local imported
  while IFS= read -r imported; do
    [[ -z "$imported" ]] && continue
    import_real="$(ip_realpath "$imported")"
    [[ "$import_real" == "$want" ]] && return 0
    if [[ -f "$import_real" ]] && _ip_reaches "$import_real" "$want" $((depth + 1)); then
      return 0
    fi
  done < <(_ip_imports_of "$from")
  return 1
}

_ip_find_wiring() {
  local root="$1" dir="$2" want="$3" entry
  _ip_wired=""
  _ip_blocker=""
  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    [[ -n "$_ip_blocker" ]] || _ip_blocker="${entry#"$root"/}"
    if _ip_reaches "$entry" "$want" 0; then
      _ip_wired="${entry#"$root"/}"
      return 0
    fi
  done < <(ip_entry_points_on_path "$root" "$dir")
}

ip_index_target_loaded() {
  local root="${1:-.}" target="${2:-}"
  [[ -n "$target" ]] || {
    printf 'UNREACHABLE\tno target given\n'
    return 1
  }

  local abs_target
  case "$target" in
    /*) abs_target="$(ip_realpath "$target")" ;;
    *) abs_target="$(ip_realpath "$root/$target")" ;;
  esac
  if [[ ! -f "$abs_target" ]]; then
    printf 'UNREACHABLE\t%s does not exist\n' "$target"
    return 1
  fi

  case "$target" in
    CLAUDE.md | CLAUDE.local.md | .claude/CLAUDE.md)
      printf 'LOADED\t%s is a root memory file, loaded at session start\n' "$target"
      return 0
      ;;
    *) ;;
  esac

  local target_dir="."
  [[ "$target" == /* ]] || target_dir="$(dirname "$target")"

  local _ip_wired _ip_blocker
  _ip_find_wiring "$root" "$target_dir" "$abs_target"
  if [[ -n "$_ip_wired" ]]; then
    printf 'LOADED\t%s reaches %s\n' "$_ip_wired" "$target"
    return 0
  fi

  if [[ -z "$_ip_blocker" && ("$target" == AGENTS.md || "$target" == */AGENTS.md) ]]; then
    printf 'NATIVE\t%s is not blocked: no CLAUDE.md, .claude/CLAUDE.md or CLAUDE.local.md on its path, so Claude Code reads it directly where AGENTS.md support is available\n' \
      "$target"
    return 0
  fi

  printf 'UNREACHABLE\t%s is not imported by any memory file on its path%s\n' \
    "$target" \
    "${_ip_blocker:+, and $_ip_blocker is read instead of it}"
  return 1
}
