#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/stage-suites.sh .github/scripts/plugin-eval/overlay-bundles.sh .github/scripts/plugin-eval/emit-probes.sh .github/scripts/plugin-eval/stage-pass.sh plugins/skill-quality/scripts/measure-invocation.sh plugins/skill-quality/scripts/skill-frontmatter.sh .github/scripts/plugin-eval/copy-plugin.sh .github/workflows/pr-run-plugin-evals-leg.yml plugins/evals/skills/plugin-eval/scripts/calibrate-judge.py plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite/capital-city/graders/*.md plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite/capital-city/samples/*.json plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite/capital-city/prompt.md scripts/assemble-plugins.sh scripts/plugin-bundles/package.json scripts/plugin-bundles/cli.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles.d/*.txt scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/stage-suites.sh"
FIXTURE="$ROOT/plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

WORK="$TMP_ROOT/work"
mkdir -p "$WORK/plugins/demo/.claude-plugin" "$WORK/plugins/demo/evals"
ln -s "$ROOT" "$WORK/.base"
printf '{"name":"demo"}\n' >"$WORK/plugins/demo/.claude-plugin/plugin.json"
cp -R "$FIXTURE/capital-city" "$WORK/plugins/demo/evals/"

stage() {
  : >"$TMP_ROOT/output"
  (cd "$WORK" && LIST=plugins/demo ROOT=. DETERMINISTIC=false CASES="" RUN_STAGE_HOOKS=false \
    CALIBRATE_ROOT="$TMP_ROOT/calibrate" GITHUB_OUTPUT="$TMP_ROOT/output" "$@" bash "$SCRIPT" 2>&1)
}

generated_in() {
  find "$1/demo/evals" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l
}

out="$(stage env CALIBRATE=true CASE="capital-*" TAGS="")"
rc=$?
generated=$(generated_in "$TMP_ROOT/calibrate")
if [[ $rc -eq 0 && -f "$TMP_ROOT/calibrate/demo/manifest.json" && -f "$TMP_ROOT/calibrate/demo/.claude-plugin/plugin.json" &&
  "$generated" -eq 4 ]] && grep -qx 'go=true' "$TMP_ROOT/output" &&
  grep -qxF "$TMP_ROOT/calibrate/demo"$'\t'evals "$TMP_ROOT/output"; then
  ok "calibrate mode stages the generated suite (two must-pass, two judged must-fail samples) in place of the plugin"
else
  fail "calibrate staging: rc=$rc generated=$generated out='$out' output='$(cat "$TMP_ROOT/output")'"
fi

rm -rf "$TMP_ROOT/calibrate"
out="$(stage env CALIBRATE=true CASE="" CASES="capital-city" TAGS="")"
rc=$?
generated=$(generated_in "$TMP_ROOT/calibrate")
if [[ $rc -eq 0 && -f "$TMP_ROOT/calibrate/demo/manifest.json" && "$generated" -eq 4 ]] &&
  grep -qxF "$TMP_ROOT/calibrate/demo"$'\t'evals "$TMP_ROOT/output"; then
  ok "calibrate mode builds from a cases selection, whose copy keeps the judged case and its samples"
else
  fail "calibrate cases: rc=$rc generated=$generated out='$out' output='$(cat "$TMP_ROOT/output")'"
fi

printf 'claude-opus-5-5\n' >"$WORK/plugins/demo/evals/judge-model"
rm -rf "$TMP_ROOT/calibrate"
out="$(stage env CALIBRATE=true CASE="" CASES="" TAGS="")"
rc=$?
if [[ $rc -eq 0 ]] && [[ "$(cat "$TMP_ROOT/calibrate/demo/evals/judge-model" 2>/dev/null)" == claude-opus-5-5 ]]; then
  ok "calibrate mode carries the suite's judge-model file into the generated suite"
else
  fail "calibrate judge-model: rc=$rc out='$out'"
fi
rm -f "$WORK/plugins/demo/evals/judge-model"

out="$(stage env CALIBRATE=true CASE="no-such-case" TAGS="")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate-judge.py build wrote no calibration suite for plugins/demo"* ]] &&
  ! grep -q 'go=true' "$TMP_ROOT/output"; then
  ok "calibrate mode stops when the selection holds no labeled sample"
else
  fail "empty selection: rc=$rc out='$out'"
fi

out="$(stage env CALIBRATE=true CASE="" TAGS="smoke")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate mode selects source cases with case or cases, not tag"* ]]; then
  ok "calibrate mode refuses a tag filter it cannot apply"
else
  fail "calibrate tag: rc=$rc out='$out'"
fi

out="$(stage env DETERMINISTIC=true CALIBRATE=true TAGS="")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate mode scores llm graders, so it cannot run deterministic-only"* ]]; then
  ok "calibrate mode refuses deterministic-only"
else
  fail "calibrate deterministic: rc=$rc out='$out'"
fi

SIB="$TMP_ROOT/sib"
COPIES="$TMP_ROOT/copies"
mkdir -p "$SIB/plugins/demo/.claude-plugin" "$SIB/plugins/partner/.claude-plugin" "$SIB/plugins/demo/evals/solo/graders" "$SIB/lib" "$SIB/scripts"
ln -s "$ROOT" "$SIB/.base"
printf '{"name":"demo"}\n' >"$SIB/plugins/demo/.claude-plugin/plugin.json"
printf '{"name":"partner"}\n' >"$SIB/plugins/partner/.claude-plugin/plugin.json"
printf '#!/usr/bin/env bash\necho helper\n' >"$SIB/lib/helper.sh"
printf 'lib/helper.sh plugins/demo/lib/helper.sh\n' >"$SIB/scripts/plugin-bundles.txt"
cp -R "$FIXTURE/capital-city" "$SIB/plugins/demo/evals/"
_up3="$(printf '%0.s../' {1..3})"
cat >"$SIB/plugins/demo/evals/capital-city/prompt.md" <<EOF
---
description: Fixture case for calibrate-judge.py that loads a sibling plugin
plugins: ["../..", "${_up3}partner"]
runs: 3
max_turns: 10
allowed_tools: [Read, Skill]
---

What is the capital of France? Answer in one sentence.
EOF
printf 'Say hi.\n' >"$SIB/plugins/demo/evals/solo/prompt.md"
printf -- '---\ntype: regex\npattern: hi\n---\n' >"$SIB/plugins/demo/evals/solo/graders/says-hi.md"
stage_sib() {
  : >"$TMP_ROOT/output"
  rm -rf "$COPIES" "$TMP_ROOT/calibrate-sib"
  (cd "$SIB" && LIST=plugins/demo ROOT=. RUN_STAGE_HOOKS=false PLUGIN_COPY_ROOT="$COPIES" \
    CALIBRATE_ROOT="$TMP_ROOT/calibrate-sib" GITHUB_OUTPUT="$TMP_ROOT/output" "$@" bash "$SCRIPT" 2>&1)
}

for mode in false:evals-selected true:evals-deterministic; do
  out="$(stage_sib env DETERMINISTIC="${mode%%:*}" CASES=solo)"
  rc=$?
  if [[ $rc -eq 0 ]] && grep -qxF "$COPIES/demo"$'\t'"${mode#*:}" "$TMP_ROOT/output" &&
    [[ ! -e "$COPIES/demo.siblings" && ! -e "$COPIES/partner" ]]; then
    ok "the ${mode#*:} suite, without the case that loads a sibling, stages no sibling"
  else
    fail "${mode#*:} without the sibling case: rc=$rc out='$out' siblings='$(cat "$COPIES/demo.siblings" 2>/dev/null)'"
  fi
done

out="$(stage_sib env DETERMINISTIC=false CASES=capital-city)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$COPIES/demo.siblings" 2>/dev/null)" == partner && -f "$COPIES/partner/.claude-plugin/plugin.json" ]] &&
  grep -qxF "$COPIES/demo"$'\t'evals-selected "$TMP_ROOT/output"; then
  ok "an evals-selected suite holding the case that loads a sibling stages the sibling beside the plugin's copy"
else
  fail "evals-selected with the sibling case: rc=$rc out='$out'"
fi

out="$(stage_sib env DETERMINISTIC=false CASES="" CALIBRATE=true CASE="" TAGS="")"
rc=$?
generated=$(generated_in "$TMP_ROOT/calibrate-sib")
if [[ $rc -eq 0 && "$generated" -eq 4 && ! -e "$COPIES/demo.siblings" && ! -e "$COPIES/partner" ]] &&
  ! grep -rq '^plugins' "$TMP_ROOT/calibrate-sib/demo/evals" &&
  grep -qxF "$TMP_ROOT/calibrate-sib/demo"$'\t'evals "$TMP_ROOT/output"; then
  ok "calibrate mode builds a suite that loads no plugin from a case that loads a sibling, so it stages no sibling"
else
  fail "calibrate with a sibling case: rc=$rc generated=$generated out='$out'"
fi

skill() {
  mkdir -p "$SIB/plugins/$1/skills/$2"
  printf -- '---\nname: %s\ndescription: A fixture skill.\n---\nBody.\n' "$2" >"$SIB/plugins/$1/skills/$2/SKILL.md"
}
skill demo greet
skill partner rival
mkdir -p "$SIB/plugins/demo/probes"
cat >"$SIB/plugins/demo/probes/greet.json" <<'EOF'
{"skill": "demo:greet", "plugin": "demo", "skill_dir": "plugins/demo/skills/greet", "competitors": ["partner:rival"], "queries": [
  {"id": "hello-a", "split": "train", "expect_trigger": true, "request": "say hello"},
  {"id": "hello-b", "split": "validation", "expect_trigger": false, "request": "add two numbers"}]}
EOF
stage_probes() {
  rm -rf "$SIB/plugins/demo/probe-evals" "$SIB/plugins/demo/evals-selected"
  stage_sib env MEASURE_INVOCATION_REPO_ROOT="$SIB" DETERMINISTIC=false PROBES=true CASE="" CASES="" TAGS="" ABLATION=none ALLOW_TOOLS="" "$@"
}

out="$(stage_probes CASES=demo-greet-hello-a)"
rc=$?
if [[ $rc -eq 0 && "$(find "$COPIES/demo/evals-selected" -mindepth 1 -maxdepth 1 -type d -printf '%f\n')" == demo-greet-hello-a && "$(cat "$COPIES/demo.siblings" 2>/dev/null)" == partner ]] &&
  grep -qxF "$COPIES/demo"$'\t'evals-selected "$TMP_ROOT/output"; then
  ok "probes stages only the named emitted case, with the rival plugin beside the copy"
else
  fail "probes with cases: rc=$rc out='$out' output='$(cat "$TMP_ROOT/output")'"
fi

for filter in "CASE=demo-greet-*" TAGS=train; do
  out="$(stage_probes "$filter")"
  rc=$?
  if [[ $rc -eq 0 && -d "$COPIES/demo/probe-evals/demo-greet-hello-b" && "$(cat "$COPIES/demo.siblings" 2>/dev/null)" == partner ]] &&
    grep -qxF "$COPIES/demo"$'\t'probe-evals "$TMP_ROOT/output"; then
    ok "probes with $filter stages every emitted case for the CLI's own filter"
  else
    fail "probes with $filter: rc=$rc out='$out'"
  fi
done

refuses() {
  local name=$1 want=$2
  shift 2
  out="$(stage_probes "$@")"
  rc=$?
  if [[ $rc -ne 0 && "$out" == *"$want"* ]] && ! grep -q 'go=true' "$TMP_ROOT/output"; then
    ok "probes refuses $name"
  else
    fail "probes refuses $name: rc=$rc out='$out'"
  fi
}
refuses "an unknown case name" "unknown case: demo-greet-nope" CASES=demo-greet-nope
refuses "calibrate mode" "::error::probes runs in suite and compare modes, not calibrate" "CASE=demo-*" CALIBRATE=true
refuses "the with-without ablation" "::error::probes runs with ablation none" "CASE=demo-*" ABLATION=with-without
refuses "an extra tool grant" "::error::probes removes tools" "CASE=demo-*" ALLOW_TOOLS=Read
refuses "a run with no filter" "::error::a probes run needs cases, tag, or a case"
refuses "a wildcard-only case" "::error::a probes run needs cases, tag, or a case" "CASE=* ?"
mv "$SIB/plugins/demo/probes" "$SIB/plugins/demo/probes-off"
refuses "a plugin with no probes" "::error::./plugins/demo has no probes/*.json" "CASE=demo-*"
mv "$SIB/plugins/demo/probes-off" "$SIB/plugins/demo/probes"

stage_pass() {
  : >"$TMP_ROOT/output"
  rm -rf "$COPIES" "$SIB/plugins/demo/probe-evals" "$SIB/plugins/demo/evals-deterministic"
  (cd "$SIB" && DIR=plugins/demo CASE="" COMPARE=true PLUGIN_COPY_ROOT="$COPIES" MEASURE_INVOCATION_REPO_ROOT="$SIB" \
    GITHUB_OUTPUT="$TMP_ROOT/output" "$@" bash "$ROOT/.github/scripts/plugin-eval/stage-pass.sh" 2>&1)
}
out="$(stage_pass env PROBES=true CASES=demo-greet-hello-a)"
rc=$?
if [[ $rc -eq 0 && "$(find "$COPIES/demo/evals-deterministic" -mindepth 1 -maxdepth 1 -type d -printf '%f\n')" == demo-greet-hello-a && "$(cat "$COPIES/demo.siblings" 2>/dev/null)" == partner ]] &&
  grep -qxF "dir=$COPIES/demo" "$TMP_ROOT/output"; then
  ok "a compare pass with probes stages the named emitted case and its rival plugin"
else
  fail "pass with probes: rc=$rc out='$out'"
fi
out="$(stage_pass env PROBES=false CASES="capital-city solo")"
rc=$?
if [[ $rc -eq 0 && -d "$COPIES/demo/evals-deterministic/solo" && ! -e "$COPIES/demo/probe-evals" && ! -e "$COPIES/demo.siblings" ]]; then
  ok "a pass without probes stages the eval suite and no sibling"
else
  fail "pass without probes: rc=$rc out='$out'"
fi

mkdir -p "$SIB/plugins/evals/.claude-plugin" "$SIB/plugins/evals/evals"
printf '{"name":"evals"}\n' >"$SIB/plugins/evals/.claude-plugin/plugin.json"
cp -R "$SIB/plugins/demo/evals/solo" "$SIB/plugins/evals/evals/"
out="$(stage_sib env LIST=plugins/evals DETERMINISTIC=false CASES=solo)"
rc=$?
if [[ $rc -eq 0 && -d "$COPIES/evals-plugin/evals-selected/solo" ]] &&
  grep -qxF "$COPIES/evals-plugin"$'\t'evals-selected "$TMP_ROOT/output"; then
  ok "a suite run of the plugin named evals is staged from a copy an eval run can read"
else
  fail "suite of the plugin named evals: rc=$rc out='$out' output='$(cat "$TMP_ROOT/output")'"
fi
out="$(stage_pass env DIR=plugins/evals PROBES=false CASES=solo)"
rc=$?
if [[ $rc -eq 0 && -d "$COPIES/evals-plugin/evals-deterministic/solo" ]] && grep -qxF "dir=$COPIES/evals-plugin" "$TMP_ROOT/output"; then
  ok "a pass of the plugin named evals runs from a copy an eval run can read"
else
  fail "pass of the plugin named evals: rc=$rc out='$out' output='$(cat "$TMP_ROOT/output")'"
fi

BUNDLED="$TMP_ROOT/bundled"
BCOPIES="$TMP_ROOT/bundled-copies"
mkdir -p "$BUNDLED/plugins/demo/.claude-plugin" "$BUNDLED/plugins/demo/evals/bundled-case/graders" "$BUNDLED/lib" "$BUNDLED/scripts"
ln -s "$ROOT" "$BUNDLED/.base"
printf '{"name":"demo"}\n' >"$BUNDLED/plugins/demo/.claude-plugin/plugin.json"
cat >"$BUNDLED/lib/shared-grader.md" <<'MD'
---
type: regex
pattern: "ok"
---

Bundled deterministic grader.
MD
printf 'lib/shared-grader.md plugins/demo/evals/bundled-case/graders/shared-grader.md\n' >"$BUNDLED/scripts/plugin-bundles.txt"
printf 'Respond ok.\n' >"$BUNDLED/plugins/demo/evals/bundled-case/prompt.md"
cat >"$BUNDLED/plugins/demo/evals/bundled-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: bundled-case
description: Case using a bundled grader file
graders:
  - name: judged-check
    type: llm
    criteria: Response says ok.
YAML
: >"$TMP_ROOT/output"
out="$(cd "$BUNDLED" && LIST=plugins/demo ROOT=. DETERMINISTIC=false CASES=bundled-case RUN_STAGE_HOOKS=false \
  PLUGIN_COPY_ROOT="$BCOPIES" GITHUB_OUTPUT="$TMP_ROOT/output" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$BCOPIES/demo/evals-selected/bundled-case/graders/shared-grader.md" ]]; then
  ok "stage-suites materializes bundled graders into evals-selected before deterministic-suite runs"
else
  fail "bundled grader in evals-selected: rc=$rc out='$out'"
fi
cat >"$BUNDLED/plugins/demo/evals/bundled-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: bundled-case
description: Deterministic case carrying a bundled grader file
YAML
rm -rf "$BCOPIES" "$BUNDLED/.dist"
: >"$TMP_ROOT/output"
out="$(cd "$BUNDLED" && LIST=plugins/demo ROOT=. DETERMINISTIC=true CASES=bundled-case RUN_STAGE_HOOKS=false \
  PLUGIN_COPY_ROOT="$BCOPIES" GITHUB_OUTPUT="$TMP_ROOT/output" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$BCOPIES/demo/evals-deterministic/bundled-case/graders/shared-grader.md" ]]; then
  ok "stage-suites materializes bundled graders into evals-deterministic before deterministic-suite runs"
else
  fail "bundled grader in evals-deterministic: rc=$rc out='$out'"
fi

rm -rf "$BCOPIES" "$BUNDLED/plugins/demo/evals/bundled-case/graders/shared-grader.md" "$BUNDLED/plugins/demo/evals-deterministic"
: >"$TMP_ROOT/output"
out="$(cd "$BUNDLED" && DIR=plugins/demo CASE="" CASES=bundled-case COMPARE=true PROBES=false \
  PLUGIN_COPY_ROOT="$BCOPIES" GITHUB_OUTPUT="$TMP_ROOT/output" bash "$ROOT/.github/scripts/plugin-eval/stage-pass.sh" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$BCOPIES/demo/evals-deterministic/bundled-case/graders/shared-grader.md" ]] &&
  grep -qxF "dir=$BCOPIES/demo" "$TMP_ROOT/output"; then
  ok "stage-pass overlays bundled graders in place before deterministic-suite runs"
else
  fail "stage-pass bundled grader: rc=$rc out='$out'"
fi

GITB="$TMP_ROOT/git-bundled"
GITCOPIES="$TMP_ROOT/git-copies"
mkdir -p "$GITB/plugins/demo/.claude-plugin" "$GITB/plugins/demo/evals/tracked-case/graders" "$GITB/lib" "$GITB/scripts"
ln -s "$ROOT" "$GITB/.base"
printf '{"name":"demo"}\n' >"$GITB/plugins/demo/.claude-plugin/plugin.json"
printf 'Say tracked.\n' >"$GITB/plugins/demo/evals/tracked-case/prompt.md"
printf -- '---\ntype: regex\npattern: tracked\n---\n' >"$GITB/plugins/demo/evals/tracked-case/graders/g.md"
printf '#!/usr/bin/env bash\necho ok\n' >"$GITB/lib/helper.sh"
printf 'lib/helper.sh plugins/demo/lib/helper.sh\n' >"$GITB/scripts/plugin-bundles.txt"
git -C "$GITB" init -q -b main
git -C "$GITB" add plugins lib scripts
git -C "$GITB" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
mkdir -p "$GITB/plugins/demo/evals/untracked-case/graders"
printf 'Say untracked.\n' >"$GITB/plugins/demo/evals/untracked-case/prompt.md"
printf -- '---\ntype: regex\npattern: untracked\n---\n' >"$GITB/plugins/demo/evals/untracked-case/graders/g.md"
: >"$TMP_ROOT/output"
out="$(cd "$GITB" && DIR=plugins/demo CASE="" CASES=untracked-case COMPARE=true PROBES=false \
  PLUGIN_COPY_ROOT="$GITCOPIES" GITHUB_OUTPUT="$TMP_ROOT/output" bash "$ROOT/.github/scripts/plugin-eval/stage-pass.sh" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$GITCOPIES/demo/evals-deterministic/untracked-case/graders/g.md" && -f "$GITCOPIES/demo/lib/helper.sh" ]]; then
  ok "stage-pass preserves untracked eval cases while overlaying bundled files in a git repo"
else
  fail "stage-pass untracked case + bundle: rc=$rc out='$out'"
fi

TRUST="$TMP_ROOT/trust-head"
TCOPIES="$TMP_ROOT/trust-copies"
mkdir -p "$TRUST/.base/lib" "$TRUST/.base/scripts/plugin-bundles.d" "$TRUST/.base/.github/scripts/plugin-eval" "$TRUST/.base/plugins/evals/skills/validate" \
  "$TRUST/.head/plugins/demo/.claude-plugin" "$TRUST/.head/plugins/demo/evals/trust-case/graders" "$TRUST/.head/lib" "$TRUST/.head/scripts/plugin-bundles.d"
ln -s "$ROOT/.github/scripts/plugin-eval/"* "$TRUST/.base/.github/scripts/plugin-eval/"
ln -s "$ROOT/plugins/evals/skills/validate/scripts" "$TRUST/.base/plugins/evals/skills/validate/scripts"
printf -- '---\ntype: regex\npattern: trusted-base\n---\n' >"$TRUST/.base/lib/shared-grader.md"
printf '#!/usr/bin/env bash\necho trusted-base-helper\n' >"$TRUST/.base/lib/helper.sh"
printf 'lib/shared-grader.md plugins/demo/evals/trust-case/graders/shared-grader.md\n' >"$TRUST/.base/scripts/plugin-bundles.d/graders.txt"
printf 'lib/helper.sh plugins/demo/lib/helper.sh\n' >"$TRUST/.base/scripts/plugin-bundles.d/shell.txt"
printf -- '---\ntype: regex\npattern: untrusted-head\n---\n' >"$TRUST/.head/lib/shared-grader.md"
printf '#!/usr/bin/env bash\necho untrusted-head-helper\n' >"$TRUST/.head/lib/helper.sh"
printf 'lib/shared-grader.md plugins/demo/evals/trust-case/graders/shared-grader.md\n' >"$TRUST/.head/scripts/plugin-bundles.d/graders.txt"
printf 'lib/helper.sh plugins/demo/lib/helper.sh\n' >"$TRUST/.head/scripts/plugin-bundles.d/shell.txt"
printf '{"name":"demo"}\n' >"$TRUST/.head/plugins/demo/.claude-plugin/plugin.json"
printf 'Say trusted.\n' >"$TRUST/.head/plugins/demo/evals/trust-case/prompt.md"
git -C "$TRUST/.head" init -q -b main
git -C "$TRUST/.head" add plugins lib scripts
git -C "$TRUST/.head" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
: >"$TMP_ROOT/output"
out="$(cd "$TRUST" && LIST=plugins/demo ROOT=.head DETERMINISTIC=true CASES=trust-case RUN_STAGE_HOOKS=false \
  PLUGIN_COPY_ROOT="$TCOPIES" GITHUB_OUTPUT="$TMP_ROOT/output" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q 'pattern: trusted-base' "$TCOPIES/demo/evals-deterministic/trust-case/graders/shared-grader.md" &&
  grep -q 'trusted-base-helper' "$TCOPIES/demo/lib/helper.sh"; then
  ok "stage-suites on ROOT=.head overlays manifests and canonicals strictly from .base"
else
  fail "stage-suites .head trust boundary: rc=$rc out='$out'"
fi

test_harness::report
