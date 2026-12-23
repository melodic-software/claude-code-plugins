#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/select-tests/action.yml .github/actions/pr-require-checks/lint-shell/action.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"
SELECT_WORKFLOW="$ROOT/.github/actions/pr-require-checks/select-tests/action.yml"
LINT_SHELL_WORKFLOW="$ROOT/.github/actions/pr-require-checks/lint-shell/action.yml"
# shellcheck source=test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

awk '/^ {8,12}lint_shell:$/ { on = 1; next }
  on && /^ {10,14}[^ ]/ { sub(/^ +/, ""); print; next }
  on { exit }' "$SELECT_WORKFLOW" >"$TMP_ROOT/patterns"
if [[ ! -s "$TMP_ROOT/patterns" ]]; then
  fail "no lint_shell filter group in $SELECT_WORKFLOW"
  test_harness::report
  exit 1
fi

repo="$TMP_ROOT/repo"
mkdir -p "$repo"
git_test_config "$repo" init -q
cp "$TMP_ROOT/patterns" "$repo/.gitignore"

matches() { git_test_config "$repo" check-ignore --no-index -q -- "$1"; }

for p in \
  plugins/harness-ops/reference/x.md \
  plugins/alpha/skills/s/reference/y.md \
  plugins/alpha/docs/notes.md \
  plugins/alpha/.claude-plugin/plugin.json \
  plugins/alpha/config/extra-hooks.json \
  plugins/alpha/config/custom-hooks.conf \
  plugins/alpha/hooks/hooks.json \
  plugins/alpha/skills/s/SKILL.md \
  scripts/check-shell-portability.sh \
  scripts/release-notes \
  lib/x.sh \
  .github/scripts/alpha/run-gate \
  .github/scripts/alpha/alpha.test.mjs \
  .github/workflows/pr-require-checks.yml; do
  if matches "$p"; then ok "starts lint-shell: $p"; else fail "should start lint-shell: $p"; fi
done

for p in \
  docs/plugin-philosophy.md \
  README.md \
  .github/actionlint.yaml \
  src/App.cs; do
  if matches "$p"; then fail "should not start lint-shell: $p"; else ok "does not start lint-shell: $p"; fi
done

lint_shell_caller="$(awk '
  /^  lint-shell:$/ { on = 1; print; next }
  on && /^  [A-Za-z0-9_-]+:$/ { exit }
  on { print }
' "$WORKFLOW")"
lint_shell_job="$(cat "$LINT_SHELL_WORKFLOW")"
# shellcheck disable=SC2016 # workflow expressions are literal text, not shell expansions
if [[ "$lint_shell_caller" == *'standards-sha: ${{ needs.select-tests.outputs.standards_sha }}'* ]]; then
  ok "lint-shell caller forwards standards_sha"
else
  fail "lint-shell caller missing standards-sha forwarding"
fi
# shellcheck disable=SC2016 # workflow expressions are literal text, not shell expansions
for want in \
  'STANDARDS_COMMIT: ${{ needs.select-tests.outputs.standards_sha }}' \
  'uses: melodic-software/ci-workflows/.github/actions/download-standards@main' \
  '"standards-ref":{1}}}'\'', toJSON(steps.changed_shell.outputs.files-from), toJSON(steps.standards.outputs.sha || env.STANDARDS_COMMIT || '\''main'\'')' \
  'STANDARDS_DIR: ${{ steps.standards.outputs.path }}'; do
  if [[ "$lint_shell_caller" == *"$want"* || "$lint_shell_job" == *"$want"* ]]; then
    ok "lint-shell carries: $want"
  else
    fail "lint-shell missing: $want"
  fi
done

lint_full_step="$(awk '
  /^  - name: Lint changed shell scripts over 2,000 lines with dataflow analysis$/ { on = 1; print; next }
  on && /^  - name: / { exit }
  on { print }
' <<<"$lint_shell_job")"
# shellcheck disable=SC2016 # workflow expressions are literal text, not shell expansions
if [[ "$lint_full_step" == *'STANDARDS_DIR: ${{ steps.standards.outputs.path }}'* ]]; then
  ok "lint_full step env carries STANDARDS_DIR"
else
  fail "lint_full step env missing STANDARDS_DIR"
fi

test_harness::report
