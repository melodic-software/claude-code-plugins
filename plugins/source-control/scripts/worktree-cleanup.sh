#!/usr/bin/env bash
set -uo pipefail
USER_SSH_COMMAND="$(git config --global --includes --get core.sshCommand 2>/dev/null || git config --system --includes --get core.sshCommand 2>/dev/null || printf ssh)"
export GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never
export GIT_CONFIG_COUNT=10 \
  GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0=false \
  GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null \
  GIT_CONFIG_KEY_2=core.sshCommand GIT_CONFIG_VALUE_2="$USER_SSH_COMMAND" \
  GIT_CONFIG_KEY_3=protocol.allow GIT_CONFIG_VALUE_3=never \
  GIT_CONFIG_KEY_4=protocol.file.allow GIT_CONFIG_VALUE_4=always \
  GIT_CONFIG_KEY_5=protocol.https.allow GIT_CONFIG_VALUE_5=always \
  GIT_CONFIG_KEY_6=protocol.ssh.allow GIT_CONFIG_VALUE_6=always \
  GIT_CONFIG_KEY_7=protocol.ext.allow GIT_CONFIG_VALUE_7=never \
  GIT_CONFIG_KEY_8=core.gitProxy GIT_CONFIG_VALUE_8="" \
  GIT_CONFIG_KEY_9=remote.origin.uploadpack GIT_CONFIG_VALUE_9=git-upload-pack

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<EOF
Usage: $PROG [--dry-run] [--root DIR]... [--repo-dir DIR]... [--extra-scan-root DIR]...
             [--stale-days N] [--reap-after-hours N] [--idle-minutes N] [--jobs N]
             [--caller-session-id ID] [--log FILE | --no-log] [--no-lock]
             [--no-pr-proof] [--no-branches] [--no-unregistered] [--manifest FILE]

Unattended worktree cleanup sharing settings, lock, in-use checks, age computation,
decision rules and recovery archiving with worktree-reap.sh.

Scope and recovery:
  Only linked worktrees under --root or --extra-scan-root (and nested .work/
  repositories discovered under them) are evaluated unless --repo-dir explicitly
  widens scope to a whole repository. Non-empty aged unregistered folders and
  loose files under roots are archived to <state>/reaped/unregistered/ (30-day
  retention) before deletion; empty directories and verified .git-only husks
  remove directly.

Remotes:
  Fetches allow only https://, ssh://, and file:// remotes (protocol.allow=never
  refuses cleartext http://, git://, and ext:: helpers). A repository using a
  disallowed remote transport is reported and kept as fetch-failed.

Exit status:
  0  finished with no failed removal, or another cleanup/reap run holds the host lock
  1  a removal, discovery self-check, or plugin-record verification failed
  2  bad arguments or a missing helper script
  3  refused because the 4-source in-use check (claude_code, codex, antigravity, processes) was incomplete
EOF
}

lib_missing() {
  printf '%s: source-control script lib/%s not found under %s; refusing\n' "$PROG" "$1" "$SCRIPT_DIR" >&2
  exit 2
}

# shellcheck source=lib/worktree-verdicts.sh
. "$SCRIPT_DIR/lib/worktree-verdicts.sh" 2>/dev/null || lib_missing worktree-verdicts.sh
# shellcheck source=lib/worktree-facts.sh
. "$SCRIPT_DIR/lib/worktree-facts.sh" 2>/dev/null || lib_missing worktree-facts.sh
# shellcheck source=lib/worktree-holders.sh
. "$SCRIPT_DIR/lib/worktree-holders.sh" 2>/dev/null || lib_missing worktree-holders.sh
# shellcheck source=lib/worktree-reap-decide.sh
. "$SCRIPT_DIR/lib/worktree-reap-decide.sh" 2>/dev/null || lib_missing worktree-reap-decide.sh
# shellcheck source=lib/worktree-reap-facts.sh
. "$SCRIPT_DIR/lib/worktree-reap-facts.sh" 2>/dev/null || lib_missing worktree-reap-facts.sh
# shellcheck source=lib/worktree-recovery.sh
. "$SCRIPT_DIR/lib/worktree-recovery.sh" 2>/dev/null || lib_missing worktree-recovery.sh
# shellcheck source=lib/worktree-recovery-unregistered.sh
. "$SCRIPT_DIR/lib/worktree-recovery-unregistered.sh" 2>/dev/null || lib_missing worktree-recovery-unregistered.sh
# shellcheck source=lib/worktree-age.sh
. "$SCRIPT_DIR/lib/worktree-age.sh" 2>/dev/null || lib_missing worktree-age.sh
# shellcheck source=lib/worktree-in-use.sh
. "$SCRIPT_DIR/lib/worktree-in-use.sh" 2>/dev/null || lib_missing worktree-in-use.sh
# shellcheck source=lib/worktree-reap-log.sh
. "$SCRIPT_DIR/lib/worktree-reap-log.sh" 2>/dev/null || lib_missing worktree-reap-log.sh
# shellcheck source=lib/worktree-cleanup-ops.sh
. "$SCRIPT_DIR/lib/worktree-cleanup-ops.sh" 2>/dev/null || lib_missing worktree-cleanup-ops.sh

dry_run=false
cli_roots=()
cli_repos=()
extra_scan_roots=()
stale_days_cli=""
hours_cli=""
idle_minutes=120
jobs=8
caller_sid="${CLAUDE_CODE_SESSION_ID:-${CLAUDE_SESSION_ID:-}}"
use_log=true
default_log=true
use_lock=true
no_pr_proof=false
clean_branches=true
clean_unregistered=true
log="${XDG_STATE_HOME:-$HOME/.local/state}/worktree-reap/reap.log"
manifest_file=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      dry_run=true
      shift
      ;;
    --root)
      [[ $# -ge 2 ]] || {
        printf '%s: --root requires a value\n' "$PROG" >&2
        exit 2
      }
      cli_roots+=("$2")
      shift 2
      ;;
    --repo-dir)
      [[ $# -ge 2 ]] || {
        printf '%s: --repo-dir requires a value\n' "$PROG" >&2
        exit 2
      }
      cli_repos+=("$2")
      shift 2
      ;;
    --extra-scan-root)
      [[ $# -ge 2 ]] || {
        printf '%s: --extra-scan-root requires a value\n' "$PROG" >&2
        exit 2
      }
      extra_scan_roots+=("$2")
      shift 2
      ;;
    --stale-days)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || {
        printf '%s: --stale-days must be a positive integer\n' "$PROG" >&2
        exit 2
      }
      stale_days_cli="$2"
      shift 2
      ;;
    --reap-after-hours)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || {
        printf '%s: --reap-after-hours must be a positive integer\n' "$PROG" >&2
        exit 2
      }
      hours_cli="$2"
      shift 2
      ;;
    --idle-minutes)
      [[ $# -ge 2 && "$2" =~ ^[0-9]{1,9}$ ]] || {
        printf '%s: --idle-minutes must be a non-negative integer\n' "$PROG" >&2
        exit 2
      }
      idle_minutes="$2"
      shift 2
      ;;
    --jobs)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || {
        printf '%s: --jobs must be a positive integer\n' "$PROG" >&2
        exit 2
      }
      jobs="$2"
      shift 2
      ;;
    --caller-session-id)
      [[ $# -ge 2 ]] || {
        printf '%s: --caller-session-id requires a value\n' "$PROG" >&2
        exit 2
      }
      caller_sid="$2"
      shift 2
      ;;
    --log)
      [[ $# -ge 2 ]] || {
        printf '%s: --log requires a value\n' "$PROG" >&2
        exit 2
      }
      log="$2"
      default_log=false
      use_log=true
      shift 2
      ;;
    --no-log)
      use_log=false
      shift
      ;;
    --no-lock)
      use_lock=false
      shift
      ;;
    --no-pr-proof)
      no_pr_proof=true
      shift
      ;;
    --no-branches)
      clean_branches=false
      shift
      ;;
    --no-unregistered)
      clean_unregistered=false
      shift
      ;;
    --manifest)
      [[ $# -ge 2 ]] || {
        printf '%s: --manifest requires a value\n' "$PROG" >&2
        exit 2
      }
      manifest_file="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf '%s: unknown argument: %s\n' "$PROG" "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

stale_days="${stale_days_cli:-$(resolve_stale_days)}"
if [[ -n "$stale_days_cli" ]]; then
  release_days="$(resolve_option worktree_held_release_days "$stale_days")"
else
  release_days="$(resolve_held_release_days)"
fi
hours="${hours_cli:-$(resolve_option worktree_reap_after_hours 48)}"
max_archive_mib="$(resolve_option worktree_recovery_max_archive_mib 1024)"
min_free_percent="$(resolve_option worktree_recovery_min_free_percent 10)"

on_windows=false
case "$(uname -s 2>/dev/null || true)" in
  MINGW* | MSYS* | CYGWIN*) on_windows=true ;;
  *) ;;
esac

proc_root="${WORKTREE_REAP_PROC_ROOT:-/proc}"
now="${WORKTREE_REAP_NOW:-$(date +%s)}"
[[ "$now" =~ ^[0-9]+$ ]] || {
  printf '%s: WORKTREE_REAP_NOW must be epoch seconds\n' "$PROG" >&2
  exit 2
}
fetch_timeout="${WORKTREE_REAP_FETCH_TIMEOUT:-180}"

if ! $on_windows && realpath -e / >/dev/null 2>&1; then
  canon_dir() { realpath -e -- "$1" 2>/dev/null; }
else
  canon_dir() { [[ -d "$1" ]] && (cd -P -- "$1" 2>/dev/null && pwd -P); }
fi
if find / -maxdepth 0 -printf '' >/dev/null 2>&1; then
  find_printf=true
else
  find_printf=false
fi
timeout_bin=""
for t in timeout gtimeout; do
  command -v "$t" >/dev/null 2>&1 && {
    timeout_bin="$t"
    break
  }
done
with_timeout() {
  local secs="$1"
  shift
  if [[ -n "$timeout_bin" ]]; then
    "$timeout_bin" "$secs" "$@" 9>&-
  else
    "$@" 9>&-
  fi
}

win_processes=""
read_win_processes() {
  $on_windows || return 0
  win_processes="$(holders_win_listing with_timeout 120)" && [[ -n "$win_processes" ]]
}
if ! read_win_processes; then
  printf '%s: refusing to run under Windows bash (%s): the Windows process query read no process, so it cannot see native Windows processes and a worktree in use could be removed\n' \
    "$PROG" "$(uname -s)" >&2
  exit 3
fi

state_dir="$(dirname -- "$log")"
runs_dir="$state_dir/cleanup"

if $use_lock; then
  if command -v flock >/dev/null 2>&1; then
    lock_fd9() { flock -n 9; }
  elif command -v perl >/dev/null 2>&1; then
    lock_fd9() { perl -MFcntl=:flock -e 'open(my $fh, ">&=", 9) or exit 2; flock($fh, LOCK_EX | LOCK_NB) or exit 1'; }
  else
    printf '%s: host lock needs flock or perl\n' "$PROG" >&2
    exit 2
  fi
  if $use_log; then
    reap_log_open "$state_dir" "$log" "$default_log" "$dry_run" "$PROG"
  else
    mkdir -p -- "$state_dir" || exit 2
    if $default_log; then reap_log_check_path "$state_dir" "$log.lock" "$PROG"; fi
    exec 9>>"$log.lock" || exit 2
    if ! lock_fd9; then
      printf '%s another cleanup or reap run holds %s; exiting\n' "$(date -Is)" "$log.lock"
      exit 0
    fi
  fi
elif $use_log; then
  mkdir -p -- "$state_dir" || exit 2
  exec >>"$log" 2>&1 || exit 2
fi

scripts="${WORKTREE_REAP_SCRIPTS:-$SCRIPT_DIR}"
for s in lib/worktree-facts.sh ../lib/gh.sh landed-work.sh worktree-claim.sh worktree-root-resolve.sh worktree-include.sh worktree-held-files.sh; do
  [[ -f "$scripts/$s" ]] || {
    printf '%s: source-control script %s not found under %s; refusing\n' "$PROG" "$s" "$scripts" >&2
    exit 2
  }
done

TMP_WORK="$(mktemp -d)" || exit 2
cleanup_tmp() { rm -rf -- "$TMP_WORK"; }
trap cleanup_tmp EXIT

in_use_report="$TMP_WORK/in-use.json"
IN_USE_WIN_PROCS="$win_processes" in_use_collect_report "$in_use_report" "$idle_minutes" "$caller_sid" "$proc_root" "$now" || {
  printf '%s: failed to collect in-use report; refusing deletion\n' "$PROG" >&2
  exit 3
}
if ! in_use_verify_report "$in_use_report"; then
  exit 3
fi

mkdir -p "$runs_dir" || {
  printf '%s: cannot create state directory %s\n' "$PROG" "$runs_dir" >&2
  exit 2
}
t_now="$EPOCHREALTIME"
TZ=UTC0 printf -v run_stamp '%(%Y%m%dT%H%M%S)T' "${t_now%[.,]*}"
[[ -n "$manifest_file" ]] || manifest_file="$runs_dir/cleanup-manifest-$run_stamp.${t_now#*[.,]}Z.jsonl"
run_file="$runs_dir/cleanup-$run_stamp.${t_now#*[.,]}Z.jsonl"
if ! (: >"$manifest_file" && : >"$run_file") 2>/dev/null || [[ ! -w "$manifest_file" || ! -w "$run_file" ]]; then
  printf '%s: cannot write manifest or run log (%s, %s)\n' "$PROG" "$manifest_file" "$run_file" >&2
  exit 2
fi

raw_roots=()
explicit_scope=false
if ((${#cli_roots[@]} > 0 || ${#cli_repos[@]} > 0)); then
  explicit_scope=true
fi
if ((${#cli_roots[@]} > 0)); then
  raw_roots=("${cli_roots[@]}")
elif ! $explicit_scope; then
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] && raw_roots+=("$line")
  done < <(bash "$scripts/worktree-root-resolve.sh" --all 2>/dev/null)
  ((${#raw_roots[@]} > 0)) || raw_roots=("$HOME/worktrees")
fi

roots=()
declare -A seen_roots=()
for r in "${raw_roots[@]}"; do
  resolved=""
  if resolved="$(canon_dir "$r")" && [[ -d "$resolved" ]]; then
    if [[ -z "${seen_roots[$resolved]+x}" ]]; then
      seen_roots["$resolved"]=1
      roots+=("$resolved")
    fi
  else
    printf '%s: worktree root %s does not resolve; skipping\n' "$PROG" "$r"
  fi
done

if ! $explicit_scope; then
  agy_wt_dir="${WORKTREE_IN_USE_ANTIGRAVITY_DIR:-${ANTIGRAVITY_HOME:-$HOME/.gemini/antigravity}}/worktrees"
  [[ -d "$agy_wt_dir" ]] && extra_scan_roots+=("$agy_wt_dir")
fi
if [[ -n "${WORKTREE_CLEANUP_EXTRA_SCAN_ROOTS:-}" ]]; then
  IFS=: read -r -a env_extras <<<"$WORKTREE_CLEANUP_EXTRA_SCAN_ROOTS"
  for er in "${env_extras[@]}"; do
    [[ -d "$er" ]] && extra_scan_roots+=("$er")
  done
fi

extra_scan_roots_canon=()
declare -A seen_extra_roots=()
for er in "${extra_scan_roots[@]}"; do
  resolved=""
  if resolved="$(canon_dir "$er")" && [[ -d "$resolved" ]]; then
    if [[ -z "${seen_extra_roots[$resolved]+x}" ]]; then
      seen_extra_roots["$resolved"]=1
      extra_scan_roots_canon+=("$resolved")
    fi
  fi
done

declare -A repos=() explicit_repos=() nested_work_parent=()
add_repo_path() {
  local rp=""
  rp="$(canon_dir "$1")" || rp="$1"
  [[ -d "$rp" ]] || return 0
  if [[ -e "$rp/.git" ]] || [[ -f "$rp/HEAD" && -d "$rp/objects" && -d "$rp/refs" ]]; then
    repos["$rp"]=1
  fi
}

for r in "${cli_repos[@]}"; do
  rp_canon=""
  rp_canon="$(canon_dir "$r")" || rp_canon="$r"
  add_repo_path "$rp_canon"
  [[ -n "${repos[$rp_canon]+x}" ]] && explicit_repos["$rp_canon"]=1
done

declare -A _scan_repo_listed=() _scan_repo_wts=()

for r in "${roots[@]}"; do
  scan_gitfiles_under "$r"
done
for er in "${extra_scan_roots_canon[@]}"; do
  scan_gitfiles_under "$er"
  while IFS=$'\t' read -r found_repo _gd; do
    [[ -n "$found_repo" ]] && add_repo_path "$found_repo"
  done < <(discover_registrations_under "$er")
done

mapfile -t initial_repos < <(printf '%s\n' "${!repos[@]}" | sort)
for r in "${initial_repos[@]}"; do
  [[ -d "$r/.work" ]] || continue
  while IFS=$'\t' read -r nested_repo _gd; do
    if [[ -n "$nested_repo" ]]; then
      nr_canon="$(canon_dir "$nested_repo")" || nr_canon="$nested_repo"
      add_repo_path "$nr_canon"
      [[ -n "${repos[$nr_canon]+x}" && -z "${nested_work_parent[$nr_canon]+x}" ]] && nested_work_parent["$nr_canon"]="$r"
    fi
  done < <(discover_registrations_under "$r/.work")
done

path_under_any_root() {
  local p="$1" r
  for r in "${roots[@]}"; do
    [[ "$p" == "$r"/* ]] && return 0
  done
  return 1
}

path_under_any_extra_scan_root() {
  local p="$1" er
  for er in "${extra_scan_roots_canon[@]}"; do
    [[ "$p" == "$er"/* ]] && return 0
  done
  return 1
}

worktree_in_scope() {
  local target_repo="$1" p="$2" parent_repo=""
  [[ -n "${explicit_repos[$target_repo]+x}" ]] && return 0
  path_under_any_root "$p" && return 0
  path_under_any_extra_scan_root "$p" && return 0
  parent_repo="${nested_work_parent[$target_repo]:-}"
  [[ -n "$parent_repo" && "$p" == "$parent_repo/.work/"* ]] && return 0
  return 1
}

declare -A plugin_records=() local_records=()
installed_plugins="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
plugin_records_unreadable=false
plugin_paths_out=""
if plugin_paths_out="$(bash "$scripts/reap-stale-plugin-records.sh" --list-paths --installed "$installed_plugins" 2>/dev/null)"; then
  while IFS=$'\t' read -r p_scope p; do
    p="${p%$'\r'}"
    [[ -n "$p" ]] || continue
    p_canon="$(canon_dir "$p")" || p_canon="$p"
    if [[ "$p_scope" == local ]]; then
      local_records["$p_canon"]=$((${local_records["$p_canon"]:-0} + 1))
    else
      plugin_records["$p_canon"]=$((${plugin_records["$p_canon"]:-0} + 1))
    fi
  done <<<"$plugin_paths_out"
else
  plugin_records_unreadable=true
fi

# shellcheck disable=SC2034 # DETAIL and held are populated/read by sourced lib/worktree-reap-facts.sh
declare -A FACT=() REGISTERED_PATHS=() DETAIL=() held=()
set_fact() { FACT["$1|$3"]="$4"; }

gh_limited=false
enumeration_failed=false
failed=0
removed_paths=()
deleted_branches_log="$TMP_WORK/deleted-branches.tsv"
: >"$deleted_branches_log"

mapfile -t repo_list < <(printf '%s\n' "${!repos[@]}" | sort)

for repo in "${repo_list[@]}"; do
  [[ -n "$repo" ]] || continue
  printf '%s repo %s\n' "$(date -Is)" "$repo"
  git_repo_cmd=(git -c safe.bareRepository=explicit -c core.sshCommand="$USER_SSH_COMMAND" -c core.fsmonitor=false -c core.hooksPath=/dev/null)
  if [[ -d "$repo/.git" || -f "$repo/.git" ]]; then
    git_repo_cmd+=(-C "$repo")
  else
    git_repo_cmd+=(--git-dir="$repo")
  fi
  has_origin=false
  origin_url=""
  if origin_url="$("${git_repo_cmd[@]}" remote get-url origin 2>/dev/null)"; then
    has_origin=true
  fi
  if $has_origin; then
    origin_rc=0
    if $dry_run; then
      "${git_repo_cmd[@]}" worktree prune --dry-run >/dev/null 2>&1 || true
      preview_heads="$(with_timeout "$fetch_timeout" "${git_repo_cmd[@]}" ls-remote --heads origin 2>/dev/null)" || origin_rc=$?
    else
      "${git_repo_cmd[@]}" worktree prune >/dev/null 2>&1 || true
      with_timeout "$fetch_timeout" "${git_repo_cmd[@]}" fetch --prune --no-tags --quiet origin 2>/dev/null || origin_rc=$?
    fi
    if ((origin_rc != 0)); then
      worktree_report_fetch_failure "$origin_url"
      while IFS=$'\t' read -r wp wh wb _b wl _lk _lr _pr; do
        [[ "$wp" == path || "$wl" != yes ]] && continue
        cp="$(canon_dir "$wp")" || cp="$wp"
        REGISTERED_PATHS["$cp"]=1
        worktree_in_scope "$repo" "$cp" || continue
        worktree_set_repo_fact "$cp" fetch-failed
        decide "$cp" 1
        manifest_emit "$cp" "$repo" "${wb#refs/heads/}" "$wh" 0 0 0 "${DECISION%% *}" "${DECISION#* }" ""
        outcome_emit "$cp" "$repo" "${wb#refs/heads/}" "$wh" "${DECISION%% *}" "${DECISION#* }" kept
      done < <(bash "$scripts/lib/worktree-facts.sh" list "$repo")
      continue
    fi
  fi

  base="$(lane_repo_base "$repo")" || base=""
  if [[ -n "$base" ]] && grep -qw down < <("${git_repo_cmd[@]}" show "$base:docs/conventions/workspace-environment.md" 2>/dev/null); then
    while IFS=$'\t' read -r wp wh wb _b wl _lk _lr _pr; do
      [[ "$wp" == path || "$wl" != yes ]] && continue
      cp="$(canon_dir "$wp")" || cp="$wp"
      REGISTERED_PATHS["$cp"]=1
      worktree_in_scope "$repo" "$cp" || continue
      worktree_set_repo_fact "$cp" workspace-down
      decide "$cp" 1
      manifest_emit "$cp" "$repo" "${wb#refs/heads/}" "$wh" 0 0 0 "${DECISION%% *}" "${DECISION#* }" ""
      outcome_emit "$cp" "$repo" "${wb#refs/heads/}" "$wh" "${DECISION%% *}" "${DECISION#* }" kept
    done < <(bash "$scripts/lib/worktree-facts.sh" list "$repo")
    continue
  fi

  recovery_dir="$(recovery_dir "$repo" "$state_dir")"
  $dry_run || recovery_expire "$repo" "$recovery_dir" "$now"
  lane_regen_args "$repo" "$base" "$SCRIPT_DIR/../lib/yaml-subset.awk"
  mapfile -t regen_names < <(bash "$scripts/worktree-held-files.sh" --print-archive-excluded)
  ((${#RECOVERY_BUILD_OUTPUT[@]})) || mapfile -t RECOVERY_BUILD_OUTPUT < <(bash "$scripts/worktree-held-files.sh" --print-build-output)

  declare -A gone=() own=() open_prs=()
  if $has_origin; then
    if $dry_run; then
      while IFS=$'\t' read -r oid b; do
        [[ "$b" == refs/heads/?* ]] && own["${b#refs/heads/}"]="$oid"
      done <<<"$preview_heads"
    else
      while IFS= read -r b; do
        own["${b#origin/}"]=1
      done < <(git -C "$repo" for-each-ref --format='%(refname:short)' refs/remotes/origin)
    fi
    while IFS=$'\t' read -r b upstream track; do
      if $dry_run && [[ "$upstream" == refs/remotes/origin/?* ]]; then
        [[ -n "${own[${upstream#refs/remotes/origin/}]+x}" ]] || gone["$b"]=1
      elif [[ "$track" == '[gone]' ]]; then
        gone["$b"]=1
      fi
    done < <(git -C "$repo" for-each-ref --format='%(refname:short)%09%(upstream)%09%(upstream:track)' refs/heads)
  fi

  wt_rows_file="$TMP_WORK/facts.tsv"
  if ! bash "$scripts/lib/worktree-facts.sh" list "$repo" >"$wt_rows_file"; then
    failed=$((failed + 1))
    enumeration_failed=true
    continue
  fi

  has_own_remote=false
  repo_wt_paths=()
  while IFS=$'\t' read -r wp wh wb _b wl _lk _lr _pr; do
    [[ "$wp" == path || "$wl" != yes ]] && continue
    wb="${wb#refs/heads/}"
    if [[ -d "$wp" ]]; then
      cp="$(canon_dir "$wp")" || cp="$wp"
      REGISTERED_PATHS["$cp"]=1
      worktree_in_scope "$repo" "$cp" || continue
      repo_wt_paths+=("$cp")
    else
      REGISTERED_PATHS["$wp"]=1
      parent_wp="$(canon_dir "${wp%/*}")" && wp="$parent_wp/${wp##*/}"
      worktree_in_scope "$repo" "$wp" || continue
    fi
    if [[ -n "$wb" ]] && ! worktree_is_detached_branch "$wb" && [[ -n "${own[$wb]+x}" && -z "${gone[$wb]+x}" ]]; then
      has_own_remote=true
    fi
  done <"$wt_rows_file"

  if ! $has_own_remote && $clean_branches && $has_origin; then
    while IFS= read -r lbr; do
      [[ -n "$lbr" && "$lbr" != main && "$lbr" != master && -n "${own[$lbr]+x}" && -z "${gone[$lbr]+x}" ]] && {
        has_own_remote=true
        break
      }
    done < <(git -C "$repo" for-each-ref --format='%(refname:short)' refs/heads)
  fi

  open_prs_known=yes
  $has_origin && worktree_fetch_open_prs "$repo" no

  declare -A repo_in_use=()
  in_use_batch_ok=true
  if ((${#repo_wt_paths[@]} > 0)); then
    iu_match_out=""
    iu_match_rc=0
    iu_match_out="$(printf '%s\0' "${repo_wt_paths[@]}" | in_use_match_batch "$in_use_report" 2>/dev/null)" || iu_match_rc=$?
    if ((iu_match_rc != 0)); then
      in_use_batch_ok=false
    else
      while IFS=$'\t' read -r iu_p iu_src; do
        [[ -n "$iu_p" ]] && repo_in_use["$iu_p"]="$iu_src"
      done <<<"$iu_match_out"
    fi
  fi

  cand=()
  missing_locked=()
  declare -A cand_branch=() cand_head=() cand_locked=() cand_reason=() cand_age=() cand_uncomm=() cand_unpushed=()
  while IFS=$'\t' read -r path head branch _bare linked locked reason _prunable; do
    [[ "$path" == path || "$linked" != yes ]] && continue
    branch="${branch#refs/heads/}"
    if [[ ! -d "$path" ]]; then
      raw="$path"
      parent_raw="$(canon_dir "${raw%/*}")" && raw="$parent_raw/${raw##*/}"
      worktree_in_scope "$repo" "$raw" || continue
      worktree_set_missing_facts "$path" "$locked"
      cand_branch["$path"]="$branch"
      cand_head["$path"]="$head"
      cand_locked["$path"]="$locked"
      [[ "$reason" == "-" ]] && cand_reason["$path"]="" || cand_reason["$path"]="$reason"
      if [[ "$locked" == yes ]]; then
        missing_locked+=("$path")
      else
        decide "$path" 1
        manifest_emit "$path" "$repo" "$branch" "$head" 0 0 0 "${DECISION%% *}" "${DECISION#* }" ""
        outcome_emit "$path" "$repo" "$branch" "$head" "${DECISION%% *}" "${DECISION#* }" kept
      fi
      continue
    fi
    path="$(canon_dir "$path")" || continue
    worktree_in_scope "$repo" "$path" || continue
    cand_branch["$path"]="$branch"
    cand_head["$path"]="$head"
    cand_locked["$path"]="$locked"
    [[ "$reason" == "-" ]] && cand_reason["$path"]="" || cand_reason["$path"]="$reason"

    worktree_gather_initial_facts "$path" "$repo" "$branch"
    cand_age["$path"]="$WT_GATHER_AGE_DAYS"

    decide "$path" 0
    if [[ "$DECISION" != pending ]]; then
      manifest_emit "$path" "$repo" "$branch" "$head" 0 0 "$WT_GATHER_AGE_DAYS" "${DECISION%% *}" "${DECISION#* }" "$WT_GATHER_IN_USE_SRC"
      outcome_emit "$path" "$repo" "$branch" "$head" "${DECISION%% *}" "${DECISION#* }" kept
      continue
    fi
    cand+=("$path")
  done <"$wt_rows_file"

  if ((${#missing_locked[@]} > 0)); then
    miss_out="$(printf '%s\0' "${missing_locked[@]}" |
      bash "$scripts/worktree-claim.sh" stale --batch --repo-dir "$repo" --idle-minutes "$idle_minutes" ${caller_sid:+--caller-session-id "$caller_sid"} 2>/dev/null || true)"
    while IFS=$'\t' read -r s_rc s_path _s_note; do
      [[ -n "$s_path" ]] && worktree_apply_stale_fact "$s_path" "$s_rc"
    done <<<"$miss_out"
    for mp in "${missing_locked[@]}"; do
      [[ -n "${FACT["$mp|stale_rc"]+x}" ]] || worktree_apply_stale_fact "$mp" unread
      decide "$mp" 1
      manifest_emit "$mp" "$repo" "${cand_branch[$mp]}" "${cand_head[$mp]}" 0 0 0 "${DECISION%% *}" "${DECISION#* }" ""
      if [[ "$DECISION" == "prune stale-lock" ]]; then
        if $dry_run; then
          outcome_emit "$mp" "$repo" "${cand_branch[$mp]}" "${cand_head[$mp]}" prune stale-lock would-prune
        else
          if git -C "$repo" worktree unlock "$mp" >/dev/null 2>&1 && git -C "$repo" worktree prune >/dev/null 2>&1; then
            outcome_emit "$mp" "$repo" "${cand_branch[$mp]}" "${cand_head[$mp]}" prune stale-lock pruned
          else
            failed=$((failed + 1))
            outcome_emit "$mp" "$repo" "${cand_branch[$mp]}" "${cand_head[$mp]}" prune stale-lock prune-failed
          fi
        fi
      else
        outcome_emit "$mp" "$repo" "${cand_branch[$mp]}" "${cand_head[$mp]}" "${DECISION%% *}" "${DECISION#* }" kept
      fi
    done
  fi

  if ((${#cand[@]} > 0)); then
    lw_args=(--repo-dir "$repo" --no-peers --jobs "$jobs" --stats-file "$TMP_WORK/lw.stats")
    if $has_origin && ! $no_pr_proof && ! $gh_limited; then
      lw_args+=(--merged-pr-proof)
    fi
    for p in "${cand[@]}"; do lw_args+=(--worktree "$p"); done
    lw_rc=0
    lw_out="$(bash "$scripts/landed-work.sh" "${lw_args[@]}" 2>"$TMP_WORK/lw.err")" || lw_rc=$?
    if ((lw_rc != 0)); then
      for p in "${cand[@]}"; do
        worktree_set_landed_work_failed "$p"
        decide "$p" 1
        manifest_emit "$p" "$repo" "${cand_branch[$p]}" "${cand_head[$p]}" 0 0 "${cand_age[$p]}" "${DECISION%% *}" "${DECISION#* }" ""
        outcome_emit "$p" "$repo" "${cand_branch[$p]}" "${cand_head[$p]}" "${DECISION%% *}" "${DECISION#* }" kept
      done
    else
      if grep -q '^rate_limited=yes$' "$TMP_WORK/lw.stats" 2>/dev/null; then
        gh_limited=true
      fi
      while IFS=$'\t' read -r p _b _h unp _l _m _base inprog stg unstg conf untr _peers risk why; do
        [[ "$p" == path || -z "${cand_branch[$p]+x}" ]] && continue
        worktree_apply_landed_work_row "$p" "$unp" "$inprog" "$stg" "$unstg" "$conf" "$untr" "$risk" "$why"
        cand_uncomm["$p"]="$WT_LANDED_UNCOMMITTED"
        cand_unpushed["$p"]="$WT_LANDED_UNPUSHED"
      done <<<"$lw_out"

      guard_dir="$TMP_WORK/guards"
      rm -rf -- "$guard_dir"
      mkdir -p "$guard_dir"

      check_guards_worker() {
        local idx="$1" p="${cand[$1]}" br="${cand_branch[${cand[$1]}]}"
        local gfile="$guard_dir/g.$idx"
        local inc_rc=0 inc_status="" h_rc=0 h_newest="" aged=no
        if worktree_skip_guard_checks "$p" "$br"; then
          printf 'skip\n' >"$gfile"
          return 0
        fi
        local inc_out=""
        inc_out="$(bash "$scripts/worktree-include.sh" diff "$p" --main-root "$repo" --worktree-only 2>/dev/null)" || inc_rc=$?
        if ((inc_rc == 1)); then
          inc_status="$(cut -f1 <<<"${inc_out%%$'\n'*}")"
        fi
        if ((inc_rc == 0 || inc_rc == 1)); then
          local hout=""
          hout="$(bash "$scripts/worktree-held-files.sh" "$p" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} --newest-ctime 2>&1)" || h_rc=$?
          h_newest="$(printf '%s\n' "$hout" | sed -n 's/^# newest-ctime \([0-9][0-9]*\)$/\1/p')"
          worktree_held_files_aged "$h_rc" "$h_newest" "$now" "$release_days" && aged=yes
        fi
        printf '%s|%s|%s|%s|%s\n' "$inc_rc" "${inc_status:--}" "$h_rc" "${h_newest:--}" "$aged" >"$gfile"
      }

      cand_idxs=()
      for ((ci = 0; ci < ${#cand[@]}; ci++)); do cand_idxs+=("$ci"); done
      run_bounded_pool "$jobs" check_guards_worker "${cand_idxs[@]}"

      locked_cands=()
      for ((ci = 0; ci < ${#cand[@]}; ci++)); do
        p="${cand[$ci]}"
        br="${cand_branch[$p]}"
        worktree_set_landed_work_missing "$p"
        if [[ -f "$guard_dir/g.$ci" ]] && ! worktree_skip_guard_checks "$p" "$br"; then
          IFS='|' read -r inc_rc inc_st h_rc h_new h_aged <"$guard_dir/g.$ci"
          if [[ "$inc_rc" != skip ]]; then
            [[ "$inc_st" == "-" ]] && inc_st=""
            [[ "$h_new" == "-" ]] && h_new=""
            worktree_apply_carried_facts "$p" "$inc_rc" "$inc_st"
            if ((inc_rc == 0 || inc_rc == 1)); then
              worktree_apply_held_facts "$p" "$h_rc" "$h_new" "$h_aged"
            fi
          fi
        fi
        worktree_apply_branch_and_lock_facts "$p" "$br" "${cand_locked[$p]:-no}"
        decide "$p" 0
        if [[ "$DECISION" == pending && "${cand_locked[$p]:-no}" == yes ]]; then
          locked_cands+=("$p")
        fi
      done

      if ((${#locked_cands[@]} > 0)); then
        batch_out="$(printf '%s\0' "${locked_cands[@]}" |
          bash "$scripts/worktree-claim.sh" stale --batch --repo-dir "$repo" --idle-minutes "$idle_minutes" ${caller_sid:+--caller-session-id "$caller_sid"} 2>/dev/null || true)"
        while IFS=$'\t' read -r s_rc s_path _s_note; do
          [[ -n "$s_path" && -n "${cand_branch[$s_path]+x}" ]] && worktree_apply_stale_fact "$s_path" "$s_rc"
        done <<<"$batch_out"
        for p in "${locked_cands[@]}"; do
          [[ -n "${FACT["$p|stale_rc"]+x}" ]] || worktree_apply_stale_fact "$p" unread
        done
      fi

      to_remove=()
      declare -A rm_verdict=()
      for p in "${cand[@]}"; do
        br="${cand_branch[$p]}"
        hd="${cand_head[$p]}"
        decide "$p" 1
        if [[ "$DECISION" == "remove "* ]]; then
          if $plugin_records_unreadable; then
            DECISION="keep plugin-records-unreadable"
          elif ((${local_records[$p]:-0} > 0)); then
            DECISION="keep local-plugin-records"
          fi
        fi
        manifest_emit "$p" "$repo" "$br" "$hd" "${cand_uncomm[$p]:-0}" "${cand_unpushed[$p]:-0}" "${cand_age[$p]:-0}" "${DECISION%% *}" "${DECISION#* }" ""
        if [[ "$DECISION" != "remove "* ]]; then
          outcome_emit "$p" "$repo" "$br" "$hd" "${DECISION%% *}" "${DECISION#* }" kept
          continue
        fi
        if $dry_run; then
          outcome_emit "$p" "$repo" "$br" "$hd" remove "${DECISION#* }" would-remove
          continue
        fi
        to_remove+=("$p")
        rm_verdict["$p"]="$DECISION"
      done

      if ((${#to_remove[@]} > 0)); then
        if [[ -z "${WORKTREE_IN_USE_REPORT:-}" ]]; then
          if ! read_win_processes ||
            ! IN_USE_WIN_PROCS="$win_processes" in_use_collect_report "$in_use_report" "$idle_minutes" "$caller_sid" "$proc_root" "$now" ||
            ! in_use_verify_report "$in_use_report"; then
            printf '%s: failed to refresh in-use report before removal; keeping batch\n' "$PROG" >&2
            for p in "${to_remove[@]}"; do
              outcome_emit "$p" "$repo" "${cand_branch[$p]}" "${cand_head[$p]}" keep in-use-check-failed kept
            done
            failed=$((failed + 1))
            to_remove=()
          fi
        fi
      fi
      if ((${#to_remove[@]} > 0)); then
        rm_res_dir="$TMP_WORK/rm-res"
        rm -rf -- "$rm_res_dir"
        mkdir -p "$rm_res_dir"

        prep_recovery_worker() {
          local idx="$1" p="${to_remove[$1]}"
          local br="${cand_branch[$p]}" hd="${cand_head[$p]}"
          local res_file="$rm_res_dir/r.$idx"
          local rec_slug="" guard_reason="" pre_fp=""
          if ! worktree_removal_guard "$p" "$br" "$hd"; then
            printf 'keep\t%s\tkept\t0\n' "${guard_reason:-process-scan}" >"$res_file"
            return 0
          fi
          pre_fp="$(worktree_content_fingerprint "$p")"
          rec_slug="$(recovery_branch_slug "$br" "$hd" "$p")"
          if ! recovery_write "$repo" "$p" "$rec_slug" "$hd" "$recovery_dir" "$now" "$max_archive_mib" "$min_free_percent" "${regen_names[@]}"; then
            printf 'keep\t%s\tkept\t0\n' "${RECOVERY_REASON:-recovery-failed}" >"$res_file"
            return 0
          fi
          {
            printf 'rec_slug=%q\n' "$rec_slug"
            printf 'pre_fp=%q\n' "$pre_fp"
            printf 'RECOVERY_ARCHIVE=%q\n' "$RECOVERY_ARCHIVE"
            printf 'RECOVERY_ARCHIVE_ID=%q\n' "$RECOVERY_ARCHIVE_ID"
            printf 'RECOVERY_REPO=%q\n' "$RECOVERY_REPO"
            printf 'RECOVERY_REF=%q\n' "$RECOVERY_REF"
          } >"$rm_res_dir/rec.$idx.env"
        }

        remove_under_claim_guard() {
          local idx="$1" p="${to_remove[$1]}"
          local br="${cand_branch[$p]}" hd="${cand_head[$p]}" v="${rm_verdict[$p]}"
          local res_file="$rm_res_dir/r.$idx"
          local force_flag=no rec_slug="" pre_fp="" guard_reason="" cur_touch=""
          [[ "$v" == "remove aged-force" ]] && force_flag=yes
          [[ -f "$res_file" ]] && return 0
          # shellcheck disable=SC1090
          if [[ ! -s "$rm_res_dir/rec.$idx.env" ]] || ! source "$rm_res_dir/rec.$idx.env" 2>/dev/null; then
            printf 'keep\trecovery-failed\tkept\t0\n' >"$res_file"
            return 0
          fi
          if ! worktree_claim_guard "$repo"; then
            printf 'keep\tclaim-busy\tkept\t0\n' >"$res_file"
            return 0
          fi
          if ! cleanup_recheck_before_remove "$p" "$br" "$v"; then
            printf 'keep\t%s\tkept\t0\n' "${guard_reason:-changed}" >"$res_file"
            return 0
          fi
          if [[ "${cand_locked[$p]:-no}" == yes ]] &&
            ! bash "$scripts/worktree-claim.sh" stale "$p" --repo-dir "$repo" --idle-minutes "$idle_minutes" ${caller_sid:+--caller-session-id "$caller_sid"} >/dev/null 2>&1; then
            printf 'keep\tlock-went-live\tkept\t0\n' >"$res_file"
            return 0
          fi
          if ! worktree_removal_guard "$p" "$br" "$hd"; then
            printf 'keep\t%s\tkept\t0\n' "${guard_reason:-process-scan}" >"$res_file"
            return 0
          fi
          if ! recovery_valid "$repo" "$rec_slug" "$hd" "$now"; then
            printf 'keep\trecovery-changed\tkept\t0\n' >"$res_file"
            return 0
          fi
          if [[ "${FACT["$p|stale_aged"]:-no}" == yes ]]; then
            cur_touch="$(worktree_last_touch_epoch "$p" 2>/dev/null || true)"
            if [[ ! "$cur_touch" =~ ^[0-9]+$ ]] || ((now < cur_touch || (now - cur_touch) / 86400 < stale_days)); then
              printf 'keep\ttree-touched-after-scan\tkept\t0\n' >"$res_file"
              return 0
            fi
          fi
          if [[ "$(worktree_content_fingerprint "$p")" != "$pre_fp" ]]; then
            printf 'keep\ttree-changed-after-archive\tkept\t0\n' >"$res_file"
            return 0
          fi
          if [[ "${cand_locked[$p]:-no}" == yes ]]; then
            if ! git -C "$repo" worktree unlock "$p" >/dev/null 2>&1; then
              printf 'remove\tunlock-failed\tkept\t0\n' >"$res_file"
              return 0
            fi
          fi
          if $on_windows; then
            if [[ "$force_flag" != yes && -n "$(git -C "$p" status --porcelain 2>/dev/null)" ]]; then
              if [[ "${cand_locked[$p]:-no}" == yes ]]; then
                git -C "$repo" worktree lock ${cand_reason[$p]:+--reason "${cand_reason[$p]}"} "$p" >/dev/null 2>&1 || true
              fi
              printf 'keep\tdirty-before-remove\tkept\t0\n' >"$res_file"
              return 0
            fi
            local trash_dest="$p.cleanup-trash-$$"
            if ! mv -- "$p" "$trash_dest" 2>/dev/null; then
              if [[ "${cand_locked[$p]:-no}" == yes ]]; then
                git -C "$repo" worktree lock ${cand_reason[$p]:+--reason "${cand_reason[$p]}"} "$p" >/dev/null 2>&1 || true
              fi
              printf 'remove\trename-refused\tkept\t0\n' >"$res_file"
              return 0
            fi
            printf '%s\n' "$trash_dest" >"$rm_res_dir/trash.$idx"
            printf 'remove\t%s\tremoved\t1\n' "${v#* }" >"$res_file"
            return 0
          fi
          local rm_rc=0
          if [[ "$force_flag" == yes ]]; then
            git -C "$repo" worktree remove --force "$p" >/dev/null 2>&1 || rm_rc=$?
          else
            git -C "$repo" worktree remove "$p" >/dev/null 2>&1 || rm_rc=$?
          fi
          if ((rm_rc != 0)); then
            chmod -R u+w -- "$p" 2>/dev/null || true
            rm_rc=0
            if [[ "$force_flag" == yes ]]; then
              git -C "$repo" worktree remove --force "$p" >/dev/null 2>&1 || rm_rc=$?
            else
              git -C "$repo" worktree remove "$p" >/dev/null 2>&1 || rm_rc=$?
            fi
          fi
          if ((rm_rc != 0)); then
            if [[ "${cand_locked[$p]:-no}" == yes ]]; then
              git -C "$repo" worktree lock ${cand_reason[$p]:+--reason "${cand_reason[$p]}"} "$p" >/dev/null 2>&1 || true
            fi
            printf 'remove\t%s\tremove-failed\t0\n' "${v#* }" >"$res_file"
            return 0
          fi
          if [[ -e "$p" ]]; then
            printf 'remove\t%s\thusk\t0\n' "${v#* }" >"$res_file"
          else
            printf 'remove\t%s\tremoved\t1\n' "${v#* }" >"$res_file"
          fi
        } 8>&-

        rm_idxs=()
        for ((ri = 0; ri < ${#to_remove[@]}; ri++)); do rm_idxs+=("$ri"); done
        run_bounded_pool "$jobs" prep_recovery_worker "${rm_idxs[@]}"
        for ri in "${rm_idxs[@]}"; do
          remove_under_claim_guard "$ri"
        done

        if $on_windows; then
          git -C "$repo" worktree prune >/dev/null 2>&1 || true
          trash_items=()
          for ((ri = 0; ri < ${#to_remove[@]}; ri++)); do
            [[ -f "$rm_res_dir/trash.$ri" ]] && trash_items+=("$(<"$rm_res_dir/trash.$ri")")
          done
          if ((${#trash_items[@]} > 0)); then
            rm_trash_item() {
              chmod -R u+w -- "$1" 2>/dev/null || true
              rm -rf -- "$1" 2>/dev/null || true
            }
            run_bounded_pool "$jobs" rm_trash_item "${trash_items[@]}"
          fi
          for ((ri = 0; ri < ${#to_remove[@]}; ri++)); do
            [[ -f "$rm_res_dir/trash.$ri" ]] || continue
            trash_path="$(<"$rm_res_dir/trash.$ri")"
            if [[ -e "$trash_path" ]]; then
              if [[ -f "$rm_res_dir/r.$ri" ]]; then
                IFS=$'\t' read -r rv rr _rout _del_br <"$rm_res_dir/r.$ri"
              else
                rv=remove rr=aged
              fi
              printf '%s\t%s\thusk\t0\n' "$rv" "$rr" >"$rm_res_dir/r.$ri"
            fi
          done
        fi

        for ((ri = 0; ri < ${#to_remove[@]}; ri++)); do
          p="${to_remove[$ri]}"
          br="${cand_branch[$p]}"
          hd="${cand_head[$p]}"
          if [[ -f "$rm_res_dir/r.$ri" ]]; then
            IFS=$'\t' read -r rv rr rout del_br <"$rm_res_dir/r.$ri"
          else
            rv=remove rr=remove-failed rout=remove-failed del_br=0
          fi
          outcome_emit "$p" "$repo" "$br" "$hd" "$rv" "$rr" "$rout"
          if [[ "$rout" == remove-failed || "$rout" == husk ]]; then
            failed=$((failed + 1))
          elif [[ "$rout" == removed ]]; then
            removed_paths+=("$p")
            if [[ "$del_br" == 1 && "$br" != "(detached)" && "$br" != "-" ]]; then
              cur_tip="$(git -C "$repo" rev-parse -q --verify "refs/heads/$br" 2>/dev/null || true)"
              if [[ "$cur_tip" == "$hd" ]]; then
                if [[ "$rv $rr" == "remove aged" || "$rv $rr" == "remove aged-force" ]]; then
                  if worktree_delete_branch_at_tip "$repo" "$br" "$hd"; then
                    printf '%s\t%s\t%s\n' "$repo" "$br" "$hd" >>"$deleted_branches_log"
                  fi
                elif git -C "$repo" branch -d --end-of-options "$br" >/dev/null 2>&1; then
                  printf '%s\t%s\t%s\n' "$repo" "$br" "$hd" >>"$deleted_branches_log"
                fi
              fi
            fi
          fi
        done
      fi
      unset rm_verdict
    fi
  fi

  $dry_run || git -C "$repo" worktree prune >/dev/null 2>&1 || true

  $clean_branches && cleanup_orphaned_branches "$repo"

  unset gone own open_prs repo_in_use cand_branch cand_head cand_locked cand_reason cand_age cand_uncomm cand_unpushed
done

cleanup_unregistered_entries

if ! $dry_run; then
  for rp in "${removed_paths[@]}"; do
    worktree_sweep_empty_parents "$rp"
  done
fi

cleanup_reap_and_verify_plugins

control_ok=true
if ! verify_discovery_control; then
  control_ok=false
  failed=$((failed + 1))
  printf 'error: discovery self-check failed — planted worktree registration was not found\n' >&2
fi

cleanup_detect_wsl_status
summary_from_manifest
((failed == 0))
