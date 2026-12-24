#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/automation-conventions-query.jq plugins/guardrails/hooks/automation-conventions-query.mjs plugins/guardrails/lib/git-hooks/missing-tool.sh plugins/guardrails/lib/git-hooks/standards-check-lib.sh
# test-scope: plugins/guardrails/git-hooks/content-scan.sh plugins/guardrails/git-hooks/gitleaks-scan.sh plugins/guardrails/git-hooks/gitleaks-content.toml plugins/guardrails/git-hooks/pre-push-content.sh
# test-scope: plugins/guardrails/git-hooks/entries.json plugins/guardrails/hooks/resolve-convention-pattern.sh plugins/guardrails/lib/git-hooks/install.mjs
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/git-hooks/pre-commit-content.sh plugins/guardrails/git-hooks/reference-verify.sh
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/cli-flag-verify.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-output.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/run-guards.sh
# test-scope: plugins/guardrails/hooks/skill-reference-verify.sh plugins/guardrails/hooks/stale-path-verify.sh plugins/guardrails/lib/git-hooks/check-lib.sh
# test-scope: plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh plugins/guardrails/lib/path-detection/machine-path-patterns.sh
# test-scope: plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/verification/cli-flag-cache.sh plugins/guardrails/lib/verification/verify-cli-flag.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT GIT_EDITOR
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT "${!GIT_CONFIG_KEY_@}" "${!GIT_CONFIG_VALUE_@}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/commit-msg-convention.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"
if SH="$(command -v dash)"; then
  echo "running the hook under $SH"
else
  SH="sh"
  echo "note: dash is not on PATH, so the hook runs under sh"
fi

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

# shellcheck source=../lib/git-hooks-test-helpers.sh
source "$PLUGIN/lib/git-hooks-test-helpers.sh"

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  if [[ -n "${1:-}" ]]; then
    mkdir -p "$REPO/docs/conventions"
    printf '%s\n' "$1" >"$REPO/docs/conventions/source-control.yaml"
    git -C "$REPO" add docs/conventions/source-control.yaml
  fi
  return 0
}
folder() {
  mkdir -p "$1/docs/conventions/source-control"
  printf '%s\n' "$2" >"$1/docs/conventions/source-control/commit-convention.yml"
  git -C "$1" add docs/conventions/source-control/commit-convention.yml
}

msg() {
  local repo="$1" text="$2" script="${3:-$CHECK}"
  printf '%s\n' "$text" >"$WORK/msg"
  (cd "$repo" && "$SH" "$script" "$WORK/msg") >/dev/null 2>&1
  echo $?
}

TICKET=$'subject_pattern: \047^[A-Z]+-[0-9]+: .+\047'

new_repo ""
expect "no tracked pattern: any subject passes" 0 "$(msg "$REPO" "whatever subject")"
new_repo "$TICKET"
expect "from the plugin folders, a matching subject passes" 0 "$(msg "$REPO" "ABC-1: fine")"
expect "from the plugin folders, another subject fails" 1 "$(msg "$REPO" "junk subject")"

personal() {
  git -C "$1" config core.excludesFile "$WORK/no-global-excludes"
  mkdir -p "$1/docs/conventions"
  printf '%s\n' "subject_pattern: '^[A-Z]+-[0-9]+: .+'" >"$1/docs/conventions/source-control.local.yaml"
  printf '%s\n' 'docs/conventions/**/*.local.*' >"$1/.gitignore"
}

expect "the sentinel marker stays on line 2 of the source" yes \
  "$(grep -q 'guardrails-commit-msg-convention' < <(sed -n 2p "$CHECK") && echo yes)"

new_repo ""
folder "$REPO" "$TICKET"
git -C "$REPO" commit -q --allow-empty -m "ABC-1: seed"
status="$(node "$INSTALL" copy --scope local --entry commit-msg-convention --repo "$REPO")"
expect "the vendored installer installs the entry" '[{"entry":"commit-msg-convention","status":"installed"}]' "$status"
while IFS= read -r a; do
  expect "the $a asset is installed beside the copy" yes \
    "$(cmp -s "$PLUGIN/$a" "$REPO/.git/hooks/guardrails/${a##*/}" && echo yes)"
done < <(jq -r '.entries[] | select(.name == "commit-msg-convention") | .assets[]' "$HERE/entries.json")
git -C "$REPO" commit -q --allow-empty -m "junk subject" 2>/dev/null
expect "git commit runs the installed entry and refuses an off-convention subject" 1 "$?"
git -C "$REPO" commit -q --allow-empty -m "#123 fix thing" 2>/dev/null
expect "git commit -m refuses a subject that starts with #" 1 "$?"
git -C "$REPO" commit -q --allow-empty -m "ABC-2: fine subject" 2>/dev/null
expect "git commit with a matching subject succeeds" 0 "$?"
mkdir -p "$REPO/docs/conventions"
printf '%s\n' "subject_pattern: '^feat: .+'" >"$REPO/docs/conventions/source-control.yaml"
git -C "$REPO" add docs/conventions/source-control.yaml
git -C "$REPO" commit -q -m "feat: track the team yaml" 2>/dev/null
expect "the installed entry accepts a subject the team yaml allows" 0 "$?"
git -C "$REPO" commit -q --allow-empty -m "ABC-3: folder shape" 2>/dev/null
expect "the installed entry enforces the team yaml over the folder form" 1 "$?"
expect "verify reports the entry ok" "ok	commit-msg-convention" \
  "$(node "$INSTALL" verify --repo "$REPO" | grep 'commit-msg-convention')"
new_repo ""
personal "$REPO"
git -C "$REPO" commit -q --allow-empty -m "seed" 2>/dev/null
node "$INSTALL" copy --scope local --entry commit-msg-convention --repo "$REPO" >/dev/null
git -C "$REPO" commit -q --allow-empty -m "junk subject" 2>/dev/null
expect "the installed entry enforces the personal pattern" 1 "$?"
git -C "$REPO" commit -q --allow-empty -m "ABC-4: fine subject" 2>/dev/null
expect "the installed entry accepts a subject the personal pattern allows" 0 "$?"

echo "commit-msg-convention: $PASS passed, $FAIL failed"
((FAIL == 0))
