#!/usr/bin/env bash
# shellcheck disable=SC2034 # worktree-reap.sh reads RECOVERY_REASON and the RECOVERY_* counters

RECOVERY_REFS=0 RECOVERY_REFS_KIB=0 RECOVERY_ARCHIVES=0 RECOVERY_ARCHIVES_KIB=0
RECOVERY_EXPIRED_REFS=0 RECOVERY_EXPIRED_ARCHIVES=0
RECOVERY_BUILD_OUTPUT=()

recovery_stamp() { TZ=UTC0 printf '%(%Y%m%dT%H%M%S)TZ' "$1"; }

recovery_name() {
  local id
  id="$(printf '%s' "$3" | git -C "$1" hash-object --stdin)" || return 1
  printf '%s-%s-%s.tar.gz' "$2" "${3//[^A-Za-z0-9._-]/-}" "${id:0:12}"
}

recovery_file_id() {
  [[ -f "$1" && ! -L "$1" ]] && LC_ALL=C stat -c '%h %Y %s %d %i %y %z' -- "$1" # portability-ok: GNU stat only, otherwise preserve the file
}

recovery_direct_ref() {
  local actual
  actual="$(git -C "$1" for-each-ref --format='%(refname):%(objectname):%(objecttype)%(symref)' "$2" 2>/dev/null)" &&
    [[ "$actual" == "$2:$3:commit" ]]
}

recovery_plain_path() {
  local p win paths=""
  for p in "$@"; do
    [[ -n "$p" && "/$p/" != */../* ]] || return 1
    [[ "$p" == /* || "$p" == [a-zA-Z]:/* ]] || p="$PWD/$p"
    case "$OSTYPE" in
      msys* | cygwin*)
        win="$(cygpath -aw -- "$p")" || return 1
        paths+="${paths:+|}$win"
        ;;
      *) ;;
    esac
    while [[ "$p" == */* ]]; do
      [[ ! -L "$p" ]] || return 1
      p="${p%/*}"
    done
  done
  [[ -n "$paths" ]] || return 0
  # shellcheck disable=SC2016 # PowerShell variables
  RECOVERY_PATHS="$paths" powershell.exe -NoProfile -NonInteractive -Command '
    $ErrorActionPreference = "Stop"
    foreach ($path in $env:RECOVERY_PATHS.Split("|")) {
      for ($p=$path; $p; $p=[IO.Path]::GetDirectoryName($p)) {
        try { if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) { exit 1 } }
        catch [IO.FileNotFoundException] {} catch [IO.DirectoryNotFoundException] {}
      }
    }
    exit 0'
}

recovery_dir() {
  if git -C "$1" check-ignore -q .work/reaped/MANIFEST.txt 2>/dev/null; then
    printf '%s/.work/reaped' "$1"
  else
    local slug="${1#/}"
    printf '%s/reaped/%s' "$2" "${slug//[^A-Za-z0-9._-]/-}"
  fi
}

recovery_branch_slug() {
  local branch="${1:-}" head="${2:-}" wt_path="${3:-}" ph=""
  if [[ -n "$branch" && "$branch" != "(detached)" && "$branch" != "-" &&
    "$branch" =~ ^[A-Za-z0-9_][A-Za-z0-9_./-]*$ && "$branch" != *..* ]]; then
    printf '%s' "$branch"
  elif [[ -n "$wt_path" ]]; then
    ph="$(printf '%s' "$wt_path" | git hash-object --stdin 2>/dev/null)" || ph=""
    printf 'detached-%s-%s' "${head:0:12}" "${ph:0:8}"
  else
    printf 'detached-%s' "${head:0:12}"
  fi
}

recovery_list_files() {
  local wt="$1" out="$2" raw item sub
  shift 2
  local -a excl=() prune=()
  for item in "$@"; do
    excl+=(-x "$item")
    if ((${#prune[@]} > 0)); then
      prune+=(-o)
    fi
    prune+=(-name "$item")
  done
  local -a find_expr=(! -type d -print0)
  ((${#prune[@]} == 0)) || find_expr=(\( "${prune[@]}" \) -prune -o "${find_expr[@]}")
  raw="$(mktemp)" || return 1
  if ! git -C "$wt" ls-files -o -z ${excl[@]+"${excl[@]}"} >"$raw" 2>/dev/null; then
    rm -f -- "$raw"
    return 1
  fi
  : >"$out"
  local list_rc=0
  while IFS= read -r -d '' item; do
    [[ -n "$item" ]] || continue
    if [[ "$item" == */ ]]; then
      sub="${item%/}"
      if [[ -d "$wt/$sub" && ! -L "$wt/$sub" ]]; then
        local sub_rel="./${sub#./}" sub_f=""
        (cd -- "$wt" && find -P "$sub_rel" "${find_expr[@]}") >"$raw.sub" 2>/dev/null || {
          list_rc=1
          break
        }
        while IFS= read -r -d '' sub_f; do
          printf '%s\0' "${sub_f#./}"
        done <"$raw.sub"
        rm -f -- "$raw.sub"
      fi
    else
      printf '%s\0' "$item"
    fi
  done <"$raw" >>"$out"
  if ((list_rc == 0)); then
    if git -C "$wt" diff --name-only -z --no-renames --ignore-submodules=all --diff-filter=d HEAD -- >"$raw" 2>/dev/null; then
      while IFS= read -r -d '' item; do
        [[ -n "$item" ]] || continue
        if [[ -L "$wt/$item" || (-f "$wt/$item") ]]; then
          printf '%s\0' "$item"
        fi
      done <"$raw" >>"$out"
    else
      list_rc=1
    fi
  fi
  rm -f -- "$raw"
  return "$list_rc"
}

recovery_tracked_diff_bytes() {
  local wt="$1" b1=0 b2=0
  b1="$(git -C "$wt" diff --binary --no-renames --ignore-submodules=all HEAD -- 2>/dev/null | wc -c | tr -d '[:space:]')" || b1=0
  b2="$(git -C "$wt" diff --cached --binary --no-renames --ignore-submodules=all HEAD -- 2>/dev/null | wc -c | tr -d '[:space:]')" || b2=0
  printf '%s\n' "$((${b1:-0} + ${b2:-0}))"
}

recovery_bytes() {
  local tmp bytes patch_bytes
  tmp="$(mktemp)" || {
    printf '0\n'
    return 0
  }
  if recovery_list_files "$1" "$tmp" "${@:2}"; then
    bytes="$( (cd -- "$1" && xargs -0 -r stat --printf '%s\n' --) <"$tmp" 2>/dev/null | # portability-ok: GNU stat only; elsewhere the archive write fails as well
      awk '{ s += $1 } END { print s + 0 }')"
  else
    bytes=0
  fi
  rm -f -- "$tmp"
  patch_bytes="$(recovery_tracked_diff_bytes "$1")"
  printf '%s\n' "$((${bytes:-0} + ${patch_bytes:-0}))"
}

recovery_archive() {
  local wt="$1" head="$2" branch="$3" archive="$4" tmp list n entries
  local -a meta=(MANIFEST.txt)
  tmp="$(mktemp -d)" || return 1
  list="$tmp/list"
  if ! git -C "$wt" diff --binary --no-renames --ignore-submodules=all HEAD -- >"$tmp/TRACKED.patch" 2>/dev/null ||
    ! git -C "$wt" diff --cached --binary --no-renames --ignore-submodules=all HEAD -- >"$tmp/INDEX.patch" 2>/dev/null; then
    rm -rf -- "$tmp"
    return 1
  fi
  [[ -s "$tmp/TRACKED.patch" ]] && meta+=(TRACKED.patch)
  [[ -s "$tmp/INDEX.patch" ]] && meta+=(INDEX.patch)
  if ! recovery_list_files "$wt" "$list" "${@:5}" ||
    ! { printf 'worktree\t%s\nhead\t%s\nbranch\t%s\n' "$wt" "$head" "$branch" &&
      (cd -- "$wt" && xargs -0 -r stat --printf '%s\t%Z\t%n\n' --) <"$list"; } >"$tmp/MANIFEST.txt" 2>/dev/null || # portability-ok: GNU stat only; elsewhere the write fails and the worktree is kept
    ! tar -czf "$archive" -C "$tmp" "${meta[@]}" -C "$wt" --null -T "$list" 2>/dev/null ||
    ! gzip -t -- "$archive" 2>/dev/null; then
    rm -rf -- "$tmp"
    rm -f -- "$archive"
    return 1
  fi
  n="$(tr -cd '\0' <"$list" | wc -c)"
  entries="$(tar -tzf "$archive" 2>/dev/null | awk '!/\/$/ { c++ } END { print c + 0 }')"
  rm -rf -- "$tmp"
  ((entries == n + ${#meta[@]})) || {
    rm -f -- "$archive"
    return 1
  }
}

recovery_enter_dir() {
  local dir="$1" file="$2"
  [[ ! -e "$dir/$file" && ! -L "$dir/$file" ]] || return 1
  if [[ ! -d "$dir" ]]; then
    recovery_plain_path "$dir" && mkdir -p -- "$dir" || return 1
  fi
  cd -P -- "$dir" || return 1
  [[ ! -e "$file" && ! -L "$file" && . -ef "$dir" ]] && recovery_plain_path "$dir"
}

recovery_within_limits() {
  local kib="$1" max_mib="$2" min_pct="$3" pct
  pct="$(df -Pk -- . | awk 'NR==2 {sub("%", "", $5); print 100 - $5}')"
  [[ "$kib" =~ ^[0-9]+$ ]] || return 1
  if ((kib > max_mib * 1024)); then
    printf archive-too-large
    return 1
  elif [[ ! "$pct" =~ ^[0-9]+$ ]] || ((pct < min_pct)); then
    printf low-disk
    return 1
  fi
}

recovery_publish() (
  umask 077
  local repo="$1" wt="$2" branch="$3" head="$4" dir="$5" ref="$6" tmp archive kib name b keep=()
  local max_mib="$7" min_pct="$8" file="$9" common identity
  shift 9
  common="$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)" || return 1
  recovery_enter_dir "$dir" "$file" || return 1
  tmp="$(mktemp -d ./.recovery.XXXXXXXX)" || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  archive="$tmp/archive.tar.gz"
  for name in "$@"; do
    for b in ${RECOVERY_BUILD_OUTPUT[@]+"${RECOVERY_BUILD_OUTPUT[@]}"}; do [[ "$name" == "$b" ]] && continue 2; done
    keep+=("$name")
  done
  if ((${#keep[@]} < $# && $(recovery_bytes "$wt" ${keep[@]+"${keep[@]}"}) <= max_mib * 1048576)) &&
    recovery_archive "$wt" "$head" "$branch" "$archive" ${keep[@]+"${keep[@]}"}; then
    kib="$(du -k -- "$archive" | cut -f1)"
    ((kib <= max_mib * 1024)) || rm -f -- "$archive"
  fi
  if [[ ! -e "$archive" ]]; then
    recovery_archive "$wt" "$head" "$branch" "$archive" "$@" || return 1
    kib="$(du -k -- "$archive" | cut -f1)"
  fi
  recovery_within_limits "$kib" "$max_mib" "$min_pct" || return 1
  recovery_plain_path "$dir/$file" "$common/$ref" && [[ . -ef "$dir" ]] || return 1
  git -C "$repo" symbolic-ref -q "$ref" >/dev/null 2>&1 && return 1
  ln -T -- "$archive" "$file" && [[ "$archive" -ef "$file" ]] && rm -- "$archive" || return 1
  identity="$(recovery_file_id "$file")" || return 1
  if ! git -C "$repo" update-ref --no-deref "$ref" "$head" "" 2>/dev/null; then
    [[ "$(recovery_file_id "$file")" == "$identity" ]] && rm -- "$file"
    return 1
  fi
  [[ . -ef "$dir" && "$(recovery_file_id "$file")" == "$identity" ]] && recovery_plain_path "$dir/$file" || return 1
  printf '%s\t%s' "$kib" "$identity"
)

recovery_accept() {
  local kib
  IFS=$'\t' read -r kib RECOVERY_ARCHIVE_ID <<<"$1"
  [[ "$kib" =~ ^[0-9]+$ && "$RECOVERY_ARCHIVE_ID" == '1 '* ]] || return 1
  RECOVERY_REASON=""
  RECOVERY_ARCHIVE="$2"
  RECOVERY_ARCHIVES=$((RECOVERY_ARCHIVES + 1))
  RECOVERY_ARCHIVES_KIB=$((RECOVERY_ARCHIVES_KIB + kib))
}

recovery_write() {
  local dir="$5" stamp file ref result
  RECOVERY_REASON="recovery-failed" RECOVERY_ARCHIVE_ID=""
  [[ -n "$dir" ]] || return 1
  [[ "$dir" == /* || "$dir" == [a-zA-Z]:/* ]] || dir="$PWD/$dir"
  stamp="$(recovery_stamp "$6")"
  file="$(recovery_name "$1" "$stamp" "$3")" || return 1
  ref="refs/reaped/$stamp/$3"
  if ! result="$(recovery_publish "$1" "$2" "$3" "$4" "$dir" "$ref" "$7" "$8" "$file" "${@:9}")"; then
    RECOVERY_REASON="${result:-recovery-failed}"
    return 1
  fi
  recovery_accept "$result" "$dir/$file" || return 1
  RECOVERY_REPO="$1" RECOVERY_REF="$ref"
  RECOVERY_REFS=$((RECOVERY_REFS + 1))
}

recovery_valid() {
  local ref common
  ref="refs/reaped/$(recovery_stamp "$4")/$2" || return 1
  [[ -n "${RECOVERY_ARCHIVE_ID:-}" && "$1" == "$RECOVERY_REPO" && "$ref" == "$RECOVERY_REF" ]] || return 1
  common="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)" || return 1
  recovery_plain_path "$RECOVERY_ARCHIVE" "$common/$ref" && recovery_direct_ref "$1" "$ref" "$3" &&
    [[ "$(recovery_file_id "$RECOVERY_ARCHIVE")" == "$RECOVERY_ARCHIVE_ID" ]]
}

recovery_enter_expirable() {
  local dir="$1" file="$2" cutoff="$3" links mtime size rest
  local limit=$((${max_archive_mib:-1024} * 1048576))
  cd -P -- "$dir" && [[ . -ef "$dir" && -f "$file" && ! -L "$file" ]] || return 1
  before="$(recovery_file_id "$file")" || return 1
  read -r links mtime size rest <<<"$before"
  ((links == 1 && mtime < cutoff && size <= limit)) || return 1
  recovery_plain_path "$dir/$file"
}

recovery_manifest() {
  with_timeout 120 gzip -dc -- "$1" 2>/dev/null | tar -xOf - MANIFEST.txt 2>/dev/null
}

recovery_unlink_same() {
  local dir="$1" file="$2" before="$3"
  recovery_plain_path "$dir/$file" &&
    [[ . -ef "$dir" && "$(recovery_file_id "$file")" == "$before" ]] && rm -- "$file"
}

recovery_expire_archive() (
  local dir="$1" file="$2" ref="$3" oid="$4" cutoff="$5" repo="$6" before
  recovery_enter_expirable "$dir" "$file" "$cutoff" || return 1
  set -o pipefail
  recovery_manifest "$file" |
    awk -v oid="$oid" -v branch="${ref#refs/reaped/*/}" '
      NR == 1 && !/^worktree\t./ { exit 1 }
      NR == 2 && $0 != "head\t" oid { exit 1 }
      NR == 3 && $0 != "branch\t" branch { exit 1 }
      END { if (NR < 3) exit 1 }' || return 1
  recovery_direct_ref "$repo" "$ref" "$oid" && recovery_unlink_same "$dir" "$file" "$before"
)

recovery_expire() {
  local ref_cut arch_cut ref stamp branch oid kind sym file common="" dir="$2" LC_ALL=C
  [[ -n "$dir" ]] || return 0
  [[ "$dir" == /* || "$dir" == [a-zA-Z]:/* ]] || dir="$PWD/$dir"
  ref_cut="$(recovery_stamp "$(($3 - 90 * 86400))")"
  arch_cut="$(recovery_stamp "$(($3 - 30 * 86400))")"
  while read -r ref oid kind sym; do
    [[ "$kind" == commit && -z "$sym" && "$ref" =~ ^refs/reaped/([0-9]{8}T[0-9]{6}Z)/([A-Za-z0-9_][A-Za-z0-9_./-]*)$ ]] || continue
    stamp="${BASH_REMATCH[1]}" branch="${BASH_REMATCH[2]}"
    [[ "$stamp" < "$arch_cut" ]] || continue
    if [[ -z "$common" ]]; then
      common="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)" || return 0
      recovery_plain_path "$dir" "$common/refs/reaped" || return 0
    fi
    worktree_timestamp_valid "${stamp:0:4}-${stamp:4:2}-${stamp:6:5}:${stamp:11:2}:${stamp:13:3}" || continue
    file="$(recovery_name "$1" "$stamp" "$branch")" || continue
    if [[ -e "$dir/$file" || -L "$dir/$file" ]]; then
      recovery_expire_archive "$dir" "$file" "$ref" "$oid" "$(($3 - 30 * 86400))" "$1" || continue
      RECOVERY_EXPIRED_ARCHIVES=$((RECOVERY_EXPIRED_ARCHIVES + 1))
    fi
    [[ "$stamp" < "$ref_cut" ]] || continue
    recovery_plain_path "$dir" "$common/$ref" || continue
    git -C "$1" update-ref --no-deref -d "$ref" "$oid" && RECOVERY_EXPIRED_REFS=$((RECOVERY_EXPIRED_REFS + 1))
  done < <(git -C "$1" for-each-ref --format='%(refname) %(objectname) %(objecttype) %(symref)' refs/reaped/ 2>/dev/null)
  return 0
}

recovery_count() {
  local n kib f
  n="$(git -C "$1" for-each-ref --format=x refs/reaped/ 2>/dev/null | grep -c x)"
  RECOVERY_REFS=$((RECOVERY_REFS + n))
  if ((n)); then
    kib="$(git -C "$1" rev-list --disk-usage --objects --glob=refs/reaped --not --branches --remotes 2>/dev/null)"
    [[ "$kib" =~ ^[0-9]+$ ]] && RECOVERY_REFS_KIB=$((RECOVERY_REFS_KIB + kib / 1024))
  fi
  [[ -d "$2" ]] && recovery_plain_path "$2" || return 0
  for f in "$2"/*.tar.gz; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    kib="$(du -k -- "$f" | cut -f1)"
    RECOVERY_ARCHIVES=$((RECOVERY_ARCHIVES + 1))
    RECOVERY_ARCHIVES_KIB=$((RECOVERY_ARCHIVES_KIB + ${kib:-0}))
  done
}
