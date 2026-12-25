#!/usr/bin/env bash
# test-scope: scripts/check-fixture-git-isolation.sh scripts/lib/fixture-git-isolation-scan.awk scripts/lib/read-list.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
SCRIPT="$ROOT/scripts/check-fixture-git-isolation.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh" || exit 2

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

seq_n=0
REPO=""
new_repo() {
  seq_n=$((seq_n + 1))
  REPO="$TMP/r$seq_n"
  mkdir -p "$REPO/scripts/lib"
  cp "$SCRIPT" "$REPO/scripts/check-fixture-git-isolation.sh"
  cp "$ROOT/scripts/lib/read-list.sh" "$ROOT/scripts/lib/fixture-git-isolation-scan.awk" "$REPO/scripts/lib/"
  git -C "$REPO" init -q
}

stage_all() { git -C "$1" add -A >/dev/null 2>&1; }

run_gate() {
  local repo="$1"
  shift
  (cd "$repo" && bash scripts/check-fixture-git-isolation.sh "$@" 2>&1)
}

new_repo
r="$REPO"
stage_all "$r"

out="$(run_gate "$r" --paths)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"usage:"* ]]; then
  ok "--paths with no files exits 2 with usage"
else
  fail "--paths empty should exit 2: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths missing.test.sh)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"no such file: missing.test.sh"* ]]; then
  ok "--paths with a missing file exits 2"
else
  fail "--paths missing file should exit 2: rc=$rc out='$out'"
fi

new_repo
r="$REPO"
mkdir -p "$r/lib" "$r/tests"
cat >"$r/lib/base-env.sh" <<'SH'
# shellcheck shell=bash
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
SH
cat >"$r/lib/harness.sh" <<'SH'
# shellcheck shell=bash
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
. "$(dirname "${BASH_SOURCE[0]}")/base-env.sh"
new_fixture_repo() {
  local dir
  dir="$(mktemp -d)" || exit 2
  git -C "$dir" init -q
  printf '%s\n' "$dir"
}
SH
cat >"$r/tests/clean.test.sh" <<'SH'
#!/usr/bin/env bash
. "$(dirname "$0")/../lib/harness.sh"
repo="$(new_fixture_repo)" || exit 2
git -C "$repo" config user.email test@example.com
SH
cat >"$r/tests/leaky-isolation.test.sh" <<'SH'
#!/usr/bin/env bash
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
repo="$(mktemp -d)" || exit 2
git -C "$repo" init -q
SH
cat >"$r/tests/leaky-global.test.sh" <<'SH'
#!/usr/bin/env bash
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
repo="$(mktemp -d)" || exit 2
git -C "$repo" init -q
SH
cat >"$r/tests/unchecked-temp.test.sh" <<'SH'
#!/usr/bin/env bash
. "$(dirname "$0")/../lib/harness.sh"
repo="$(new_fixture_repo)"
git -C "$repo" config user.email test@example.com
SH
cat >"$r/tests/leaky.test.mjs" <<'JS'
import { execFileSync } from "node:child_process";
execFileSync("git", ["status"]);
JS
cat >"$r/tests/clean.test.mjs" <<'JS'
import { execFileSync } from "node:child_process";
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";
execFileSync("git", ["status"]);
JS
printf '# Readme\n' >"$r/README.md"
stage_all "$r"

out="$(run_gate "$r" --paths tests/clean.test.sh)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"fixture git isolation: OK (1 isolated"* ]]; then
  ok "--paths resolves transitive sourced harnesses and ignores untouched leaky suites"
else
  fail "--paths clean suite failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths tests/leaky-isolation.test.sh)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FIXTURE GIT ISOLATION"* && "$out" == *"tests/leaky-isolation.test.sh"* ]]; then
  ok "--paths flags fixture isolation violation in target shell suite"
else
  fail "--paths leaky isolation failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths tests/leaky-global.test.sh)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"GIT GLOBAL CONFIG ISOLATION"* && "$out" == *"tests/leaky-global.test.sh:4"* ]]; then
  ok "--paths flags global git config violation in target shell suite"
else
  fail "--paths leaky global failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths tests/unchecked-temp.test.sh)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FIXTURE TEMPORARY FOLDER"* && "$out" == *"tests/unchecked-temp.test.sh:3"* ]]; then
  ok "--paths catches unchecked helper-derived mktemp -d across transitive sourced harness"
else
  fail "--paths unchecked temp failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths tests/leaky.test.mjs)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"GIT GLOBAL CONFIG ISOLATION"* && "$out" == *"tests/leaky.test.mjs:2"* ]]; then
  ok "--paths flags global git config violation in JS test suite"
else
  fail "--paths leaky JS failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths tests/clean.test.mjs)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"1 git-running suites read no host config"* ]]; then
  ok "--paths passes clean JS test suite"
else
  fail "--paths clean JS failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths README.md)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"OK (0 isolated"* ]]; then
  ok "--paths with non-scannable file exits 0 without hanging on stdin"
else
  fail "--paths non-scannable file failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --list --paths tests/clean.test.sh tests/leaky-isolation.test.sh)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"isolated    tests/clean.test.sh"* && "$out" == *"VIOLATION   tests/leaky-isolation.test.sh"* ]]; then
  ok "--list --paths composes cleanly and reports only targeted suites"
else
  fail "--list --paths failed: rc=$rc out='$out'"
fi

cat >"$r/tests/untracked-leaky.test.sh" <<'SH'
#!/usr/bin/env bash
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
repo="$(mktemp -d)" || exit 2
git -C "$repo" init -q
SH
out="$(run_gate "$r" --paths ./tests/untracked-leaky.test.sh)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"tests/untracked-leaky.test.sh"* ]]; then
  ok "--paths checks newly added untracked suites and normalizes leading ./"
else
  fail "--paths untracked suite failed: rc=$rc out='$out'"
fi

printf 'tests/leaky-isolation.test.sh\ntests/clean.test.sh\n' >"$r/scripts/fixture-git-isolation-baseline.txt"
printf 'tests/leaky-global.test.sh\n' >"$r/scripts/fixture-git-global-baseline.txt"
stage_all "$r"

out="$(run_gate "$r" --paths tests/leaky-isolation.test.sh)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"0 isolated, 1 baselined"* ]]; then
  ok "--paths honors baseline on targeted suite without flagging untouched baseline entries as stale"
else
  fail "--paths baselined target failed: rc=$rc out='$out'"
fi

out="$(run_gate "$r" --paths tests/clean.test.sh)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"STALE BASELINE:"*"tests/clean.test.sh"* ]]; then
  ok "--paths still catches a stale baseline entry when that suite is targeted"
else
  fail "--paths stale baseline detection failed: rc=$rc out='$out'"
fi

test_harness::report
