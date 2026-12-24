#!/usr/bin/env bash
# test-scope: scripts/run-lint-repo-hygiene.sh scripts/lib/hygiene-runner.sh scripts/lib/merge-group-diff.sh scripts/aggregate-hygiene-results.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-lint-repo-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
count="$(printf '%s\n' "$gates" | grep -c '[^[:space:]]')"
if [[ "$count" -eq 41 ]]; then
  ok "--list-gates prints all 41 consolidated lint-repo hygiene gates"
else
  bad "--list-gates prints all 41 consolidated lint-repo hygiene gates" "got count=$count"
fi

if grep -qx 'adr-numbers' <<<"$gates" && grep -qx 'runner-policy' <<<"$gates" && grep -qx 'concurrency-policy' <<<"$gates" && grep -qx 'literal-ban-policy' <<<"$gates" && grep -qx 'dead-code-diff' <<<"$gates" && grep -qx 'lint-ratchets' <<<"$gates" && grep -qx 'vocabulary' <<<"$gates" && grep -qx 'test-plan-corpus' <<<"$gates" && grep -qx 'skill-prose-rules' <<<"$gates" && grep -qx 'eval-raw-transcripts' <<<"$gates" && grep -qx 'eval-upload-scan' <<<"$gates"; then
  ok "--list-gates includes both unconditional and workflow-gated checks"
else
  bad "--list-gates includes both unconditional and workflow-gated checks" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  DIFF_BASE="" LINT_REPO_HYGIENE_ONLY="reference-verify" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/reference-verify.log" ]]; then
  ok "running a single passing gate succeeds and captures its log under the gate name"
else
  bad "running a single passing gate succeeds and captures its log under the gate name" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  LINT_REPO_HYGIENE_ONLY="nonexistent-gate" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"::error title=nonexistent-gate failed::"* ]] && grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/summary.md"; then
  ok "a failing gate exits non-zero and emits per-gate annotation and job summary"
else
  bad "a failing gate exits non-zero and emits per-gate annotation and job summary" "rc=$rc out=$out"
fi

par_tmp="$TMP_ROOT/par-tmp"
par_out_dir="$TMP_ROOT/par-hygiene"
mkdir -p "$par_tmp"
: >"$TMP_ROOT/par-summary.md"
out="$(TMPDIR="$par_tmp" HYGIENE_JOBS=2 HYGIENE_OUTPUT_DIR="$par_out_dir" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/par-summary.md" GITHUB_EVENT_NAME="" DIFF_BASE="" \
  LINT_REPO_HYGIENE_ONLY="reference-verify nonexistent-gate stale-base-overlap" \
  bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
pos1="${out%%::group::reference-verify*}"
pos2="${out%%::group::nonexistent-gate*}"
pos3="${out%%::group::stale-base-overlap*}"
if [[ "$rc" -ne 0 ]] &&
  [[ -f "$par_out_dir/reference-verify.log" && -f "$par_out_dir/nonexistent-gate.log" && -f "$par_out_dir/stale-base-overlap.log" ]] &&
  [[ "${#pos1}" -lt "${#pos2}" && "${#pos2}" -lt "${#pos3}" ]] &&
  [[ "$out" == *"::error title=nonexistent-gate failed::"* ]] &&
  [[ "$out" != *"::error title=reference-verify failed::"* ]] &&
  [[ "$out" != *"::error title=stale-base-overlap failed::"* ]] &&
  grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/par-summary.md" &&
  [[ -z "$(ls -A "$par_tmp")" ]]; then
  ok "parallel execution (HYGIENE_JOBS=2) preserves declared order, log capture, exit aggregation, and temp cleanup"
else
  bad "parallel execution (HYGIENE_JOBS=2) preserves declared order, log capture, exit aggregation, and temp cleanup" "rc=$rc leftover=$(ls -A "$par_tmp") out=$out"
fi

serial_out_dir="$TMP_ROOT/serial-hygiene"
: >"$TMP_ROOT/serial-summary.md"
out="$(HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$serial_out_dir" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/serial-summary.md" GITHUB_EVENT_NAME="" DIFF_BASE="" \
  LINT_REPO_HYGIENE_ONLY="reference-verify stale-base-overlap" \
  bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$serial_out_dir/reference-verify.log" && -f "$serial_out_dir/stale-base-overlap.log" ]]; then
  ok "HYGIENE_JOBS=1 serial fallback succeeds and captures each gate log"
else
  bad "HYGIENE_JOBS=1 serial fallback succeeds and captures each gate log" "rc=$rc out=$out"
fi

errexit_ok=1
for jobs_val in 1 2; do
  errexit_dir="$TMP_ROOT/errexit-$jobs_val"
  out="$(
    HYGIENE_JOBS="$jobs_val" HYGIENE_OUTPUT_DIR="$errexit_dir" GITHUB_STEP_SUMMARY="" \
      bash -c '
        set -uo pipefail
        trap "echo caller-exit-trap-intact" EXIT
        run_one_gate() {
          case "$1" in
            fail-early)
              false
              true
              ;;
            ok-gate)
              echo "ok"
              ;;
          esac
        }
        . "$1/scripts/lib/hygiene-runner.sh"
        hygiene_runner::run "$1/scripts" fail-early ok-gate
      ' _ "$ROOT" 2>&1
  )" && rc=0 || rc=$?
  if grep -qxE 'fail-early took [0-9]+ s' <<<"$out" && grep -qxE 'ok-gate took [0-9]+ s' <<<"$out"; then
    ok "every gate's duration is printed under HYGIENE_JOBS=$jobs_val, a failing gate's included"
  else
    bad "every gate's duration is printed under HYGIENE_JOBS=$jobs_val, a failing gate's included" "$out"
  fi
  if [[ "$rc" -eq 0 || "$out" != *"::error title=fail-early failed::"* || "$out" == *"::error title=ok-gate failed::"* || "$out" != *"caller-exit-trap-intact"* ]]; then
    errexit_ok=0
    bad "multi-statement gate failing before final command fails and preserves caller EXIT trap under HYGIENE_JOBS=$jobs_val" "rc=$rc out=$out"
  fi
done
if [[ "$errexit_ok" -eq 1 ]]; then
  ok "multi-statement gate failing before final command fails and preserves caller EXIT trap under HYGIENE_JOBS=1 and HYGIENE_JOBS=2"
fi

out="$(HYGIENE_JOBS=0 LINT_REPO_HYGIENE_ONLY="reference-verify" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "invalid HYGIENE_JOBS exits 2"
else
  bad "invalid HYGIENE_JOBS exits 2" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

slow_gates_ok=1
# shellcheck source=lib/merge-group-diff.sh
. "$ROOT/scripts/lib/merge-group-diff.sh"
known_gates="$(bash "$SCRIPT" --list-gates)"
for gate in "${!MG_DIFF_PULL_REQUEST_GATE_SECONDS[@]}"; do
  grep -qxF -- "$gate" <<<"$known_gates" && ((MG_DIFF_PULL_REQUEST_GATE_SECONDS[$gate] > 2)) || slow_gates_ok=0
done
if [[ "$slow_gates_ok" -eq 1 ]]; then
  ok "every gate scoped on pull_request exists and took more than 2 seconds"
else
  bad "every gate scoped on pull_request exists and took more than 2 seconds" "$(declare -p MG_DIFF_PULL_REQUEST_GATE_SECONDS)"
fi

mg_repo="$TMP_ROOT/mg-lint-repo"
mkdir -p "$mg_repo/scripts/lib" "$mg_repo/lib" "$mg_repo/docs" "$mg_repo/plugins/demo/evals"
cp "$ROOT/scripts/run-lint-repo-hygiene.sh" "$mg_repo/scripts/"
cp "$ROOT/scripts/lib/hygiene-runner.sh" "$mg_repo/scripts/lib/"
cp "$ROOT/scripts/aggregate-hygiene-results.sh" "$mg_repo/scripts/"
cp "$ROOT/scripts/lib/hygiene-output-tail.awk" "$mg_repo/scripts/lib/"
if [[ -f "$ROOT/scripts/lib/merge-group-diff.sh" ]]; then
  cp "$ROOT/scripts/lib/merge-group-diff.sh" "$mg_repo/scripts/lib/"
fi
cat >"$mg_repo/scripts/check-eval-upload-scan.sh" <<'EOF'
#!/usr/bin/env bash
printf 'eval-upload-scan %s\n' "$*" >>"${GATE_LOG:?}"
EOF
chmod +x "$mg_repo/scripts/check-eval-upload-scan.sh"
cat >"$mg_repo/scripts/lint-ratchet.py" <<'EOF'
import os, sys
with open(os.environ["GATE_LOG"], "a", encoding="utf-8") as fh:
    fh.write("lint-ratchets " + " ".join(sys.argv[1:]) + "\n")
sys.exit(int(os.environ.get("PYRIGHT_RC", "0")))
EOF
cat >"$mg_repo/scripts/check-vocabulary.py" <<'EOF'
import os, sys
with open(os.environ["GATE_LOG"], "a", encoding="utf-8") as fh:
    fh.write("vocabulary " + " ".join(sys.argv[1:]) + "\n")
EOF
printf '{}\n' >"$mg_repo/pyrightconfig.json"
printf '{}\n' >"$mg_repo/scripts/vocabulary-senses.json"
printf 'hello\n' >"$mg_repo/docs/readme.txt"
git -C "$mg_repo" init -q -b main
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "base"
mg_base="$(git -C "$mg_repo" rev-parse HEAD)"

pyright_gate() {
  : >"$TMP_ROOT/pyright-gate.log"
  GATE_LOG="$TMP_ROOT/pyright-gate.log" HYGIENE_OUTPUT_DIR="$TMP_ROOT/pyright-gate" \
    GITHUB_STEP_SUMMARY="$TMP_ROOT/pyright-gate.md" GITHUB_EVENT_NAME=pull_request \
    LINT_REPO_HYGIENE_ONLY=lint-ratchets DIFF_BASE="$1" PYRIGHT_RC="$2" \
    bash "$mg_repo/scripts/run-lint-repo-hygiene.sh" >/dev/null 2>&1
}
if ! pyright_gate "$mg_base" 1 && grep -qxF "lint-ratchets pyright --base-ref $mg_base" "$TMP_ROOT/pyright-gate.log"; then
  ok "lint-ratchets fails when the Pyright comparison with the lane base fails"
else
  bad "lint-ratchets fails when the Pyright comparison with the lane base fails" "$(cat "$TMP_ROOT/pyright-gate.log")"
fi
if pyright_gate "" 0 && grep -qxF 'lint-ratchets pyright' "$TMP_ROOT/pyright-gate.log"; then
  ok "lint-ratchets compares with nothing when the lane has no base"
else
  bad "lint-ratchets compares with nothing when the lane has no base" "$(cat "$TMP_ROOT/pyright-gate.log")"
fi

printf 'updated text\n' >"$mg_repo/docs/readme.txt"
git -C "$mg_repo" add docs/readme.txt
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "docs txt only"

mg_log="$TMP_ROOT/mg-lint-fast.log"
: >"$mg_log"
out="$(GATE_LOG="$mg_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-lint-out1" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-lint-sum1.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base" \
  LINT_REPO_HYGIENE_ONLY="eval-upload-scan lint-ratchets vocabulary" \
  bash "$mg_repo/scripts/run-lint-repo-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] &&
  ! grep -q '^eval-upload-scan' "$mg_log" &&
  ! grep -q '^lint-ratchets' "$mg_log" &&
  grep -qxF 'vocabulary -- docs/readme.txt' "$mg_log"; then
  ok "merge_group diff-scopes lint-repo gates (skips eval-upload-scan/lint-ratchets, passes changed file to vocabulary)"
else
  bad "merge_group diff-scopes lint-repo gates (skips eval-upload-scan/lint-ratchets, passes changed file to vocabulary)" "rc=$rc log=$(cat "$mg_log") out=$out"
fi

run_mg_repo_gates() {
  local event="$1" base="$2" log="$3"
  shift 3
  : >"$log"
  out="$(GATE_LOG="$log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$log.out" GITHUB_STEP_SUMMARY="$log.md" \
    GITHUB_EVENT_NAME="$event" DIFF_BASE="$base" LINT_REPO_HYGIENE_ONLY="$*" \
    bash "$mg_repo/scripts/run-lint-repo-hygiene.sh" 2>&1)" && rc=0 || rc=$?
}

pr_log="$TMP_ROOT/mg-lint-pr.log"
run_mg_repo_gates pull_request "$mg_base" "$pr_log" eval-upload-scan vocabulary
if [[ "$rc" -eq 0 && "$(cat "$pr_log")" == 'vocabulary -- docs/readme.txt' && "$out" == *'skipping eval-upload-scan on pull_request.'* ]]; then
  ok "pull_request scopes the slow lint-repo gates to the change and names the event"
else
  bad "pull_request scopes the slow lint-repo gates to the change and names the event" "rc=$rc log=$(cat "$pr_log") out=$out"
fi

for full_run in "schedule $mg_base" "pull_request 0000000000000000000000000000000000000000"; do
  run_mg_repo_gates "${full_run% *}" "${full_run#* }" "$pr_log" eval-upload-scan lint-ratchets vocabulary
  if [[ "$rc" -eq 0 && "$(cut -d' ' -f1 "$pr_log" | tr '\n' ' ')" == 'eval-upload-scan lint-ratchets vocabulary ' ]] &&
    grep -qxF 'vocabulary ' "$pr_log"; then
    ok "every slow lint-repo gate scans the whole repository on ${full_run% *} from base ${full_run#* }"
  else
    bad "every slow lint-repo gate scans the whole repository on ${full_run% *} from base ${full_run#* }" "rc=$rc log=$(cat "$pr_log") out=$out"
  fi
done

pattern_repo="$TMP_ROOT/pattern-repo"
mkdir -p "$pattern_repo/scripts/lib"
cp "$ROOT/scripts/run-lint-repo-hygiene.sh" "$ROOT/scripts/aggregate-hygiene-results.sh" "$pattern_repo/scripts/"
cp "$ROOT/scripts/lib/hygiene-runner.sh" "$pattern_repo/scripts/lib/"
cat >"$pattern_repo/scripts/lib/merge-group-diff.sh" <<'EOF'
mg_diff::load() { :; }
mg_diff::run_gate() { printf '%s\n' "$3" >"$PATTERN_FILE"; }
EOF

gate_input_pattern() {
  local file="$TMP_ROOT/pattern"
  : >"$file"
  PATTERN_FILE="$file" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$file.out" GITHUB_STEP_SUMMARY="$file.md" \
    LINT_REPO_HYGIENE_ONLY="$1" bash "$pattern_repo/scripts/run-lint-repo-hygiene.sh" >/dev/null 2>&1
  cat "$file"
}

while read -r want gate path; do
  got=skips
  pattern="$(gate_input_pattern "$gate")"
  [[ -n "$pattern" ]] && grep -qE -- "$pattern" <<<"$path" && got=runs
  if [[ -n "$pattern" && "$got" == "$want" ]]; then
    ok "$gate $want when only $path changed"
  else
    bad "$gate $want when only $path changed" "got=$got pattern=$pattern"
  fi
done <<'EOF'
runs no-magic-ids release.mjs
runs no-magic-ids prompts/x.mjs
runs no-magic-ids new-directory/x.yml
skips no-magic-ids docs/conventions/x.md
runs convention-yaml-schema CLAUDE.md
runs convention-yaml-schema new-home/pr-pipeline.yaml
skips convention-yaml-schema docs/conventions/x.md
runs selector-live scripts/shared-copy-parts.txt
EOF

probed_paths="$TMP_ROOT/probed-paths"
: >"$probed_paths"
(
  bash() {
    [[ "$1" != scripts/affected-tests.sh || "$2" == --each-from ]] || printf '%s\n' "${!#}" >>"$probed_paths"
    return 1
  }
  export -f bash
  export probed_paths
  command bash "$ROOT/scripts/affected-tests-live.sh" >/dev/null 2>&1
)
selector_pattern="$(gate_input_pattern selector-live)"
unmatched="$(grep -vE -- "$selector_pattern" "$probed_paths")"
if [[ -n "$selector_pattern" && -z "$unmatched" ]] && grep -q '^plugins/' "$probed_paths"; then
  ok "selector-live runs when any path it probes changed ($(sort -u "$probed_paths" | wc -l | tr -d ' ') paths)"
else
  bad "selector-live runs when any path it probes changed" "paths its pattern in run-lint-repo-hygiene.sh misses: $unmatched"
fi

printf '{"updated":true}\n' >"$mg_repo/pyrightconfig.json"
printf '{"updated":true}\n' >"$mg_repo/scripts/vocabulary-senses.json"
printf 'eval\n' >"$mg_repo/plugins/demo/evals/case.json"
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "global config and eval"

fb_log="$TMP_ROOT/mg-lint-fallback.log"
: >"$fb_log"
out="$(GATE_LOG="$fb_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-lint-out2" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-lint-sum2.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base" \
  LINT_REPO_HYGIENE_ONLY="eval-upload-scan lint-ratchets vocabulary" \
  bash "$mg_repo/scripts/run-lint-repo-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -q '^eval-upload-scan' "$fb_log" &&
  grep -q '^lint-ratchets' "$fb_log" &&
  grep -qxF 'vocabulary ' "$fb_log"; then
  ok "merge_group falls back to whole-repo scan when global config or eval files change"
else
  bad "merge_group falls back to whole-repo scan when global config or eval files change" "rc=$rc log=$(cat "$fb_log") out=$out"
fi

mkdir -p "$mg_repo/plugins/rate-limits/reference"
cat >"$mg_repo/scripts/check-loop-lane-floor-drift.sh" <<'EOF'
#!/usr/bin/env bash
printf 'loop-lane-floor-drift %s\n' "$*" >>"${GATE_LOG:?}"
EOF
chmod +x "$mg_repo/scripts/check-loop-lane-floor-drift.sh"
git -C "$mg_repo" add scripts/check-loop-lane-floor-drift.sh
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "seed floor-drift stub"
mg_base2="$(git -C "$mg_repo" rev-parse HEAD)"
printf 'updated contract\n' >"$mg_repo/plugins/rate-limits/reference/reader-contract.md"
git -C "$mg_repo" add plugins/rate-limits/reference/reader-contract.md
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "edit reader-contract.md"
fd_log="$TMP_ROOT/mg-floor-drift.log"
: >"$fd_log"
out="$(GATE_LOG="$fd_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-floor-drift-out" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-floor-drift-sum.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base2" \
  LINT_REPO_HYGIENE_ONLY="loop-lane-floor-drift" \
  bash "$mg_repo/scripts/run-lint-repo-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '^loop-lane-floor-drift --check$' "$fd_log"; then
  ok "merge_group runs loop-lane-floor-drift when plugins/rate-limits/reference/reader-contract.md changes"
else
  bad "merge_group runs loop-lane-floor-drift when plugins/rate-limits/reference/reader-contract.md changes" "rc=$rc log=$(cat "$fd_log") out=$out"
fi

cat >"$mg_repo/scripts/check-line-citations.py" <<'EOF'
import os
with open(os.environ["GATE_LOG"], "a", encoding="utf-8") as fh:
    fh.write("line-citations\n")
EOF
git -C "$mg_repo" add scripts/check-line-citations.py
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "seed line-citations stub"
mg_base3="$(git -C "$mg_repo" rev-parse HEAD)"
printf 'echo updated\n' >"$mg_repo/lib/cited.sh"
git -C "$mg_repo" add lib/cited.sh
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "edit cited non-markdown target"
lc_log="$TMP_ROOT/mg-line-citations.log"
: >"$lc_log"
out="$(GATE_LOG="$lc_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-line-citations-out" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-line-citations-sum.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base3" \
  LINT_REPO_HYGIENE_ONLY="line-citations" \
  bash "$mg_repo/scripts/run-lint-repo-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'line-citations' "$lc_log"; then
  ok "merge_group runs line-citations unconditionally when only a cited non-Markdown file changes"
else
  bad "merge_group runs line-citations unconditionally when only a cited non-Markdown file changes" "rc=$rc log=$(cat "$lc_log") out=$out"
fi

test_harness::report
