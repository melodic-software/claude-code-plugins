#!/usr/bin/env bash
# portability-scope: local state under the git directory; --from-pre-ready reads the base through read-pre-ready.sh's gh calls.
set -uo pipefail

usage() {
  cat <<'EOF'
verify-gate.sh: bind the ready flip's verify result to the head commit.

Usage:
  verify-gate.sh run    --head <sha> [--base <commit-ish>] [--dir <tree>] -- <command> [args...]
  verify-gate.sh record --head <sha> --result pass|fail|skipped [--dir <checkout>]
  verify-gate.sh record --from-pre-ready --repo <owner/repo> --base <b> --head <sha> [--dir <checkout>]
  verify-gate.sh check  --head <sha> [--dir <checkout>]

  run               run <command> in the tree at <sha> and record its result: `pass` on exit 0;
                    on a failure with --base, run it again in a throwaway worktree at the
                    merge-base of <sha> and --base, and record `base-fail` only when both runs
                    exit with the same status and fail the same tests: the same sorted list of
                    failing test names, duplicates included, from the output forms the gate
                    reads (TAP, pytest, go, Pester, dotnet, spec reporters, `FAIL: [n] name`,
                    `FAIL <name> (exit N)`, compared with its exit); output in any other form
                    is not compared. An exit of 128 and above records `fail`. When neither run
                    names a failing test, the logs must match once tree paths, 40-hex shas,
                    `<n>ms`/`<n>s` durations and color codes are normalized, and an exit of 2,
                    126 or 127, or a head log with nothing in it, records `fail`. Anything else records `fail`;
                    without --base a failure records `fail`. The command must not name the
                    tree's path: any argument containing it as a substring is refused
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

store_from() {
  mkdir -p "$dir" || die 2 "cannot create $dir"
  cp "$1" "$file" || die 2 "cannot write $file"
}

failing_names() {
  awk '
    {
      gsub(/\033\][^\007\033]*(\007|\033\\)/, "")
      gsub(/\033\[[0-9;?]*[A-Za-z]/, "")
      sub(/[ \t\r]+$/, "")
      n = ""
      d = ""
      if ($0 ~ /^[ \t]*not ok [0-9]+/) {
        if (toupper($0) ~ /# *(TODO|SKIP)/) next
        n = $0; sub(/^[ \t]*not ok [0-9]+( -)? */, "", n)
      } else if ($0 ~ /^(FAILED|ERROR) /) {
        n = $0; sub(/^[A-Z]+ /, "", n)
        p = 0
        if ((s = index(n, " - ")) > 0 && (b = index(n, "[")) > 0 && b < s && (c = index(substr(n, b), "]")) > 0) p = b + c - 1
        if ((i = index(substr(n, p + 1), " - ")) > 0) { i += p; d = substr(n, i + 3); n = substr(n, 1, i - 1) }
      } else if ($0 ~ /^[ \t]*--- FAIL:/) {
        n = $0; sub(/^[ \t]*--- FAIL: */, "", n); sub(/ \(.*$/, "", n)
      } else if ($0 ~ /^FAIL: \[[0-9]+\]/) {
        n = $0; sub(/^FAIL: \[[0-9]+\] */, "", n)
        if ((i = index(n, " — ")) > 0) { d = substr(n, i + length(" — ")); n = substr(n, 1, i - 1) }
      } else if (match($0, /^FAIL [^ ]+ \(exit [0-9]+\)/)) {
        n = substr($0, 6, RLENGTH - 5)
      } else if ($0 ~ /^[ \t]*\[-\]/) {
        n = $0; sub(/^[ \t]*\[-\] */, "", n); sub(/ [0-9.]+ ?m?s( \(.*\))?$/, "", n)
      } else if ($0 ~ /^[ \t]*Failed [^ ]+ \[/) {
        n = $0; sub(/^[ \t]*Failed /, "", n); sub(/ \[.*$/, "", n)
      } else if ($0 ~ /^[ \t]*(✖|✕|×)( |$)/) {
        n = $0; sub(/^[ \t]*(✖|✕|×) */, "", n); sub(/ \([0-9.]+ ?m?s\)$/, "", n)
        if (n == "failing tests:") next
      } else next
      if (n == "") n = "<unnamed>"
      gsub(/\t/, " ", n)
      gsub(/\t/, " ", d)
      print n "\t" d
    }
  ' "$1"
}

normalize() {
  local -a paths
  mapfile -t paths < <(printf '%s\n' "$tree" "$real_tree" "$base_tree" "$real_base" | awk '{ print length($0) "\t" $0 }' | sort -rn | cut -f2-)
  P1="${paths[0]}" P2="${paths[1]}" P3="${paths[2]}" P4="${paths[3]}" awk '
    function rep(s, f, t, i, o) {
      o = ""
      while (f != "" && (i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) }
      return o s
    }
    {
      gsub(/\033\][^\007\033]*(\007|\033\\)/, "")
      gsub(/\033\[[0-9;?]*[A-Za-z]/, "")
      for (k = 1; k <= 4; k++) $0 = rep($0, ENVIRON["P" k], "<tree>")
      print
    }' "$1" | sed -E 's/[0-9a-f]{40}/<sha>/g; s/(^|[^[:alnum:]_])[0-9]+(\.[0-9]+)?(ms|s)([^[:alnum:]]|$)/\1<duration>\4/g'
}

report() {
  awk -F '\t' -v head="$HEAD_SHA" '
    NR == 2 { base = substr($0, 6) }
    NR == 3 { method = substr($0, 8) }
    /^failing / { names[++n] = substr($0, 9) }
    /^detail-head / { dh[substr($1, 13)] = $2 }
    /^detail-base / { db[substr($1, 13)] = $2 }
    END {
      if (method != "names") {
        printf "verify: base-fail on head %s: the same %s and the same normalized output on base %s (compared by exit status and output: no failing test names in the output)\n", head, method, base
        exit
      }
      for (i = 1; i <= n && i <= 10; i++) {
        x = names[i]
        if ((x in dh) || (x in db)) x = x " [head: " dh[x] "; base: " db[x] "]"
        s = s (i > 1 ? ", " : "") x
      }
      if (n > 10) s = s " and " (n - 10) " more"
      printf "verify: base-fail on head %s: the same %d failing test(s) and exit status on base %s (compared by failing test names; details are shown, not compared): %s\n", head, n, base, s
    }' "$file"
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
  base_tree="$work/base" real_base=""
  trap 'rm -rf "$work"; git -C "$tree" worktree prune >/dev/null 2>&1' EXIT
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
  [[ -n "$BASE" ]] || refuse "no --base, so the failure is not compared with the base"
  ((head_rc < 128)) || refuse "exit $head_rc means the command was killed by a signal, so its output may stop before the failures that matter"
  base_sha=$(git -C "$tree" merge-base "$BASE" HEAD 2>/dev/null) || refuse "no merge-base with $(printf '%q' "$BASE") to compare against"
  [[ "$base_sha" != "$HEAD_SHA" ]] || refuse "the head is the base, so nothing predates it"
  git -C "$tree" -c core.hooksPath=/dev/null worktree add --quiet --detach "$base_tree" "$base_sha" >/dev/null 2>&1 ||
    refuse "cannot check out base $base_sha in a throwaway worktree"
  real_base=$(cd "$base_tree" && pwd -P)
  printf 'verify-gate: head %s failed (exit %s); running the same command on base %s\n' "$HEAD_SHA" "$head_rc" "$base_sha" >&2
  (cd "$base_tree" && "$@") >"$work/base.log" 2>&1
  base_rc=$?
  ((base_rc != 0)) || refuse "the command passes on base $base_sha"
  ((base_rc == head_rc)) || refuse "base $base_sha fails with exit $base_rc, not $head_rc"
  failing_names "$work/head.log" >"$work/head.names"
  failing_names "$work/base.log" >"$work/base.names"
  if [[ -s "$work/head.names" || -s "$work/base.names" ]]; then
    cut -f1 "$work/head.names" | LC_ALL=C sort >"$work/head.sorted"
    ! grep -Eq ' \(exit (1(2[89]|[3-9][0-9])|2[0-9][0-9])\)$' "$work/head.sorted" ||
      refuse "a step was killed by a signal, so its output may stop before the failures that matter"
    cut -f1 "$work/base.names" | LC_ALL=C sort >"$work/base.sorted"
    if ! cmp -s "$work/head.sorted" "$work/base.sorted"; then
      only_head=$(LC_ALL=C comm -23 "$work/head.sorted" "$work/base.sorted" | paste -sd ',' - | sed 's/,/, /g')
      only_base=$(LC_ALL=C comm -13 "$work/head.sorted" "$work/base.sorted" | paste -sd ',' - | sed 's/,/, /g')
      refuse "the failing tests differ from base $base_sha (head only: ${only_head:-none}; base only: ${only_base:-none})"
    fi
    {
      printf '%s\n' base-fail "base $base_sha" "method names"
      sed 's/^/failing /' "$work/head.sorted"
      awk -F '\t' '$2 != "" && !seen[$1]++ { print "detail-head " $1 "\t" $2 }' "$work/head.names"
      awk -F '\t' '$2 != "" && !seen[$1]++ { print "detail-base " $1 "\t" $2 }' "$work/base.names"
    } >"$work/record"
  else
    ((head_rc != 2 && head_rc != 126 && head_rc != 127)) ||
      refuse "exit $head_rc means the command could not run, so its exit status says nothing about which tests failed"
    normalize "$work/head.log" >"$work/head.norm"
    [[ -n "$(tr -d '[:space:]' <"$work/head.norm")" ]] || refuse "the command printed nothing to compare"
    normalize "$work/base.log" | cmp -s "$work/head.norm" - ||
      refuse "neither run names a failing test, and the output differs from base $base_sha once paths, shas and durations are normalized"
    printf '%s\n' base-fail "base $base_sha" "method exit $head_rc" >"$work/record"
  fi
  store_from "$work/record"
  report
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
    mapfile -t rec <"$file"
    [[ "${rec[1]-}" =~ ^base\ [0-9a-f]{40}$ && "${rec[2]-}" =~ ^method\ (names|exit\ [0-9]+)$ ]] ||
      die 2 "unreadable base-fail record for head $HEAD_SHA"
    [[ "${rec[2]}" != "method names" || "${rec[3]-}" == failing\ * ]] || die 2 "unreadable base-fail record for head $HEAD_SHA"
    report
    exit 0
    ;;
  fail) die 3 "the verify gate failed on head $HEAD_SHA; fix it and run the gate again" ;;
  *) die 2 "unreadable verify result for head $HEAD_SHA" ;;
esac
