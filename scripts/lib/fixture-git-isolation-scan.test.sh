#!/usr/bin/env bash
# test-scope: scripts/lib/fixture-git-isolation-scan.awk
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=test-harness.sh
. "$LIB/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
cd "$TMP" || exit 1

cat >leaky.py <<'PY'
import subprocess
subprocess.run(["git", "init", "-b", "topic#1", "repo"], check=True)
PY
printf 'VALUE = 1\n' >clean.py
printf '%s' "git init repo \\" >leaky.sh
printf 'true\n' >clean.sh

for kind in py sh; do
  out="$(awk -f "$LIB/fixture-git-isolation-scan.awk" "leaky.$kind" "clean.$kind")"
  if [[ "$out" == *$'FIXTURE\t'"leaky.$kind"* && "$out" != *"clean.$kind"* ]]; then
    ok "$kind: a statement still open at the end of a file is charged to that file"
  else
    fail "$kind: open statement at end of file: out='$out'"
  fi
done

test_harness::report
