#!/usr/bin/env bash
# test-scope: scripts/run-check-skills-hygiene.sh scripts/lib/hygiene-runner.sh scripts/lib/merge-group-diff.sh scripts/aggregate-hygiene-results.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-check-skills-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
count="$(printf '%s\n' "$gates" | grep -c '[^[:space:]]')"
if [[ "$count" -eq 12 ]]; then
  ok "--list-gates prints all 12 consolidated check-skills hygiene gates"
else
  bad "--list-gates prints all 12 consolidated check-skills hygiene gates" "got count=$count"
fi

if grep -qx 'detector-findings-crosswalk' <<<"$gates" && grep -qx 'spoke-heading-cites' <<<"$gates" && grep -qx 'skill-size-ratchets' <<<"$gates" && grep -qx 'eval-cases' <<<"$gates" && grep -qx 'eval-grader-separation' <<<"$gates"; then
  ok "--list-gates includes expected skill hygiene gates"
else
  bad "--list-gates includes expected skill hygiene gates" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  GITHUB_EVENT_NAME=workflow_dispatch \
  CHECK_SKILLS_HYGIENE_ONLY="changed-skills" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/changed-skills.log" ]]; then
  ok "running a single passing gate succeeds and captures its log"
else
  bad "running a single passing gate succeeds and captures its log" "rc=$rc out=$out"
fi

out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  GITHUB_EVENT_NAME=workflow_dispatch \
  CHECK_SKILLS_HYGIENE_ONLY="eval-grader-separation" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/eval-grader-separation.log" ]] && grep -q 'no base ref' "$out_dir/eval-grader-separation.log"; then
  ok "eval-grader-separation declines cleanly when DIFF_BASE is absent"
else
  bad "eval-grader-separation declines cleanly when DIFF_BASE is absent" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  CHECK_SKILLS_HYGIENE_ONLY="nonexistent-gate" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
# shellcheck disable=SC2016 # literal Markdown backticks
if [[ "$rc" -ne 0 && "$out" == *"::error title=nonexistent-gate failed::"* ]] && grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/summary.md"; then
  ok "a failing gate exits non-zero and emits per-gate annotation and job summary"
else
  bad "a failing gate exits non-zero and emits per-gate annotation and job summary" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

mg_repo="$TMP_ROOT/mg-skills-repo"
mkdir -p "$mg_repo/scripts/lib" \
  "$mg_repo/plugins/alpha/.claude-plugin" "$mg_repo/plugins/alpha/evals" "$mg_repo/plugins/alpha/skills/demo" \
  "$mg_repo/plugins/beta/.claude-plugin" "$mg_repo/plugins/beta/evals" \
  "$mg_repo/plugins/evals/skills/validate/scripts"
cp "$ROOT/scripts/run-check-skills-hygiene.sh" "$mg_repo/scripts/"
cp "$ROOT/scripts/lib/hygiene-runner.sh" "$mg_repo/scripts/lib/"
cp "$ROOT/scripts/aggregate-hygiene-results.sh" "$mg_repo/scripts/"
cp "$ROOT/scripts/lib/hygiene-output-tail.awk" "$mg_repo/scripts/lib/"
cp "$ROOT/scripts/lib/merge-group-diff.sh" "$mg_repo/scripts/lib/"
printf '{"name":"alpha"}\n' >"$mg_repo/plugins/alpha/.claude-plugin/plugin.json"
printf '{"name":"beta"}\n' >"$mg_repo/plugins/beta/.claude-plugin/plugin.json"
printf '# alpha\n' >"$mg_repo/plugins/alpha/skills/demo/SKILL.md"
cat >"$mg_repo/plugins/evals/skills/validate/scripts/validate-cases.py" <<'EOF'
import os, sys
with open(os.environ["GATE_LOG"], "a", encoding="utf-8") as fh:
    fh.write("eval-cases " + " ".join(sys.argv[1:]) + "\n")
EOF
cat >"$mg_repo/scripts/check-orphaned-fixtures.sh" <<'EOF'
#!/usr/bin/env bash
printf 'orphaned-fixtures %s\n' "$*" >>"${GATE_LOG:?}"
EOF
chmod +x "$mg_repo/scripts/check-orphaned-fixtures.sh"
git -C "$mg_repo" init -q -b main
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "base"
mg_base="$(git -C "$mg_repo" rev-parse HEAD)"

printf '# alpha v2\n' >"$mg_repo/plugins/alpha/skills/demo/SKILL.md"
git -C "$mg_repo" add plugins/alpha/skills/demo/SKILL.md
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "touch alpha skill only"

mg_log="$TMP_ROOT/mg-skills-fast.log"
: >"$mg_log"
out="$(GATE_LOG="$mg_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-skills-out1" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-skills-sum1.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base" \
  CHECK_SKILLS_HYGIENE_ONLY="eval-cases orphaned-fixtures" \
  bash "$mg_repo/scripts/run-check-skills-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'eval-cases plugins/alpha/evals' "$mg_log" &&
  ! grep -q 'plugins/beta/evals' "$mg_log" &&
  ! grep -q '^orphaned-fixtures' "$mg_log"; then
  ok "merge_group diff-scopes check-skills gates to touched plugin"
else
  bad "merge_group diff-scopes check-skills gates to touched plugin" "rc=$rc log=$(cat "$mg_log") out=$out"
fi

printf '\n# validator changed\n' >>"$mg_repo/plugins/evals/skills/validate/scripts/validate-cases.py"
printf '\n# fixtures changed\n' >>"$mg_repo/scripts/check-orphaned-fixtures.sh"
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "validators changed"

fb_log="$TMP_ROOT/mg-skills-fb.log"
: >"$fb_log"
out="$(GATE_LOG="$fb_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-skills-out2" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-skills-sum2.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base" \
  CHECK_SKILLS_HYGIENE_ONLY="eval-cases orphaned-fixtures" \
  bash "$mg_repo/scripts/run-check-skills-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'eval-cases plugins/alpha/evals' "$fb_log" &&
  grep -qxF 'eval-cases plugins/beta/evals' "$fb_log" &&
  grep -q '^orphaned-fixtures' "$fb_log"; then
  ok "merge_group falls back to whole-repo check-skills scan when validators change"
else
  bad "merge_group falls back to whole-repo check-skills scan when validators change" "rc=$rc log=$(cat "$fb_log") out=$out"
fi

test_harness::report
