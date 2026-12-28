#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/fetch-diff-base.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/pr-require-checks/fetch-diff-base.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=scripts/test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

origin_repo="$TMP/origin"
mkdir -p "$origin_repo"
git_init_test_repo "$origin_repo"
git -C "$origin_repo" checkout -qB main
printf 'v1\n' >"$origin_repo/file.txt"
git -C "$origin_repo" add file.txt
git -C "$origin_repo" commit -qm "base commit 1"
for i in 2 3 4 5; do
  printf 'v%s\n' "$i" >"$origin_repo/file.txt"
  git -C "$origin_repo" commit -qam "base commit $i"
done
base_sha="$(git -C "$origin_repo" rev-parse HEAD)"

git -C "$origin_repo" checkout -qb feature
for i in 1 2 3; do
  printf 'feat %s\n' "$i" >"$origin_repo/feat.txt"
  git -C "$origin_repo" add feat.txt
  git -C "$origin_repo" commit -qm "feature commit $i"
done
head_sha="$(git -C "$origin_repo" rev-parse HEAD)"

git -C "$origin_repo" checkout -q main
for i in 6 7 8; do
  printf 'v%s\n' "$i" >"$origin_repo/file.txt"
  git -C "$origin_repo" commit -qam "main advance $i"
done

pr_clone="$TMP/pr-clone"
git clone -q --depth=1 --branch feature "file://$origin_repo" "$pr_clone"
(
  cd "$pr_clone"
  EVENT_NAME=pull_request BASE_REF=main bash "$SCRIPT"
)
mb="$(git -C "$pr_clone" merge-base origin/main HEAD 2>/dev/null || true)"
if [[ "$mb" == "$base_sha" ]]; then
  ok "pull_request shallow clone resolves merge-base with origin/main"
else
  fail "pull_request merge-base mismatch: got '$mb', want '$base_sha'"
fi

mg_clone="$TMP/mg-clone"
git clone -q --depth=1 --branch feature "file://$origin_repo" "$mg_clone"
(
  cd "$mg_clone"
  EVENT_NAME=merge_group MERGE_GROUP_BASE_SHA="$base_sha" bash "$SCRIPT"
)
if git -C "$mg_clone" merge-base --is-ancestor "$base_sha" HEAD 2>/dev/null; then
  ok "merge_group shallow clone fetches ancestor base SHA"
else
  fail "merge_group base SHA $base_sha is not an ancestor of $head_sha"
fi

sched_clone="$TMP/sched-clone"
git clone -q --depth=1 --branch main "file://$origin_repo" "$sched_clone"
(
  cd "$sched_clone"
  EVENT_NAME=schedule bash "$SCRIPT"
)
want_parent="$(git -C "$origin_repo" rev-parse main^1)"
got_parent="$(git -C "$sched_clone" rev-parse --verify HEAD^1 2>/dev/null || true)"
if [[ "$got_parent" == "$want_parent" && "$(git -C "$sched_clone" rev-parse --is-shallow-repository)" == "true" ]]; then
  ok "schedule event fetches HEAD^1 while keeping clone shallow"
else
  fail "schedule event parent/shallow check failed: parent='$got_parent' want='$want_parent' shallow='$(git -C "$sched_clone" rev-parse --is-shallow-repository)'"
fi

git -C "$origin_repo" checkout -q --detach main
git -C "$origin_repo" merge -q --no-ff -m "synthetic merge" feature
merge_sha="$(git -C "$origin_repo" rev-parse HEAD)"
git -C "$origin_repo" update-ref refs/pull/1/merge "$merge_sha"
git -C "$origin_repo" checkout -q main
detached_clone="$TMP/detached-clone"
mkdir -p "$detached_clone"
git -C "$detached_clone" init -q
git -C "$detached_clone" remote add origin "file://$origin_repo"
git -C "$detached_clone" fetch -q --depth=1 origin refs/pull/1/merge
git -C "$detached_clone" checkout -q FETCH_HEAD
(
  cd "$detached_clone"
  EVENT_NAME=pull_request BASE_REF=main GITHUB_REF=refs/pull/1/merge bash "$SCRIPT"
)
detached_mb="$(git -C "$detached_clone" merge-base origin/main HEAD 2>/dev/null || true)"
main_tip="$(git -C "$origin_repo" rev-parse main)"
if [[ "$detached_mb" == "$main_tip" ]]; then
  ok "detached refs/pull/1/merge depth=1 checkout resolves merge-base with origin/main"
else
  fail "detached merge-base mismatch: got '$detached_mb', want '$main_tip'"
fi

broken_clone="$TMP/broken-clone"
git clone -q --depth=1 --branch feature "file://$origin_repo" "$broken_clone"
git -C "$broken_clone" remote set-url origin "file://$TMP/does-not-exist"
broken_rc=0
broken_err="$(
  cd "$broken_clone"
  EVENT_NAME=pull_request BASE_REF=main bash "$SCRIPT" 2>&1
)" || broken_rc=$?
if [[ "$broken_rc" -ne 0 && "$broken_err" == *"::error::"* && "$broken_err" == *"origin/main"* ]]; then
  ok "unreachable remote exits non-zero and emits ::error:: naming target ref"
else
  fail "unreachable remote should fail loudly (rc=$broken_rc): $broken_err"
fi

test_harness::report
