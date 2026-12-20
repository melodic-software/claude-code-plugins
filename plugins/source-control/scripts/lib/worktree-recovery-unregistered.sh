#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # sourced after lib/worktree-recovery.sh; callers read RECOVERY_*

recovery_hash_str() {
  local h
  if command -v sha256sum >/dev/null 2>&1; then
    h="$(printf '%s' "$1" | sha256sum)" || return 1
  elif command -v shasum >/dev/null 2>&1; then
    h="$(printf '%s' "$1" | shasum -a 256)" || return 1
  else
    h="$(printf '%s' "$1" | git hash-object --stdin 2>/dev/null)" || return 1
  fi
  printf '%s' "${h%% *}"
}

recovery_unregistered_name() {
  local stamp="$1" entry="$2" base id
  base="${entry##*/}"
  id="$(recovery_hash_str "$entry")" || return 1
  printf '%s-%s-%s.tar.gz' "$stamp" "${base//[^A-Za-z0-9._-]/-}" "${id:0:12}"
}

recovery_unregistered_fingerprint() {
  local entry="$1" kind="$2" fp_meta=""
  if [[ "$kind" == file ]]; then
    [[ -f "$entry" && ! -L "$entry" ]] || return 1
    # portability-ok: GNU stat only; elsewhere archiving fails closed too
    fp_meta="$(LC_ALL=C stat -c '%h %Y %Z %s %d %i' -- "$entry" 2>/dev/null)" || return 1
    {
      printf '%s\n' "$fp_meta"
      cksum -- "$entry" 2>/dev/null
    } | cksum
    return 0
  fi
  [[ "$kind" == dir && -d "$entry" && ! -L "$entry" ]] || return 1
  fp_meta="$(
    set -o pipefail
    cd -- "$entry" &&
      find -P . -print0 2>/dev/null | LC_ALL=C sort -z |
      xargs -0 -r stat -c '%n|%F|%s|%Y|%Z' -- 2>/dev/null # portability-ok: GNU stat only; elsewhere archiving fails closed too
  )" || return 1
  [[ -n "$fp_meta" ]] || return 1
  printf '%s\n' "$fp_meta" | cksum
}

recovery_unregistered_archive() {
  local entry="$1" kind="$2" stamp="$3" archive="$4" tmp list n entries parent_dir base rel
  tmp="$(mktemp -d)" || return 1
  list="$tmp/list"
  if [[ "$kind" == file ]]; then
    [[ -f "$entry" && ! -L "$entry" ]] || {
      rm -rf -- "$tmp"
      return 1
    }
    parent_dir="${entry%/*}"
    [[ "$parent_dir" == "$entry" ]] && parent_dir="."
    base="${entry##*/}"
    printf '%s\0' "$base" >"$list"
    if ! {
      printf 'unregistered\t%s\nkind\tfile\nstamp\t%s\n' "$entry" "$stamp"
      (cd -- "$parent_dir" && stat --printf '%s\t%Z\t%n\n' -- "$base") # portability-ok: GNU stat only; elsewhere the write fails and the entry is kept
    } >"$tmp/MANIFEST.txt" 2>/dev/null ||
      ! tar -czf "$archive" -C "$tmp" MANIFEST.txt -C "$parent_dir" --null -T "$list" 2>/dev/null ||
      ! gzip -t -- "$archive" 2>/dev/null; then
      rm -rf -- "$tmp"
      rm -f -- "$archive"
      return 1
    fi
    n=1
  elif [[ "$kind" == dir ]]; then
    [[ -d "$entry" && ! -L "$entry" ]] || {
      rm -rf -- "$tmp"
      return 1
    }
    if [[ -n "$(find -P "$entry" ! -type d ! -type f ! -type l -print -quit 2>/dev/null)" ]]; then
      rm -rf -- "$tmp"
      return 1
    fi
    : >"$list"
    if ! (
      set -o pipefail
      cd -- "$entry" && find -P . ! -path . -print0 | LC_ALL=C sort -z
    ) >"$tmp/raw" 2>/dev/null; then
      rm -rf -- "$tmp"
      return 1
    fi
    while IFS= read -r -d '' rel; do
      [[ -n "$rel" ]] || continue
      printf '%s\0' "${rel#./}" >>"$list"
    done <"$tmp/raw"
    n="$(tr -cd '\0' <"$list" | wc -c)"
    if ! {
      printf 'unregistered\t%s\nkind\tdir\nstamp\t%s\n' "$entry" "$stamp"
      (cd -- "$entry" && xargs -0 -r stat --printf '%s\t%Z\t%n\n' --) <"$list" # portability-ok: GNU stat only; elsewhere the write fails and the entry is kept
    } >"$tmp/MANIFEST.txt" 2>/dev/null; then
      rm -rf -- "$tmp"
      return 1
    fi
    if ((n > 0)); then
      if ! tar -czf "$archive" -C "$tmp" MANIFEST.txt -C "$entry" --no-recursion --null -T "$list" 2>/dev/null; then
        rm -rf -- "$tmp"
        rm -f -- "$archive"
        return 1
      fi
    elif ! tar -czf "$archive" -C "$tmp" MANIFEST.txt 2>/dev/null; then
      rm -rf -- "$tmp"
      rm -f -- "$archive"
      return 1
    fi
    if ! gzip -t -- "$archive" 2>/dev/null; then
      rm -rf -- "$tmp"
      rm -f -- "$archive"
      return 1
    fi
  else
    rm -rf -- "$tmp"
    return 1
  fi
  entries="$(tar -tzf "$archive" 2>/dev/null | awk 'END { print NR + 0 }')"
  rm -rf -- "$tmp"
  ((entries == n + 1)) || {
    rm -f -- "$archive"
    return 1
  }
}

recovery_publish_unregistered() (
  umask 077
  local entry="$1" kind="$2" stamp="$3" dir="$4" max_mib="$5" min_pct="$6" file="$7"
  local tmp archive kib pct identity
  [[ ! -e "$dir/$file" && ! -L "$dir/$file" ]] || return 1
  if [[ ! -d "$dir" ]]; then
    recovery_plain_path "$dir" && mkdir -p -- "$dir" || return 1
  fi
  cd -P -- "$dir" || return 1
  [[ ! -e "$file" && ! -L "$file" && . -ef "$dir" ]] && recovery_plain_path "$dir" || return 1
  tmp="$(mktemp -d ./.recovery.XXXXXXXX)" || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  archive="$tmp/archive.tar.gz"
  recovery_unregistered_archive "$entry" "$kind" "$stamp" "$archive" || return 1
  kib="$(du -k -- "$archive" | cut -f1)"
  pct="$(df -Pk -- . | awk 'NR==2 {sub("%", "", $5); print 100 - $5}')"
  [[ "$kib" =~ ^[0-9]+$ ]] || return 1
  if ((kib > max_mib * 1024)); then
    printf archive-too-large
    return 1
  elif [[ ! "$pct" =~ ^[0-9]+$ ]] || ((pct < min_pct)); then
    printf low-disk
    return 1
  fi
  recovery_plain_path "$dir/$file" && [[ . -ef "$dir" ]] || return 1
  ln -T -- "$archive" "$file" && [[ "$archive" -ef "$file" ]] && rm -- "$archive" || return 1
  identity="$(recovery_file_id "$file")" || return 1
  [[ . -ef "$dir" && "$(recovery_file_id "$file")" == "$identity" ]] && recovery_plain_path "$dir/$file" || return 1
  printf '%s\t%s' "$kib" "$identity"
)

recovery_write_unregistered() {
  local entry="$1" kind="$2" dir="$3" now_ts="$4" max_mib="$5" min_pct="$6"
  local stamp file kib result
  RECOVERY_REASON="recovery-failed" RECOVERY_ARCHIVE_ID="" RECOVERY_ARCHIVE=""
  [[ -n "$dir" ]] || return 1
  [[ "$dir" == /* || "$dir" == [a-zA-Z]:/* ]] || dir="$PWD/$dir"
  stamp="$(recovery_stamp "$now_ts")"
  file="$(recovery_unregistered_name "$stamp" "$entry")" || return 1
  if ! result="$(recovery_publish_unregistered "$entry" "$kind" "$stamp" "$dir" "$max_mib" "$min_pct" "$file")"; then
    RECOVERY_REASON="${result:-recovery-failed}"
    return 1
  fi
  IFS=$'\t' read -r kib RECOVERY_ARCHIVE_ID <<<"$result"
  [[ "$kib" =~ ^[0-9]+$ && "$RECOVERY_ARCHIVE_ID" == '1 '* ]] || return 1
  RECOVERY_REASON=""
  RECOVERY_ARCHIVE="$dir/$file"
  RECOVERY_ARCHIVES=$((RECOVERY_ARCHIVES + 1))
  RECOVERY_ARCHIVES_KIB=$((RECOVERY_ARCHIVES_KIB + kib))
}

recovery_unregistered_valid() {
  [[ -n "${RECOVERY_ARCHIVE_ID:-}" && -n "${RECOVERY_ARCHIVE:-}" ]] || return 1
  recovery_plain_path "$RECOVERY_ARCHIVE" &&
    [[ "$(recovery_file_id "$RECOVERY_ARCHIVE")" == "$RECOVERY_ARCHIVE_ID" ]]
}

recovery_expire_unregistered_archive() (
  local dir="$1" file="$2" stamp="$3" cutoff="$4" before links mtime size rest
  local limit=$((${max_archive_mib:-1024} * 1048576))
  cd -P -- "$dir" && [[ . -ef "$dir" && -f "$file" && ! -L "$file" ]] || return 1
  before="$(recovery_file_id "$file")" || return 1
  read -r links mtime size rest <<<"$before"
  ((links == 1 && mtime < cutoff && size <= limit)) || return 1
  recovery_plain_path "$dir/$file" || return 1
  set -o pipefail
  with_timeout 120 gzip -dc -- "$file" 2>/dev/null | tar -xOf - MANIFEST.txt 2>/dev/null |
    awk -v stamp="$stamp" '
      NR == 1 && !/^unregistered\t./ { exit 1 }
      NR == 2 && !/^kind\t(file|dir)$/ { exit 1 }
      NR == 3 && $0 != "stamp\t" stamp { exit 1 }
      END { if (NR < 3) exit 1 }' || return 1
  recovery_plain_path "$dir/$file" &&
    [[ . -ef "$dir" && "$(recovery_file_id "$file")" == "$before" ]] && rm -- "$file"
)

recovery_expire_unregistered() {
  local dir="$1" now_ts="$2" arch_cut cutoff f base stamp LC_ALL=C
  [[ -n "$dir" && -d "$dir" ]] || return 0
  [[ "$dir" == /* || "$dir" == [a-zA-Z]:/* ]] || dir="$PWD/$dir"
  recovery_plain_path "$dir" || return 0
  cutoff=$((now_ts - 30 * 86400))
  arch_cut="$(recovery_stamp "$cutoff")"
  for f in "$dir"/*.tar.gz; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    base="${f##*/}"
    [[ "$base" =~ ^([0-9]{8}T[0-9]{6}Z)-.*-[0-9a-f]{12}\.tar\.gz$ ]] || continue
    stamp="${BASH_REMATCH[1]}"
    [[ "$stamp" < "$arch_cut" ]] || continue
    worktree_timestamp_valid "${stamp:0:4}-${stamp:4:2}-${stamp:6:5}:${stamp:11:2}:${stamp:13:3}" || continue
    if recovery_expire_unregistered_archive "$dir" "$base" "$stamp" "$cutoff"; then
      RECOVERY_EXPIRED_ARCHIVES=$((RECOVERY_EXPIRED_ARCHIVES + 1))
    fi
  done
  return 0
}
