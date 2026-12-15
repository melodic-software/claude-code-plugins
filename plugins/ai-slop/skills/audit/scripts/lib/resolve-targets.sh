# shellcheck shell=bash

PROSE_EXTENSIONS=(md)

list_tracked_markdown() {
  local -a globs=("${PROSE_EXTENSIONS[@]/#/*.}")
  git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$1" -c core.quotePath=false ls-files -- "${globs[@]}"
}

walk_markdown_files() {
  find "$1" -name '*.md' -type f 2>/dev/null
}

normalize_dir_target() {
  local dir="${1%/}"
  if [[ -z "$dir" || "$dir" == [A-Za-z]: ]]; then
    printf '%s\n' "$1"
    return 0
  fi
  printf '%s\n' "$dir"
}

list_tracked_or_fallback() {
  local dir="$1" mode="$2" inside listing status rel

  if ! command -v git >/dev/null 2>&1; then
    if [[ "$mode" == walk ]]; then
      echo "detect.sh: git is not on PATH; directory $dir expanded via filesystem walk (tracked-files-only is not achievable)" >&2
      walk_markdown_files "$dir"
    else
      echo "detect.sh: git is not on PATH; a bare invocation has no tracked markdown to list (pass paths explicitly)" >&2
    fi
    return 0
  fi

  inside="$(git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$dir" rev-parse --is-inside-work-tree 2>/dev/null)"
  status=$?
  if [[ "$mode" == walk ]]; then
    if [[ "$status" -ne 0 ]]; then
      echo "detect.sh: git could not confirm a work tree under $dir (exit $status); expanding via filesystem walk" >&2
    fi
    if [[ "$status" -ne 0 || "$inside" != "true" ]]; then
      walk_markdown_files "$dir"
      return 0
    fi
  elif [[ "$status" -ne 0 || "$inside" != "true" ]]; then
    echo "detect.sh: git could not confirm a work tree at $dir; a bare invocation has no tracked markdown to list (pass paths explicitly)" >&2
    return 0
  fi

  listing="$(list_tracked_markdown "$dir")"
  status=$?
  if [[ "$status" -ne 0 ]]; then
    if [[ "$mode" == walk ]]; then
      echo "detect.sh: git ls-files failed under $dir (exit $status); that directory expanded to nothing" >&2
    else
      echo "detect.sh: git ls-files failed in $dir (exit $status); nothing was scanned" >&2
    fi
    return 0
  fi

  if [[ "$mode" != walk ]]; then
    [[ -n "$listing" ]] && printf '%s\n' "$listing"
    return 0
  fi
  local sep=/
  [[ "$dir" == */ || "$dir" == *\\ ]] && sep=""
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    printf '%s%s%s\n' "$dir" "$sep" "$rel"
  done <<<"$listing"
}

expand_dir_target() {
  list_tracked_or_fallback "$(normalize_dir_target "$1")" walk
}

list_repo_markdown() {
  list_tracked_or_fallback "$1" none
}

declare -gA LINK_TREES=()
LINK_TREE=""
LINK_ROOT=""
SKIPPED_PATHS=()

target_excluded() { return 1; }

# The repository that holds repo_root is the one being audited, so a link on
# the way to it does not bound the files inside it.
find_link_root() {
  local d
  LINK_ROOT=""
  d="$(CDPATH='' cd -P -- "$1" 2>/dev/null && pwd -P)"
  while [[ -n "$d" ]]; do
    if [[ -e "$d/.git" ]]; then
      LINK_ROOT="$d"
      return 0
    fi
    d="${d%/*}"
  done
}

# Drop each `..` with the directory before it, except after a symlink, where
# `..` is the parent of the link's target and the link must stay visible.
collapse_dotdot() {
  local d="$1" out="" c
  local -a parts=()
  if [[ "$d" != /* ]]; then
    out="${d%%/*}"
    d="${d#*/}"
  fi
  IFS=/ read -r -a parts <<<"$d"
  for c in ${parts[@]+"${parts[@]}"}; do
    case "$c" in
      '' | .) ;;
      ..)
        if [[ -L "$out" || "$out" == */.. ]]; then out+=/..; else out="${out%/*}"; fi
        ;;
      *) out+="/$c" ;;
    esac
  done
  COLLAPSED="${out:-/}"
}

find_link_tree() {
  local p="$1" d key need=0 tree="" win=0
  [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]] && win=1
  ((win)) && p="${p//\\//}"
  [[ -L "$p" ]] && need=1
  if [[ "$p" == */* ]]; then
    d="${p%/*}"
    d="${d:-/}"
  else
    d=.
  fi
  [[ "$d" == /* ]] || { ((win)) && [[ "$d" == [A-Za-z]:* ]]; } || d="$PWD/$d"
  if [[ "$d/" == */../* ]]; then
    collapse_dotdot "$d"
    d="$COLLAPSED"
  fi
  key="$need|$d"
  if [[ -n "${LINK_TREES["$key"]+set}" ]]; then
    LINK_TREE="${LINK_TREES["$key"]}"
    return 0
  fi
  while :; do
    while [[ "$d" == ?*/ ]]; do d="${d%/}"; done
    if [[ -e "$d/.git" ]]; then
      if ((need)); then
        tree="$d"
        need=0
      fi
      [[ -n "$LINK_ROOT" && "$d" -ef "$LINK_ROOT" ]] && break
    fi
    [[ -L "$d" ]] && need=1
    [[ "$d" == / || "$d" != */* ]] && break
    d="${d%/*}"
    d="${d:-/}"
  done
  LINK_TREES["$key"]="$tree"
  LINK_TREE="$tree"
}

path_readable() {
  local p="$1" real_top real prefix tool
  find_link_tree "$p"
  [[ -n "$LINK_TREE" ]] || return 0
  for tool in realpath git; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "detect.sh: $tool is not on PATH; skipped a symlinked path inside a repository: $p" >&2
      return 1
    fi
  done
  real_top="$(realpath -- "$LINK_TREE" 2>/dev/null)"
  real="$(realpath -- "$p" 2>/dev/null)"
  prefix="${real_top%/}/"
  if [[ -n "$real_top" && "$real" == "$prefix"?* ]] &&
    git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$real_top" ls-files --error-unmatch -- ":(literal)${real#"$prefix"}" >/dev/null 2>&1; then
    return 0
  fi
  echo "detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $p -> ${real:-(unresolvable)}" >&2
  return 1
}

resolve_targets() {
  local -n dest_ref="$1"
  local repo_root="$2" paths_file="$3" offset="$4" limit="$5" skip_window="$6"
  shift 6
  local -a raw=("$@")
  local line rest t end p
  local -a expanded=() windowed=() files=()
  LINK_TREES=()
  SKIPPED_PATHS=()
  find_link_root "$repo_root"

  if [[ -n "$paths_file" ]]; then
    if [[ ! -r "$paths_file" ]]; then
      echo "detect.sh: cannot read --paths-file: $paths_file" >&2
      return 2
    fi
    while IFS= read -r line || [[ -n $line ]]; do
      [[ -n "${line//[[:space:]]/}" ]] || continue
      rest="${line#*$'\t'}"
      [[ "$rest" != "$line" && "$rest" != *$'\t'* ]] && line="$rest"
      raw+=("$line")
    done <"$paths_file"
    if [[ "${#raw[@]}" -eq 0 ]]; then
      echo "detect.sh: --paths-file lists no paths; nothing was scanned: $paths_file" >&2
    fi
  elif [[ "${#raw[@]}" -eq 0 ]]; then
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      raw+=("$repo_root/$line")
    done < <(list_repo_markdown "$repo_root")
  fi

  for t in ${raw[@]+"${raw[@]}"}; do
    if [[ -d "$t" ]]; then
      while IFS= read -r line; do
        [[ -n "$line" ]] && expanded+=("$line")
      done < <(expand_dir_target "$t")
    else
      expanded+=("$t")
    fi
  done

  mapfile -t windowed < <(printf '%s\n' ${expanded[@]+"${expanded[@]}"} | sort -u)
  if [[ "$skip_window" -eq 0 ]] && [[ "$offset" -gt 0 || "$limit" -gt 0 ]]; then
    end="${#windowed[@]}"
    [[ "$limit" -gt 0 ]] && end=$((offset + limit))
    mapfile -t windowed < <(printf '%s\n' ${windowed[@]+"${windowed[@]}"} | awk -v s="$offset" -v e="$end" 'NR > s && NR <= e')
  fi

  for p in ${windowed[@]+"${windowed[@]}"}; do
    [[ -f "$p" ]] || continue
    if ! target_excluded "$p" && ! path_readable "$p"; then
      SKIPPED_PATHS+=("$p")
      continue
    fi
    files+=("$p")
  done

  # shellcheck disable=SC2034  # nameref: writes the caller's array
  dest_ref=(${files[@]+"${files[@]}"})
}
