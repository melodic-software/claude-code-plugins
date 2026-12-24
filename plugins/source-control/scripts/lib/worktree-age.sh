#!/usr/bin/env bash
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read WT_AGE_REFLOG, WT_AGE_COMMIT, WT_AGE_FILE, WT_AGE_EPOCH

worktree_reflog_epoch() {
  local log_file="$1" line ts=""
  [[ -f "$log_file" && -r "$log_file" && -s "$log_file" ]] || return 1
  line="$(awk 'NF { last = $0 } END { print last }' "$log_file" 2>/dev/null)" || return 1
  [[ -n "$line" ]] || return 1
  local head_part="${line%%$'\t'*}"
  if [[ "$head_part" =~ ([0-9]{9,})[[:space:]]+[+-][0-9]{4}$ ]]; then
    ts="${BASH_REMATCH[1]}"
  fi
  [[ "$ts" =~ ^[0-9]+$ ]] || return 1
  printf '%s' "$ts"
}

worktree_reflog_head_epoch() {
  worktree_reflog_epoch "$1/logs/HEAD"
}

worktree_commit_epoch() {
  local path="$1" ts=""
  [[ -e "$path/.git" ]] || return 1
  ts="$(GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 \
    git -C "$path" -c core.fsmonitor=false -c core.hooksPath=/dev/null log -1 --format=%ct HEAD 2>/dev/null)" || return 1
  ts="${ts%$'\r'}"
  [[ "$ts" =~ ^[0-9]+$ ]] || return 1
  printf '%s' "$ts"
}

worktree_newest_file_epoch() {
  local path="$1" ts=""
  [[ -d "$path" ]] || return 1
  if find -P "$path" -maxdepth 0 -printf '' >/dev/null 2>&1; then
    ts="$(find -P "$path" \( -name .git -o -name node_modules -o -name .venv \) -prune -o \( -type f -o -type d \) -printf '%T@\n' 2>/dev/null |
      awk 'BEGIN { max = -1 } { v = int($1); if (v > max) max = v } END { if (max >= 0) print max }')"
  elif command -v perl >/dev/null 2>&1; then
    ts="$(perl -MFile::Find -e '
      my $max = -1;
      find({
        no_chdir => 1,
        wanted => sub {
          my $name = (split m{/}, $_)[-1] // $_;
          if (-d $_ && ! -l $_ && ($name eq ".git" || $name eq "node_modules" || $name eq ".venv")) {
            $File::Find::prune = 1;
            return;
          }
          return if -l $_ || (! -f $_ && ! -d $_);
          my $m = (lstat($_))[9];
          $max = $m if defined($m) && $m > $max;
        }
      }, $ARGV[0]);
      print "$max\n" if $max >= 0;
    ' "$path" 2>/dev/null)"
  else
    ts="$(find -P "$path" \( -name .git -o -name node_modules -o -name .venv \) -prune -o \( -type f -o -type d \) -exec stat -f '%m' {} + 2>/dev/null |
      awk 'BEGIN { max = -1 } { if ($1 + 0 > max) max = $1 + 0 } END { if (max >= 0) print max }')"
  fi
  ts="${ts%$'\r'}"
  [[ "$ts" =~ ^[0-9]+$ ]] || return 1
  printf '%s' "$ts"
}

worktree_mtime_epoch() {
  # portability-ok: GNU stat first, BSD stat -f fallback
  stat -c %Y -- "$1" 2>/dev/null || stat -f %m -- "$1" 2>/dev/null
}

worktree_gitdir_for_path() {
  local path="$1" line target
  if [[ -d "$path/.git" && ! -L "$path/.git" ]]; then
    printf '%s/.git' "$path"
    return 0
  fi
  if [[ -f "$path/.git" && ! -L "$path/.git" ]]; then
    IFS= read -r line <"$path/.git" || return 1
    line="${line%$'\r'}"
    if [[ "$line" == "gitdir: "* ]]; then
      target="${line#gitdir: }"
      [[ "$target" == /* || "$target" =~ ^[A-Za-z]:[/\\] ]] || target="$path/$target"
      [[ -d "$target" ]] && {
        printf '%s' "$target"
        return 0
      }
    fi
  fi
  return 1
}

worktree_last_touch_epoch() {
  local path="$1" gitdir="${2:-}" cutoff="${3:-}" commit_ts="${4:-}"
  local reflog_ts="" file_ts="" max_ts=""
  WT_AGE_REFLOG="" WT_AGE_COMMIT="" WT_AGE_FILE="" WT_AGE_EPOCH=""
  if [[ -z "$gitdir" && -e "$path/.git" ]]; then
    gitdir="$(worktree_gitdir_for_path "$path" 2>/dev/null)" || gitdir=""
  fi
  if [[ -n "$gitdir" ]]; then
    reflog_ts="$(worktree_reflog_head_epoch "$gitdir" 2>/dev/null)" || reflog_ts=""
  fi
  WT_AGE_REFLOG="$reflog_ts"
  if [[ -n "$cutoff" && "$reflog_ts" =~ ^[0-9]+$ ]] && ((reflog_ts > cutoff)); then
    WT_AGE_EPOCH="$reflog_ts"
    printf '%s' "$reflog_ts"
    return 0
  fi
  if [[ ! "$commit_ts" =~ ^[0-9]+$ ]]; then
    commit_ts="$(worktree_commit_epoch "$path" 2>/dev/null)" || commit_ts=""
  fi
  WT_AGE_COMMIT="$commit_ts"
  if [[ -n "$cutoff" && "$commit_ts" =~ ^[0-9]+$ ]] && ((commit_ts > cutoff)); then
    WT_AGE_EPOCH="$commit_ts"
    printf '%s' "$commit_ts"
    return 0
  fi
  file_ts="$(worktree_newest_file_epoch "$path" 2>/dev/null)" || file_ts=""
  WT_AGE_FILE="$file_ts"
  local v
  for v in "$reflog_ts" "$commit_ts" "$file_ts"; do
    [[ "$v" =~ ^[0-9]+$ ]] || continue
    if [[ -z "$max_ts" ]] || ((v > max_ts)); then
      max_ts="$v"
    fi
  done
  if [[ -z "$max_ts" && -e "$path" ]]; then
    max_ts="$(worktree_mtime_epoch "$path")" || max_ts=""
  fi
  [[ "$max_ts" =~ ^[0-9]+$ ]] || return 1
  WT_AGE_EPOCH="$max_ts"
  printf '%s' "$max_ts"
}

worktree_epoch_is_stale() {
  local epoch="$1" now="$2" days="$3"
  [[ "$epoch" =~ ^[0-9]+$ ]] && ((now >= epoch && (now - epoch) / 86400 >= days))
}

worktree_age_days() {
  local epoch="$1" now="$2"
  [[ "$epoch" =~ ^[0-9]+$ && "$now" =~ ^[0-9]+$ ]] || return 1
  if ((now <= epoch)); then
    printf '0'
  else
    printf '%s' "$(((now - epoch) / 86400))"
  fi
}

worktree_is_stale_aged() {
  local path="$1" now="$2" stale_days="$3" known_ct="${4:-}" cutoff last_touch
  if ((now / 86400 < stale_days)); then
    printf 'no'
    return 0
  fi
  cutoff=$((now - stale_days * 86400))
  last_touch="$(worktree_last_touch_epoch "$path" "" "$cutoff" "$known_ct" 2>/dev/null)" || last_touch=""
  if worktree_epoch_is_stale "$last_touch" "$now" "$stale_days"; then
    printf 'yes'
  else
    printf 'no'
  fi
}
