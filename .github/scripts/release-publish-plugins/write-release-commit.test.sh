#!/usr/bin/env bash
# test-scope: .github/scripts/release-publish-plugins/write-release-commit.sh .github/workflows/release-publish-plugins.yml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/release-publish-plugins/write-release-commit.sh"
WORKFLOW="$ROOT/.github/workflows/release-publish-plugins.yml"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

if grep -qF 'run: bash .github/scripts/release-publish-plugins/write-release-commit.sh' "$WORKFLOW"; then
  ok "workflow invokes write-release-commit.sh"
else
  fail "workflow does not invoke write-release-commit.sh"
fi

REPO="$TMP_ROOT/repo"
BIN="$TMP_ROOT/bin"
RUNNER="$TMP_ROOT/runner"
mkdir -p "$REPO/plugins/alpha" "$REPO/.claude-plugin" "$REPO/docs/contracts" "$REPO/docs/conventions" "$REPO/.changes/alpha" "$BIN" "$RUNNER"
git -C "$REPO" init -q
git -C "$REPO" config user.name test
git -C "$REPO" config user.email test@example.com
printf '1.0.0\n' >"$REPO/plugins/alpha/version.txt"
printf '{"plugins":[{"name":"alpha","version":"1.0.0"}]}\n' >"$REPO/.claude-plugin/marketplace.json"
printf 'frag\n' >"$REPO/.changes/alpha/a.md"
git -C "$REPO" add -A
git -C "$REPO" commit -qm base
MAIN_SHA="$(git -C "$REPO" rev-parse HEAD)"

printf '1.0.1\n' >"$REPO/plugins/alpha/version.txt"
printf '{"plugins":[{"name":"alpha","version":"1.0.1"}]}\n' >"$REPO/.claude-plugin/marketplace.json"
mv "$REPO/.changes/alpha/a.md" "$REPO/plugins/alpha/CHANGELOG.md"

cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$*" in
  *"api graphql"*)
    cat >"$PAYLOAD_COPY"
    printf '{"data":{"createCommitOnBranch":{"commit":{"oid":"cccccccccccccccccccccccccccccccccccccccc"}}}}\n'
    ;;
  *"git/ref/heads/release/plugins"*)
    exit 0
    ;;
esac
SH
chmod +x "$BIN/gh"

log="$TMP_ROOT/gh.log"
payload="$TMP_ROOT/payload.json"
: >"$log"
out="$(cd "$REPO" && PATH="$BIN:$PATH" GH_LOG="$log" PAYLOAD_COPY="$payload" GITHUB_REPOSITORY=o/r \
  MAIN_SHA="$MAIN_SHA" RELEASED=1 RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"Wrote release commit cccccccccccccccccccccccccccccccccccccccc."* ]] &&
  jq -e '.variables.input.fileChanges.additions | map(.path) | index("plugins/alpha/version.txt") != null and index(".claude-plugin/marketplace.json") != null and index("plugins/alpha/CHANGELOG.md") != null' "$payload" >/dev/null &&
  [[ "$(jq -r '.variables.input.fileChanges.deletions[0].path' "$payload")" == ".changes/alpha/a.md" ]]; then
  ok "stages plugin additions, marketplace.json, and deletions into GraphQL commit payload"
else
  fail "write-release-commit failed: rc=$rc out='$out' payload='$(cat "$payload" 2>/dev/null)'"
fi

test_harness::report
