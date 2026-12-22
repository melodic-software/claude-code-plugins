#!/usr/bin/env bash
# test-scope: .github/scripts/release-publish-plugins/open-or-update-pr.sh plugins/source-control/skills/pull-request/scripts/check-body-sections.sh plugins/source-control/hooks/pr-linkage-validator.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/release-publish-plugins/open-or-update-pr.sh"
CHECK_SECTIONS="$ROOT/plugins/source-control/skills/pull-request/scripts/check-body-sections.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

BIN="$TMP_ROOT/bin"
RUNNER="$TMP_ROOT/runner"
mkdir -p "$BIN" "$RUNNER"

cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$1 $2" in
  "pr list")
    printf '%s\n' "${STUB_PR_NUMBER:-}"
    ;;
  "pr create" | "pr edit")
    prev=""
    for a in "$@"; do
      [[ "$prev" == "--body-file" ]] && cp "$a" "$BODY_COPY"
      prev="$a"
    done
    ;;
esac
SH
chmod +x "$BIN/gh"

REPORT="$TMP_ROOT/report.txt"
cat >"$REPORT" <<'TXT'
alpha: 1.0.0 -> 1.0.1 (patch) from 1 fragment(s): .changes/alpha/fix.md
beta: no release; deleted 1 bump: none fragment(s): .changes/beta/chore.md
TXT

run_case() {
  local pr_num="$1" skipped="${2:-}"
  : >"$TMP_ROOT/gh.log"
  : >"$TMP_ROOT/summary.md"
  rm -f "$TMP_ROOT/body.md"
  OUT="$(PATH="$BIN:$PATH" GH_LOG="$TMP_ROOT/gh.log" BODY_COPY="$TMP_ROOT/body.md" \
    STUB_PR_NUMBER="$pr_num" GITHUB_REPOSITORY="melodic-software/claude-code-plugins" \
    MAIN_SHA="0123456789abcdef0123456789abcdef01234567" RELEASED="1" \
    REPORT="$REPORT" SKIPPED="$skipped" RUNNER_TEMP="$RUNNER" \
    GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
    bash "$SCRIPT" 2>&1)"
  RC=$?
}

run_case "" ".changes/gamma/bad.md"
first_line="$(head -n 1 "$TMP_ROOT/body.md")"
# shellcheck disable=SC2016 # backticks in single quotes are literal Markdown assertions
if [[ $RC -eq 0 ]] && grep -q '^pr create ' "$TMP_ROOT/gh.log" &&
  [[ "$first_line" == "No related issue: automated plugin release from .changes/ fragments." ]] &&
  grep -qF '| `alpha` | 1.0.0 | 1.0.1 | patch | `.changes/alpha/fix.md` |' "$TMP_ROOT/body.md" &&
  grep -qF 'Deleted with no release (`bump: none`) for `beta`: `.changes/beta/chore.md`' "$TMP_ROOT/body.md" &&
  grep -qF '**Not released:** `.changes/gamma/bad.md`.' "$TMP_ROOT/body.md"; then
  ok "create: emits line-1 opt-out linkage, table, bump:none, and skipped notes"
else
  fail "create failed: rc=$RC first='$first_line' log='$(cat "$TMP_ROOT/gh.log")'"
fi

if bash "$CHECK_SECTIONS" Summary Fix Verification Related <"$TMP_ROOT/body.md"; then
  ok "create: generated PR body passes check-body-sections.sh for Summary Fix Verification Related"
else
  fail "create: generated PR body failed check-body-sections.sh"
fi

run_case "42" ""
if [[ $RC -eq 0 ]] && grep -q '^pr edit 42 ' "$TMP_ROOT/gh.log" &&
  [[ "$OUT" == *"Updated release pull request #42."* ]] &&
  grep -qF -- "- **Release PR:** Updated #42 (\`chore(release): release 1 plugins\`)." "$TMP_ROOT/summary.md" &&
  [[ "$(head -n 1 "$TMP_ROOT/body.md")" == "No related issue: automated plugin release from .changes/ fragments." ]]; then
  ok "edit: updates existing open release PR with line-1 opt-out linkage and writes step summary"
else
  fail "edit failed: rc=$RC out='$OUT' summary='$(cat "$TMP_ROOT/summary.md")' log='$(cat "$TMP_ROOT/gh.log")'"
fi

test_harness::report
