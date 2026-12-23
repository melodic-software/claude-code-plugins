#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
PROBE="$SCRIPT_DIR/untracked-cache-probe.sh"
readonly PROBE

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

WORK="$(mktemp -d)" || exit 2
readonly WORK
trap 'rm -rf "$WORK"' EXIT

REPO="$WORK/repo"
ROOT="$WORK/probe-root"
mkdir -p "$REPO" "$ROOT"
git -C "$REPO" init -q
printf 'tracked\n' >"$REPO/a.txt"
git -C "$REPO" -c core.autocrlf=false add a.txt

from() {
  cd "$1" || return 2
  shift
  "$@"
}

probe() {
  local dir="$1"
  shift
  capture from "$dir" bash "$PROBE" "$@"
}

left_in() { find "$1" -maxdepth 1 -name 'untracked-cache-probe.*' | wc -l | tr -d ' '; }

line() { sed -n "s/^$1=//p" <<<"$RUN_OUT"; }

SHIM="$WORK/shim"
mkdir -p "$SHIM"
cat >"$SHIM/df" <<'DF'
#!/usr/bin/env bash
path="${!#}"
[[ -n "${FAKE_DF_FAIL:-}" ]] && exit 1
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
case "$path" in
  *probe-root*) printf '%s 1 1 1 1%% /x\n' "${FAKE_ROOT_VOLUME:-VOLA}" ;;
  *) printf 'VOLA 1 1 1 1%% /x\n' ;;
esac
DF
chmod +x "$SHIM/df"

index_hash() { sha256sum "$(git -C "$1" rev-parse --path-format=absolute --git-path index)" | cut -d' ' -f1; }

status_before="$(git -C "$REPO" status --porcelain --untracked-files=all)"
index_before="$(index_hash "$REPO")"
assert_eq "the repository has an index to compare" "64" "${#index_before}"
probe "$REPO" --scratch-root "$ROOT"
case "$RUN_RC:$(line result)" in
  0:supported | 1:unsupported) pass "the exit code and the result line agree ($RUN_RC)" ;;
  *) fail "the exit code and the result line agree" "0:supported or 1:unsupported" "$RUN_RC:$(line result)" ;;
esac
assert_contains "git's own message is passed through" "Testing mtime in" "$(line detail)"
assert_contains "git tested the scratch dir, not the repository" "untracked-cache-probe." "$(line detail)"
assert_eq "the volume tested is named" "yes" "$([[ -n "$(line volume)" && "$(line volume)" != unknown ]] && echo yes || echo no)"
assert_eq "the scratch root is on the repository's volume" "$(line volume)" "$(line scratch_volume)"
assert_eq "the scratch dir is removed after a measurement" "0" "$(left_in "$ROOT")"
assert_eq "the repository's status is unchanged" "$status_before" "$(git -C "$REPO" status --porcelain --untracked-files=all)"
assert_eq "the repository's index is unchanged" "$index_before" "$(index_hash "$REPO")"

OTHER="$WORK/other"
mkdir -p "$OTHER"
git -C "$OTHER" init -q
printf 'x\n' >"$OTHER/b.txt"
git -C "$OTHER" -c core.autocrlf=false add b.txt
other_index="$(index_hash "$OTHER")"
assert_eq "the inherited repository has an index to compare" "64" "${#other_index}"
other_files="$(find "$OTHER/.git" -type f | sort)"
capture from "$REPO" env GIT_DIR="$OTHER/.git" GIT_WORK_TREE="$OTHER" bash "$PROBE" --scratch-root "$ROOT"
assert_not_contains "the inherited repository is not the one tested" "not-checked" "$(line result)"
assert_contains "git tested the scratch dir despite GIT_DIR" "untracked-cache-probe." "$(line detail)"
assert_eq "the inherited repository's index is unchanged" "$other_index" "$(index_hash "$OTHER")"
assert_eq "no file is added to the inherited repository" "$other_files" "$(find "$OTHER/.git" -type f | sort)"
assert_eq "the scratch dir is removed with an inherited GIT_DIR" "0" "$(left_in "$ROOT")"

capture from "$REPO" env PATH="$SHIM:$PATH" FAKE_ROOT_VOLUME=VOLB bash "$PROBE" --scratch-root "$ROOT"
assert_eq "another volume is not checked" "2" "$RUN_RC"
assert_eq "the result says not-checked" "not-checked" "$(line result)"
assert_eq "the reason code is no-data" "no-data" "$(line reason_code)"
assert_eq "the repository volume is named" "VOLA" "$(line volume)"
assert_eq "the scratch volume is named" "VOLB" "$(line scratch_volume)"
assert_contains "the reason names both volumes" "scratch root is on VOLB, the repository on VOLA" "$(line reason)"
assert_eq "nothing is created on another volume" "0" "$(left_in "$ROOT")"
assert_not_contains "git never ran" "detail=" "$RUN_OUT"

capture from "$REPO" env PATH="$SHIM:$PATH" FAKE_DF_FAIL=1 bash "$PROBE" --scratch-root "$ROOT"
assert_eq "an unreadable volume is not checked" "2|no-data" "$RUN_RC|$(line reason_code)"
assert_eq "the unknown volume is shown as unknown" "unknown" "$(line volume)"

mkdir -p "$WORK/plain"
probe "$WORK/plain" --scratch-root "$ROOT"
assert_eq "outside a repository is not checked" "2|no-data" "$RUN_RC|$(line reason_code)"
assert_contains "the reason says why" "not inside a git working tree" "$(line reason)"
assert_eq "nothing is created outside a repository" "0" "$(left_in "$ROOT")"

probe "$REPO" --scratch-root /
assert_eq "/ is refused as a scratch root" "2|no-data" "$RUN_RC|$(line reason_code)"
probe "$REPO" --scratch-root C:/
assert_eq "a drive root is refused as a scratch root" "2|no-data" "$RUN_RC|$(line reason_code)"
probe "$REPO" --scratch-root /c
assert_eq "a mounted drive root is refused as a scratch root" "2|no-data" "$RUN_RC|$(line reason_code)"
probe "$REPO" --scratch-root "$WORK/missing"
assert_eq "a missing root is refused" "2|no-data" "$RUN_RC|$(line reason_code)"
assert_eq "a missing root is not created" "absent" "$([[ -e "$WORK/missing" ]] && echo present || echo absent)"

capture from "$REPO" env TMPDIR="$ROOT" bash "$PROBE"
assert_contains "the default root is TMPDIR" "$(basename "$ROOT")/untracked-cache-probe." "$(line detail)"
assert_eq "the scratch dir under TMPDIR is removed" "0" "$(left_in "$ROOT")"

probe "$REPO" --nope
assert_eq "an unknown argument exits 2" "2" "$RUN_RC"
assert_contains "the usage is printed" "--scratch-root <dir>" "$RUN_OUT"

MKSHIM="$WORK/shim-mktemp"
mkdir -p "$MKSHIM"
cat >"$MKSHIM/mktemp" <<'MK'
#!/usr/bin/env bash
printf 'mktemp: refused\n' >&2
exit 1
MK
chmod +x "$MKSHIM/mktemp"
capture from "$REPO" env PATH="$MKSHIM:$PATH" bash "$PROBE" --scratch-root "$ROOT"
assert_eq "a scratch dir that cannot be created is not checked" "2|refused-by-guard" "$RUN_RC|$(line reason_code)"
assert_contains "the reason says what failed" "could not create a scratch dir under" "$(line reason)"
assert_contains "the reason names git's own test as a separate tool" "git update-index --test-untracked-cache" "$(line reason)"
assert_eq "git never ran when the scratch dir could not be created" "0" "$(grep -c '^detail=' <<<"$RUN_OUT")"

mkdir -p "$REPO/sub"
status_before="$(git -C "$REPO" status --porcelain --untracked-files=all)"
index_before="$(index_hash "$REPO")"
probe "$REPO" --scratch-root "$REPO/sub"
assert_eq "a scratch root inside the repository is not checked" "2|no-data" "$RUN_RC|$(line reason_code)"
assert_contains "the reason says the root is inside the repository" "is inside the repository" "$(line reason)"
assert_eq "nothing is created inside the repository" "0" "$(left_in "$REPO/sub")"
assert_eq "git never ran inside the repository" "0" "$(grep -c '^detail=' <<<"$RUN_OUT")"
assert_eq "the repository's status is unchanged by an inside root" "$status_before" "$(git -C "$REPO" status --porcelain --untracked-files=all)"
assert_eq "the repository's index is unchanged by an inside root" "$index_before" "$(index_hash "$REPO")"

status_before="$(git -C "$REPO" status --porcelain --untracked-files=all)"
index_before="$(index_hash "$REPO")"
probe "$REPO" --scratch-root "$REPO"
assert_eq "a scratch root that is the repository is not checked" "2|no-data" "$RUN_RC|$(line reason_code)"
assert_contains "the reason says the root is inside the repository" "is inside the repository" "$(line reason)"
assert_eq "git never ran for a root that is the repository" "0" "$(grep -c '^detail=' <<<"$RUN_OUT")"
assert_eq "the repository's status is unchanged by a root that is the repository" "$status_before" "$(git -C "$REPO" status --porcelain --untracked-files=all)"
assert_eq "the repository's index is unchanged by a root that is the repository" "$index_before" "$(index_hash "$REPO")"

XDG_SAME="$WORK/xdg-same"
mkdir -p "$XDG_SAME"
FALLBACK_SHIM="$WORK/shim-fallback"
mkdir -p "$FALLBACK_SHIM"
cat >"$FALLBACK_SHIM/df" <<'DF'
#!/usr/bin/env bash
path="${!#}"
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
case "$path" in
  *probe-root*) printf 'VOLB 1 1 1 1%% /tmp\n' ;;
  *xdg-other*) printf 'VOLC 1 1 1 1%% /cache\n' ;;
  *) printf 'VOLA 1 1 1 1%% /work\n' ;;
esac
DF
chmod +x "$FALLBACK_SHIM/df"

capture from "$REPO" env PATH="$FALLBACK_SHIM:$PATH" TMPDIR="$ROOT" XDG_CACHE_HOME="$XDG_SAME" bash "$PROBE"
case "$RUN_RC:$(line result)" in
  0:supported | 1:unsupported) pass "XDG cache fallback succeeds when TMPDIR is on another volume ($RUN_RC)" ;;
  *) fail "XDG cache fallback succeeds when TMPDIR is on another volume" "0:supported or 1:unsupported" "$RUN_RC:$(line result)" ;;
esac
assert_contains "XDG fallback uses performance-probe dir" "xdg-same/performance-probe/untracked-cache-probe." "$(line detail)"
assert_eq "XDG fallback leaves no leftover dirs" "0" "$(left_in "$XDG_SAME/performance-probe")"
assert_eq "nothing created in cross-volume TMPDIR" "0" "$(left_in "$ROOT")"

XDG_OTHER="$WORK/xdg-other"
mkdir -p "$XDG_OTHER"
capture from "$REPO" env PATH="$FALLBACK_SHIM:$PATH" TMPDIR="$ROOT" XDG_CACHE_HOME="$XDG_OTHER" bash "$PROBE"
case "$RUN_RC:$(line result)" in
  0:supported | 1:unsupported) pass "repo-parent fallback succeeds when TMPDIR and XDG cache are off-volume ($RUN_RC)" ;;
  *) fail "repo-parent fallback succeeds when TMPDIR and XDG cache are off-volume" "0:supported or 1:unsupported" "$RUN_RC:$(line result)" ;;
esac
assert_contains "repo-parent fallback runs in parent dir, outside repo" "$(basename "$WORK")/untracked-cache-probe." "$(line detail)"
assert_not_contains "repo-parent fallback never writes inside repo" "$REPO/untracked-cache-probe." "$(line detail)"
assert_eq "repo-parent fallback leaves no leftover dirs" "0" "$(left_in "$WORK")"

capture from "$REPO" env PATH="$FALLBACK_SHIM:$PATH" TMPDIR="$ROOT" XDG_CACHE_HOME="$REPO/.cache" bash "$PROBE"
case "$RUN_RC:$(line result)" in
  0:supported | 1:unsupported) pass "inside-repo XDG_CACHE_HOME is skipped for repo parent ($RUN_RC)" ;;
  *) fail "inside-repo XDG_CACHE_HOME is skipped for repo parent" "0:supported or 1:unsupported" "$RUN_RC:$(line result)" ;;
esac
assert_eq "inside-repo XDG_CACHE_HOME is never created" "absent" "$([[ -e "$REPO/.cache" ]] && echo present || echo absent)"
assert_eq "repo-parent fallback after inside-repo XDG leaves no leftover dirs" "0" "$(left_in "$WORK")"

capture from "$REPO" env PATH="$FALLBACK_SHIM:$PATH" TMPDIR="$ROOT" XDG_CACHE_HOME="$WORK/missing/../repo/cache" bash "$PROBE"
case "$RUN_RC:$(line result)" in
  0:supported | 1:unsupported) pass "dotdot-normalized inside-repo XDG_CACHE_HOME is skipped for repo parent ($RUN_RC)" ;;
  *) fail "dotdot-normalized inside-repo XDG_CACHE_HOME is skipped for repo parent" "0:supported or 1:unsupported" "$RUN_RC:$(line result)" ;;
esac
assert_eq "missing prefix before dotdot is never created" "absent" "$([[ -e "$WORK/missing" ]] && echo present || echo absent)"
assert_eq "dotdot target inside repo is never created" "absent" "$([[ -e "$REPO/cache" ]] && echo present || echo absent)"
assert_not_contains "dotdot-normalized inside-repo XDG never probes inside repo" "$REPO/" "$(line detail)"
assert_eq "repo-parent fallback after dotdot XDG leaves no leftover dirs" "0" "$(left_in "$WORK")"

ln -s "$REPO" "$WORK/repo-link"
capture from "$REPO" env PATH="$FALLBACK_SHIM:$PATH" TMPDIR="$ROOT" XDG_CACHE_HOME="$WORK/missing/../repo-link/cache" bash "$PROBE"
case "$RUN_RC:$(line result)" in
  0:supported | 1:unsupported) pass "dotdot-plus-symlink inside-repo XDG_CACHE_HOME is skipped ($RUN_RC)" ;;
  *) fail "dotdot-plus-symlink inside-repo XDG_CACHE_HOME is skipped" "0:supported or 1:unsupported" "$RUN_RC:$(line result)" ;;
esac
assert_eq "dotdot-plus-symlink target inside repo is never created" "absent" "$([[ -e "$REPO/cache" ]] && echo present || echo absent)"
assert_not_contains "dotdot-plus-symlink XDG never probes inside repo" "$REPO/" "$(line detail)"

capture from "$WORK/plain" env PATH="$FALLBACK_SHIM:$PATH" TMPDIR="$ROOT" XDG_CACHE_HOME="$XDG_SAME" bash "$PROBE" --repo "$REPO" --json
case "$RUN_RC" in
  0 | 1) pass "--repo --json succeeds from outside the repository ($RUN_RC)" ;;
  *) fail "--repo --json succeeds from outside the repository" "0 or 1" "$RUN_RC ($RUN_OUT)" ;;
esac
assert_eq "--json prints valid JSON with result and volumes" "yes" \
  "$(python3 -c 'import json,sys; d=json.loads(sys.stdin.read()); print("yes" if d.get("result") in ("supported","unsupported") and d.get("volume")=="VOLA" and d.get("scratch_volume")=="VOLA" and "Testing mtime in" in d.get("detail","") else "no")' <<<"$RUN_OUT" 2>/dev/null || echo no)"
assert_eq "--repo --json leaves no leftover dirs" "0" "$(left_in "$XDG_SAME/performance-probe")"

capture from "$WORK/plain" bash "$PROBE" --repo "$WORK/plain" --json
assert_eq "--json on not-checked exits 2" "2" "$RUN_RC"
assert_eq "--json on not-checked emits valid JSON with reason_code" "yes" \
  "$(python3 -c 'import json,sys; d=json.loads(sys.stdin.read()); print("yes" if d.get("result")=="not-checked" and d.get("reason_code")=="no-data" and d.get("reason") else "no")' <<<"$RUN_OUT" 2>/dev/null || echo no)"

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
