#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<EOF
Usage: $PROG [--cleanup-only] [--dry-run] [--root DIR]... [--reap-after-hours N] [--idle-minutes N] [--log FILE | --no-log] [--no-pr-proof] [--no-cache]
       $PROG --report [RUN-FILE] [--log FILE]

Removes a linked worktree under configured roots, and its branch if fully merged,
only when every guard holds: after one \`git fetch --prune\` per repository the
branch's upstream is [gone], or the branch has no remote of its own and both the
worktree and its last commit are older than N hours; landed-work.sh reports a
safe clean idle verdict (landed, or ok for [gone] only); HEAD has not moved; no
process holds a path in it; any lock is proven stale by worktree-claim.sh; no
.worktreeinclude carried file differs from or is new relative to main; and
worktree-held-files.sh finds no untracked or ignored file changed since the
worktree was created (checked again just before removal). Held files, or a
creation time it cannot read, send the worktree to review. A repository adds
folders whose files never hold with worktree_regenerable_folders in
docs/conventions/source-control.yaml on its default branch; held-files and
no-manifest rows record held_age_days, the newest held file's age; once every
held file is older than worktree_held_release_days (default 30) the worktree is
removed as "remove aged".

Recovery: before each removal the reap writes refs/reaped/<utc>/<branch> at the
analyzed HEAD and <utc>-<branch>.tar.gz of every untracked and ignored file
outside dependency caches, with MANIFEST.txt. Build output and the folders a
repository names in worktree_regenerable_folders go in the archive. It is written to the
main checkout's .work/reaped/ when git ignores it there, else reaped/<repo> in
the log's directory. An archive over worktree_recovery_max_archive_mib is
written again without build output. An archive it cannot write and verify, one
still over worktree_recovery_max_archive_mib, or less than
worktree_recovery_min_free_percent free space after writing keeps the worktree.
Refs older than 90 days and archives older than 30 days are deleted at each
repository's turn.

Lane verdicts: worktree-review-lane.sh writes verdicts/<sha256 of path>.json in
the log's directory. A stranded or carried-edited review row whose release
verdict, at most 30 days old, matches its current key (HEAD, review reason,
index, git diff HEAD, held files with size and ctime, carried-file diff and
contents) is removed as "remove released" after every check above, the verdict
and key re-read after each held-file check. A stranded row with uncommitted
changes or an operation in progress, and an unknown-work row, are never
released. A path with a release verdict skips the verdict cache.

Options:
  --cleanup-only        Require exact ancestry on origin's advertised default
                        branch, no locks, local files, stashes or verdicts.
                        Never consume releases, age out work, prune,
                        delete branches or change plugin records. Requires python3.
                        Keeps unresolved rows out of the automatic review queue.
  --dry-run             Preview using advertised origin branches and local
                        history. Write reports and cache, but do not fetch,
                        expire logs or prune refs. Refresh stale history first.
  --root DIR            Worktree root to scan (repeatable; default: all roots
                        from worktree-root-resolve.sh --all, else ~/worktrees).
  --reap-after-hours N  Reap age in hours (default: CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS
                        > settings.json pluginConfigs > 48).
  --idle-minutes N      Stale-lock idle window in minutes (default: 120).
  --log FILE            Append output to FILE and hold FILE.lock via flock
                        (default: \${XDG_STATE_HOME:-~/.local/state}/worktree-reap/reap.log).
                        Only the default rotates at 1 MiB before a non-dry run.
                        Default logging refuses a symlinked worktree-reap directory.
  --no-log              Write to stdout/stderr only (skip log file and flock).
  --no-pr-proof         Do not pass --merged-pr-proof to landed-work.sh (offline).
  --no-cache            Check every worktree in full instead of reusing a cached
                        verdict; the run still refreshes the cache.
  --report [RUN-FILE]   Print the report for RUN-FILE (default: the newest run
                        file) and exit. Needs jq or python3.
  -h, --help            Show this help text.

Run record: each run writes runs/<utc>.jsonl in the log's directory (also under
--no-log): one {"type":"worktree"} line per examined worktree with its facts,
verdict (remove, keep or review), reason and outcome, and one closing
{"type":"run"} line. Run and reviews/ files older than 14 days are deleted at
start. The closing summary is the report for the run's own file.

Verdict cache: verdict-cache.tsv in the log's directory keeps each worktree's
last stranded, no-manifest, carried-edited, dirty or not-landed verdict. A later
run reuses it, without running landed-work.sh or the carried-file diff, while
the worktree's HEAD, upstream state, index, carried.index and .worktreeinclude,
the main checkout's .worktreeinclude, the proof mode and these scripts are
unchanged (for stranded and not-landed, the repository's remote refs too), for
at most 7 days after the full check. A reused row carries "cache":"hit" and
"cached_from" (the run file holding its full facts) in its worktree-reap facts,
and the report counts them. A remove verdict is never cached, so every removal
runs every check.

Platforms: Linux, WSL included, and Windows bash (uname -s MINGW*, MSYS* or
CYGWIN*). Windows bash's /proc lists only its own processes, so there the reap
also reads every native process's executable path and command line through
PowerShell's Win32_Process and keeps a worktree either one names. When that
query reads no process, a reap or --dry-run refuses with exit 3; --report still
runs. Before each removal it renames the worktree with git worktree move, which
Windows refuses while any process has its current directory or an open file
inside it, and keeps the worktree when the rename fails; --dry-run skips that
rename. Without GNU realpath -e, find -printf or timeout
the script falls back to cd -P, readlink and a shell watchdog; without flock,
--log takes its lock through perl, and with neither it refuses (exit 2).

Exit status:
  0  finished with no failed removal, or another run holds the log lock
  1  a removal failed, or --report found no finished run file
  2  bad arguments, a missing helper script, or no flock or perl for --log
  3  refused on Windows bash because the Windows process query read no process

Environment seams:
  WORKTREE_REAP_SCRIPTS        Override the source-control scripts directory.
  WORKTREE_REAP_PROC_ROOT      Override /proc for process-hold scans (testing).
  WORKTREE_REAP_NOW            Override current epoch seconds (testing).
  WORKTREE_REAP_FETCH_TIMEOUT  Override the 180-second fetch timeout (testing).
EOF
}

lib_missing() {
  printf '%s: source-control script lib/%s not found under %s; refusing\n' "$PROG" "$1" "$SCRIPT_DIR" >&2
  exit 2
}
# shellcheck source=lib/worktree-verdicts.sh
. "$SCRIPT_DIR/lib/worktree-verdicts.sh" 2>/dev/null || lib_missing worktree-verdicts.sh

dry_run=false
cleanup_only=false
hours=""
idle_minutes=120
use_log=true
default_log=true
no_pr_proof=false
use_cache=true
report_only=false
report_file=""
log="${XDG_STATE_HOME:-$HOME/.local/state}/worktree-reap/reap.log"
cli_roots=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --cleanup-only)
      cleanup_only=true
      export GIT_OPTIONAL_LOCKS=0
      no_pr_proof=true
      use_cache=false
      shift
      ;;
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
    --reap-after-hours)
      [[ $# -ge 2 ]] || {
        printf '%s: --reap-after-hours requires a value\n' "$PROG" >&2
        exit 2
      }
      hours="$2"
      shift 2
      ;;
    --idle-minutes)
      [[ $# -ge 2 ]] || {
        printf '%s: --idle-minutes requires a value\n' "$PROG" >&2
        exit 2
      }
      idle_minutes="$2"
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
    --no-pr-proof)
      no_pr_proof=true
      shift
      ;;
    --no-cache)
      use_cache=false
      shift
      ;;
    --report)
      report_only=true
      if [[ $# -ge 2 && "$2" != -* ]]; then
        report_file="$2"
        shift
      fi
      shift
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

if [[ -n "$hours" ]]; then
  [[ "$hours" =~ ^[1-9][0-9]*$ ]] || {
    printf '%s: --reap-after-hours must be a positive integer\n' "$PROG" >&2
    exit 2
  }
else
  hours="$(resolve_option worktree_reap_after_hours 48)"
fi
release_days="$(resolve_option worktree_held_release_days 30)"
max_archive_mib="$(resolve_option worktree_recovery_max_archive_mib 1024)"
min_free_percent="$(resolve_option worktree_recovery_min_free_percent 10)"

[[ "$idle_minutes" =~ ^[0-9]{1,9}$ ]] || {
  printf '%s: --idle-minutes must be a non-negative integer\n' "$PROG" >&2
  exit 2
}

state_dir="$(dirname -- "$log")"
runs_dir="$state_dir/runs"
if $report_only; then
  # shellcheck source=lib/worktree-reap-report.sh
  . "$SCRIPT_DIR/lib/worktree-reap-report.sh" 2>/dev/null || lib_missing worktree-reap-report.sh
  if [[ -z "$report_file" ]]; then
    report_file="$(find "$runs_dir" -maxdepth 1 -type f -name '*.jsonl' 2>/dev/null | sort | tail -n 1)"
  fi
  report "${report_file:-$runs_dir/<none>}"
  exit
fi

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
[[ "$fetch_timeout" =~ ^[1-9][0-9]*$ ]] || {
  printf '%s: WORKTREE_REAP_FETCH_TIMEOUT must be a positive integer\n' "$PROG" >&2
  exit 2
}

fallbacks=()
if ! $on_windows && realpath -e / >/dev/null 2>&1; then
  canon_dir() { realpath -e -- "$1" 2>/dev/null; }
else
  $on_windows || fallbacks+=("realpath -e: cd -P")
  canon_dir() { [[ -d "$1" ]] && (cd -P -- "$1" 2>/dev/null && pwd -P); }
fi
if find / -maxdepth 0 -printf '' >/dev/null 2>&1; then
  find_printf=true
else
  find_printf=false
  fallbacks+=("find -printf: readlink")
fi
timeout_bin=""
for t in timeout gtimeout; do
  command -v "$t" >/dev/null 2>&1 && {
    timeout_bin="$t"
    break
  }
done
[[ -n "$timeout_bin" ]] || fallbacks+=("timeout: shell watchdog")
with_timeout() {
  local secs="$1" pid dog rc
  shift
  if [[ -n "$timeout_bin" ]]; then
    "$timeout_bin" "$secs" "$@" 9>&-
    return
  fi
  set -m
  "$@" </dev/null 9>&- &
  pid=$!
  (
    sleep "$secs"
    kill -TERM -- "-$pid"
    kill -CONT -- "-$pid"
  ) </dev/null >/dev/null 2>&1 9>&- &
  dog=$!
  set +m
  wait "$pid"
  rc=$?
  kill -- "-$dog" 2>/dev/null
  wait "$dog" 2>/dev/null
  return "$rc"
}

# shellcheck source=lib/worktree-facts.sh
. "$SCRIPT_DIR/lib/worktree-facts.sh" 2>/dev/null || lib_missing worktree-facts.sh
# shellcheck source=lib/worktree-holders.sh
. "$SCRIPT_DIR/lib/worktree-holders.sh" 2>/dev/null || lib_missing worktree-holders.sh
# shellcheck source=lib/worktree-reap-report.sh
. "$SCRIPT_DIR/lib/worktree-reap-report.sh" 2>/dev/null || lib_missing worktree-reap-report.sh
# shellcheck source=lib/worktree-reap-cache.sh
. "$SCRIPT_DIR/lib/worktree-reap-cache.sh" 2>/dev/null || lib_missing worktree-reap-cache.sh
# shellcheck source=lib/worktree-reap-decide.sh
. "$SCRIPT_DIR/lib/worktree-reap-decide.sh" 2>/dev/null || lib_missing worktree-reap-decide.sh
# shellcheck source=lib/worktree-recovery.sh
. "$SCRIPT_DIR/lib/worktree-recovery.sh" 2>/dev/null || lib_missing worktree-recovery.sh
win_processes=""
if $on_windows; then
  if ! win_processes="$(holders_win_listing with_timeout 120)" || [[ -z "$win_processes" ]]; then
    printf '%s: refusing to run under Windows bash (%s): the Windows process query read no process, so it cannot see native Windows processes and a worktree in use could be removed\n' \
      "$PROG" "$(uname -s)" >&2
    exit 3
  fi
fi

if $use_log; then
  if command -v flock >/dev/null 2>&1; then
    lock_fd9() { flock -n 9; }
  elif command -v perl >/dev/null 2>&1; then
    fallbacks+=("flock: perl")
    lock_fd9() { perl -MFcntl=:flock -e 'open(my $fh, ">&=", 9) or exit 2; flock($fh, LOCK_EX | LOCK_NB) or exit 1'; }
  else
    printf '%s: --log needs flock or perl to hold its lock; install one or pass --no-log\n' "$PROG" >&2
    exit 2
  fi
  # shellcheck source=lib/worktree-reap-log.sh
  . "$SCRIPT_DIR/lib/worktree-reap-log.sh" 2>/dev/null || lib_missing worktree-reap-log.sh
  reap_log_open "$state_dir" "$log" "$default_log" "$dry_run" "$PROG"
fi

export GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never

scripts="${WORKTREE_REAP_SCRIPTS:-$SCRIPT_DIR}"
for s in lib/worktree-facts.sh ../lib/gh.sh landed-work.sh worktree-claim.sh worktree-root-resolve.sh worktree-include.sh worktree-held-files.sh; do
  [[ -f "$scripts/$s" ]] || {
    printf '%s: source-control script %s not found under %s; refusing\n' "$PROG" "$s" "$scripts"
    exit 2
  }
done

raw_roots=()
if ((${#cli_roots[@]} > 0)); then
  raw_roots=("${cli_roots[@]}")
else
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] && raw_roots+=("$line")
  done < <(bash "$scripts/worktree-root-resolve.sh" --all 2>/dev/null)
  if $cleanup_only && { ! wait "$!" || ((${#raw_roots[@]} == 0)); }; then
    printf '%s: cannot determine configured worktree roots, refusing\n' "$PROG" >&2
    exit 2
  fi
  if ((${#raw_roots[@]} == 0)); then
    raw_roots=("$HOME/worktrees")
  fi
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
    printf '%s: worktree root %s does not resolve; skipping root\n' "$PROG" "$r"
  fi
done

if ((${#roots[@]} == 0)); then
  printf '%s: no worktree root resolved; nothing to do\n' "$PROG"
  exit 0
fi

report_error() {
  printf '%s: cannot record cleanup safely in %s, refusing\n' "$PROG" "$runs_dir" >&2
  exit 2
}
report_check() {
  $cleanup_only || return 0
  [[ -f "$run_file" && ! -L "$run_file" && ! -L "$runs_dir" && "$run_file" -ef "/dev/fd/$report_fd" ]] || report_error
}
if $cleanup_only; then
  umask 077
  [[ ! -L "$runs_dir" ]] && mkdir -p "$runs_dir" || report_error
else
  mkdir -p "$runs_dir" "$state_dir/reviews"
  $dry_run || find "$runs_dir" "$state_dir/reviews" -maxdepth 1 -type f -name '*.jsonl' -mtime +14 -delete 2>/dev/null || true
fi
t_now="$EPOCHREALTIME"
TZ=UTC0 printf -v run_stamp '%(%Y%m%dT%H%M%S)T' "${t_now%[.,]*}"
run_file="$runs_dir/$run_stamp.${t_now#*[.,]}Z.jsonl"
if $cleanup_only; then
  run_file="${run_file%.jsonl}.cleanup-only.jsonl"
  (set -o noclobber; : >"$run_file") || report_error
  exec {report_fd}>>"$run_file" || report_error
  report_check
else
  : >"$run_file"
fi

cache_init "$state_dir" "$now" "$run_file" "$use_cache" "$no_pr_proof" "${BASH_SOURCE[0]}" "$SCRIPT_DIR/lib/worktree-reap-cache.sh" "$SCRIPT_DIR/lib/worktree-reap-decide.sh" \
  "$scripts/landed-work.sh" "$scripts/worktree-include.sh" "$scripts/worktree-held-files.sh" "$scripts/lib/worktree-facts.sh" "$scripts/../lib/gh.sh"

mode=reap
$cleanup_only && mode=cleanup-only
$dry_run && mode=dry-run
roots_display="$(
  IFS=,
  printf '%s' "${roots[*]}"
)"
printf '%s start (%s): roots %s, reap age %s h, idle %s m, scripts %s\n' \
  "$(date -Is)" "$mode" "$roots_display" "$hours" "$idle_minutes" "$scripts"
((${#fallbacks[@]} == 0)) || printf '  tool fallbacks: %s\n' "$(
  IFS=,
  printf '%s' "${fallbacks[*]}"
)"
avail_before=$(df -Pk -- "${roots[0]}" | awk 'NR==2 {print $4}')

path_under_any_root() {
  local p="$1" r
  for r in "${roots[@]}"; do
    [[ "$p" == "$r"/* ]] && return 0
  done
  return 1
}

declare -A held=()
proc_complete=true
holders_proc_snapshot "$proc_root" "$find_printf" || proc_complete=false
for target in "${HOLDER_TARGETS[@]}"; do
  while path_under_any_root "$target"; do
    held["$target"]=1
    target="${target%/*}"
  done
done

declare -A plugin_records=() local_records=()
installed_plugins="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
# The ordinary plugin helper tolerates missing records. A scheduled deletion needs positive evidence.
cleanup_metadata() {
  python3 -I - "$installed_plugins" "${#raw_roots[@]}" "${raw_roots[@]}" "$@" <<'PY'
import hashlib, json, os, re, stat, subprocess, sys
from pathlib import Path

def require(ok, reason="invalid-registry"):
    if not ok:
        print(reason)
        raise SystemExit(1)

def unique(pairs):
    result = dict(pairs)
    require(len(pairs) == len(result))
    return result

def inspect_path(path, may_be_missing=False):
    require(isinstance(path, str) and path.startswith("/") and len(path.encode()) < 4096)
    parts = path.split("/")[1:]
    require(not re.search(r"[\x00-\x1f\x7f\\]", path))
    require(all(name not in ("", ".", "..") and len(name.encode()) <= 255 for name in parts))
    flags = os.O_DIRECTORY | os.O_RDONLY | os.O_NOFOLLOW
    fd = os.open("/", flags)
    try:
        visited = []
        for name in [*parts, None]:
            st = os.fstat(fd)
            require(st.st_mode & 0o444 and st.st_mode & 0o111 and os.access(".", os.R_OK | os.X_OK, dir_fd=fd))
            if name is None:
                break
            try:
                child = os.open(name, flags, dir_fd=fd)
            except FileNotFoundError:
                require(may_be_missing)
                break
            os.close(fd)
            fd = child
            visited.append(name)
        parent = "/" + "/".join(visited)
        require(os.readlink(f"/proc/self/fd/{fd}") == parent)
        mount = re.search(r"^mnt_id:\s*(\d+)$", Path(f"/proc/self/fdinfo/{fd}").read_text(), re.M)
        require(mount is not None)
        return parent, mount[1], st.st_dev, st.st_ino
    finally:
        os.close(fd)

def disjoint(a, b):
    a, b = a.casefold(), b.casefold()
    return os.path.commonpath((a, b)) not in (a, b)

n = int(sys.argv[2])
roots = [inspect_path(p) for p in sys.argv[3:3+n]]
require(roots)
context = sys.argv[3+n:]
if context:
    expected, wt, gd, head, tip, repo, branch = context
    inspect_path(wt)

index = Path(sys.argv[1])
require(stat.S_ISREG(index.lstat().st_mode))
with index.open("rb") as f:
    raw = f.read(16 * 1024 * 1024 + 1)
require(len(raw) <= 16 * 1024 * 1024)
digest = hashlib.sha256(raw)
digest.update(repr(roots).encode())
plugins = json.loads(raw, object_pairs_hook=unique)["plugins"]
require(isinstance(plugins, dict))
for group in plugins.values():
    require(isinstance(group, list))
    for record in group:
        scope = record["scope"]
        if scope in ("user", "managed") and "projectPath" not in record:
            continue
        require(scope in ("project", "local"))
        p = record["projectPath"]
        identity = inspect_path(p, may_be_missing=True)
        parent, mount, _, _ = identity
        if parent != p:
            # ENOENT is conclusive only below a verified directory outside every configured root.
            require(all(mount == r[1] and disjoint(parent, r[0]) for r in roots))
        digest.update(repr(identity).encode())
        if context:
            require(disjoint(wt, p), "local-plugin-records" if scope == "local" else "protected")
if not context:
    print(digest.hexdigest())
    raise SystemExit
require(digest.hexdigest() == expected, "plugin-records-changed")

def private(ok):
    require(ok, "private-state")

def small(path, limit=8192):
    private(stat.S_ISREG(path.lstat().st_mode))
    with path.open("rb") as f:
        data = f.read(limit + 1)
    private(0 < len(data) <= limit and data.endswith(b"\n"))
    return data[:-1]

# A linked checkout owns its entire administration directory, including its private HEAD history.
d = Path(gd)
private(d.resolve(strict=True) == d and d.parent == Path(repo, ".git/worktrees"))
private(small(d / "commondir") == b"../.." and small(d / "gitdir") == os.fsencode(wt + "/.git"))
private(small(d / "HEAD") == b"ref: " + os.fsencode(branch))
private(stat.S_ISREG((d / "index").lstat().st_mode))
private(stat.S_ISDIR((d / "logs").lstat().st_mode))
private(all(entry.name == "HEAD" for entry in os.scandir(d / "logs")))
commits = {head}
for entry in os.scandir(d):
    if entry.name == "ORIG_HEAD":
        commits.add(small(d / entry.name).decode("ascii"))
    elif entry.name == "refs":
        private(entry.is_dir(follow_symlinks=False) and not any(os.scandir(entry.path)))
    else:
        private(entry.name in {"gitdir", "commondir", "HEAD", "index", "logs"})
common = d.parent.parent
for name in ("config.lock", "HEAD.lock", "packed-refs.lock", "index.lock", branch + ".lock", "info/grafts", "shallow"):
    private(not os.path.lexists(common / name))
for line in small(d / "logs/HEAD", 1024 * 1024).split(b"\n"):
    old, new, _ = line.split(b" ", 2)
    commits.update((old.decode("ascii"), new.decode("ascii")))
commits.discard("0" * len(head))
private(all(len(oid) == len(head) and re.fullmatch("[0-9a-f]+", oid) for oid in commits))
history = "\n".join([*commits, "^" + tip, ""]).encode()
proof = subprocess.run(["git", "--no-replace-objects", "-C", wt, "rev-list", "-1", "--stdin"],
                       input=history, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=15)
require(proof.returncode == 0 and not proof.stdout, "private-history")
PY
}
if $cleanup_only; then
  if ! install_id="$(cleanup_metadata 2>/dev/null)" || [[ ! "$install_id" =~ ^[a-f0-9]{64}$ ]]; then
    printf '%s: cannot verify installed plugin records, refusing\n' "$PROG" >&2
    exit 2
  fi
else
  while IFS=$'\t' read -r p_scope p; do
    p="${p%$'\r'}"
    [[ -n "$p" ]] || continue
    p_canon="$(canon_dir "$p")" || p_canon="$p"
    if [[ "$p_scope" == local ]]; then
      local_records["$p_canon"]=$((${local_records["$p_canon"]:-0} + 1))
    else
      plugin_records["$p_canon"]=$((${plugin_records["$p_canon"]:-0} + 1))
    fi
  done < <(bash "$scripts/reap-stale-plugin-records.sh" --list-paths --installed "$installed_plugins")
fi

declare -A repos=()
for r in "${roots[@]}"; do
  while IFS= read -r -d '' gitfile; do
    [[ -f "$gitfile" && ! -L "$gitfile" ]] || continue
    gitdir="$(sed -n 's/^gitdir: //p' "$gitfile")"
    common="${gitdir%/worktrees/*}"
    [[ "$common" == */.git && -d "$common" ]] || continue
    repo_root="$(canon_dir "${common%/.git}")" || repo_root="${common%/.git}"
    repos["$repo_root"]=1
  done < <(
    shopt -s nullglob
    for gf in "$r"/*/.git "$r"/.[!.]*/.git; do
      printf '%s\0' "$gf"
    done
  )
done

removed=0 removed_kib=0 would=0 would_kib=0 failed=0 gh_calls=0

declare -A FACT=() FRAG=() DETAIL=() HELD_LIST=() INC_OUT=() REL_FOR=()
set_fact() {
  local p="$1" owner="$2" key="$3" val="$4"
  FACT["$p|$key"]="$val"
  json_str "$val"
  FRAG["$p|$owner"]+="${FRAG["$p|$owner"]:+,}\"$key\":$REPLY"
}

emit_record() {
  local p="$1" line owner frag sep=""
  if $cleanup_only && [[ "$5" == review ]]; then
    set -- "$1" "$2" "$3" "$4" keep "$6" "$7"
  fi
  json_str "$p"
  line="{\"type\":\"worktree\",\"path\":$REPLY"
  json_str "$2"
  line+=",\"repo\":$REPLY"
  json_str "$3"
  line+=",\"branch\":$REPLY"
  json_str "$4"
  line+=",\"head\":$REPLY,\"verdict\":\"$5\",\"reason\":\"$6\",\"outcome\":\"$7\",\"facts\":{"
  for owner in worktree-reap landed-work worktree-include worktree-held-files worktree-claim; do
    frag="${FRAG["$p|$owner"]:-}"
    [[ -n "$frag" ]] || continue
    line+="$sep\"$owner\":{$frag}"
    sep=","
  done
  report_check
  printf '%s}}\n' "$line" >>"$run_file" || { $cleanup_only && report_error; }
  [[ "$7" == kept ]] || return 0
  cache_store "$p" "$4" "$5" "$6"
  case "$6" in
    remote-not-gone | detached | under-age | fetch-failed | workspace-down | landed-work-failed) ;;
    *) printf '  skip %-16s %s%s\n' "$6" "$p" "${DETAIL[$p]:+ (${DETAIL[$p]})}" ;;
  esac
}

keep_row() {
  decide "$1" 1
  emit_record "$1" "$2" "$3" "$4" "${DECISION%% *}" "${DECISION#* }" kept
}

repo_keep() {
  local repo="$1" why="$2" wpath whead wbranch _b wlinked _rest real
  while IFS=$'\t' read -r wpath whead wbranch _b wlinked _rest; do
    [[ "$wpath" == path || "$wlinked" != yes ]] && continue
    real="$(canon_dir "$wpath")" || real="$wpath"
    path_under_any_root "$real" || continue
    set_fact "$real" worktree-reap repo "$why"
    keep_row "$real" "$repo" "${wbranch#refs/heads/}" "$whead"
  done < <(bash "$scripts/lib/worktree-facts.sh" list "$repo")
}

gh_limited=false
lw_err="$(mktemp)"
lw_stats="$(mktemp)"
trap 'rm -f "$lw_err" "$lw_stats"' EXIT
branch_ok() { [[ "$1" =~ ^[A-Za-z0-9._/-]+$ && "$1" != -* && "$1" != *..* ]]; }
relock() {
  [[ "${cand_locked[$1]:-no}" == yes ]] || return 0
  if [[ -n "${cand_reason[$1]}" ]]; then
    git -C "$repo" worktree lock --reason "${cand_reason[$1]}" "${2:-$1}" || true
  else
    git -C "$repo" worktree lock "${2:-$1}" || true
  fi
}

held_check() {
  local out rc=0 newest t0="${EPOCHREALTIME/[.,]/}"
  out="$(bash "$scripts/worktree-held-files.sh" "$1" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} --newest-ctime 2>&1)" || rc=$?
  phase_add held-files "$t0"
  newest="$(printf '%s\n' "$out" | sed -n 's/^# newest-ctime \([0-9][0-9]*\)$/\1/p')"
  out="$(printf '%s\n' "$out" | grep -v '^# newest-ctime [0-9]*$')"
  HELD_LIST["$1"]=""
  [[ "$rc" == 1 ]] && HELD_LIST["$1"]="$out"
  aged=no
  ! $cleanup_only && [[ "$rc" == 1 && -n "$newest" ]] && (((now - newest) / 86400 >= release_days)) && aged=yes
  if [[ -n "${FACT["$1|held_files_rc"]+x}" ]]; then
    FACT["$1|held_files_rc"]="$rc"
    FACT["$1|aged"]="$aged"
    set_fact "$1" worktree-held-files recheck_rc "$rc"
  else
    set_fact "$1" worktree-held-files held_files_rc "$rc"
    [[ "$rc" == 1 && -n "$newest" ]] && set_fact "$1" worktree-held-files held_age_days "$(((now - newest) / 86400))"
    set_fact "$1" worktree-held-files aged "$aged"
  fi
  case "$rc" in
    0) ;;
    1) DETAIL["$1"]="$(printf '%s\n' "$out" | grep -c .) held file(s), first ${out%%$'\n'*}" ;;
    *) DETAIL["$1"]="held-file check unreadable (exit $rc): $(printf '%s\n' "$out" | tail -n 1)" ;;
  esac
}

lane_release() {
  $cleanup_only && return 1
  local rel=stale
  if ! lane_verdict_get "$(lane_verdict_file "$state_dir" "$1")" "$now" 1 || [[ "$LANE_V_VERDICT" != release ]]; then
    [[ -n "${2:-}" && -n "${FACT["$1|release"]+x}" ]] || return 1
    FACT["$1|release"]=stale
    DETAIL["$1"]="its lane release verdict is gone or no longer a release"
    return 1
  fi
  [[ -n "${2:-}" ]] || return 0
  REL_FOR["$1"]="$2"
  lane_verdict_key "$1" "$2" "${HELD_LIST[$1]:-}" "${INC_OUT[$1]:-}" && [[ "$LANE_KEY" == "$LANE_V_HASH" ]] && rel=yes
  if [[ -n "${FACT["$1|release"]+x}" ]]; then FACT["$1|release"]="$rel"; else set_fact "$1" worktree-reap release "$rel"; fi
  [[ "$rel" == yes ]] || DETAIL["$1"]="its lane release verdict no longer matches the worktree"
}
carried_recheck() {
  local wt="$1" out rc=0
  out="$(bash "$scripts/worktree-include.sh" diff "$wt" --main-root "$repo" --worktree-only 2>/dev/null)" || rc=$?
  if [[ -n "${REL_FOR[$wt]+x}" ]]; then
    INC_OUT["$wt"]="$out"
    lane_release "$wt" "${REL_FOR[$wt]}"
    ((rc < 2)) || FACT["$wt|release"]=stale
  elif [[ "$rc" != "${FACT["$wt|carried_rc"]}" || "$out" != "${INC_OUT[$wt]}" ]] || ((rc > 1)); then
    FACT["$wt|carried_rc"]=changed
    DETAIL["$wt"]="carried files changed or became unreadable during the run"
  fi
}

# Overrides, patch equivalence and an absent upstream cannot prove publication.
cleanup_guard() {
  local wt="$1" head="$2" file dir="$state_dir/verdicts"
  guard_reason=unconfirmed-landing
  [[ "${FACT["$wt|risk"]:-}" == landed && "${cand_locked[$wt]:-}" == no ]] || return 1
  GIT_NO_REPLACE_OBJECTS=1 git -C "$repo" merge-base --is-ancestor "$head" "$cleanup_tip" || return 1
  guard_reason=previous-verdict
  [[ ! -L "$dir" && (! -e "$dir" || (-d "$dir" && -r "$dir" && -x "$dir")) ]] || return 1
  file="$(lane_verdict_file "$state_dir" "$wt")" || return 1
  [[ "${file##*/}" =~ ^[a-f0-9]{64}\.json$ && ! -e "$file" && ! -L "$file" ]] || return 1
  guard_reason=local-state
  git -C "$repo" for-each-ref --format='%(refname)' refs/stash 2>&1 | awk 'NR { exit 1 }' || return 1
  # Reject hidden index entries and submodules. Check all files, including ignored build output.
  git -C "$wt" ls-files -v --stage 2>&1 | LC_ALL=C awk '$1 != "H" || $2 == "160000" { exit 1 }' || return 1
  git -C "$wt" -c core.fsmonitor=false -c core.untrackedCache=false status --porcelain --ignored=matching --untracked-files=normal 2>&1 |
    awk 'NR { exit 1 }'
}

removal_guard() {
  local wt="$1" ref="refs/heads/$2" expected="$3" gd lock listing rc=0
  if $cleanup_only; then cleanup_guard "$wt" "$expected" || return 1; fi
  guard_reason=process-scan
  if $on_windows; then
    listing="$(holders_win_listing with_timeout 120)" && [[ -n "$listing" ]] || return 1
    if holders_win_names "$listing" "$wt"; then
      guard_reason=process-entered
      return 1
    fi
  fi
  holders_proc_hold "$wt" "$proc_root" "$find_printf" || rc=$?
  ((rc != 0)) || guard_reason=process-entered
  ((rc == 1)) || return 1
  guard_reason="head-moved"
  [[ "$(git -C "$wt" symbolic-ref -q HEAD)" == "$ref" &&
  "$(git -C "$wt" rev-parse -q --verify HEAD)" == "$expected" &&
  "$(git -C "$repo" rev-parse -q --verify "$ref")" == "$expected" ]] || return 1
  gd="$(git -C "$wt" rev-parse --absolute-git-dir)" && [[ -d "$gd" ]] || return 1
  guard_reason="operation-in-progress"
  worktree_operation_idle "$gd" || return 1
  guard_reason="lock-changed"
  [[ ! -e "$gd/index.lock" && ! -L "$gd/index.lock" && ! -L "$gd/locked" ]] || return 1
  if $cleanup_only; then
    if ! guard_reason="$(cleanup_metadata "$install_id" "$wt" "$gd" "$expected" "$cleanup_tip" "$repo" "$ref" 2>/dev/null)"; then
      guard_reason="${guard_reason:-private-state}"
      return 1
    fi
    guard_reason="lock-changed"
  fi
  if [[ "${cand_locked[$wt]}" == yes ]]; then
    [[ -f "$gd/locked" ]] && lock="$(<"$gd/locked")" && [[ "$lock" == "${cand_reason[$wt]}" ]]
  else
    [[ ! -e "$gd/locked" ]]
  fi
}

remove_if_unchanged() {
  local head="$1"
  if ! worktree_claim_guard "$repo"; then
    emit_record "$path" "$repo" "$branch" "$head" keep claim-busy kept
    return 1
  fi
  held_check "$path"
  carried_recheck "$path"
  decide "$path" 1
  if [[ "$DECISION" != "$verdict" ]]; then
    emit_record "$path" "$repo" "$branch" "$head" "${DECISION%% *}" "${DECISION#* }" kept
    return 1
  fi
  if [[ "${cand_locked[$path]:-no}" == yes ]] &&
    ! bash "$scripts/worktree-claim.sh" stale "$path" --repo-dir "$repo" --idle-minutes "$idle_minutes" >/dev/null 2>&1; then
    DETAIL["$path"]='lock went live before removal'
    emit_record "$path" "$repo" "$branch" "$head" keep lock-went-live kept
    return 1
  fi
  if ! removal_guard "$path" "$branch" "$head"; then
    emit_record "$path" "$repo" "$branch" "$head" keep "$guard_reason" kept
    return 1
  fi
  if ! recovery_valid "$repo" "$branch" "$head" "$now"; then
    emit_record "$path" "$repo" "$branch" "$head" keep recovery-changed kept
    return 1
  fi
  if $cleanup_only; then
    report_check
    json_str "$path"
    printf '{"type":"before-remove","path":%s,"head":"%s"}\n' "$REPLY" "$head" >&"$report_fd" || report_error
    sync -d -- "$run_file" || report_error
    report_check
  fi
  if [[ "${cand_locked[$path]:-no}" == "yes" ]]; then
    if ! git -C "$repo" worktree unlock "$path"; then
      emit_record "$path" "$repo" "$branch" "$head" remove unlock-failed kept
      return 1
    fi
  fi

  gone_path="$path"
  if $on_windows; then
    gone_path="$path.reap-$$"
    if ! git -C "$repo" worktree move "$path" "$gone_path" 2>/dev/null; then
      relock "$path"
      DETAIL["$path"]='a process holds a path in it (the rename was refused)'
      emit_record "$path" "$repo" "$branch" "$head" remove rename-refused kept
      return 1
    fi
  fi

  if ! git -C "$repo" worktree remove "$gone_path"; then
    [[ "$gone_path" != "$path" ]] && git -C "$repo" worktree move "$gone_path" "$path" && gone_path="$path"
    relock "$path" "$gone_path"
    printf '  FAILED to remove %s; left at %s\n' "$path" "$gone_path"
    failed=$((failed + 1))
    emit_record "$path" "$repo" "$branch" "$head" remove "${verdict#* }" remove-failed
    return 1
  fi

  outcome=removed
  if [[ -e "$gone_path" ]]; then
    printf '  HUSK REMAINS %s (unregistered; a process may hold it)\n' "$gone_path"
    failed=$((failed + 1))
    outcome=husk
  fi
  $cleanup_only && return 0
  if [[ "$(git -C "$repo" rev-parse -q --verify "refs/heads/$branch")" != "$head" ]]; then
    printf '  kept branch %s: it moved off the analyzed %s\n' "$branch" "$head"
  else
    git -C "$repo" branch -d --end-of-options "$branch" ||
      printf '  kept branch %s: git refused to delete it\n' "$branch"
  fi
  return 0
} 8>&-

declare -A PHASE_US=([fetch]=0 ["landed-work"]=0 [carried]=0 ["held-files"]=0 [stale]=0 [remove]=0)
phase_add() {
  local now_us="${EPOCHREALTIME/[.,]/}"
  PHASE_US[$1]=$((PHASE_US[$1] + now_us - $2))
}

mapfile -t repo_list < <(printf '%s\n' "${!repos[@]}" | sort)
for repo in "${repo_list[@]}"; do
  [[ -n "$repo" ]] || continue
  cache_cand=()
  printf '%s repo %s\n' "$(date -Is)" "$repo"
  t0="${EPOCHREALTIME/[.,]/}"
  origin_rc=0
  if $cleanup_only; then
    preview_heads="$(with_timeout "$fetch_timeout" git -C "$repo" ls-remote --symref origin HEAD 'refs/heads/*')" || origin_rc=$?
  elif $dry_run; then
    git -C "$repo" worktree prune --dry-run --verbose
    preview_heads="$(with_timeout "$fetch_timeout" git -C "$repo" ls-remote --heads origin)" || origin_rc=$?
  else
    git -C "$repo" worktree prune --verbose
    with_timeout "$fetch_timeout" git -C "$repo" fetch --prune --no-tags --quiet origin || origin_rc=$?
  fi
  if ((origin_rc != 0)); then
    phase_add fetch "$t0"
    printf '  skip repo: origin query failed or timed out; its worktrees are left alone\n'
    repo_keep "$repo" fetch-failed
    continue
  fi
  phase_add fetch "$t0"
  base="$(lane_repo_base "$repo")" || base=''
  if [[ -n "$base" ]] && grep -qw down < <(git -C "$repo" show "$base:docs/conventions/workspace-environment.md" 2>/dev/null); then
    printf '  skip repo: declares a Workspace environment down command\n'
    repo_keep "$repo" workspace-down
    continue
  fi
  cache_repo_ids "$repo"
  recovery_dir="$(recovery_dir "$repo" "$state_dir")"
  $cleanup_only || $dry_run || recovery_expire "$repo" "$recovery_dir" "$now"
  recovery_count "$repo" "$recovery_dir"
  lane_regen_args "$repo" "$base" "$SCRIPT_DIR/../lib/yaml-subset.awk"
  mapfile -t regen_names < <(bash "$scripts/worktree-held-files.sh" --print-regenerable)
  ((${#RECOVERY_BUILD_OUTPUT[@]})) || mapfile -t RECOVERY_BUILD_OUTPUT < <(bash "$scripts/worktree-held-files.sh" --print-build-output)

  declare -A gone=() own=()
  if $dry_run || $cleanup_only; then
    advertised=""
    while IFS=$'\t' read -r oid b; do
      [[ "$b" == HEAD && "$oid" == "ref: refs/heads/"?* ]] && advertised="${oid#ref: refs/heads/}"
      [[ "$b" == refs/heads/?* ]] && own["${b#refs/heads/}"]="$oid"
    done <<<"$preview_heads"
    base_branch="${base#refs/remotes/origin/}"
    if [[ "$base_branch" == HEAD ]]; then
      base_branch="$(git -C "$repo" symbolic-ref -q refs/remotes/origin/HEAD)"
      base_branch="${base_branch#refs/remotes/origin/}"
    fi
    if [[ -z "$base_branch" || -z "${own[$base_branch]:-}" || "${own[$base_branch]}" != "$(git -C "$repo" rev-parse -q --verify "$base")" ]] ||
      { $cleanup_only && [[ "$advertised" != "$base_branch" ]]; }; then
      printf '  skip repo: cannot confirm current origin history for cleanup\n'
      unset gone own
      repo_keep "$repo" fetch-failed
      continue
    fi
    cleanup_tip="${own[$base_branch]}"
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

  cand=()
  declare -A cand_branch=() cand_locked=() cand_reason=() cand_head=()
  while IFS=$'\t' read -r path head branch _bare linked locked reason _prunable; do
    [[ "$path" == path || "$linked" != yes ]] && continue
    branch="${branch#refs/heads/}"
    raw="$path"
    if [[ ! -d "$path" ]] || ! path="$(canon_dir "$path")"; then
      parent="$(canon_dir "${raw%/*}")" && raw="$parent/${raw##*/}"
      path_under_any_root "$raw" || continue
      set_fact "$raw" worktree-reap missing yes
      keep_row "$raw" "$repo" "$branch" "$head"
      continue
    fi
    path_under_any_root "$path" || continue
    if [[ "$branch" == "(detached)" || "$branch" == "-" ]]; then
      set_fact "$path" worktree-reap detached yes
      keep_row "$path" "$repo" "$branch" "$head"
      continue
    fi
    set_fact "$path" worktree-reap detached no
    if $cleanup_only && [[ -n "${own[$branch]+x}" ]]; then
      set_fact "$path" worktree-reap upstream own-remote
    elif [[ -n "${gone[$branch]+x}" ]]; then
      set_fact "$path" worktree-reap upstream gone
    elif [[ -n "${own[$branch]+x}" ]]; then
      set_fact "$path" worktree-reap upstream own-remote
    else
      set_fact "$path" worktree-reap upstream none
    fi
    age_ok=yes
    if $cleanup_only || [[ "${FACT["$path|upstream"]}" == none ]]; then
      # portability-ok: tries GNU stat -c first and falls back to BSD stat -f
      born="$(stat -c %Y -- "$path/.git" 2>/dev/null || stat -f %m -- "$path/.git" 2>/dev/null)" || born=''
      if [[ ! "$born" =~ ^[0-9]+$ ]] || (((now - born) / 3600 < hours)); then
        age_ok=no
      fi
    fi
    if [[ "$age_ok" == yes && "${FACT["$path|upstream"]}" != own-remote ]]; then
      ct="$(git -C "$repo" log -1 --format=%ct "refs/heads/$branch" 2>/dev/null)" || ct=''
      if [[ ! "$ct" =~ ^[0-9]+$ ]] || (((now - ct) / 3600 < hours)); then
        age_ok=no
      fi
    fi
    set_fact "$path" worktree-reap age_ok "$age_ok"
    if ! $proc_complete; then
      DETAIL["$path"]="incomplete process scan"
      emit_record "$path" "$repo" "$branch" "$head" keep process-scan kept
      continue
    fi
    if [[ -n "${held[$path]+x}" ]] || { $on_windows && holders_win_names "$win_processes" "$path"; }; then
      set_fact "$path" worktree-reap held yes
    else
      set_fact "$path" worktree-reap held no
    fi
    if $cleanup_only && [[ "$locked" != no || "$_prunable" != no || -n "${plugin_records[$path]+x}" ]]; then
      emit_record "$path" "$repo" "$branch" "$head" keep protected kept
      continue
    fi
    decide "$path" 0
    if [[ "$DECISION" != pending ]]; then
      emit_record "$path" "$repo" "$branch" "$head" "${DECISION%% *}" "${DECISION#* }" kept
      continue
    fi
    cache_reason=""
    [[ -n "${CACHE_ROW[$path]+x}" ]] && IFS=$'\t' read -r _ _ _ _ cache_reason _ <<<"${CACHE_ROW[$path]}"
    [[ "$cache_reason" == no-manifest ]] && held_check "$path"
    if [[ "${FACT["$path|aged"]:-}" == yes ]] || lane_release "$path"; then
      CACHE_SEEN["$path"]=1
    elif cache_hit "$path" "$head"; then
      emit_record "$path" "$repo" "$branch" "$head" "$c_verdict" "$c_reason" kept
      continue
    fi
    cache_cand["$path"]=1
    cand_locked["$path"]="$locked"
    if [[ "$locked" == yes ]]; then
      if [[ "$reason" == "-" ]]; then
        cand_reason["$path"]=""
      else
        cand_reason["$path"]="$reason"
      fi
    fi
    cand+=("$path")
    cand_branch["$path"]="$branch"
    cand_head["$path"]="$head"
  done < <(bash "$scripts/lib/worktree-facts.sh" list "$repo")
  unset gone own
  if ((${#cand[@]} == 0)); then
    unset cand_branch cand_locked cand_reason cand_head
    continue
  fi

  args=(--repo-dir "$repo" --no-peers --stats-file "$lw_stats")
  proof_on=false
  if ! $no_pr_proof && ! $gh_limited; then
    args+=(--merged-pr-proof)
    proof_on=true
  fi
  for p in "${cand[@]}"; do
    args+=(--worktree "$p")
  done
  rc=0
  : >"$lw_stats"
  t0="${EPOCHREALTIME/[.,]/}"
  record="$(bash "$scripts/landed-work.sh" "${args[@]}" 2>"$lw_err")" || rc=$?
  phase_add landed-work "$t0"
  if ((rc)); then
    printf '  skip repo: landed-work.sh failed (exit %s); %s candidates left alone\n' "$rc" "${#cand[@]}"
    sed -n '1,5s/^/    landed-work.sh: /p' "$lw_err"
    for path in "${cand[@]}"; do
      set_fact "$path" landed-work landed_work failed
      keep_row "$path" "$repo" "${cand_branch[$path]}" "${cand_head[$path]}"
    done
    unset cand_branch cand_locked cand_reason cand_head
    continue
  fi
  run_gh_calls=0
  run_rate_limited="no"
  while IFS='=' read -r k v; do
    case "$k" in
      gh_calls) [[ "$v" =~ ^[0-9]+$ ]] && run_gh_calls="$v" ;;
      rate_limited) run_rate_limited="$v" ;;
      *) ;;
    esac
  done <"$lw_stats"
  gh_calls=$((gh_calls + run_gh_calls))
  if [[ "$proof_mode" == proof ]] && { ! $proof_on || [[ "$run_rate_limited" == yes ]]; }; then
    cache_cand=()
  fi
  if ! $gh_limited && [[ "$run_rate_limited" == "yes" ]]; then
    gh_limited=true
    printf '  GitHub answered with a rate limit; the merged-PR proof is off for the rest of this run\n'
  fi

  while IFS=$'\t' read -r path _b _h _u _l _m _base inprog staged unstaged conflicted untracked _peers risk why; do
    [[ "$path" == path || -z "${cand_branch[$path]+x}" ]] && continue
    set_fact "$path" landed-work landed_work row
    set_fact "$path" landed-work risk "$risk"
    set_fact "$path" landed-work inprogress "$inprog"
    set_fact "$path" landed-work changes "$staged$unstaged$conflicted$untracked"
    set_fact "$path" landed-work reason "$why"
    DETAIL["$path"]="risk=$risk inprogress=$inprog staged=$staged unstaged=$unstaged conflicted=$conflicted untracked=$untracked: $why"
  done <<<"$record"

  eligible=()
  locked_cands=()
  for path in "${cand[@]}"; do
    branch="${cand_branch[$path]}"
    [[ -n "${FACT["$path|landed_work"]+x}" ]] || set_fact "$path" landed-work landed_work no-row
    decide "$path" 0
    if [[ "$DECISION" != pending ]] && ! { [[ "$DECISION" == "review stranded" ]] && lane_release "$path"; }; then
      emit_record "$path" "$repo" "$branch" "${cand_head[$path]}" "${DECISION%% *}" "${DECISION#* }" kept
      continue
    fi
    inc_rc=0
    t0="${EPOCHREALTIME/[.,]/}"
    inc_out="$(bash "$scripts/worktree-include.sh" diff "$path" --main-root "$repo" --worktree-only 2>/dev/null)" || inc_rc=$?
    phase_add carried "$t0"
    INC_OUT["$path"]="$inc_out"
    set_fact "$path" worktree-include carried_rc "$inc_rc"
    if ((inc_rc == 1)); then
      set_fact "$path" worktree-include carried_status "$(cut -f1 <<<"${inc_out%%$'\n'*}")"
      [[ -z "${FACT["$path|held_files_rc"]+x}" ]] && held_check "$path"
      first_rel="$(cut -f2 <<<"${inc_out%%$'\n'*}")"
      DETAIL["$path"]="${first_rel:-carried file} differs from the main checkout"
    elif ((inc_rc != 0)); then
      DETAIL["$path"]="worktree-include diff unreadable (exit $inc_rc)"
    else
      held_check "$path"
    fi
    if branch_ok "$branch"; then
      set_fact "$path" worktree-reap branch_ok yes
    else
      set_fact "$path" worktree-reap branch_ok no
      DETAIL["$path"]="$branch"
    fi
    set_fact "$path" worktree-reap locked "${cand_locked[$path]:-no}"
    decide "$path" 0
    case "$DECISION" in
      "review stranded" | "review carried-edited") lane_release "$path" "${DECISION#* }" && decide "$path" 0 ;;
      *) ;;
    esac
    case "$DECISION" in
      pending) locked_cands+=("$path") ;;
      "remove landed" | "remove aged" | "remove released") ;;
      *)
        emit_record "$path" "$repo" "$branch" "${cand_head[$path]}" "${DECISION%% *}" "${DECISION#* }" kept
        continue
        ;;
    esac
    eligible+=("$path")
  done

  declare -A stale_note=()
  if ((${#locked_cands[@]} > 0)); then
    batch_rc=0
    t0="${EPOCHREALTIME/[.,]/}"
    batch_out="$(printf '%s\0' "${locked_cands[@]}" |
      bash "$scripts/worktree-claim.sh" stale --batch --repo-dir "$repo" --idle-minutes "$idle_minutes" 2>/dev/null)" || batch_rc=$?
    phase_add stale "$t0"
    if ((batch_rc == 0)); then
      while IFS=$'\t' read -r s_rc s_path s_note; do
        [[ -n "$s_path" && -n "${cand_branch[$s_path]+x}" ]] || continue
        set_fact "$s_path" worktree-claim stale_rc "$s_rc"
        stale_note["$s_path"]="$s_note"
      done <<<"$batch_out"
    fi
    for path in "${locked_cands[@]}"; do
      [[ -n "${FACT["$path|stale_rc"]+x}" ]] || set_fact "$path" worktree-claim stale_rc unread
    done
  fi

  t_remove="${EPOCHREALTIME/[.,]/}"
  for path in "${eligible[@]}"; do
    branch="${cand_branch[$path]}"
    head="${cand_head[$path]}"
    decide "$path" 1
    if [[ "$DECISION" != "remove "* ]]; then
      [[ "$DECISION" == "keep live-lock" ]] && DETAIL["$path"]="${cand_reason[$path]:-<no reason>}"
      emit_record "$path" "$repo" "$branch" "$head" "${DECISION%% *}" "${DECISION#* }" kept
      continue
    fi
    if ((${local_records[$path]:-0})); then
      DETAIL["$path"]="${local_records[$path]} local-scope plugin record(s); run claude plugin uninstall <id> -s local --keep-data inside it first"
      emit_record "$path" "$repo" "$branch" "$head" keep local-plugin-records kept
      continue
    fi
    if [[ "${cand_locked[$path]:-no}" == "yes" ]]; then
      printf '  stale lock %s: %s\n' "$path" "${stale_note[$path]}"
    fi
    kib="$(du -sk -- "$path" 2>/dev/null | cut -f1)" || kib=0
    kib="${kib:-0}"
    records="${plugin_records[$path]:-0}"
    if $dry_run; then
      if $cleanup_only && ! removal_guard "$path" "$branch" "$head"; then
        emit_record "$path" "$repo" "$branch" "$head" keep "$guard_reason" kept
        continue
      fi
      printf '  would remove %s (branch %s, %s KiB)\n' "$path" "$branch" "$kib"
      ((records)) && printf '    leaves %s project-scope plugin record(s)\n' "$records"
      would=$((would + 1))
      would_kib=$((would_kib + kib))
      emit_record "$path" "$repo" "$branch" "$head" remove "${DECISION#* }" would-remove
      continue
    fi

    if ! removal_guard "$path" "$branch" "$head"; then
      emit_record "$path" "$repo" "$branch" "$head" keep "$guard_reason" kept
      continue
    fi

    held_check "$path"
    carried_recheck "$path"
    decide "$path" 1
    verdict="$DECISION"
    if [[ "$verdict" != "remove "* ]]; then
      emit_record "$path" "$repo" "$branch" "$head" "${verdict%% *}" "${verdict#* }" kept
      continue
    fi
    if ! recovery_write "$repo" "$path" "$branch" "$head" "$recovery_dir" "$now" "$max_archive_mib" "$min_free_percent" "${regen_names[@]}"; then
      DETAIL["$path"]="no recovery archive under $recovery_dir"
      emit_record "$path" "$repo" "$branch" "$head" keep "$RECOVERY_REASON" kept
      continue
    fi
    set_fact "$path" worktree-reap recovery_ref "refs/reaped/$(recovery_stamp "$now")/$branch"
    set_fact "$path" worktree-reap recovery_archive "$RECOVERY_ARCHIVE"

    remove_if_unchanged "$head" || continue
    [[ -z "${REL_FOR[$path]+x}" ]] || rm -f -- "$(lane_verdict_file "$state_dir" "$path")"
    printf '  removed %s (branch %s, %s KiB)\n' "$path" "$branch" "$kib"
    if ((records)); then
      if [[ "$outcome" == husk ]]; then
        printf '    leaves %s project-scope plugin record(s): a husk remains\n' "$records"
      elif reap_out="$(bash "$scripts/reap-orphaned-plugin-records.sh" --remove-on-failure "$path" 2>&1)" &&
        ! grep -q 'nothing to reap' <<<"$reap_out"; then
        printf '    reaped its %s project-scope plugin record(s)\n' "$records"
      else
        reap_why="$(grep -m 1 '^error: \[' <<<"$reap_out")" || reap_why=''
        if [[ -z "$reap_why" ]] && grep -q 'nothing to reap' <<<"$reap_out"; then
          reap_why="the helper matched no record to the recreated path's spelling"
        fi
        [[ -n "$reap_why" ]] || reap_why="$(printf '%s\n' "$reap_out" | tail -n 1)"
        printf '    leaves %s project-scope plugin record(s): %s\n' "$records" "${reap_why:-the helper gave no reason}"
      fi
    fi
    removed=$((removed + 1))
    removed_kib=$((removed_kib + kib))
    emit_record "$path" "$repo" "$branch" "$head" remove "${verdict#* }" "$outcome"
  done
  phase_add remove "$t_remove"

  $cleanup_only || $dry_run || git -C "$repo" worktree prune
  unset cand_branch cand_locked cand_reason cand_head stale_note
done

if ! $cleanup_only; then
  cache_write

  record_roots=("${roots[@]}")
  for repo in "${repo_list[@]}"; do record_roots+=("$repo/.claude/worktrees"); done
  stale_args=(--installed "$installed_plugins")
  $dry_run && stale_args+=(--dry-run)
  bash "$scripts/reap-stale-plugin-records.sh" "${stale_args[@]}" "${record_roots[@]}" | sed 's/^/  /' ||
    failed=$((failed + 1))
fi

stale_work=""
for repo in "${repo_list[@]}"; do
  [[ -d "$repo/.work" ]] || continue
  for item in "$repo"/.work/*; do
    [[ -e "$item" && "$item" != "$repo/.work/reaped" ]] || continue
    [[ -z "$(find "$item" -type f -mtime -30 -print -quit 2>/dev/null)" ]] || continue
    kib="$(du -sk -- "$item" 2>/dev/null | cut -f1)"
    json_str "$item"
    stale_work+="${stale_work:+,}{\"path\":$REPLY,\"kib\":${kib:-0}}"
  done
done

mem_peak=unknown mem_cgroup=unknown
cgroup="$(sed -n 's/^0:://p' /proc/self/cgroup 2>/dev/null)"
if [[ -n "$cgroup" && -r "/sys/fs/cgroup$cgroup/memory.peak" ]]; then
  mem_peak="$(<"/sys/fs/cgroup$cgroup/memory.peak")"
  mem_cgroup="$cgroup"
fi
phases=""
for ph in fetch landed-work carried held-files stale remove; do
  phases+="${phases:+,}\"$ph\":$((PHASE_US[$ph] / 1000))"
done

avail_after=$(df -Pk -- "${roots[0]}" | awk 'NR==2 {print $4}')
json_str "${roots[0]}"
root_json="$REPLY"
json_str "$mem_cgroup"
report_check
printf '{"type":"run","mode":"%s","end":"%s","removed":%d,"removed_kib":%d,"would":%d,"would_kib":%d,"failed":%d,"gh_calls":%d,"cached":%d,"root":%s,"avail_before":"%s","avail_after":"%s","phases_ms":{%s},"memory_peak":"%s","memory_cgroup":%s,"stale_work":[%s],"recovery":{"refs":%d,"refs_kib":%d,"archives":%d,"archives_kib":%d,"expired_refs":%d,"expired_archives":%d}}\n' \
  "$mode" "$(date -Is)" "$removed" "$removed_kib" "$would" "$would_kib" "$failed" "$gh_calls" "$cached" "$root_json" \
  "$avail_before" "$avail_after" "$phases" "$mem_peak" "$REPLY" "$stale_work" \
  "$RECOVERY_REFS" "$RECOVERY_REFS_KIB" "$RECOVERY_ARCHIVES" "$RECOVERY_ARCHIVES_KIB" "$RECOVERY_EXPIRED_REFS" "$RECOVERY_EXPIRED_ARCHIVES" >>"$run_file" || { $cleanup_only && report_error; }
if $cleanup_only && ! $dry_run; then
  # Retain incomplete, shared, unrecognized and mixed review reports.
  find "$runs_dir" -maxdepth 1 -type f -uid "$EUID" -links 1 -name '*Z.cleanup-only.jsonl' -mtime +14 -size -16M \
    -exec jq -se '.[-1].type == "run" and .[-1].mode == "cleanup-only" and
      all(.[]; .type == "run" or .type == "before-remove" or (.type == "worktree" and (.verdict == "keep" or .verdict == "remove")))' {} \; \
    -delete >/dev/null 2>&1 || true
fi
report "$run_file"
((failed == 0))
