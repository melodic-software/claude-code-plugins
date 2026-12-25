#!/usr/bin/env bash
# test-scope: scripts/affected-tests.sh scripts/affected-tests-no-suite.txt scripts/lib/suite-references.awk scripts/lib/js-specifier.awk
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
write tool/rules.ts 'export const rules = 1;'
write tool/panel.tsx 'export const panel = 1;'
write tool/store.mts 'export const store = 1;'
write tool/legacy.cts 'export const legacy = 1;'
write tool/plain.js 'export const plain = 1;'
write tool/plain.d.ts 'export const plain: number;'
write tool/checks/emitted.test.ts 'import { rules } from "../rules.js";
import { panel } from "../panel.js";
import { store } from "../store.mjs";
import { legacy } from "../legacy.cjs";
import { plain } from "../plain.js";'
write other/rules.test.ts 'import { rules } from "./rules.js";'
write one/index.ts 'export const one = 1;'
write one/first.test.ts 'import { one } from "./index.js";'
write one/deep/nested.test.ts 'import { one } from "../index.ts";'
write two/seed.test.sh 'echo index.ts'
write pkg/package.json '{"dependencies":{"foo":"1.0.0"}}'
write pkg/src/mod.ts 'import { x } from "foo";'
write pkg/src/mod.test.ts 'import "./mod.ts";'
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

expect_only() {
  local label="$1" want="$2" out
  shift 2
  out="$(cd "$repo" && bash scripts/affected-tests.sh "$@" 2>/dev/null)"
  if [[ "$out" == "$want" ]]; then
    ok "$label"
  else
    fail "$label: expected only [$want], got: $out"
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
for source in rules.ts panel.tsx store.mts legacy.cts plain.d.ts; do
  expect_selection "a JavaScript extension in an import selects the suite that loads $source" \
    0 tool/checks/emitted.test.ts "tool/$source"
done
expect_only "a JavaScript extension resolves from the importing file's own directory" \
  tool/checks/emitted.test.ts tool/rules.ts
expect_selection "a deleted file of the same name does not hide the importers of the surviving one" \
  0 tool/checks/emitted.test.ts other/rules.ts tool/rules.ts
expect_only "an index.ts file is selected through its path, not through its bare name elsewhere" \
  $'one/deep/nested.test.ts\none/first.test.ts' one/index.ts
write pkg/package.json '{"dependencies":{"foo":"2.0.0"}}'
expect_only "a package.json dependency bump selects a TypeScript importer's .test.ts suite" \
  pkg/src/mod.test.ts pkg/package.json

test_harness::report
