#!/usr/bin/env bash
# test-scope: scripts/affected-tests.sh scripts/affected-tests-no-suite.txt scripts/lib/suite-references.awk
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

repo=""
fixture_tree::build repo --git --sut affected-tests.sh
cp "$SELF_DIR/affected-tests-no-suite.txt" "$repo/scripts/"
printf '%s\n' '#!/usr/bin/env bash' "printf 'src\tlib/shared.sh\n'" >"$repo/scripts/sync-shared.sh"

write() {
  mkdir -p "$repo/$(dirname "$1")"
  printf '%s\n' "$2" >"$repo/$1"
}
write tool/parse.ts 'export const parse = 1;'
write tool/view.tsx 'import { parse } from "./parse.ts";'
write tool/run.ts 'import "./view.tsx";'
write tool/pipeline.test.ts 'import "./run.ts";'
write tool/launch.sh 'echo launch'
write tool/launcher.test.ts 'spawnSync("bash", ["tool/launch.sh"]);'
write tool/types.d.mts 'export type Row = string;'
write tool/rows.test.ts 'import type { Row } from "./types.d.mts";'
write tool/documented.ts 'export const documented = 1;'
write tool/notes.test.ts '// documented.ts is described here'
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base

expect_selection() {
  local label="$1" want_rc="$2" want="$3" out rc
  shift 3
  out="$(cd "$repo" && bash scripts/affected-tests.sh "$@" 2>&1)"
  rc=$?
  if [[ "$rc" == "$want_rc" && "$out" == *"$want"* ]]; then
    ok "$label"
  else
    fail "$label: expected exit $want_rc with [$want], got exit $rc: $out"
  fi
}

expect_selection "a TypeScript module selects the suite that reaches it through other TypeScript files" \
  0 tool/pipeline.test.ts tool/parse.ts
expect_selection "a shell script selects the TypeScript suite that runs it" \
  0 tool/launcher.test.ts tool/launch.sh
expect_selection "a declaration file selects the suite that imports it" \
  0 tool/rows.test.ts tool/types.d.mts
expect_selection "a TypeScript comment that names a module is no coverage" \
  1 'UNMAPPED: 1 changed file(s)' tool/documented.ts

test_harness::report
