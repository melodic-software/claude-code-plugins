#!/usr/bin/env bash
# test-scope: .github/workflows/pr-test-platforms.yml scripts/test-windows-inert-paths.txt
# test-scope: scripts/suite-seconds.txt scripts/run-plugin-tests-serial.txt plugins/planning/shared/tests/ui-[a-z].test.sh plugins/planning/shared/tests/ui-parts.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*)
    printf 'SKIP: on Windows every case is left to CI: the planner runs only in the ubuntu plan job of pr-test-platforms.yml, and its about 60 planner runs take 90 s or more under Git Bash against a 30 s share; Linux CI covers them (no coverage here, not a pass)\n'
    test_harness::report
    exit
    ;;
  *) ;;
esac

repo="" scratch=""
fixture_tree::build repo --sut plan-test-lanes.sh --sut affected-tests.sh --sut run-plugin-tests.sh \
  --git --label plan-test-lanes || exit 1
fixture_tree::build scratch --label plan-test-lanes-err || exit 1
ERR="$scratch/plan.err"

cp "$REPO_ROOT/scripts/affected-tests-no-suite.txt" "$REPO_ROOT/scripts/node-subprojects.txt" "$repo/scripts/"
: >"$repo/scripts/run-plugin-tests-serial.txt"
printf '%s\n' plugins/knowledge/vendor/repo-analysis .github/actions/request-lane-token .github/actions/setup-runner-isolation \
  .github/actions/log-api-budget .github/scripts/lib .github/scripts/pr-merge .github/scripts/upstream-apply-changelog \
  scripts/lane-transcripts >"$repo/scripts/outside-node-packages.txt"
printf 'plugins/fx/evals/fixtures/\n' >"$repo/scripts/outside-node-exclusions.txt"

mk() {
  local dir="${1%/*}"
  [[ "$dir" == "$1" || -d "$repo/$dir" ]] || mkdir -p "$repo/$dir"
  printf '%s\n' "${2:-# $1}" >"$repo/$1"
}
mk lib/widget.sh "widget() { :; }"
mk scripts/sync-widget.sh "[ \"\$1\" = --print-manifest ] && printf 'src\\tlib/widget.sh\\n'"
for s in a b c d e f g h; do
  mk "plugins/$s/$s.sh" "echo $s"
  mk "plugins/$s/$s.test.sh" "bash \"\$(dirname \"\$0\")/$s.sh\""
done
mk plugins/a/a.css "p {}"
printf 'cat a.css\n' >>"$repo/plugins/a/a.test.sh"
printf 'plugins/a/*.css # a stylesheet no Windows step reads\n' >"$repo/scripts/test-windows-inert-paths.txt"
mk plugins/animation/anim.sh
mk plugins/animation/anim.test.sh
mk plugins/speech/sp.sh
mk plugins/speech/sp.test.sh
mk plugins/harness-ops/skills/inventory/inv.sh
mk plugins/harness-ops/skills/inventory/inv.test.sh
mk plugins/p/p.py "VALUE = 1"
mk plugins/p/test_p.py "from p import VALUE"
mk plugins/q/test_q.py "assert True"
mk plugins/fx/evals/fixtures/test_fx.py "assert True"
mk plugins/fx/evals/fixtures/fx.test.js "// fixture"
mk lib/w.mjs "export const w = 1;"
mk lib/w.test.mjs "import { w } from './w.mjs';"
mk lib/w.test.sh "node w.test.mjs"
mk plugins/knowledge/vendor/repo-analysis/index.js "module.exports = 1;"
mk plugins/knowledge/vendor/repo-analysis/index.test.js "require('./index.js');"
mk plugins/knowledge/vendor/repo-analysis/package.json '{"scripts":{"test":"node --test"}}'
mk plugins/knowledge/skills/video-digest/extraction/package.json \
  "{\"dependencies\":{\"@melodic-software/repo-analysis\":\"file:$(printf '%0.s../' {1..3})vendor/repo-analysis\"}}"
mk plugins/orphan/o.js "module.exports = 1;"
mk plugins/orphan/o.test.js "require('./o.js');"
mk plugins/ps/x.ps1 "function X {}"
mk plugins/ps/x.Tests.ps1 ". \$PSScriptRoot/x.ps1"
mk plugins/z/data.cfg "k=v"
mk plugins/z/z.sh "echo z"
mk .github/actions/run-platform-lane/action.yml "name: Run Platform Lane"
mk .github/actions/other/action.yml "name: other"
mk docs/conventions/pr-pipeline/pr-pipeline.schema.json "{}"
mk .python-version 3.14
mk pyproject.toml "[project]"
mk .node-version 24
mk .npmrc "ignore-scripts=true"
mk .github/workflows/pr-require-checks.yml "name: ci"
mk .github/workflows/pr-test-platforms.yml "name: test-windows"
printf '%s\n' "# seconds" \
  "plugins/a/a.test.sh 100" "plugins/b/b.test.sh 30" "plugins/c/c.test.sh 90" "plugins/d/d.test.sh 60" \
  "plugins/e/e.test.sh 50" "plugins/f/f.test.sh 40" "plugins/g/g.test.sh 20" "plugins/h/h.test.sh 10" \
  "plugins/p/test_p.py 200" "plugins/q/test_q.py 100" \
  "plugins/animation/anim.test.sh 5" "plugins/speech/sp.test.sh 5" \
  "plugins/harness-ops/skills/inventory/inv.test.sh 5" >"$repo/scripts/suite-seconds.txt"
printf '%s\n' "# job key [pattern...]" \
  "win-a plugins/a/a.test.sh" \
  "win-b plugins/ps/run.ps1 plugins/ps/*.Tests.ps1" \
  "win-b plugins/b/b.test.sh" >"$repo/scripts/test-windows-plan.txt"
git_test_config "$repo" add -A >/dev/null
git_test_config "$repo" commit -qm base >/dev/null

cp "$repo/scripts/suite-seconds.txt" "$scratch/suite-seconds.txt"
restore_seconds() { cp "$scratch/suite-seconds.txt" "$repo/scripts/suite-seconds.txt"; }

OUT="" RC=0
plan() {
  OUT="$(cd "$repo" && bash scripts/plan-test-lanes.sh "$@" 2>"$ERR")" && RC=0 || RC=$?
}
key() { sed -n "s/^$1=//p" <<<"$OUT"; }
suites() { key "$1_plan" | jq -r '.[][]' | tr -d '\r' | LC_ALL=C sort; }
check() {
  if [[ "$2" -eq 0 ]]; then ok "$1"; else fail "$1 (rc=$RC) $(cat "$ERR") $OUT"; fi
}
is() { [[ "$1" == "$2" ]]; }
same() { [[ -n "$1" && "$1" == "$2" ]]; }

plan -- plugins/a/a.sh plugins/b/b.sh
is "$(suites bash | tr '\n' ' ')" "plugins/a/a.test.sh plugins/b/b.test.sh " &&
  is "$(key python)" false && is "$(key node)" false
check "two shell changes plan their two siblings" $?

is "$(key bash_plan)" '{"a-b":["plugins/a/a.test.sh","plugins/b/b.test.sh"]}'
check "the fewest partitions that keep the budget's critical path are the plan" $?

is "$(key windows_jobs)" '["win-a","win-b"]' && is "$(key windows_steps)" '["plugins/a/a.test.sh","plugins/b/b.test.sh"]'
check "test-windows runs the steps whose suites the change selects, and their jobs" $?

plan -- plugins/a/a.sh plugins/b/b.sh plugins/c/c.sh plugins/d/d.sh plugins/e/e.sh plugins/f/f.sh plugins/g/g.sh plugins/h/h.sh
is "$(key bash_partitions | jq 'length')" 2 && is "$(suites bash | wc -l | tr -d ' ')" 8 &&
  is "$(key bash_plan | jq -r '[.[][]] | length' | tr -d '\r')" 8 &&
  is "$(key bash_plan | jq -r '[.[][]] | unique | length' | tr -d '\r')" 8
check "400 suite-seconds the budget puts on 4 partitions (critical path 100 s) fit 2, each suite once" $?

grep -qE 'bash: 8 suite\(s\), 400 suite-seconds, 2 partition\(s\): [a-z][a-z0-9-]*=200s/4 [a-z][a-z0-9-]*=200s/4' "$ERR"
check "exact makespan simulation balances 400 suite-seconds evenly across 2 semantic partitions" $?

plan -- plugins/a/a.sh plugins/d/d.sh plugins/f/f.sh plugins/g/g.sh plugins/h/h.sh
is "$(key bash_plan)" '{"a":["plugins/a/a.test.sh","plugins/d/d.test.sh","plugins/f/f.test.sh","plugins/g/g.test.sh","plugins/h/h.test.sh"]}'
check "a short suite rides on the longest suite's partition when that partition still ends with it" $?

printf '%s\n' "plugins/a/a.test.sh 5" "plugins/b/b.test.sh 40" "plugins/c/c.test.sh 10" "plugins/d/d.test.sh 10" \
  "plugins/e/e.test.sh 20" "plugins/f/f.test.sh 10" "plugins/g/g.test.sh 180" "plugins/h/h.test.sh 30" \
  "plugins/animation/anim.test.sh 90" "plugins/speech/sp.test.sh 30" \
  "plugins/harness-ops/skills/inventory/inv.test.sh 10" >"$repo/scripts/suite-seconds.txt"
plan -- plugins/{a/a,b/b,c/c,d/d,e/e,f/f,g/g,h/h,animation/anim,speech/sp,harness-ops/skills/inventory/inv}.test.sh
restore_seconds
is "$(key bash_partitions | jq 'length')" 2 && is "$(suites bash | wc -l | tr -d ' ')" 11
check "the plan takes the shortest critical path of any partition count, though the budget's count ends later" $?

ui_dir=plugins/planning/shared/tests
browser=("$ui_dir"/ui-{a,b,c,d,e,f}.test.sh)
for suite in "${browser[@]}"; do
  mk "$suite" "true"
  printf '%s 40\n' "$suite" >>"$repo/scripts/suite-seconds.txt"
done
printf '%s\n' "${browser[@]}" >"$repo/scripts/run-plugin-tests-serial.txt"
plan -- "${browser[@]}" plugins/animation/anim.test.sh plugins/harness-ops/skills/inventory/inv.test.sh
is "$(key bash_plan | jq '[.[] | map(select(contains("/ui-"))) | length] | max')" 1 && is "$(suites bash | wc -l | tr -d ' ')" 8
check "two small families share a partition when that leaves each long browser suite one of its own" $?

cp "$REPO_ROOT/scripts/"{suite-seconds,run-plugin-tests-serial}.txt "$repo/scripts/" || exit 1
cp "$REPO_ROOT/$ui_dir/ui-parts.txt" "$REPO_ROOT/$ui_dir"/ui-[a-z].test.sh "$repo/$ui_dir/" || exit 1
plan -- "$ui_dir/ui-parts.txt"
is "$RC" 0 && is "$(suites bash)" "$(printf '%s\n' "${browser[@]}")" &&
  is "$(key bash_plan | jq 'map(length) | max')" 1 &&
  is "$(key bash_needs | jq 'all(.[]; . == "browser")')" true
check "changing ui-parts.txt gives each shipped UI part its own Chromium partition" $?
rm -rf "${repo:?}/plugins/planning"
: >"$repo/scripts/run-plugin-tests-serial.txt"
restore_seconds

many=()
for i in $(seq -w 1 79); do
  mk "plugins/n/n$i.test.sh" "true"
  printf 'plugins/n/n%s.test.sh 40\n' "$i" >>"$repo/scripts/suite-seconds.txt"
  many+=("plugins/n/n$i.test.sh")
done
plan -- plugins/a/a.test.sh "${many[@]}"
rm -rf "${repo:?}/plugins/n"
restore_seconds
p80_count="$(key bash_partitions | jq 'length')"
p80_max="$(awk '/^bash: 80 suite\(s\), 3260 suite-seconds,/ { max = 0; for (i = 1; i <= NF; i++) if ($i ~ /=[0-9]+s\/[0-9]+$/) { s = $i; sub(/^.*=/, "", s); sub(/s\/.*$/, "", s); if (s + 0 > max) max = s + 0 } print max }' "$ERR")"
p80_a_part="$(key bash_plan | jq -r 'to_entries[] | select(.value | index("plugins/a/a.test.sh")) | .key')"
p80_a_load="$(awk -v p="$p80_a_part" '/^bash: 80 suite\(s\), 3260 suite-seconds,/ { for (i = 1; i <= NF; i++) if (index($i, p "=") == 1) { s = $i; sub(/^.*=/, "", s); sub(/s\/.*$/, "", s); print s } }' "$ERR")"
p80_a_makespan="$(key bash_plan | jq -r --arg p "$p80_a_part" '.[$p][]' | awk '
  { d[++n] = ($0 == "plugins/a/a.test.sh") ? 100 : 40 }
  END {
    for (i = 1; i <= n; i++) for (j = i + 1; j <= n; j++) if (d[j] > d[i]) { t = d[i]; d[i] = d[j]; d[j] = t }
    w[0] = 0; w[1] = 0; w[2] = 0
    for (i = 1; i <= n; i++) {
      b = 0; for (k = 1; k < 3; k++) if (w[k] < w[b]) b = k
      w[b] += d[i]
    }
    mx = w[0]; for (k = 1; k < 3; k++) if (w[k] > mx) mx = w[k]
    print mx
  }
')"
grep -qE 'bash: 80 suite\(s\), 3260 suite-seconds, 10 partition\(s\):' "$ERR" &&
  ((p80_count == 10)) &&
  ((p80_max > 0 && p80_max <= 360)) &&
  ((p80_a_load > 0 && p80_a_load <= 340)) &&
  ((p80_a_makespan >= 100 && p80_a_makespan <= 120))
check "exact makespan simulator packs 80 suites (3260 suite-seconds) across 10 partitions with longest-suite makespan near 100s (count=$p80_count max=${p80_max}s a=${p80_a_load}s makespan=${p80_a_makespan}s)" $?

plan -- plugins/a/a.sh plugins/g/g.sh
before="$(key bash_partitions | jq 'length')"
printf 'plugins/g/g.test.sh\n' >"$repo/scripts/run-plugin-tests-serial.txt"
plan -- plugins/a/a.sh plugins/g/g.sh
: >"$repo/scripts/run-plugin-tests-serial.txt"
is "$before" 1 && is "$(key bash_partitions | jq 'length')" 2
check "a suite that runs alone weighs three times its seconds: 100 + 3 x 20 needs a second partition" $?

printf 'plugins/g/g.test.sh\n' >"$repo/scripts/run-plugin-tests-serial.txt"
plan -- plugins/d/d.sh plugins/e/e.sh plugins/g/g.sh plugins/h/h.sh
: >"$repo/scripts/run-plugin-tests-serial.txt"
is "$(key bash_partitions | jq 'length')" 2 &&
  is "$(key bash_plan | jq -r '[.[][]] | length')" 4
check "a partition's serial suites run before its longest suite can start, so they add to its weight" $?

plan -- plugins/animation/anim.sh plugins/harness-ops/skills/inventory/inv.sh plugins/a/a.sh plugins/c/c.sh
is "$(key bash_needs | jq -c 'to_entries | map(.value) | sort')" '["","animation duckdb"]'
check "a partition's needs name the optional toolchains of its own suites only" $?

awk '$1 ~ /inv[.]test[.]sh$/ { $2 = 95 } $1 ~ /anim[.]test[.]sh$/ { $2 = 10 } 1' "$scratch/suite-seconds.txt" >"$repo/scripts/suite-seconds.txt"
plan -- plugins/a/a.sh plugins/c/c.sh plugins/animation/anim.sh plugins/harness-ops/skills/inventory/inv.sh
restore_seconds
is "$(key bash_partitions | jq 'length')" 3 &&
  is "$(key bash_needs | jq -c 'to_entries | map(.value) | sort')" '["","animation","duckdb"]'
check "a toolchain adds 5 s to its partition and keeps optional toolchains isolated from pure base" $?

plan -- plugins/speech/sp.sh
is "$(key bash_needs)" '{"media-and-video":"animation"}'
check "a speech suite gets the animation wheels, where its numpy comes from" $?

mk plugins/testing/skills/check-visual-parity/scripts/vc.sh
mk plugins/testing/skills/check-visual-parity/scripts/vc.test.sh
plan -- plugins/testing/skills/check-visual-parity/scripts/vc.sh
is "$(key bash_needs)" '{"testing-visual":"visualcheck"}'
check "a check-visual-parity suite gets the visual-compare packages" $?
rm -rf "$repo/plugins/testing"

planning_browser_case() {
  local suite
  for suite in "${@:2}"; do
    mk "$suite"
    plan -- "$suite"
    is "$(key bash_needs)" '{"planning-browser":"browser"}'
    check "the shared-page $1 suite ${suite##*/} gets Chromium on its planning-browser partition" $?
  done
}
planning_browser_case UI "${browser[@]}"
mk plugins/planning/shared/tests/ui-require-browser.test.sh
plan -- plugins/planning/shared/tests/ui-require-browser.test.sh
is "$(key bash_needs)" '{"planning":""}'
check "the UI runner's own suite, which runs stubs, gets no Chromium" $?
planning_browser_case alignment plugins/planning/shared/tests/align-{a,b,c,d,e}.test.sh
rm -rf "$repo/plugins/planning"

for plugin in guardrails code-tidying; do
  mk "plugins/$plugin/git-hooks/lefthook-remote.test.sh"
  plan -- "plugins/$plugin/git-hooks/lefthook-remote.test.sh"
  is "$(key bash_needs)" '{"hooks-and-formatters":"lefthook"}'
  check "the $plugin remote's end-to-end suite gets lefthook on its hooks-and-formatters partition" $?
  rm -rf "$repo/plugins/$plugin"
done

mk scripts/lefthook-config.test.sh
plan -- scripts/lefthook-config.test.sh
is "$(key bash_needs)" '{"hooks-and-formatters":"lefthook"}'
check "the root lefthook.yml suite gets lefthook on its hooks-and-formatters partition" $?
rm -f "$repo/scripts/lefthook-config.test.sh"

mk plugins/playwright/skills/demo-video/requirements.txt "numpy==2.5.4"
mk plugins/playwright/skills/demo-video/scripts/demo-video.test.sh \
  "# test-scope: plugins/playwright/skills/demo-video/scripts/* plugins/playwright/skills/demo-video/requirements.txt"
plan -- plugins/playwright/skills/demo-video/requirements.txt
is "$(key bash_plan)" '{"media-and-video":["plugins/playwright/skills/demo-video/scripts/demo-video.test.sh"]}' &&
  is "$(key bash_needs)" '{"media-and-video":"animation demovideo mediarender"}'
check "a demo-video requirements change puts the demovideo toolchain in its media-and-video partition needs" $?
rm -rf "$repo/plugins/playwright"

mk plugins/locks/locks.test.sh "# test-scope: .github/requirements-ci.txt .github/requirements-relock.txt plugins/animation/requirements.txt plugins/playwright/skills/demo-video/requirements.txt lib/media-render/requirements.txt"
for lock in .github/requirements-ci.txt plugins/animation/requirements.txt \
  plugins/playwright/skills/demo-video/requirements.txt lib/media-render/requirements.txt; do
  mk "$lock" "numpy==2.5.4"
  plan -- "$lock" plugins/c/c.sh plugins/a/a.sh
  is "$(key bash_needs | jq -r '[.[]] | map(select(. == "animation demovideo mediarender")) | length' | tr -d '\r')" 1 &&
    is "$(key bash_needs | jq -r '[.[]] | map(select(test("demovideo"))) | length' | tr -d '\r')" 1
  check "a change to $lock installs every co-installed lock together on one partition only" $?
done
mk .github/requirements-relock.txt "numpy==2.5.4"
plan -- .github/requirements-relock.txt
is "$(key bash_needs)" '{"locks":""}'
check "a change to a lock the test-bash step never installs brings no lock toolchain" $?
rm -rf "$repo/plugins/locks" "$repo/plugins/animation/requirements.txt" "$repo/plugins/playwright" "$repo/lib/media-render" \
  "$repo/.github/requirements-ci.txt" "$repo/.github/requirements-relock.txt"

mk lib/media-render/media-render.test.sh "# test-scope: lib/media-render/*"
mk plugins/explainer-video/scripts/explainer-video.test.sh "# test-scope: plugins/explainer-video/scripts/*"
plan -- lib/media-render/media_encode.py plugins/explainer-video/scripts/stills.py
is "$(key bash_needs)" '{"media-and-video":"mediarender"}'
check "the media-render and explainer-video suites get the mediarender toolchain" $?
rm -rf "$repo/lib/media-render" "$repo/plugins/explainer-video"

plan -- plugins/p/p.py
is "$(suites python)" "plugins/p/test_p.py" && is "$(key bash)" false && is "$(key python_partitions)" '["p"]'
check "a Python change plans its test module on test-python, and test-bash has no work" $?

plan --trace-legs 2 -- plugins/p/p.py
is "$(key bash)" true && is "$(key bash_partitions)" '["trace-1","trace-2"]' && is "$(key bash_plan)" '{"trace-1":[],"trace-2":[]}' &&
  is "$(key bash_needs)" '{"trace-1":"","trace-2":""}' && is "$(suites python)" "plugins/p/test_p.py"
check "two selection-trace shards give a change with no shell suite two empty trace partitions" $?

plan --trace-legs 3 -- plugins/a/a.sh plugins/b/b.sh
is "$(key bash_partitions)" '["a-b","trace-1","trace-2"]' && is "$(key bash_plan)" '{"a-b":["plugins/a/a.test.sh","plugins/b/b.test.sh"],"trace-1":[],"trace-2":[]}'
check "three trace shards pad a one-partition plan to three partitions and leave its suites on the semantic partition" $?

plan --trace-legs 1 -- plugins/a/a.sh plugins/b/b.sh plugins/c/c.sh plugins/d/d.sh plugins/e/e.sh plugins/f/f.sh plugins/g/g.sh plugins/h/h.sh
is "$(key bash_partitions | jq 'length')" 2 && is "$(suites bash | wc -l | tr -d ' ')" 8
check "fewer trace shards than planned partitions leave the plan as it was" $?

plan --trace-legs x -- plugins/a/a.sh
is "$RC" 2
check "a --trace-legs that is not a count is a usage error" $?

plan -- .python-version
is "$(suites python | tr '\n' ' ')" "plugins/p/test_p.py plugins/q/test_q.py " && is "$(key python_partitions)" '["p-q"]'
check "a Python pin runs every Python suite but the eval fixtures, fitting 300 suite-seconds on 1 partition with 3 workers" $?
is "$(key windows_jobs)" '["win-a","win-b"]'
check "the Python version pin runs every Windows step, whose jobs set up Python from it" $?
plan -- pyproject.toml
is "$(key windows_jobs)" '[]' && is "$(key python)" true
check "another Python pin runs the Python suites but no Windows step" $?
plan -- plugins/animation/requirements.txt
is "$(suites python | tr '\n' ' ')" "plugins/p/test_p.py plugins/q/test_q.py "
check "the animation lock test-python installs is a Python pin" $?

mk plugins/u/test_u.py "assert True"
plan -- plugins/p/p.py plugins/q/test_q.py plugins/u/test_u.py
grep -q 'python: 3 suite(s), 450 suite-seconds, 1 partition(s)' "$ERR"
check "an unlisted Python suite counts the mean of the listed ones, so 200 + 100 + 150 fit 1 partition with 3 workers" $?

for i in $(seq 1 20); do printf 'plugins/one/test_one%s.py 1\n' "$i"; done >>"$repo/scripts/suite-seconds.txt"
plan -- plugins/u/test_u.py
grep -q 'python: 1 suite(s), 15 suite-seconds, 1 partition(s)' "$ERR"
check "with many 1 s rows an unlisted Python suite still weighs their mean (15), above the 5 s default" $?
grep -v 'test_[pq][.]py' "$repo/scripts/suite-seconds.txt" >"$scratch/light.txt"
cp "$scratch/light.txt" "$repo/scripts/suite-seconds.txt"
plan -- plugins/u/test_u.py
grep -q 'python: 1 suite(s), 5 suite-seconds, 1 partition(s)' "$ERR"
check "an unlisted Python suite never weighs less than the 5 s default" $?
restore_seconds
rm -f "$repo/plugins/u/test_u.py"

for s in r s t u v w x y m; do mk "plugins/$s/test_$s.py" "assert True"; done
printf '%s\n' "plugins/r/test_r.py 190" "plugins/s/test_s.py 180" "plugins/t/test_t.py 170" \
  "plugins/u/test_u.py 160" "plugins/v/test_v.py 150" "plugins/w/test_w.py 140" \
  "plugins/x/test_x.py 130" "plugins/y/test_y.py 120" "plugins/m/test_m.py 110" >>"$repo/scripts/suite-seconds.txt"
plan -- .python-version
for s in r s t u v w x y m; do rm -rf "${repo:?}/plugins/$s"; done
restore_seconds
is "$(key python_partitions | jq 'length')" 4 &&
  grep -q 'python: 11 suite(s), 1650 suite-seconds, 4 partition(s):' "$ERR"
check "test-python packs by suite-seconds onto at most 4 semantic partitions with 3 workers" $?

plan -- lib/w.mjs
is "$(suites bash)" "lib/w.test.sh" && is "$(key node)" false
check "a Node suite with a sibling .test.sh runs through it on test-bash" $?

plan -- plugins/knowledge/vendor/repo-analysis/index.js
is "$(key node_packages)" "plugins/knowledge/skills/video-digest/extraction plugins/knowledge/vendor/repo-analysis" &&
  is "$(key node)" true
check "a vendor change runs its package and the package that takes it as a file: dependency" $?

mk plugins/knowledge/scripts/work-root.mjs "export const root = 1;"
mk plugins/knowledge/scripts/work-root.test.sh "bash \"\$(dirname \"\$0\")/work-root.mjs\""
plan -- plugins/knowledge/scripts/work-root.mjs
rm -rf "${repo:?}/plugins/knowledge/scripts"
is "$(key node_packages)" "plugins/knowledge/skills/video-digest/extraction plugins/knowledge/skills/course-digest/extraction" &&
  is "$(key node)" true
check "a change to the knowledge plugin's shared scripts runs both extraction packages" $?

plan -- plugins/orphan/o.js
[[ "$RC" -eq 2 ]] && grep -q 'plugins/orphan/o.test.js is a selected Node suite that no lane runs' "$ERR"
check "a selected Node suite with no wrapper and no package fails the plan" $?

cp "$repo/scripts/node-subprojects.txt" "$scratch/node-subprojects.saved"
printf '# no rows\n' >"$repo/scripts/node-subprojects.txt"
plan -- plugins/orphan/o.js
[[ "$RC" -eq 2 ]] && grep -q 'node-subprojects.txt has no rows' "$ERR"
check "an empty sub-project list stops the plan instead of matching every suite" $?

printf 'plugins/x/server\n' >"$repo/scripts/node-subprojects.txt"
plan -- plugins/orphan/o.js
[[ "$RC" -eq 2 ]] && grep -q "row 'plugins/x/server' has no owner directory" "$ERR"
check "a sub-project row with no owner stops the plan" $?
cp "$scratch/node-subprojects.saved" "$repo/scripts/node-subprojects.txt"

plan -- plugins/fx/evals/fixtures/fx.test.js
[[ "$RC" -eq 0 ]] && is "$(key node)" false
check "a Node eval fixture is data, not a suite" $?

plan -- plugins/knowledge/scripts/helper.mjs
is "$(key node_packages)" "plugins/knowledge/skills/video-digest/extraction plugins/knowledge/skills/course-digest/extraction" && is "$(key node)" true
check "a change under a package's trigger directory runs that package" $?

plan -- plugins/ai-briefing/skills/generate/scripts/run-tests.sh
is "$(key node_packages)" "plugins/ai-briefing/skills/generate/output/build" && is "$(key node)" true
check "a change to a package's later trigger file runs that package" $?

plan -- docs/conventions/source-control.yaml
rc=0
[[ " $(key node_packages) " != *" plugins/ai-briefing/skills/generate/output/build "* ]] || rc=1
check "a sibling of a trigger file does not run that package" "$rc"

EVERY_WORKFLOW=".github/actions/log-api-budget .github/scripts/lib .github/scripts/pr-merge scripts/lane-transcripts"

plan -- .github/workflows/upstream-apply-changelog.yml
is "$(key node_packages)" "${EVERY_WORKFLOW% *} .github/scripts/upstream-apply-changelog scripts/lane-transcripts" && is "$(key node)" true
check "a change to upstream-apply-changelog.yml alone runs the upstream-apply-changelog package" $?

plan -- .github/workflows/maintenance-delete-stale-branches.yml
rc=0
[[ " $(key node_packages) " != *" .github/scripts/upstream-apply-changelog "* ]] || rc=1
check "another workflow does not run the upstream-apply-changelog package" "$rc"

plan -- .github/workflows/new-uploader.yml
is "$(key node_packages)" "$EVERY_WORKFLOW" && is "$(key node)" true
check "a workflow no suite names runs every package whose suites read every workflow" $?

plan -- .github/actions/check-kill-switch/action.yml
is "$(key node_packages)" "" && is "$(key node)" false
check "a change outside .github/workflows/ runs none of the packages that read every workflow" $?

plan -- .node-version
is "$(key node_packages | wc -w | tr -d ' ')" 11
check "a Node pin runs every Node package" $?

mk plugins/a/node-pin.test.sh "cat .node-version"
mk plugins/p/test_node_pin.py "open('.node-version')"
plan -- .node-version
node_pin_plan="$OUT"
plan -- .npmrc
rm "$repo/plugins/a/node-pin.test.sh" "$repo/plugins/p/test_node_pin.py"
is "$RC" 0 && is "$(suites bash)" plugins/a/node-pin.test.sh && is "$(suites python)" plugins/p/test_node_pin.py &&
  is "$(key node)" true && is "$OUT" "$node_pin_plan"
check "the root npm settings start the Bash, Python and Node lanes that the Node pin starts" $?

is "$(suites node)" "$(key node_packages | tr ' ' '\n' | LC_ALL=C sort)" &&
  is "$(key node_plan | jq -r '[.[][]] | length' | tr -d '\r')" 11 &&
  is "$(key node_partitions | jq 'length')" 1 && grep -q 'node: 11 suite(s), 55 suite-seconds, 1 partition(s)' "$ERR"
check "unlisted Node packages count the 5 s default, so 11 of them share one partition, each once" $?

printf '%s\n' ".github/scripts/pr-merge 90" ".github/scripts/upstream-apply-changelog 80" \
  ".github/scripts/lib 60" "plugins/ai-briefing/skills/generate/output/build 101" \
  "plugins/knowledge/skills/video-digest/extraction 1" "plugins/knowledge/skills/course-digest/extraction 1" \
  "plugins/knowledge/vendor/repo-analysis 1" ".github/actions/request-lane-token 1" ".github/actions/setup-runner-isolation 1" \
  ".github/actions/log-api-budget 1" "scripts/lane-transcripts 1" >>"$repo/scripts/suite-seconds.txt"
plan -- .node-version
restore_seconds
is "$(key node_partitions | jq 'length')" 3 &&
  is "$(key node_plan | jq -r '[.[][]] | length')" 11 &&
  grep -q 'node: 11 suite(s), 338 suite-seconds, 3 partition(s):' "$ERR"
check "338 package-seconds take ceil(338/140) = 3 semantic partitions" $?

plan -- plugins/ps/x.ps1
is "$(key windows_steps)" '["plugins/ps/run.ps1"]' && is "$(key windows_jobs)" '["win-b"]' && is "$(key bash)" false
check "a Pester suite starts the test-windows step a pattern names, and no Linux lane" $?

plan -- plugins/a/a.css
is "$(suites bash)" "plugins/a/a.test.sh" && is "$(key windows_jobs)" "[]" && is "$(key windows_steps)" "[]"
check "a change made only of inert paths runs their Linux suites and no Windows step" $?

plan -- plugins/a/a.css plugins/b/b.sh
is "$(suites bash | tr '\n' ' ')" "plugins/a/a.test.sh plugins/b/b.test.sh " &&
  is "$(key windows_jobs)" '["win-b"]' && is "$(key windows_steps)" '["plugins/b/b.test.sh"]'
check "beside an inert path, a path the list does not name still starts its Windows step" $?

grep -qx '\*\.md' "$REPO_ROOT/scripts/test-windows-inert-paths.txt"
check "repo test-windows-inert-paths.txt marks *.md as Windows-inert" $?

cp "$repo/scripts/test-windows-plan.txt" "$scratch/test-windows-plan.bak"
cp "$repo/scripts/test-windows-inert-paths.txt" "$scratch/test-windows-inert-paths.bak"
printf '*.md # markdown prose has no Windows-only branch\n' >>"$repo/scripts/test-windows-inert-paths.txt"
mk plugins/a/guide.md "# Guide"
mk plugins/a/a-doc.test.sh $'# test-scope: plugins/a/guide.md\necho ok'
printf 'test-windows-doc plugins/a/a-doc.test.sh\n' >>"$repo/scripts/test-windows-plan.txt"
plan -- plugins/a/guide.md
is "$(suites bash)" "plugins/a/a-doc.test.sh" && is "$(key windows_jobs)" "[]" && is "$(key run_windows)" "false"
check "a markdown-only change runs its Linux suite and starts no Windows job" $?

plan -- plugins/a/guide.md plugins/b/b.sh
is "$(suites bash | tr '\n' ' ')" "plugins/a/a-doc.test.sh plugins/b/b.test.sh " &&
  is "$(key windows_jobs)" '["win-b"]' && is "$(key windows_steps)" '["plugins/b/b.test.sh"]'
check "a markdown file alongside a shell script still starts the script's Windows job" $?
rm -f "$repo/plugins/a/guide.md" "$repo/plugins/a/a-doc.test.sh"
mv "$scratch/test-windows-plan.bak" "$repo/scripts/test-windows-plan.txt"
mv "$scratch/test-windows-inert-paths.bak" "$repo/scripts/test-windows-inert-paths.txt"

plan -- scripts/test-windows-inert-paths.txt
is "$(key windows_jobs)" '["win-a","win-b"]'
check "a change to the inert list runs every Windows step" $?

plan -- plugins/z/data.cfg
is "$(key unmapped)" 1 && is "$(key bash)" false && is "$(key python)" false
check "an unmapped data file runs no corpus and is counted" $?

mk plugins/a/unread.css "p {}"
plan -- plugins/a/unread.css plugins/z/data.cfg
rm "$repo/plugins/a/unread.css"
is "$(key unmapped)" 2 && is "$(key bash)" false && is "$(key windows_steps)" "[]"
check "an unmapped file on each side of the inert list counts once each" $?

wide=()
for i in $(seq -w 1 250); do
  mk "plugins/m/m$i.sh" "echo $i"
  mk "plugins/m/m$i.test.sh" "bash \"\$(dirname \"\$0\")/m$i.sh\""
  wide+=("plugins/m/m$i.sh")
done
plan -- "${wide[@]}" plugins/z/data.cfg
rm -rf "${repo:?}/plugins/m"
is "$(suites bash | wc -l | tr -d ' ')" 250 && is "$(suites bash | head -n 1)" plugins/m/m001.test.sh &&
  is "$(suites bash | tail -n 1)" plugins/m/m250.test.sh && is "$(key unmapped)" 1
check "251 changed files, split across selector runs, still plan every sibling once and count the one unmapped file" $?

plan -- plugins/z/z.sh
is "$(key unmapped)" 1 && is "$(suites bash | wc -l | tr -d ' ')" 12 && is "$(key python)" false
check "an unmapped shell file runs the whole shell corpus and is counted" $?

plan -- .github/workflows/pr-require-checks.yml
is "$(key bash_partitions | jq 'length')" 3 && is "$(suites bash | wc -l | tr -d ' ')" 12 &&
  is "$(suites python | wc -l | tr -d ' ')" 2 && is "$(key node_packages | wc -w | tr -d ' ')" 11 &&
  is "$(key windows_jobs)" "[]"
check "a pr-require-checks.yml change runs every pr-require-checks.yml lane whole, and test-windows from the selection" $?

plan -- .github/actions/pr-require-checks/test-python/action.yml
is "$(key bash)" false && is "$(suites python | wc -l | tr -d ' ')" 2 && is "$(key node)" false
check "a test-python action change scopes whole-corpus to Python only" $?

plan -- .github/capabilities/pr-checks/resolve-partition-flags.test.ts
is "$(key bash)" false && is "$(key python)" false && is "$(key node)" false
check "a capability .test.ts change does not trigger whole-corpus lanes" $?

plan -- .github/actions/run-platform-lane/action.yml
is "$(key windows_jobs)" '["win-a","win-b"]' && is "$(key bash)" false
check "the platform-lane action plans every Windows job and no pr-require-checks.yml lane" $?

plan -- .github/actions/other/action.yml
is "$(key bash)" false && is "$(key python)" false && is "$(key windows_jobs)" "[]"
check "another local action plans no lane whole" $?

plan -- .github/workflows/pr-test-platforms.yml
is "$(key windows_jobs)" '["win-a","win-b"]' && is "$(key bash)" false
check "a pr-test-platforms.yml change runs every Windows step and no pr-require-checks.yml lane" $?

plan
is "$(suites bash)" "$(cd "$repo" && bash scripts/run-plugin-tests.sh --list | LC_ALL=C sort)" &&
  is "$(key bash_partitions | jq 'length')" 3
check "the whole tree plans the runner's whole corpus into semantic partitions with isolated toolchains" $?

mk plugins/p/p.test.sh "# test-scope: plugins/p/style.css"
mk plugins/p/style.css "body {}"
printf 'pure plugins/p/p.test.sh plugins/p/test_p.py\n' >"$repo/scripts/python-in-bash-wrappers.txt"
plan --skip-covered-python-wrappers -- plugins/p/style.css
grep -qx plugins/p/p.test.sh <<<"$(suites bash)" && is "$(key bash_skipped_wrappers)" "[]"
check "scoped PR selecting pure wrapper without target test_*.py keeps wrapper in Test Bash" $?
plan --skip-covered-python-wrappers -- plugins/p/style.css plugins/p/p.py
! grep -qx plugins/p/p.test.sh <<<"$(suites bash)" &&
  is "$(key bash_skipped_wrappers)" '["plugins/p/p.test.sh"]' &&
  grep -qx plugins/p/test_p.py <<<"$(suites python)"
check "pure wrapper IS skipped when every target test_*.py is in Test Python" $?
mk plugins/p/h.test.sh "# test-scope: plugins/p/style.css"
mk plugins/p/tests/m1.py "x = 1"
mk plugins/p/tests/test_m1.py "pass"
mk plugins/p/tests/m2.py "y = 2"
mk plugins/p/tests/test_m2.py "pass"
printf 'plugins/p/h.test.sh 60\n' >>"$repo/scripts/suite-seconds.txt"
printf 'hybrid plugins/p/h.test.sh plugins/p/tests/test_*.py\n' >"$repo/scripts/python-in-bash-wrappers.txt"
plan --skip-covered-python-wrappers -- plugins/p/style.css plugins/p/tests/m1.py
grep -qx plugins/p/h.test.sh <<<"$(suites bash)" &&
  is "$(key bash_hybrid_skip_py)" "[]" &&
  grep -qx plugins/p/tests/test_m1.py <<<"$(suites python)" &&
  grep -Fq 'bash: 2 suite(s), 100 suite-seconds,' "$ERR"
check "hybrid glob wrapper keeps full timing and Python units in bash when only 1 of 2 glob modules is selected" $?
plan --skip-covered-python-wrappers -- plugins/p/style.css plugins/p/tests/m1.py plugins/p/tests/m2.py
grep -qx plugins/p/h.test.sh <<<"$(suites bash)" &&
  is "$(key bash_hybrid_skip_py)" '["plugins/p/h.test.sh"]' &&
  grep -qx plugins/p/tests/test_m1.py <<<"$(suites python)" &&
  grep -qx plugins/p/tests/test_m2.py <<<"$(suites python)" &&
  grep -Fq 'bash: 2 suite(s), 41 suite-seconds,' "$ERR"
check "hybrid glob wrapper budgets 1s and sets bash_hybrid_skip_py when every glob module is selected" $?
restore_seconds
rm -rf "$repo/plugins/p/p.test.sh" "$repo/plugins/p/h.test.sh" "$repo/plugins/p/tests" "$repo/plugins/p/style.css" "$repo/scripts/python-in-bash-wrappers.txt"

mk tools/outside/outside.test.sh "true"
plan
grep -qx tools/outside/outside.test.sh <<<"$(cd "$repo" && bash scripts/run-plugin-tests.sh --list)" &&
  grep -qx tools/outside/outside.test.sh <<<"$(suites bash)"
check "a suite outside plugins/, .claude/hooks/, .github/, scripts/ and lib/ is in the runner's --list and the whole-tree plan" $?
plan -- tools/outside/outside.test.sh
is "$(suites bash)" tools/outside/outside.test.sh
check "a narrowed plan that selects that suite runs it" $?
rm -rf "${repo:?}/tools"

live_plan="$(cd "$REPO_ROOT" && bash scripts/plan-test-lanes.sh 2>/dev/null)" &&
  grep -qx schemas/ecosystem-commands/examples.test.sh \
    <<<"$(sed -n 's/^bash_plan=//p' <<<"$live_plan" | jq -r '.[][]' | tr -d '\r')"
check "live: the whole-tree plan runs schemas/ecosystem-commands/examples.test.sh" $?

printf 'echo changed\n' >>"$repo/plugins/c/c.sh"
plan --base HEAD
is "$(suites bash)" "plugins/c/c.test.sh"
check "--base plans the working tree's change since the merge base" $?
git_test_config "$repo" checkout -q -- plugins/c/c.sh

plan --base HEAD -- plugins/a/a.sh
is "$RC" 2
check "--base and explicit paths together are a usage error" $?
plan --base
is "$RC" 2
check "--base with no ref is a usage error" $?

printf '%s\n' "test-windows-a plugins/a/a.test.sh@1/2" "test-windows-b plugins/a/a.test.sh@2/2" \
  "test-windows-c plugins/b/b.test.sh" "test-macos-a plugins/a/a.test.sh@1/1" >"$repo/scripts/test-windows-plan.txt"
plan -- plugins/a/a.sh
is "$(key windows_lanes)" '["test-windows-a","test-windows-b"]' && is "$(key run_windows)" true &&
  is "$(key macos_lanes)" '["test-macos-a"]' && is "$(key run_macos)" true &&
  is "$(key windows_steps)" '["plugins/a/a.test.sh@1/2","plugins/a/a.test.sh@2/2","plugins/a/a.test.sh@1/1"]'
check "a suite the change selects starts every lane that runs a part of it, on both systems" $?
plan -- plugins/b/b.sh
is "$(key windows_lanes)" '["test-windows-c"]' && is "$(key macos_lanes)" "[]" && is "$(key run_macos)" false
check "a change to another suite starts none of those parts" $?
git_test_config "$repo" checkout -q -- scripts/test-windows-plan.txt

plan_pairs="$(awk '!/^[[:blank:]]*(#|$)/ { print $1 " " $2 }' "$REPO_ROOT/scripts/test-windows-plan.txt" | LC_ALL=C sort -u)"
grep -q 'uses: \$/\.github/actions/run-platform-lane' "$REPO_ROOT/.github/workflows/pr-test-platforms.yml" &&
  grep -q 'matrix\.lane' "$REPO_ROOT/.github/workflows/pr-test-platforms.yml" &&
  grep -q 'fromJSON(needs\.select-tests-windows\.outputs\.windows-lanes)' "$REPO_ROOT/.github/workflows/pr-test-platforms.yml" &&
  grep -q 'fromJSON(needs\.select-tests-windows\.outputs\.macos-lanes)' "$REPO_ROOT/.github/workflows/pr-test-platforms.yml"
check "live: pr-test-platforms.yml dispatches the planned Windows and macOS lanes through run-platform-lane" $?
is "$(awk '{ split($1, job, "-"); print job[2], $2 }' <<<"$plan_pairs" | LC_ALL=C sort | uniq -d)" ""
check "live: every scripts/test-windows-plan.txt step key maps to exactly one Windows job and at most one macOS job" $?
incomplete="$(awk '{
    split($1, job, "-"); at = index($2, "@")
    suite = job[2] " " (at ? substr($2, 1, at - 1) : $2)
    split(at ? substr($2, at + 1) : "1/1", part, "/")
    if (part[1] !~ /^[1-9][0-9]*$/ || part[2] !~ /^[1-9][0-9]*$/ || part[1] + 0 > part[2] + 0) print suite, "bad part"
    if (suite in of && of[suite] != part[2]) print suite, "two part counts"
    of[suite] = part[2]; seen[suite]++
  } END { for (s in of) if (seen[s] != of[s]) print s, "has", seen[s], "of", of[s], "parts" }' <<<"$plan_pairs")"
is "$incomplete" ""
check "live: the plan names every part of each suite it splits: $incomplete" $?
is "$(sed -n 's/^windows_jobs=//p' <<<"$live_plan" | jq -r '.[]' | tr -d '\r' | LC_ALL=C sort)" \
  "$(cut -d' ' -f1 <<<"$plan_pairs" | LC_ALL=C sort -u)"
check "live: the whole-tree plan runs every Windows job the plan names" $?

job_cap="$(awk '
  /^  [A-Za-z0-9_-]+:[[:blank:]]*$/ { job = $1 }
  job == "select-tests-windows:" && /^    timeout-minutes:/ { print $2; exit }
' "$REPO_ROOT/.github/workflows/pr-test-platforms.yml")"
plan_cap="$(awk '
  match($0, /timeout [0-9]+m scripts\/plan-test-lanes\.sh/) {
    s = substr($0, RSTART + 8); sub(/m .*/, "", s); print s; exit
  }
' "$REPO_ROOT/.github/actions/run-platform-lane/plan.sh")"
((plan_cap > 0 && plan_cap < job_cap))
check "live: the Windows planner stops itself before its job's cap, so a slow plan fails instead of skipping the Windows jobs (job $job_cap, plan $plan_cap)" $?

test_harness::report
