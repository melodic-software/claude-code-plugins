#!/usr/bin/env bash
# shellcheck disable=SC2034 # worktree-reap.sh reads RECOVERY_REASON and the RECOVERY_* counters

RECOVERY_REFS=0 RECOVERY_REFS_KIB=0 RECOVERY_ARCHIVES=0 RECOVERY_ARCHIVES_KIB=0
RECOVERY_EXPIRED_REFS=0 RECOVERY_EXPIRED_ARCHIVES=0
RECOVERY_BUILD_OUTPUT=()

recovery_stamp() { TZ=UTC0 printf '%(%Y%m%dT%H%M%S)TZ' "$1"; }

recovery_dir() {
  if git -C "$1" check-ignore -q .work/reaped/MANIFEST.txt 2>/dev/null; then
    printf '%s/.work/reaped' "$1"
  else
    local slug="${1#/}"
    printf '%s/reaped/%s' "$2" "${slug//[^A-Za-z0-9._-]/-}"
  fi
}

recovery_bytes() {
  local excl=() name
  for name in "${@:2}"; do excl+=(-x "$name"); done
  git -C "$1" ls-files -o -z ${excl[@]+"${excl[@]}"} 2>/dev/null |
    (cd -- "$1" && xargs -0 -r stat --printf '%s\n' --) 2>/dev/null | # portability-ok: GNU stat only; elsewhere the archive write fails as well
    awk '{ s += $1 } END { print s + 0 }'
}

recovery_archive() {
  local wt="$1" head="$2" branch="$3" archive="$4" tmp list n entries excl=() name
  for name in "${@:5}"; do excl+=(-x "$name"); done
  tmp="$(mktemp -d)" || return 1
  list="$tmp/list"
  if ! git -C "$wt" ls-files -o -z ${excl[@]+"${excl[@]}"} >"$list" 2>/dev/null ||
    ! { printf 'worktree\t%s\nhead\t%s\nbranch\t%s\n' "$wt" "$head" "$branch" &&
      (cd -- "$wt" && xargs -0 -r stat --printf '%s\t%Z\t%n\n' --) <"$list"; } >"$tmp/MANIFEST.txt" 2>/dev/null || # portability-ok: GNU stat only; elsewhere the write fails and the worktree is kept
    ! tar -czf "$archive" -C "$tmp" MANIFEST.txt -C "$wt" --null -T "$list" 2>/dev/null ||
    ! gzip -t -- "$archive" 2>/dev/null; then
    rm -rf -- "$tmp" "$archive"
    return 1
  fi
  n="$(tr -cd '\0' <"$list" | wc -c)"
  entries="$(tar -tzf "$archive" 2>/dev/null | grep -c -v '/$')"
  rm -rf -- "$tmp"
  ((entries == n + 1)) || {
    rm -f -- "$archive"
    return 1
  }
}

recovery_write() {
  local repo="$1" wt="$2" branch="$3" head="$4" dir="$5" stamp archive kib pct id name b keep=()
  stamp="$(recovery_stamp "$6")"
  RECOVERY_REASON="recovery-failed"
  for name in "${@:9}"; do
    for b in ${RECOVERY_BUILD_OUTPUT[@]+"${RECOVERY_BUILD_OUTPUT[@]}"}; do [[ "$name" == "$b" ]] && continue 2; done
    keep+=("$name")
  done
  id="$(printf '%s' "$branch" | git hash-object --stdin)" || return 1
  archive="$dir/$stamp-${branch//[^A-Za-z0-9._-]/-}-${id:0:12}.tar.gz"
  [[ ! -e "$archive" ]] || return 1
  mkdir -p -- "$dir" || return 1
  if ((${#keep[@]} < $# - 8 && $(recovery_bytes "$wt" ${keep[@]+"${keep[@]}"}) <= $7 * 1048576)) &&
    recovery_archive "$wt" "$head" "$branch" "$archive" ${keep[@]+"${keep[@]}"}; then
    kib="$(du -k -- "$archive" | cut -f1)"
    ((kib <= $7 * 1024)) || rm -f -- "$archive"
  fi
  if [[ ! -e "$archive" ]]; then
    recovery_archive "$wt" "$head" "$branch" "$archive" "${@:9}" || return 1
    kib="$(du -k -- "$archive" | cut -f1)"
  fi
  pct="$(df -Pk -- "$dir" | awk 'NR==2 {sub("%", "", $5); print 100 - $5}')"
  if ((kib > $7 * 1024)); then
    RECOVERY_REASON="archive-too-large"
  elif [[ ! "$pct" =~ ^[0-9]+$ ]] || ((pct < $8)); then
    RECOVERY_REASON="low-disk"
  elif git -C "$repo" update-ref "refs/reaped/$stamp/$branch" "$head" "" 2>/dev/null; then
    RECOVERY_REASON=""
    RECOVERY_ARCHIVE="$archive"
    RECOVERY_REFS=$((RECOVERY_REFS + 1))
    RECOVERY_ARCHIVES=$((RECOVERY_ARCHIVES + 1))
    RECOVERY_ARCHIVES_KIB=$((RECOVERY_ARCHIVES_KIB + kib))
    return 0
  fi
  rm -f -- "$archive"
  return 1
}

recovery_expire() {
  local ref_cut arch_cut ref stamp f
  ref_cut="$(recovery_stamp "$(($3 - 90 * 86400))")"
  arch_cut="$(recovery_stamp "$(($3 - 30 * 86400))")"
  while IFS= read -r ref; do
    stamp="${ref#refs/reaped/}"
    stamp="${stamp%%/*}"
    [[ "$stamp" < "$ref_cut" ]] && git -C "$1" update-ref -d "$ref" && RECOVERY_EXPIRED_REFS=$((RECOVERY_EXPIRED_REFS + 1))
  done < <(git -C "$1" for-each-ref --format='%(refname)' refs/reaped/ 2>/dev/null)
  for f in "$2"/*.tar.gz; do
    [[ -f "$f" ]] || continue
    stamp="${f##*/}"
    [[ "${stamp:0:16}" < "$arch_cut" ]] && rm -f -- "$f" && RECOVERY_EXPIRED_ARCHIVES=$((RECOVERY_EXPIRED_ARCHIVES + 1))
  done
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
  for f in "$2"/*.tar.gz; do
    [[ -f "$f" ]] || continue
    kib="$(du -k -- "$f" | cut -f1)"
    RECOVERY_ARCHIVES=$((RECOVERY_ARCHIVES + 1))
    RECOVERY_ARCHIVES_KIB=$((RECOVERY_ARCHIVES_KIB + ${kib:-0}))
  done
}
