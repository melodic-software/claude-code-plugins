#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/automation-conventions-query.jq plugins/guardrails/hooks/automation-conventions-query.mjs plugins/guardrails/hooks/standards-checkout.sh
# test-scope: plugins/guardrails/git-hooks/pre-push-content.sh plugins/guardrails/git-hooks/push-destination.sh
# test-scope: plugins/guardrails/git-hooks/content-scan.sh plugins/guardrails/git-hooks/gitleaks-scan.sh plugins/guardrails/git-hooks/commit-ranges.awk plugins/guardrails/git-hooks/non-reindent-ranges.awk plugins/guardrails/git-hooks/gitleaks-content.toml plugins/guardrails/git-hooks/entries.json plugins/guardrails/lib/git-hooks/check-lib.sh plugins/guardrails/lib/git-hooks/install.mjs plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/git-hooks/commit-msg-convention.sh plugins/guardrails/git-hooks/reference-verify.sh
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/cli-flag-verify.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/resolve-convention-pattern.sh
# test-scope: plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/skill-reference-verify.sh plugins/guardrails/hooks/stale-path-verify.sh plugins/guardrails/hooks/yaml-subset.awk
# test-scope: plugins/guardrails/lib/verification/cli-flag-cache.sh plugins/guardrails/lib/verification/verify-cli-flag.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT "${!GIT_CONFIG_KEY_@}" "${!GIT_CONFIG_VALUE_@}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/pre-commit-content.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

# shellcheck source=../lib/git-hooks-test-helpers.sh
source "$PLUGIN/lib/git-hooks-test-helpers.sh"

SL='/'
FAKE_GHP="ghp_$(printf 'A%.0s' {1..36})"
FAKE_LINUX="${SL}home${SL}alice${SL}projects${SL}demo${SL}src${SL}main.sh"

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  printf 'line one\nline two\n' >"$REPO/notes.md"
  git -C "$REPO" add notes.md
  git -C "$REPO" commit -q -m seed --no-verify
}

check() {
  local repo="$1" err rc
  shift
  err="$(cd "$repo" && bash "$CHECK" "$@" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "$err"
}

HINT='guardrails: remove the secrets or machine-specific paths above from the change (use a placeholder, an environment variable or a portable path), then commit again. Not a fix: an allow marker, moving a secret to an exempt folder, or skipping the hook.'

new_repo
printf 'line one\nline two\nclean addition\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "from the plugin folders, clean staged text passes" "0|" "$(check "$REPO")"
printf 'line one\ntoken=%s\nsee %s here\n' "$FAKE_GHP" "$FAKE_LINUX" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "from the plugin folders, a token and a home path block" "1|notes.md:2: secret or credential pattern: GitHub PAT
notes.md:3: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

new_repo
status="$(node "$INSTALL" copy --scope local --entry pre-commit-content --repo "$REPO")"
expect "the vendored installer installs the entry" '[{"entry":"pre-commit-content","status":"installed"}]' "$status"
while IFS= read -r a; do
  expect "the $a asset is installed beside the copy" yes \
    "$(cmp -s "$PLUGIN/$a" "$REPO/.git/hooks/guardrails/${a##*/}" && echo yes)"
done < <(jq -r '.entries[] | select(.name == "pre-commit-content") | .assets[]' "$HERE/entries.json")
printf 'line one\nline two\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
err="$(git -C "$REPO" commit -q -m change 2>&1)"
expect "git commit runs the installed entry and fails on the added line" "1" "$?"
expect "the commit failure names the line" "notes.md:3: secret or credential pattern: GitHub PAT" \
  "$(printf '%s\n' "$err" | head -1)"
printf 'line one\nline two\nclean\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
git -C "$REPO" commit -q -m clean 2>/dev/null
expect "a clean commit passes through the installed entry" 0 "$?"
expect "verify reports the entry ok" "ok	pre-commit-content" \
  "$(node "$INSTALL" verify --repo "$REPO" | grep 'pre-commit-content')"

new_repo
node "$INSTALL" copy --scope shared --manager plain --entry pre-commit-content --repo "$REPO" >/dev/null
git -C "$REPO" config core.hooksPath .githooks
git -C "$REPO" add .githooks .gitattributes
git -C "$REPO" commit -q -m "add shared hooks" 2>"$WORK/shared.err"
expect "committing the shared copies passes their own check" "0|" "$?|$(cat "$WORK/shared.err")"

new_repo
node "$INSTALL" copy --scope local --manager plain --entry pre-commit-content --repo "$REPO" >/dev/null
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/secret.md"
git -C "$REPO" add secret.md
for skip_val in 1 all guardrails-pre-commit-content pre-commit-content; do
  err="$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" git -C "$REPO" commit -q -m "try bypass" 2>&1)"
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val cannot bypass installed pre-commit-content" "1" "$?"
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val still reports the finding" \
    "secret.md:1: secret or credential pattern: GitHub PAT" \
    "$(printf '%s\n' "$err" | head -1)"
done

echo "pre-commit-content: $PASS passed, $FAIL failed"
((FAIL == 0))
