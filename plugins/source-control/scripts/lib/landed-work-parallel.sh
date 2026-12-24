#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # outside-limit: landed-work.sh, which sources this file, sets and reads the T_* arrays and WORKDIR

write_kv() {
  local out="$1"
  shift
  : >"$out"
  while (($# >= 2)); do
    printf '%s=%q\n' "$1" "$2" >>"$out"
    shift 2
  done
}

load_kv() {
  # shellcheck source=/dev/null # write_kv writes this file during the run
  [[ -s "$1" ]] && source "$1" 2>/dev/null
}

resolve_unambiguous_base() {
  local p="$1" base_err="$2"
  if ! base_ref=$(resolve_base "$p"); then
    base_reason="no-base-ref"
  elif ! base_sha=$(git -C "$p" rev-parse --verify "$base_ref^{commit}" 2>"$base_err"); then
    base_reason="base-unresolvable:$base_ref"
  elif [[ -s "$base_err" ]] && grep -qi 'ambiguous' "$base_err"; then
    base_reason="base-ref-ambiguous:$base_ref"
  fi
  [[ -z "$base_reason" ]]
}

resolve_single_merge_base() {
  local count
  mb=$(git -C "$1" merge-base --all "$base_sha" HEAD 2>/dev/null) || mb=""
  count=$(printf '%s' "$mb" | grep -c .)
  if ((count == 0)); then
    base_reason="no-merge-base"
  elif ((count > 1)); then
    base_reason="ambiguous-merge-base-$count-candidates"
  fi
  [[ -z "$base_reason" ]]
}

phase1_worker() {
  local p="${T_PATH[$1]}" wdir="$WORKDIR/w.$1"
  local reason="" unpushed="" head="${T_HEAD[$1]}" branch="${T_BRANCH[$1]}"
  local landed="" method="none" base_col="" inprog="none"
  local staged="0" unstaged="0" conflicted="0" untracked="0"
  local need_p2="no" base_ok="no" base_ref="" base_sha="" mb="" repo_common=""
  local base_reason="" need_base_col=""
  mkdir -p "$wdir"
  local WORKDIR="$wdir"
  if [[ ! -d "$p" ]]; then
    reason="path-absent"
  elif ! is_worktree_root "$p"; then
    reason="not-a-worktree-root; probing it with git -C reports the containing repository"
  fi
  if [[ -n "$reason" ]]; then
    write_kv "$wdir/p1.env" notgit yes bare no unpushed "?" landed "?" method none base "" \
      inprog "?" staged "?" unstaged "?" conflicted "?" untracked "?" head "$head" branch "$branch" \
      reason "$reason" need_p2 no repo_common ""
    return 0
  fi
  if [[ "$(git -C "$p" rev-parse --is-bare-repository 2>/dev/null)" == "true" ]]; then
    write_kv "$wdir/p1.env" notgit no bare yes unpushed "n/a" landed "n/a" method none base "" \
      inprog none staged 0 unstaged 0 conflicted 0 untracked 0 head "$head" branch "(bare)" \
      reason "bare-repository; holds no working tree to strand" need_p2 no repo_common ""
    return 0
  fi
  unpushed=$(git -C "$p" rev-list --count HEAD --not --remotes 2>/dev/null) || unpushed=""
  unpushed="${unpushed:-?}"
  if [[ -z "$head" ]]; then
    head=$(git -C "$p" rev-parse HEAD 2>/dev/null || printf '')
  fi
  if [[ -z "$branch" ]]; then
    branch=$(git -C "$p" symbolic-ref --quiet --short HEAD 2>/dev/null) || branch="(detached)"
  fi
  resolve_unambiguous_base "$p" "$wdir/base-resolve.err" && base_ok="yes"
  if [[ "$unpushed" == "0" ]]; then
    if [[ "$base_ok" == "yes" ]] &&
      git -C "$p" merge-base --is-ancestor HEAD "$base_sha" 2>/dev/null; then
      landed="yes"
      method="ancestor"
      base_col="$base_ref@${base_sha:0:12}"
      reason="nothing-unpushed; head-is-ancestor-of-base"
    else
      landed="n/a"
      reason="nothing-unpushed"
    fi
  else
    need_p2="yes"
    if [[ "$base_ok" == "yes" ]]; then
      need_base_col="$base_ref@${base_sha:0:12}"
      if resolve_single_merge_base "$p"; then
        repo_common=$(repo_common_dir "$p") || repo_common=""
        if ! git -C "$p" rev-list --no-merges "$mb..$base_sha" 2>/dev/null >"$wdir/need-base.commits"; then
          base_reason="base-range-unreadable"
          : >"$wdir/need-base.commits"
        fi
      fi
    fi
    write_kv "$wdir/base.env" base_sha "$base_sha" mb "$mb" base_col "$need_base_col" base_reason "$base_reason"
  fi
  inprog=$(inprogress_of "$p")
  if status_counts "$p"; then
    staged="$S_STAGED"
    unstaged="$S_UNSTAGED"
    conflicted="$S_CONFLICTED"
    untracked="$S_UNTRACKED"
  else
    staged="?"
    unstaged="?"
    conflicted="?"
    untracked="?"
    reason="${reason:+$reason; }status-unreadable: the working tree was not inspected"
  fi
  if [[ "$inprog" != "none" ]]; then
    reason="${reason:+$reason; }$inprog-in-progress: the operation's transient state (staged result recomputable from base, sequencer position) dies with the directory"
  fi
  write_kv "$wdir/p1.env" notgit no bare no unpushed "$unpushed" landed "$landed" \
    method "$method" base "$base_col" inprog "$inprog" staged "$staged" unstaged "$unstaged" \
    conflicted "$conflicted" untracked "$untracked" head "$head" branch "$branch" \
    reason "$reason" need_p2 "$need_p2" repo_common "$repo_common"
}

phase2_worker() {
  local p="${T_PATH[$1]}" wdir="$WORKDIR/w.$1"
  local SHARED_BASE_PAIRS="${P2_PAIRS[$1]:-}"
  local WORKDIR="$wdir"
  classify_landed "$p"
  write_kv "$wdir/p2.env" landed "$L_STATE" method "$L_METHOD" base "$L_BASE" l_reason "$L_REASON"
}

peer_worker() {
  local idx="$1" jdx peers=""
  for ((jdx = 0; jdx < ${#T_PATH[@]}; jdx++)); do
    if [[ $jdx -eq $idx || "${R_NOTGIT[$jdx]}" == "yes" || -z "${T_HEAD[$jdx]}" ]]; then
      continue
    fi
    if [[ "${T_HEAD[$idx]}" == "${T_HEAD[$jdx]}" ]] ||
      git -C "${T_PATH[$idx]}" merge-base --is-ancestor "${T_HEAD[$idx]}" "${T_HEAD[$jdx]}" 2>/dev/null; then
      peers="${peers:+$peers,}${T_PATH[$jdx]}"
    fi
  done
  write_kv "$WORKDIR/peers.$idx" peers "$peers"
}

cgroup_default_jobs() {
  local cg="" f val limit="" jobs
  [[ -r /proc/self/cgroup ]] || return 1
  cg="$(sed -n 's/^0:://p' /proc/self/cgroup 2>/dev/null)" || return 1
  [[ -n "$cg" ]] || return 1
  for f in "/sys/fs/cgroup$cg/memory.high" "/sys/fs/cgroup$cg/memory.max"; do
    [[ -r "$f" ]] || continue
    val="$(<"$f")"
    [[ "$val" =~ ^[1-9][0-9]*$ ]] || continue
    if [[ -z "$limit" ]] || ((val < limit)); then
      limit="$val"
    fi
  done
  [[ -n "$limit" ]] || return 1
  jobs=$((limit / (512 * 1024 * 1024)))
  ((jobs < 2)) && jobs=2
  ((jobs > 8)) && jobs=8
  printf '%s' "$jobs"
}

BASE_WINDOW_PROBES=0
BASE_WINDOW_MAX_PROBES=16

filter_readable_base_commits() {
  local p="$1" needed="$2" out="$3"
  local raw="$WORKDIR/filter.raw.$$" oids="$WORKDIR/filter.oids.$$"
  local bad_oids="$WORKDIR/filter.bad_oids.$$" bad_commits="$WORKDIR/filter.bad_commits.$$"
  if ! git -C "$p" log --raw --no-abbrev --no-renames --no-merges --no-walk --format='C %H' --stdin <"$needed" >"$raw" 2>/dev/null; then
    rm -f "$raw" "$oids" "$bad_oids" "$bad_commits"
    return 1
  fi
  awk '/^:/ {
    if ($1 != ":160000" && $3 !~ /^0+$/) print $3
    if ($2 != "160000" && $4 !~ /^0+$/) print $4
  }' "$raw" | sort -u >"$oids"
  if [[ -s "$oids" ]]; then
    git -C "$p" cat-file --batch-check='%(objectname) %(objecttype)' <"$oids" 2>/dev/null |
      awk '$2 == "missing" { print $1 }' >"$bad_oids"
  else
    : >"$bad_oids"
  fi
  if [[ -s "$bad_oids" ]]; then
    awk 'NR == FNR { bad[$1] = 1; next }
      /^C / { cur = $2; next }
      /^:/ {
        if (($1 != ":160000" && ($3 in bad)) || ($2 != "160000" && ($4 in bad))) badc[cur] = 1
      }
      END { for (c in badc) print c }' "$bad_oids" "$raw" | sort -u >"$bad_commits"
    comm -23 "$needed" "$bad_commits" >"$out"
  else
    cp "$needed" "$out"
  fi
  rm -f "$raw" "$oids" "$bad_oids" "$bad_commits"
  return 0
}

extend_base_window_bisect() {
  local p="$1" needed="$2" count mid left right
  ((BASE_WINDOW_PROBES < BASE_WINDOW_MAX_PROBES)) || return 0
  [[ -s "$needed" ]] || return 0
  BASE_WINDOW_PROBES=$((BASE_WINDOW_PROBES + 1))
  if extend_base_window "$p" "$needed"; then
    return 0
  fi
  count=$(wc -l <"$needed" | tr -d '[:space:]')
  ((count > 1)) || return 0
  mid=$((count / 2))
  left="$WORKDIR/split.$$.$BASE_WINDOW_PROBES.a"
  right="$WORKDIR/split.$$.$BASE_WINDOW_PROBES.b"
  head -n "$mid" "$needed" >"$left"
  tail -n +"$((mid + 1))" "$needed" >"$right"
  extend_base_window_bisect "$p" "$left"
  extend_base_window_bisect "$p" "$right"
  rm -f "$left" "$right"
  return 0
}

extend_base_window_partial() {
  local p="$1" needed="$2" target="$2" readable="$WORKDIR/base-window.readable.$$"
  if extend_base_window "$p" "$needed"; then
    return 0
  fi
  if filter_readable_base_commits "$p" "$needed" "$readable"; then
    if [[ ! -s "$readable" ]] || extend_base_window "$p" "$readable"; then
      rm -f "$readable"
      return 0
    fi
    target="$readable"
  fi
  BASE_WINDOW_PROBES=0
  extend_base_window_bisect "$p" "$target"
  rm -f "$readable"
  return 0
}
