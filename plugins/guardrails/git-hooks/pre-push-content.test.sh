#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/automation-conventions-query.jq plugins/guardrails/hooks/automation-conventions-query.mjs
# test-scope: plugins/guardrails/hooks/*.sh plugins/guardrails/hooks/yaml-subset.awk plugins/guardrails/lib/verification/*.sh
# test-scope: plugins/guardrails/git-hooks/content-scan.sh plugins/guardrails/git-hooks/gitleaks-scan.sh plugins/guardrails/git-hooks/push-destination.sh plugins/guardrails/git-hooks/commit-ranges.awk plugins/guardrails/git-hooks/non-reindent-ranges.awk plugins/guardrails/git-hooks/gitleaks-content.toml plugins/guardrails/git-hooks/entries.json plugins/guardrails/lib/git-hooks/check-lib.sh plugins/guardrails/lib/git-hooks/install.mjs
# test-scope: plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh plugins/guardrails/lib/path-detection/machine-path-patterns.sh
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/git-hooks/pre-commit-content.sh plugins/guardrails/git-hooks/reference-verify.sh plugins/guardrails/git-hooks/commit-msg-convention.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT "${!GIT_CONFIG_KEY_@}" "${!GIT_CONFIG_VALUE_@}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/pre-push-content.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

# shellcheck source=../lib/git-hooks-test-helpers.sh
source "$PLUGIN/lib/git-hooks-test-helpers.sh"

FAKE_GHP="ghp_$(printf 'A%.0s' {1..36})"
BRANCH="dossier/GH-7579-pre-push-secrets"
ZERO=0000000000000000000000000000000000000000

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q --bare -b main "$WORK/r$n.git"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  printf 'line one\nline two\n' >"$REPO/notes.md"
  git -C "$REPO" add notes.md
  git -C "$REPO" commit -q -m seed --no-verify
  git -C "$REPO" remote add origin "$WORK/r$n.git"
  git -C "$REPO" push -q --no-verify origin main 2>/dev/null
  git -C "$REPO" remote set-head origin main >/dev/null
  git -C "$REPO" switch -q -c "$BRANCH"
}

commit_text() {
  mkdir -p "$(dirname "$REPO/$1")"
  printf '%s' "$2" >"$REPO/$1"
  git -C "$REPO" add -- "$1"
  git -C "$REPO" commit -q -m "$3" --no-verify
}

short() { git -C "$REPO" rev-parse --short=12 "$1"; }

push_check() {
  local err rc
  err="$(cd "$REPO" && printf 'refs/heads/%s %s refs/heads/%s %s\n' "$BRANCH" "$1" "$BRANCH" "$2" |
    bash "$CHECK" origin "$WORK/r$n.git" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "$err"
}

new_push() { push_check "$(git -C "$REPO" rev-parse HEAD)" "$ZERO"; }

new_repo
commit_text notes.md $'line one\nline two\nclean addition\n' "clean"
expect "from the plugin folders, a new branch whose commits add nothing to find passes" "0|" "$(new_push)"

new_repo
status="$(node "$INSTALL" copy --scope local --entry pre-push-content --repo "$REPO")"
expect "the vendored installer installs the entry" '[{"entry":"pre-push-content","status":"installed"}]' "$status"
while IFS= read -r a; do
  expect "the $a asset is installed beside the copy" yes \
    "$(cmp -s "$PLUGIN/$a" "$REPO/.git/hooks/guardrails/${a##*/}" && echo yes)"
done < <(jq -r '.entries[] | select(.name == "pre-push-content") | .assets[]' "$HERE/entries.json")
commit_text notes.md $'line one\nline two\ntoken='"$FAKE_GHP"$'\n' "plant"
git -C "$REPO" push -q origin "$BRANCH" >/dev/null 2>"$WORK/push.err"
rc=$?
echo "planted-token push of $BRANCH: exit $rc"
expect "git push of a dossier branch with a planted token fails" yes "$( ((rc != 0)) && echo yes)"
expect "the failure names the planted line" yes \
  "$(grep -q '^notes.md:3: secret or credential pattern: GitHub PAT (commit ' "$WORK/push.err" && echo yes)"
expect "the remote did not get the branch" no \
  "$(git -C "$WORK/r$n.git" rev-parse --verify --quiet "refs/heads/$BRANCH" >/dev/null && echo yes || echo no)"
git -C "$REPO" reset -q --hard HEAD~1
commit_text notes.md $'line one\nline two\nclean\n' "clean"
git -C "$REPO" push -q origin "$BRANCH" >/dev/null 2>"$WORK/push.err"
rc=$?
echo "push of $BRANCH after the planted commit is dropped: exit $rc"
expect "with the planted commit dropped from the range, git push passes" 0 "$rc"
commit_text notes.md $'line one\nline two\nclean\ntoken='"$FAKE_GHP"$'\n' "plant again"
commit_text notes.md $'line one\nline two\nclean\n' "unplant"
git -C "$REPO" push -q origin "$BRANCH" >/dev/null 2>"$WORK/push.err"
rc=$?
expect "git push fails when one commit adds the token and a later one removes it" yes "$( ((rc != 0)) && echo yes)"
expect "verify reports the entry ok" "ok	pre-push-content" \
  "$(node "$INSTALL" verify --repo "$REPO" | grep 'pre-push-content')"

new_repo
commit_text bypass.md $'token='"$FAKE_GHP"$'\n' "planted token for bypass test"
for skip_val in 1 all guardrails-pre-push-content pre-push-content; do
  out="$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" new_push)"
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val cannot bypass pre-push-content" \
    "1|bypass.md:1: secret or credential pattern: GitHub PAT (commit $(short HEAD))" \
    "$(head -1 <<<"$out")"
done

echo "pre-push-content: $PASS passed, $FAIL failed"
((FAIL == 0))
