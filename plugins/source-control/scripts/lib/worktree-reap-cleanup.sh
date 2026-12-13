#!/usr/bin/env bash

declare PROG runs_dir state_dir cleanup_only dry_run installed_plugins scripts
declare repo cleanup_tip on_windows proc_root find_printf
declare -a raw_roots
declare -A cand_reason

report_error() {
  printf '%s: cannot record cleanup safely in %s, refusing\n' "$PROG" "$runs_dir" >&2
  exit 2
}

report_check() {
  $cleanup_only || return 0
  [[ -f "$run_file" && ! -L "$run_file" && ! -L "$runs_dir" && "$run_file" -ef "/dev/fd/$report_fd" ]] || report_error
}

reap_report_open() {
  local t_now run_stamp
  if $cleanup_only; then
    umask 077
    if [[ -L "$runs_dir" ]] || ! mkdir -p "$runs_dir"; then report_error; fi
  else
    mkdir -p "$runs_dir" "$state_dir/reviews"
    $dry_run || find "$runs_dir" "$state_dir/reviews" -maxdepth 1 -type f -name '*.jsonl' -mtime +14 -delete 2>/dev/null || true
  fi
  t_now="$EPOCHREALTIME"
  TZ=UTC0 printf -v run_stamp '%(%Y%m%dT%H%M%S)T' "${t_now%[.,]*}"
  run_file="$runs_dir/$run_stamp.${t_now#*[.,]}Z.jsonl"
  if $cleanup_only; then
    run_file="${run_file%.jsonl}.cleanup-only.jsonl"
    (
      set -o noclobber
      : >"$run_file"
    ) || report_error
    exec {report_fd}>>"$run_file" || report_error
    report_check
  else
    : >"$run_file"
  fi
}

reap_report_receipt() {
  report_check
  json_str "$1"
  printf '{"type":"before-remove","path":%s,"head":"%s"}\n' "$REPLY" "$2" >&"$report_fd" || report_error
  sync -d -- "$run_file" || report_error
  report_check
}

reap_report_expire() {
  find "$runs_dir" -maxdepth 1 -type f -uid "$EUID" -links 1 -name '*Z.cleanup-only.jsonl' -mtime +14 -size -16M \
    -exec jq -se '.[-1].type == "run" and .[-1].mode == "cleanup-only" and
      all(.[]; .type == "run" or .type == "before-remove" or (.type == "worktree" and (.verdict == "keep" or .verdict == "remove")))' {} \; \
    -delete >/dev/null 2>&1 || true
}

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
        mount = re.search(r"^mnt_id:[ \t]*([0-9]+)$", Path(f"/proc/self/fdinfo/{fd}").read_text(), re.M)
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

reap_resolve_roots() {
  local line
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
}

reap_plugin_records() {
  local p_scope p p_canon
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
}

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
