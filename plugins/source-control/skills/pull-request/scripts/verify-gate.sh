#!/usr/bin/env bash
# portability-scope: local state under the git directory; --from-pre-ready reads the base through read-pre-ready.sh's gh calls.
set -uo pipefail

usage() {
  cat <<'EOF'
verify-gate.sh: bind the ready flip's verify result to the head commit.

Usage:
  verify-gate.sh run    --head <sha> --base <commit-ish> [--dir <tree>] -- <command> [args...]
  verify-gate.sh record --head <sha> --result pass|fail|skipped [--dir <checkout>]
  verify-gate.sh record --from-pre-ready --repo <owner/repo> --base <b> --head <sha> [--dir <checkout>]
  verify-gate.sh check  --head <sha> [--dir <checkout>]

  run               run <command> in the tree at <sha> and record its result: `pass` on exit 0;
                    on a failure, run it again in a throwaway worktree at the merge-base of
                    <sha> and --base, and record `base-fail` when the same set of tests
                    fails there (by failing test names, or by the same exit status
                    when neither run's output names a failing test), otherwise `fail`
  --head            the head commit the result binds to
  --result          the verify gate's result
  --from-pre-ready  record `skipped` only when the base's `pre_ready` turns verify off
  --repo, --base    the repository and base branch read for --from-pre-ready
  --dir             any checkout of the repository (default: the current directory);
                    for run, the tree whose HEAD is --head; $READY_VERIFY_DIR wins over it
                    for where the record is kept

Exit codes:
  0  record: stored; run: `pass` or `base-fail` stored; check: `pass`, `skipped` or `base-fail`
     recorded for the head (`base-fail` prints one line naming the base and the failing tests)
  1  invalid argument, or --dir names no directory, or run's tree is not at --head
  2  check: no result recorded for the head, or the state cannot be read; run, record: the state
     cannot be written
  3  check: the recorded result for the head is `fail`; run: `fail` stored
  4  record --from-pre-ready: the base's `pre_ready` does not disable verify, or cannot be read;
     nothing is recorded
EOF
  exit 0
}

die() {
  printf 'verify-gate: %s\n' "$2" >&2
  exit "$1"
}

(($# > 0)) || die 1 "a subcommand is required (use --help)"
case "$1" in
  -h | --help) usage ;;
  run | record | check) CMD="$1" ;;
  *) die 1 "unknown subcommand $(printf '%q' "$1") (use --help)" ;;
esac
shift

HEAD_SHA="" RESULT="" CHECKOUT="" FROM_PRE_READY=0 REPO="" BASE=""
while (($# > 0)); do
  case "$1" in
    --head | --result | --repo | --base)
      (($# >= 2)) || die 1 "$1 needs a value"
      case "$1" in
        --head) HEAD_SHA="$2" ;;
        --result) RESULT="$2" ;;
        --repo) REPO="$2" ;;
        *) BASE="$2" ;;
      esac
      shift 2
      ;;
    --from-pre-ready)
      FROM_PRE_READY=1
      shift
      ;;
    --dir)
      (($# >= 2)) && [[ -n "$2" && -z "$CHECKOUT" ]] || die 1 "--dir needs one value and is given once"
      CHECKOUT="$2"
      shift 2
      ;;
    --)
      [[ "$CMD" == run ]] || die 1 "only run takes a command after --"
      shift
      break
      ;;
    *) die 1 "unknown argument $(printf '%q' "$1") (use --help)" ;;
  esac
done
[[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]] || die 1 "--head must be a full 40-character commit sha"
if [[ "$CMD" == run ]]; then
  (($# > 0)) || die 1 "run needs a command after --"
  [[ -n "$BASE" ]] || die 1 "run needs --base"
  [[ -z "$RESULT" && "$FROM_PRE_READY" == 0 && -z "$REPO" ]] || die 1 "run takes no --result, --from-pre-ready or --repo"
elif ((FROM_PRE_READY)); then
  [[ "$CMD" == record ]] || die 1 "--from-pre-ready is a record option"
  [[ -z "$RESULT" ]] || die 1 "--from-pre-ready takes no --result: the result comes from the base's pre_ready"
  [[ -n "$REPO" && -n "$BASE" ]] || die 1 "--from-pre-ready needs --repo and --base"
else
  [[ -z "$REPO" && -z "$BASE" ]] || die 1 "--repo and --base go with --from-pre-ready or run"
fi
CHECKOUT="${CHECKOUT:-.}"
[[ -d "$CHECKOUT" ]] || die 1 "--dir $(printf '%q' "$CHECKOUT") is not a directory"

dir="${READY_VERIFY_DIR:-}"
if [[ -z "$dir" ]]; then
  dir=$(git -C "$CHECKOUT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || die 2 "$(printf '%q' "$CHECKOUT") is not in a git repository, and READY_VERIFY_DIR is unset"
  dir+=/ready-verify
fi
file="$dir/$HEAD_SHA"

store() {
  mkdir -p "$dir" || die 2 "cannot create $dir"
  printf '%s\n' "$@" >"$file" || die 2 "cannot write $file"
}

failing_names() {
  awk '
    { gsub(/\033\[[0-9;]*[A-Za-z]/, ""); sub(/[ \t\r]+$/, ""); n = "" }
    /^[ \t]*not ok [0-9]+/ {
      if (toupper($0) ~ /# *(TODO|SKIP)/) next
      n = $0; sub(/^[ \t]*not ok [0-9]+( -)? */, "", n)
    }
    /^(FAILED|ERROR) [^ ]/ { n = $0; sub(/^[A-Z]+ /, "", n); sub(/ - .*$/, "", n) }
    /^[ \t]*--- FAIL: / { n = $0; sub(/^[ \t]*--- FAIL: /, "", n); sub(/ \(.*$/, "", n) }
    /^FAIL: \[[0-9]+\] / { n = $0; sub(/^FAIL: \[[0-9]+\] /, "", n); sub(/ — .*$/, "", n) }
    /^FAIL [^ ]+ \(exit [0-9]+\)/ { n = $0; sub(/^FAIL /, "", n); sub(/ \(exit .*$/, "", n) }
    /^[ \t]*\[-\] / { n = $0; sub(/^[ \t]*\[-\] /, "", n); sub(/ [0-9.]+ ?m?s( \(.*\))?$/, "", n) }
    /^[ \t]*Failed [^ ]+ \[/ { n = $0; sub(/^[ \t]*Failed /, "", n); sub(/ \[.*$/, "", n) }
    /^[ \t]*(✖|✕|×) / { n = $0; sub(/^[ \t]*(✖|✕|×) /, "", n); sub(/ \([0-9.]+ ?m?s\)$/, "", n) }
    n != "" { print n }
  ' "$1" | LC_ALL=C sort -u
}

base_fail_line() {
  local head="$1" base="$2" method="$3" shown n
  shift 3
  n=$#
  if [[ "$method" == names ]]; then
    shown=$(printf '%s, ' "${@:1:10}")
    shown="${shown%, }"
    ((n <= 10)) || shown+=" and $((n - 10)) more"
    printf 'verify: base-fail on head %s: the same %d test(s) fail on base %s (compared by failing test names): %s\n' "$head" "$n" "$base" "$shown"
  else
    printf 'verify: base-fail on head %s: the command fails with the same exit status on base %s (compared by exit status: no failing test names in the output)\n' "$head" "$base"
  fi
}

if [[ "$CMD" == run ]]; then
  tree=$(git -C "$CHECKOUT" rev-parse --show-toplevel 2>/dev/null) || die 1 "--dir $(printf '%q' "$CHECKOUT") is not in a git work tree"
  [[ "$(git -C "$tree" rev-parse HEAD 2>/dev/null)" == "$HEAD_SHA" ]] || die 1 "the tree at $(printf '%q' "$tree") is not at --head $HEAD_SHA"
  real_tree=$(cd "$tree" && pwd -P)
  for arg in "$@"; do
    [[ "$arg" != *"$tree"* && "$arg" != *"$real_tree"* ]] ||
      die 1 "the command names the head tree ($(printf '%q' "$arg")); name paths relative to it, so the base run checks the base"
  done
  unset CHECK_DATA_ROOT
  work=$(mktemp -d) || die 2 "cannot make a temp directory"
  base_tree="$work/base"
  trap '[[ ! -d "$base_tree" ]] || git -C "$tree" worktree remove --force "$base_tree" >/dev/null 2>&1 || git -C "$tree" worktree prune >/dev/null 2>&1; rm -rf "$work"' EXIT
  (cd "$tree" && "$@") 2>&1 | tee "$work/head.log"
  head_rc=${PIPESTATUS[0]}
  if ((head_rc == 0)); then
    store pass
    exit 0
  fi
  refuse() {
    printf 'verify-gate: fail on head %s (exit %s): %s\n' "$HEAD_SHA" "$head_rc" "$1" >&2
    store fail
    exit 3
  }
  base_sha=$(git -C "$tree" merge-base "$BASE" HEAD 2>/dev/null) || refuse "no merge-base with $(printf '%q' "$BASE") to compare against"
  [[ "$base_sha" != "$HEAD_SHA" ]] || refuse "the head is the base, so nothing predates it"
  git -C "$tree" -c core.hooksPath=/dev/null worktree add --quiet --detach "$base_tree" "$base_sha" >/dev/null 2>&1 ||
    refuse "cannot check out base $base_sha in a throwaway worktree"
  printf 'verify-gate: head %s failed (exit %s); running the same command on base %s\n' "$HEAD_SHA" "$head_rc" "$base_sha" >&2
  (cd "$base_tree" && "$@") >"$work/base.log" 2>&1
  base_rc=$?
  ((base_rc != 0)) || refuse "the command passes on base $base_sha"
  mapfile -t head_names < <(failing_names "$work/head.log")
  mapfile -t base_names < <(failing_names "$work/base.log")
  if ((${#head_names[@]})); then
    mapfile -t new < <(LC_ALL=C comm -23 <(printf '%s\n' "${head_names[@]}") <(printf '%s\n' ${base_names[@]+"${base_names[@]}"}))
    ((${#new[@]} == 0)) || refuse "$(printf '%d failing test(s) do not fail on base %s: ' "${#new[@]}" "$base_sha")$(printf '%s, ' "${new[@]}" | sed 's/, $//')"
    ((${#base_names[@]} == ${#head_names[@]})) ||
      refuse "base $base_sha fails $((${#base_names[@]} - ${#head_names[@]})) test(s) the head does not, so the failing sets differ"
    store base-fail "base $base_sha" "method names" "${head_names[@]/#/failing }"
    base_fail_line "$HEAD_SHA" "$base_sha" names "${head_names[@]}"
  else
    ((${#base_names[@]} == 0)) || refuse "the head names no failing test but base $base_sha does"
    ((base_rc == head_rc)) || refuse "base $base_sha fails with exit $base_rc, not $head_rc, and neither run names a failing test"
    store base-fail "base $base_sha" "method exit $head_rc"
    base_fail_line "$HEAD_SHA" "$base_sha" exit
  fi
  exit 0
fi

if ((FROM_PRE_READY)); then
  steps=$(bash "$(dirname "${BASH_SOURCE[0]}")/read-pre-ready.sh" --repo "$REPO" --base "$BASE") ||
    die 4 "the pre_ready read failed; nothing is recorded"
  awk -F '\t' 'NR == 1 && !($1 == "source" && $2 == "config" && NF == 2) { exit 1 }
    $1 == "verify" && $2 == "disabled" && NF == 2 { off = 1 } END { exit !off }' <<<"$steps" ||
    die 4 "pre_ready at $(printf '%q' "$BASE") in $(printf '%q' "$REPO") does not disable verify ($(head -n 1 <<<"$steps" | tr '\t' ' ')); nothing is recorded, so run the verify gate"
  RESULT=skipped
fi

if [[ "$CMD" == record ]]; then
  case "$RESULT" in
    pass | fail | skipped) ;;
    *) die 1 "--result must be pass, fail or skipped (base-fail comes only from run)" ;;
  esac
  store "$RESULT"
  exit 0
fi

[[ -z "$RESULT" ]] || die 1 "check takes no --result"
[[ -f "$file" ]] || die 2 "no verify result is recorded for head $HEAD_SHA; run the verify gate on this head and record it"
read -r recorded <"$file" || die 2 "cannot read $file"
case "$recorded" in
  pass | skipped) exit 0 ;;
  base-fail)
    base_sha=$(sed -n 's/^base \([0-9a-f]\{40\}\)$/\1/p' "$file")
    method=$(grep -m 1 -E '^method (names|exit [0-9]+)$' "$file")
    method="${method#method }"
    [[ -n "$base_sha" && -n "$method" ]] || die 2 "unreadable base-fail record for head $HEAD_SHA"
    mapfile -t names < <(sed -n 's/^failing //p' "$file")
    if [[ "$method" == names ]]; then
      ((${#names[@]})) || die 2 "unreadable base-fail record for head $HEAD_SHA"
      base_fail_line "$HEAD_SHA" "$base_sha" names "${names[@]}"
    else
      base_fail_line "$HEAD_SHA" "$base_sha" exit
    fi
    exit 0
    ;;
  fail) die 3 "the verify gate failed on head $HEAD_SHA; fix it and run the gate again" ;;
  *) die 2 "unreadable verify result for head $HEAD_SHA" ;;
esac
