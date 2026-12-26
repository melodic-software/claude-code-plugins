#!/usr/bin/env bash
# test-scope: scripts/plugin-bundles.d/contracts.txt
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=lib/test-harness.sh
. scripts/lib/test-harness.sh

RUNNER="scripts/run-outside-node-suites.sh"
list="$(mktemp)"
trap 'rm -f "$list"' EXIT

printf '%s\n' \
  "plugins/testing/skills/audit/evals/fixtures/positive/cant-fail-js.test.js" \
  "plugins/machine-health/skills/audit/tests/windows/lib/ConvertFrom-Jsonc.Tests.ps1" \
  "plugins/knowledge/skills/video-digest/extraction/watch/run-watch.test.js" \
  "plugins/attribution/skills/audit/scripts/fingerprint.test.mjs" \
  "plugins/ai-briefing/skills/generate/output/build/test/smoke.test.mjs" \
  >"$list"

classified() {
  if grep -q "$1" <<<"$out"; then ok "$2"; else fail "$3: $out"; fi
}

out="$(bash "$RUNNER" --paths "$list" 2>&1)" || true
classified "EXCLUDED: plugins/testing/skills/audit/evals/fixtures/positive/cant-fail-js.test.js" "eval fixtures are excluded" "eval fixtures were not excluded"
classified "PESER: plugins/machine-health/skills/audit/tests/windows/lib/ConvertFrom-Jsonc.Tests.ps1" "Pester paths are handed to test-windows" "Pester path was not classified"
classified "OWNED: plugins/knowledge/skills/video-digest/extraction/watch/run-watch.test.js" "a sub-project suite stays on its own step" "sub-project suite was not owned"
classified "OWNED: plugins/ai-briefing/skills/generate/output/build/test/smoke.test.mjs" "every scripts/node-subprojects.txt sub-project stays on its own step" "ai-briefing build suite was not owned"
classified "OWNED: plugins/attribution/skills/audit/scripts/fingerprint.test.mjs" "a sibling .test.sh wrapper is owned by the shell runner" "wrapped node suite was not owned"

# shellcheck source=lib/fixture-tree.sh
. scripts/lib/fixture-tree.sh
fixture=""
fixture_tree::build fixture --sut run-outside-node-suites.sh --label outside-node
mkdir -p "$fixture/pkgs/pass" "$fixture/pkgs/fail"
printf '{"private":true,"scripts":{"test":"exit 0"}}\n' >"$fixture/pkgs/pass/package.json"
printf '{"private":true,"scripts":{"test":"exit 3"}}\n' >"$fixture/pkgs/fail/package.json"
: >"$fixture/scripts/outside-node-exclusions.txt"
: >"$fixture/scripts/node-subprojects.txt"
printf 'pkgs/pass\n' >"$fixture/scripts/outside-node-packages.txt"
if out="$(bash "$fixture/$RUNNER" 2>&1)" && grep -q "npm test in pkgs/pass" <<<"$out"; then
  ok "with no arguments every registered package runs its own npm test"
else
  fail "the registered package did not run and pass: $out"
fi
printf 'pkgs/pass\npkgs/fail\n' >"$fixture/scripts/outside-node-packages.txt"
if bash "$fixture/$RUNNER" >/dev/null 2>&1; then
  fail "a registered package whose npm test fails should fail the run"
else
  ok "a failing registered package fails the run"
fi

mkdir -p "$fixture/pkgs/app" "$fixture/pkgs/locked" "$fixture/pkgs/unlocked" "$fixture/bin"
printf '{"private":true,"scripts":{"test":"node --test"},"dependencies":{"locked":"file:../locked","unlocked":"file:../unlocked"}}\n' \
  >"$fixture/pkgs/app/package.json"
printf '{"private":true}\n' >"$fixture/pkgs/locked/package.json"
printf '{}\n' >"$fixture/pkgs/locked/package-lock.json"
printf '{"private":true}\n' >"$fixture/pkgs/unlocked/package.json"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$fixture/npm.log" >"$fixture/bin/npm"
chmod +x "$fixture/bin/npm"
printf 'pkgs/app\n' >"$fixture/scripts/outside-node-packages.txt"
: >"$fixture/npm.log"
PATH="$fixture/bin:$PATH" bash "$fixture/$RUNNER" >/dev/null 2>&1 || true
if [[ "$(cat "$fixture/npm.log")" == "ci --ignore-scripts --prefix $fixture/pkgs/locked"$'\n'"test" ]]; then
  ok "a locked file: dependency installs before the package's npm test, an unlocked one does not"
else
  fail "expected one npm ci of pkgs/locked, then npm test: $(cat "$fixture/npm.log")"
fi

for missing in outside-node-packages.txt outside-node-exclusions.txt node-subprojects.txt; do
  printf 'pkgs/pass\n' >"$fixture/scripts/outside-node-packages.txt"
  : >"$fixture/scripts/outside-node-exclusions.txt"
  : >"$fixture/scripts/node-subprojects.txt"
  rm -f "$fixture/scripts/$missing"
  rc=0
  out="$(bash "$fixture/$RUNNER" 2>&1)" || rc=$?
  if ((rc == 2)) && ! grep -q "outside-node: done" <<<"$out"; then
    ok "a missing $missing exits 2"
  else
    fail "a missing $missing should exit 2, got $rc: $out"
  fi
done

printf '%s\n' "plugins/knowledge/vendor/not-a-suite/missing.test.js" >"$list"
if bash "$RUNNER" --paths "$list" >/dev/null 2>&1; then
  fail "an unclassified path should fail"
else
  ok "an unclassified path fails closed"
fi

test_harness::report
