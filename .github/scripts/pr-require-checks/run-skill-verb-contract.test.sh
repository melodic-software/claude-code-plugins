#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-skill-verb-contract.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-skill-verb-contract.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

init_repo() {
  local dir="$1" base_file="$2"
  rm -rf "$dir"
  mkdir -p "$dir/scripts/lib" "$dir/plugins/skill-quality/scripts"
  cat >"$dir/scripts/check-all-skills-verb-contract.sh" <<EOF
#!/usr/bin/env bash
printf 'ran\n' >"$TMP/ran.flag"
exit "\${FAIL_CHECK:-0}"
EOF
  chmod +x "$dir/scripts/check-all-skills-verb-contract.sh"
  (
    cd "$dir" || exit 1
    git init -q -b main
    git config user.name test
    git config user.email test@example.com
    printf 'hi\n' >README.md
    git add .
    git commit -q -m init
    git rev-parse HEAD >"$base_file"
  )
}

init_repo "$TMP/r1" "$TMP/base1"
(
  cd "$TMP/r1" || exit 1
  printf 'doc\n' >README.md
  git add README.md
  git commit -q -m docs
)
base1="$(cat "$TMP/base1")"
rm -f "$TMP/ran.flag"
out="$(
  cd "$TMP/r1" || exit 1
  GITHUB_EVENT_NAME="push" DIFF_BASE="$base1" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/ran.flag" && "$out" == *"::notice::No check-25 input changed"* ]]; then
  ok "skips with notice on non-pull_request when no check-25 input changed"
else
  bad "skips with notice on non-pull_request when no check-25 input changed" "rc=$rc out=$out"
fi

init_repo "$TMP/r2" "$TMP/base2"
(
  cd "$TMP/r2" || exit 1
  printf '# helper\n' >scripts/lib/x.sh
  git add scripts/lib/x.sh
  git commit -q -m lib
)
base2="$(cat "$TMP/base2")"
rm -f "$TMP/ran.flag"
(
  cd "$TMP/r2" || exit 1
  GITHUB_EVENT_NAME="push" DIFF_BASE="$base2" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && -e "$TMP/ran.flag" ]]; then
  ok "runs check-25 when scripts/lib changed on non-pull_request"
else
  bad "runs check-25 when scripts/lib changed on non-pull_request" "rc=$rc"
fi

rm -f "$TMP/ran.flag"
(
  cd "$TMP/r1" || exit 1
  GITHUB_EVENT_NAME="pull_request" DIFF_BASE="$base1" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && -e "$TMP/ran.flag" ]]; then
  ok "always runs check-25 on pull_request"
else
  bad "always runs check-25 on pull_request" "rc=$rc"
fi

rm -f "$TMP/ran.flag"
(
  cd "$TMP/r1" || exit 1
  GITHUB_EVENT_NAME="push" DIFF_BASE="deadbeef" bash "$SCRIPT" 2>/dev/null
)
rc=$?
if [[ "$rc" -eq 0 && -e "$TMP/ran.flag" ]]; then
  ok "runs check-25 when git diff fails on invalid DIFF_BASE"
else
  bad "runs check-25 when git diff fails on invalid DIFF_BASE" "rc=$rc"
fi

(
  cd "$TMP/r1" || exit 1
  FAIL_CHECK=1 GITHUB_EVENT_NAME="pull_request" bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 1 ]]; then
  ok "propagates failure from check-all-skills-verb-contract.sh"
else
  bad "propagates failure from check-all-skills-verb-contract.sh" "rc=$rc"
fi

test_harness::report
