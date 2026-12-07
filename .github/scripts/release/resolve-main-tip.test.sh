#!/usr/bin/env bash
# test-scope: .github/scripts/release/resolve-main-tip.sh .github/workflows/release-generate-dependabot-changelog-fragments.yml .github/workflows/release-publish-plugins.yml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/release/resolve-main-tip.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN" "$TMP_ROOT/runner"
cat >"$BIN/git" <<'SH'
#!/usr/bin/env bash
case "${FAKE_GIT_MODE:-ok}" in
  ok)
    printf '0123456789abcdef0123456789abcdef01234567\trefs/heads/main\n'
    printf 'fedcba9876543210fedcba9876543210fedcba98\trefs/heads/other/main\n'
    ;;
  403)
    echo "fatal: unable to access 'https://github.com/o/r.git/': The requested URL returned error: 403" >&2
    exit 128
    ;;
  empty)
    ;;
esac
SH
chmod +x "$BIN/git"

gh_out="$TMP_ROOT/out"
: >"$gh_out"
out="$(PATH="$BIN:$PATH" TIP_BRANCH=main TIP_TOKEN=secret-tok GITHUB_REPOSITORY=o/r \
  RUNNER_TEMP="$TMP_ROOT/runner" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$gh_out")" == "sha=0123456789abcdef0123456789abcdef01234567" && "$out" == *"::add-mask::"* ]]; then
  ok "resolves exact refs/heads/main SHA and masks authorization header"
else
  fail "exact tip resolution failed: rc=$rc out='$out' gh_out='$(cat "$gh_out")'"
fi

: >"$gh_out"
out="$(PATH="$BIN:$PATH" FAKE_GIT_MODE=403 TIP_BRANCH=main TIP_TOKEN=secret-tok GITHUB_REPOSITORY=o/r \
  RUNNER_TEMP="$TMP_ROOT/runner" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::GitHub refused the token (HTTP 401/403)"* ]]; then
  ok "fails immediately on HTTP 403 without retrying"
else
  fail "403 handling failed: rc=$rc out='$out'"
fi

: >"$gh_out"
out="$(PATH="$BIN:$PATH" FAKE_GIT_MODE=empty TIP_BRANCH=main TIP_TOKEN=secret-tok GITHUB_REPOSITORY=o/r \
  RUNNER_TEMP="$TMP_ROOT/runner" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::o/r has no branch main"* ]]; then
  ok "fails closed when branch is missing from ls-remote output"
else
  fail "missing branch handling failed: rc=$rc out='$out'"
fi

test_harness::report
