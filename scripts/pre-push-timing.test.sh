#!/usr/bin/env bash
# test-scope: scripts/pre-push-branch-checks.sh scripts/check-changelog-fragments.sh scripts/check-changelog-parity.sh
# test-scope: scripts/sync-plugin-options-docs.py scripts/generate-marketplace.mjs
# test-scope: scripts/generate-catalog.mjs scripts/generate-cheatsheet.mjs scripts/cheatsheet-config.mjs scripts/lib/*
# test-scope: scripts/check-vocabulary.py scripts/vocabulary-senses.json scripts/check-shell-portability.sh scripts/shell-portability-tokens.txt
# test-scope: scripts/check-fixture-git-isolation.sh scripts/check-pipefail-grep-q.sh scripts/pipefail-grep-q-baseline.txt
# test-scope: lefthook.yml
set -uo pipefail

unset GITHUB_EVENT_NAME MERGE_GROUP_BASE_SHA CHANGELOG_PR_HEAD CHANGELOG_HEAD_REF \
  CHANGELOG_PR_AUTHOR GITHUB_REPOSITORY VALIDATE_CONTRACTS_BASE_REF CHECK_DATA_ROOT CHANGELOG_PARITY_ROOT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
HOOK="$SELF_DIR/pre-push-branch-checks.sh"
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"
# shellcheck source=lib/host-reference.sh
. "$SELF_DIR/lib/host-reference.sh"
# shellcheck source=lib/hook-budget-fixture.sh
. "$SELF_DIR/lib/hook-budget-fixture.sh"

export PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=600000
BUDGET_DESK_MS=3000
DEADLINE_DESK_MS=1500
ROUNDS=3
ZERO=0000000000000000000000000000000000000000
f=""
REAL_HEAD="$(git -C "$REPO_ROOT" rev-parse HEAD)" || exit 2
OBJECTS="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-common-dir)/objects" || exit 2

now_ms() { python3 -c 'import time; print(time.monotonic_ns() // 1000000)'; }

reference_files() {
  REFERENCE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pre-push-reference.XXXXXX")" || exit 2
  host_reference::files "$REFERENCE_DIR"
}

reference() { host_reference::run "$REFERENCE_DIR"; }

median() { printf '%s\n' "$@" | sort -n | sed -n "$((($# + 1) / 2))p"; }

target=topic
push_line() { printf 'refs/heads/topic %s refs/heads/%s %s\n' "$(git -C "$f" rev-parse HEAD)" "$target" "$ZERO"; }

hook_once() { (cd "$f" && push_line | bash scripts/pre-push-branch-checks.sh origin >/dev/null 2>"${1:-/dev/null}"); }

measure() {
  local r t0 t1 t2 hooks=() refs=() ref
  if [[ "${1:-warm}" == warm ]]; then
    hook_once
    reference || return 2
  fi
  for ((r = 0; r < ROUNDS; r++)); do
    t0="$(now_ms)"
    hook_once "${2:-}"
    t1="$(now_ms)"
    reference || return 2
    t2="$(now_ms)"
    hooks+=($((t1 - t0)))
    refs+=($((t2 - t1)))
  done
  ref="$(median "${refs[@]}")"
  printf '%s %s %s\n' "$(median "${hooks[@]}")" "$ref" "$(host_reference::scale "$BUDGET_DESK_MS" "$ref")"
}

reported_ms() {
  local r err runs=() deadline=(-u PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS)
  [[ -z "$1" ]] || deadline=("PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$1")
  for ((r = 0; r < ROUNDS; r++)); do
    err="$(cd "$f" && push_line | env "${deadline[@]}" bash scripts/pre-push-branch-checks.sh origin 2>&1 >/dev/null)"
    if [[ "$err" =~ $2 ]]; then
      runs+=("${BASH_REMATCH[1]}")
    elif [[ -z "$1" && "$err" != *"report it so the slow check"* ]]; then
      runs+=("$BUDGET_DESK_MS")
    else
      return 1
    fi
  done
  median "${runs[@]}"
}

push_at_hook_budget() {
  out="$(cd "$f" && push_line | env -u PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS bash scripts/pre-push-branch-checks.sh origin 2>&1)"
}

reference_files || {
  fail "the reference workload's files could not be written"
  test_harness::report || exit 1
}
trap 'rm -rf "${REFERENCE_DIR:?}"' EXIT
fixture_tree::build f --git --label prepush-timing
printf '%s\n' "$OBJECTS" >"$f/.git/objects/info/alternates"
if ! { git_test_config "$f" update-ref refs/heads/main "$REAL_HEAD" &&
  git_test_config "$f" symbolic-ref HEAD refs/heads/main &&
  git_test_config "$f" read-tree -u --reset HEAD; }; then
  fail "the fixture could not check out HEAD"
  test_harness::report || exit 1
fi
hook_budget_fixture::write "$f/.git" "$BUDGET_DESK_MS" || exit 2
cp "$HOOK" "$f/scripts/pre-push-branch-checks.sh"
cp "$SELF_DIR/lib/pre-push-extra-checks.sh" "$f/scripts/lib/pre-push-extra-checks.sh"
cp "$SELF_DIR/check-fixture-git-isolation.sh" "$f/scripts/check-fixture-git-isolation.sh"
git_test_config "$f" add -A && git_test_config "$f" commit -q --allow-empty -m hook &&
  git_test_config "$f" update-ref refs/remotes/origin/main HEAD &&
  git_test_config "$f" checkout -q -B topic main

read -r hook_ms ref_ms budget_ms < <(measure) || true
if [[ -z "${budget_ms:-}" ]]; then
  fail "the reference workload could not run, so the hook was not timed"
elif ((hook_ms <= budget_ms)); then
  ok "the pre-push hook ran in ${hook_ms} ms, within its ${budget_ms} ms budget (reference ${ref_ms} ms, desk ${host_reference_desk_ms} ms)"
  deadline_ms="$(host_reference::scale "$DEADLINE_DESK_MS" "$ref_ms")"
  fits_deadline=0 what="print no budget warning"
  if ((hook_ms <= deadline_ms)); then
    fits_deadline=1 what="print no budget warning and leave no check to CI for time"
  fi
  clean=0 warned=0 warned_out=""
  while ((clean * 2 <= ROUNDS && warned * 2 <= ROUNDS)); do
    push_at_hook_budget
    if [[ "$out" == *"over the "*" ms hook budget"* ]] || { ((fits_deadline)) && [[ "$out" == *"is left to CI (over the "* ]]; }; then
      warned=$((warned + 1)) warned_out=$out
    else
      clean=$((clean + 1))
    fi
  done
  if ((clean > warned)); then
    ok "with the hook's ${DEADLINE_DESK_MS} ms deadline (${deadline_ms} ms here), most pushes ${what} (${clean} clean, ${warned} warned)"
  else
    fail "with the hook's ${DEADLINE_DESK_MS} ms deadline (${deadline_ms} ms here), most pushes did not ${what} (${warned} of $((clean + warned))): $warned_out"
  fi
elif ((ref_ms > host_reference_desk_ms)); then
  full_ms=$hook_ms
  took_ms="$(reported_ms "" "checks took ([0-9]+) ms")"
  stop_ms="$(reported_ms 0 "whole-branch checks ([0-9]+) ms")"
  if [[ -n "$took_ms" && -n "$stop_ms" ]] && ((took_ms <= BUDGET_DESK_MS + stop_ms)); then
    ok "on this host (reference ${ref_ms} ms) every check takes ${full_ms} ms, and with its deadline the hook reports ${took_ms} ms, within its ${BUDGET_DESK_MS} ms budget plus the ${stop_ms} ms it takes to start and stop the checks, by leaving the rest to CI"
  else
    fail "on this host (reference ${ref_ms} ms) the pre-push hook reports ${took_ms:-?} ms with its deadline, over its ${BUDGET_DESK_MS} ms budget plus the ${stop_ms:-?} ms it takes to start and stop the checks (owner-decisions L413)"
  fi
else
  fail "the pre-push hook took ${hook_ms} ms, over its ${budget_ms} ms budget (reference ${ref_ms} ms, desk ${host_reference_desk_ms} ms): make the slow check fit or move it to CI (owner-decisions L413)"
fi

case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*)
    test_harness::report
    exit
    ;;
  *) ;;
esac

slow="$(mktemp "$f/.git/slow.XXXXXX")"
original="$(mktemp "$f/.git/original.XXXXXX")"
cat "$f/scripts/check-changelog-parity.sh" >"$original"
sized_ms="${budget_ms:-$BUDGET_DESK_MS}"
awk -v b="$sized_ms" 'NR == 2 { printf "sleep %.1f\n", (b > 3500 ? b : 3500) / 4000 + 0.3 } { print }' \
  "$original" >"$slow"
cat "$slow" >"$f/scripts/check-changelog-parity.sh"
git_test_config "$f" commit -qam slow-check
read -r slow_ms _ slow_budget_ms < <(measure warmed) || true
if [[ -n "${slow_budget_ms:-}" ]] && ((slow_ms > sized_ms)); then
  ok "a check slowed past the budget fails the guard (${slow_ms} ms over ${sized_ms} ms; re-measured budget ${slow_budget_ms} ms)"
else
  fail "a check slowed past the budget did not fail the guard: ${slow_ms:-?} ms against ${sized_ms} ms"
fi
if [[ -n "${ref_ms:-}" ]]; then
  push_at_hook_budget
  if [[ "$out" == *"changelog-parity is left to CI (over the ${DEADLINE_DESK_MS} ms deadline)"* ]]; then
    ok "a push slowed past the hook's ${DEADLINE_DESK_MS} ms deadline leaves the slow check to CI"
  else
    fail "a push slowed past the hook's ${DEADLINE_DESK_MS} ms deadline did not stop the slow check: $out"
  fi
  out="$(cd "$f" && push_line | PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$DEADLINE_DESK_MS bash scripts/pre-push-branch-checks.sh origin 2>&1)"
  if [[ "$out" == *"checks took "*" ms (git state and fragment checks "*"whole-branch checks "*" ms), over the ${DEADLINE_DESK_MS} ms deadline"* ]]; then
    ok "a push over its budget warns with the time split by phase"
  else
    fail "a push over its ${DEADLINE_DESK_MS} ms budget did not warn with the time split by phase: $out"
  fi
fi

git_test_config "$f" checkout -q -f -B topic-diff main
printf '\n# timing probe\n' >>"$f/scripts/lib/pre-push-extra-checks.sh"
cat >"$f/scripts/timing-probe.test.sh" <<'SH'
#!/usr/bin/env bash
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
echo ok
SH
chmod +x "$f/scripts/timing-probe.test.sh"
git_test_config "$f" add scripts/lib/pre-push-extra-checks.sh scripts/timing-probe.test.sh
git_test_config "$f" commit -qm "test: representative non-empty pre-push diff"
target=topic-diff
push_line_diff() { printf 'refs/heads/topic-diff %s refs/heads/topic-diff %s\n' "$(git -C "$f" rev-parse HEAD)" "$ZERO"; }
diff_runs=()
diff_left=""
diff_limit="${deadline_ms:-$DEADLINE_DESK_MS}"
if ((${ref_ms:-0} > host_reference_desk_ms)); then
  diff_limit=$((DEADLINE_DESK_MS * ref_ms / host_reference_desk_ms))
fi
for ((r = 0; r < ROUNDS; r++)); do
  t0="$(now_ms)"
  diff_err="$(cd "$f" && push_line_diff | PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$diff_limit bash scripts/pre-push-branch-checks.sh origin 2>&1)"
  diff_rc=$?
  t1="$(now_ms)"
  diff_runs+=($((t1 - t0)))
  if ((diff_rc != 0)) || [[ "$diff_err" == *"is left to CI (over the "* ]]; then
    diff_left="$diff_err"
  fi
done
diff_med="$(median "${diff_runs[@]}")"
if [[ -z "$diff_left" ]] && ((diff_med <= diff_limit)); then
  ok "non-empty .sh + .test.sh diff ran all pre-push extra checks in ${diff_med} ms (within ${diff_limit} ms deadline, none left to CI)"
else
  fail "non-empty .sh + .test.sh diff took ${diff_med} ms (limit ${diff_limit} ms) or left checks to CI: $diff_left"
fi

test_harness::report
