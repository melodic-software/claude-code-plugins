#!/usr/bin/env bash
# test-scope: plugins/code-tidying/scripts/change-shape.py plugins/code-tidying/skills/remove-comments/scripts/change-shape.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
unset RUNNER_TEMP

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUDIT="$SELF_DIR/selection-audit.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

git_repo() {
  git init -q "$1" &&
    git -C "$1" config user.email t@example.invalid &&
    git -C "$1" config user.name t &&
    git -C "$1" config commit.gpgsign false
}

ci_fallback() {
  local repo="$1"
  shift
  mkdir -p "$repo/.github/workflows" "$repo/scripts"
  printf '%s\n' "          if grep -q '^UNMAPPED:' \"\$err\"; then" \
    '            scripts/run-plugin-tests.sh --jobs 3' \
    '            scripts/run-outside-node-suites.sh' \
    '          else' '            exit 1' '          fi' >"$repo/.github/workflows/pr-require-checks.yml"
  # shellcheck disable=SC2016 # the stub's $1 is its own argument, written literally
  printf '%s\n' '#!/usr/bin/env bash' '[[ "$1" == --list ]] || exit 2' "printf '%s\\n' $*" \
    >"$repo/scripts/run-plugin-tests.sh"
}

repo="$TMP_ROOT/repo"
mkdir -p "$repo" "$TMP_ROOT/repo2"
real="$(cd "$repo" && pwd -P)"
cat >"$TMP_ROOT/log" <<EOF
100 openat(AT_FDCWD<$real>, "a/b.sh", O_RDONLY) = 3<$real/a/b.sh>
100 openat(5<$real/plugins>, "x.md", O_RDONLY) = 4<$real/plugins/x.md>
100 openat(AT_FDCWD<$real>, "/usr/lib/libc.so.6", O_RDONLY) = 3</usr/lib/libc.so.6>
100 openat(AT_FDCWD<$real>, ".git/HEAD", O_RDONLY) = 3<$real/.git/HEAD>
101 openat(AT_FDCWD<$real>, "d.txt", O_RDONLY <unfinished ...>
101 <... openat resumed>) = 3<$real/c.txt>
102 openat(AT_FDCWD<$real>, "../repo2/f", O_RDONLY) = 3<$TMP_ROOT/repo2/f>
100 openat(AT_FDCWD<$real>, "a/b.sh", O_RDONLY) = 3<$real/a/b.sh>
EOF
got="$(bash "$AUDIT" reads "$TMP_ROOT/log" "$repo" 2>&1)"
want=$'a/b.sh\nc.txt\nplugins/x.md'
if [[ "$got" == "$want" ]]; then
  ok "reads: repo-relative opens, deduplicated; outside paths, .git and unfinished calls dropped"
else
  fail "reads: got [$got] want [$want]"
fi

if ! strace -qq -o /dev/null -e trace=openat true >/dev/null 2>&1; then
  fail "strace is missing or cannot trace here; the trace audit cannot be exercised"
else
  t="$TMP_ROOT/trace-repo"
  git_repo "$t"
  mkdir -p "$t/suites" "$t/data"
  echo hidden >"$t/data/hidden.txt"
  echo recorded >"$t/data/recorded.txt"
  echo named >"$t/data/named.txt"
  echo odd >"$t/data/unmapped.txt"
  echo broken >"$t/data/broken.txt"
  echo '{}' >"$t/package.json"
  echo 22 >"$t/.node-version"
  echo '*.log' >"$t/.gitignore"
  echo '* text=auto' >"$t/.gitattributes"
  echo '*.tmp' >"$t/data/.gitignore"
  echo '*.bin binary' >"$t/data/.gitattributes"
  mkdir -p "$t/.github"
  echo 'fetch-retries=1' >"$t/.github/npm-fetch.npmrc"
  printf '%s\n' '#!/usr/bin/env bash' 'cat data/hidden.txt data/recorded.txt data/named.txt data/unmapped.txt data/untracked.txt data/broken.txt' \
    'cat package.json .node-version .gitignore .gitattributes data/.gitignore data/.gitattributes .github/npm-fetch.npmrc' >"$t/suites/reader.test.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'true' >"$t/suites/quiet.test.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'cat data/unmapped.txt' >"$t/suites/zz-outside.test.sh"
  mkdir -p "$t/plugins/x/evals/fixtures"
  printf '%s\n' 'open("data/hidden.txt").read()' >"$t/plugins/x/evals/fixtures/test_fake.py"
  ci_fallback "$t" suites/reader.test.sh suites/quiet.test.sh
  printf '%s\n' '#!/usr/bin/env bash' 'cat data/hidden.txt' >"$t/scripts/selection-audit.test.sh"
  git -C "$t" add -A && git -C "$t" commit -qm base
  echo untracked >"$t/data/untracked.txt"
  cat >"$TMP_ROOT/stub-selector.sh" <<'EOF'
#!/usr/bin/env bash
# Stub of affected-tests.sh: a fixed answer per file, for one file after `--`
# or each <key>:<file> line of --each-from into --each-out, where it leaves
# data/broken.txt unanswered, so that one file falls back to its own run.
answer() {
  case "$1" in
  data/named.txt) echo suites/reader.test.sh ;;
  data/unmapped.txt) echo "UNMAPPED: 1 changed file(s) map to no test suite:" >&2 ;;
  data/broken.txt) exit 3 ;;
  data/recorded.txt) echo "no-suite: $1 (recorded in the stub)" >&2 ;;
  esac
}
f="${!#}" from="" into=""
while [[ $# -gt 0 ]]; do
  case "$1" in
  --each-from) from="$2" && shift ;;
  --each-out) into="$2" && shift ;;
  esac
  shift
done
if [[ -n "$from" ]]; then
  while IFS= read -r line; do
    [[ "${line#*:}" != data/broken.txt ]] || continue
    answer "${line#*:}" >"$into/${line%%:*}.out" 2>"$into/${line%%:*}.err"
    echo "${line#*:}" >>"${STUB_EACH_LOG:-/dev/null}"
  done <"$from"
  exit 0
fi
answer "$f"
EOF
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
    STUB_EACH_LOG="$TMP_ROOT/each.log" bash "$AUDIT" trace --jobs 2 --out "$TMP_ROOT/out") >"$TMP_ROOT/trace.log" 2>&1 || rc=$?
  if grep -qx data/named.txt "$TMP_ROOT/each.log" 2>/dev/null && ! grep -qx data/broken.txt "$TMP_ROOT/each.log"; then
    ok "trace: files are answered by one --each-from run, and a file it leaves unanswered by its own run"
  else
    fail "trace: --each-from answered [$(cat "$TMP_ROOT/each.log" 2>/dev/null)]"
  fi
  gaps="$(cat "$TMP_ROOT/out/gaps.tsv" 2>/dev/null)"
  want=$'suites/reader.test.sh\tdata/hidden.txt\tselects no suite\nsuites/zz-outside.test.sh\tdata/unmapped.txt\tunmapped: the fallback corpus does not run this suite'
  if [[ "$rc" -eq 2 ]]; then
    ok "trace: exits 2 when a selector error occurs, even alongside gaps"
  else
    fail "trace: exit $rc, want 2 (selector error on data/broken.txt): $(cat "$TMP_ROOT/trace.log")"
  fi
  if [[ "$gaps" == "$want" ]]; then
    ok "trace: gaps are the read that selects no suite, the unmapped-to-suite read and the unmapped read of a suite the fallback does not run (mapped, recorded no-suite, fallback-run, unchecked, untracked, self, root toolchain files and nested .gitignore/.gitattributes are not)"
  else
    fail "trace: gaps.tsv [$gaps] want [$want]"
  fi
  if grep -q '2 gap(s) in 2 suite(s)' "$TMP_ROOT/summary.md" 2>/dev/null &&
    grep -q '\*\*Trace error\*\*: 1 file(s)' "$TMP_ROOT/summary.md" 2>/dev/null; then
    ok "trace: the gap count and trace error both reach the step summary"
  else
    fail "trace: missing gap count or trace error in step summary: $(cat "$TMP_ROOT/summary.md" 2>/dev/null)"
  fi
  if grep -qxF $'data/broken.txt\tnot checked: selector exit 3' "$TMP_ROOT/out/verdicts.tsv" 2>/dev/null &&
    grep -q '; 1 not checked against the selector' "$TMP_ROOT/out/report.md"; then
    ok "trace: a selector error is a 'not checked' verdict with its reason, counted apart from gaps"
  else
    fail "trace: verdicts.tsv [$(cat "$TMP_ROOT/out/verdicts.tsv" 2>/dev/null)]"
  fi
  if [[ "$(cut -f1,2 "$TMP_ROOT/out/suites.tsv")" == $'suites/quiet.test.sh\t0\nsuites/reader.test.sh\t0\nsuites/zz-outside.test.sh\t0' ]]; then
    ok "trace: suites.tsv records every traced suite and its exit, and no eval fixture or audit suite"
  else
    fail "trace: suites.tsv [$(cat "$TMP_ROOT/out/suites.tsv")]"
  fi

  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary-gaps.md" \
    bash "$AUDIT" trace --out "$TMP_ROOT/out-gaps-only" suites/zz-outside.test.sh) >"$TMP_ROOT/trace-gaps.log" 2>&1 || rc=$?
  if [[ "$rc" -eq 1 ]] && grep -q '1 gap(s) in 1 suite(s)' "$TMP_ROOT/summary-gaps.md" 2>/dev/null &&
    ! grep -q '\*\*Trace error\*\*' "$TMP_ROOT/summary-gaps.md" 2>/dev/null; then
    ok "trace: gaps only (no selector error) exits 1 and reports gaps without a trace error"
  else
    fail "trace: gaps only exit $rc, want 1: $(cat "$TMP_ROOT/trace-gaps.log")"
  fi

  printf '%s\n' '#!/usr/bin/env bash' 'cat data/broken.txt' >"$t/suites/broken-only.test.sh"
  git -C "$t" add suites/broken-only.test.sh && git -C "$t" commit -qm "add broken-only suite"
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" \
    bash "$AUDIT" trace --out "$TMP_ROOT/out-err-only" suites/broken-only.test.sh) >"$TMP_ROOT/trace-err.log" 2>&1 || rc=$?
  if [[ "$rc" -eq 2 && ! -s "$TMP_ROOT/out-err-only/gaps.tsv" ]] &&
    grep -q '\*\*Trace error\*\*: 1 file(s)' "$TMP_ROOT/out-err-only/report.md"; then
    ok "trace: selector error with zero gaps exits 2 as a trace error"
  else
    fail "trace: selector-error-only exit $rc, want 2: $(cat "$TMP_ROOT/trace-err.log")"
  fi
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-strict-err" suites/broken-only.test.sh) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 1 ]]; then
    ok "trace --strict: selector error preserves exit 1 for the PR scope gate"
  else
    fail "trace --strict: selector error exit $rc, want 1"
  fi
  git -C "$t" reset -q --hard HEAD~1

  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" \
    bash "$AUDIT" trace --shard 0/3 --out "$TMP_ROOT/out-shard") >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 && "$(cut -f1 "$TMP_ROOT/out-shard/suites.tsv")" == suites/quiet.test.sh ]]; then
    ok "trace: --shard 0/3 keeps the first of three suites and finds no gap in it"
  else
    fail "trace: --shard 0/3 exit $rc, suites [$(cat "$TMP_ROOT/out-shard/suites.tsv" 2>/dev/null)]"
  fi

  rm "$t/.github/workflows/pr-require-checks.yml"
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" \
    bash "$AUDIT" trace --out "$TMP_ROOT/out-noci") >/dev/null 2>&1 || rc=$?
  git -C "$t" checkout -q -- .github/workflows/pr-require-checks.yml
  if [[ "$rc" -eq 2 ]]; then
    ok "trace: exits 2 when pr-require-checks.yml's unmapped fallback cannot be read"
  else
    fail "trace: no pr-require-checks.yml fallback exit $rc, want 2"
  fi

  mv "$t/.github/workflows/pr-require-checks.yml" "$t/.github/workflows/ci.yml"
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" \
    bash "$AUDIT" trace --shard 0/3 --out "$TMP_ROOT/out-oldci") >/dev/null 2>&1 || rc=$?
  mv "$t/.github/workflows/ci.yml" "$t/.github/workflows/pr-require-checks.yml"
  if [[ "$rc" -eq 0 && "$(cut -f1 "$TMP_ROOT/out-oldci/suites.tsv")" == suites/quiet.test.sh ]]; then
    ok "trace: a tree from before the rename reads the fallback from ci.yml"
  else
    fail "trace: ci.yml-named fallback exit $rc, want 0"
  fi

  echo 'def test_v(): pass' >"$t/suites/test_v.py"
  mkdir -p "$t/.work/venv/bin"
  # shellcheck disable=SC2016 # the stub's $1 is its own argument, written literally
  printf '%s\n' '#!/usr/bin/env bash' '[[ $1 == -I ]] && exit 0' "echo \"\$*\" >>'$TMP_ROOT/venv.log'" \
    >"$t/.work/venv/bin/python"
  chmod +x "$t/.work/venv/bin/python"
  rc=0
  (cd "$t" && env -u SETUP_ENV_VENV SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-selector.sh" \
    bash "$AUDIT" trace --out "$TMP_ROOT/out-py" suites/test_v.py) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 && "$(cat "$TMP_ROOT/venv.log" 2>/dev/null)" == "-m pytest -q -p no:cacheprovider suites/test_v.py" ]]; then
    ok "trace: a Python suite runs under the setup-env venv's python when python3 is not the pick"
  else
    fail "trace: Python suite exit $rc, venv log [$(cat "$TMP_ROOT/venv.log" 2>/dev/null)]"
  fi

  base_sha="$(git -C "$t" rev-parse HEAD)"
  echo declared >"$t/data/declared.txt"
  printf '%s\n' '#!/usr/bin/env bash' 'cat data/hidden.txt' >"$t/suites/undeclared.test.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'cat data/declared.txt' >"$t/suites/declared.test.sh"
  printf '%s\n' "import { readFileSync } from 'node:fs';" "import { test } from 'node:test';" \
    "test('reads', () => { readFileSync('data/declared.txt', 'utf8'); });" >"$t/suites/node.test.mjs"
  printf '%s\n' "import { readFileSync } from 'node:fs';" "import { test } from 'node:test';" \
    "const path: string = 'data/declared.txt';" \
    "test('reads ts', () => { readFileSync(path, 'utf8'); });" >"$t/suites/typed.test.ts"
  printf '%s\n' "import { test } from 'node:test';" "test('wrapped', () => {});" >"$t/suites/wrapped.test.mjs"
  printf '%s\n' '#!/usr/bin/env bash' 'node --test suites/wrapped.test.mjs' >"$t/suites/wrapped.test.sh"
  echo 'def test_f(): pass' >"$t/plugins/x/evals/fixtures/test_fake.py"
  echo '# changed' >>"$t/scripts/selection-audit.test.sh"
  git -C "$t" add data/declared.txt suites/undeclared.test.sh suites/declared.test.sh suites/node.test.mjs \
    suites/typed.test.ts suites/wrapped.test.mjs suites/wrapped.test.sh plugins/x/evals/fixtures/test_fake.py scripts/selection-audit.test.sh &&
    git -C "$t" commit -qm change
  got="$(cd "$t" && bash "$AUDIT" changed --base "$base_sha" 2>&1)"
  want=$'suites/declared.test.sh\nsuites/node.test.mjs\nsuites/typed.test.ts\nsuites/undeclared.test.sh\nsuites/wrapped.test.sh'
  if [[ "$got" == "$want" ]]; then
    ok "changed: lists the added suites (including .test.ts), a wrapped .test.mjs as its wrapper, and no eval fixture or strace-running suite"
  else
    fail "changed: got [$got] want [$want]"
  fi
  cat >"$TMP_ROOT/stub-changed.sh" <<'EOF'
#!/usr/bin/env bash
# data/declared.txt is declared by the suites that read it; anything else selects nothing.
case "${!#}" in
data/declared.txt) printf '%s\n' suites/declared.test.sh suites/node.test.mjs suites/typed.test.ts ;;
esac
EOF
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-undeclared" suites/undeclared.test.sh) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 1 && "$(cat "$TMP_ROOT/out-undeclared/gaps.tsv")" == $'suites/undeclared.test.sh\tdata/hidden.txt\tselects no suite' ]]; then
    ok "changed suite: an undeclared read fails the trace and names the suite and the file"
  else
    fail "changed suite: undeclared exit $rc, gaps [$(cat "$TMP_ROOT/out-undeclared/gaps.tsv" 2>/dev/null)]"
  fi
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-declared" suites/declared.test.sh suites/node.test.mjs suites/typed.test.ts) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 && "$(cut -f1,2 "$TMP_ROOT/out-declared/suites.tsv")" == $'suites/declared.test.sh\t0\nsuites/node.test.mjs\t0\nsuites/typed.test.ts\t0' ]] &&
    grep -qxF $'suites/node.test.mjs\tdata/declared.txt' "$TMP_ROOT/out-declared/edges.tsv" &&
    grep -qxF $'suites/typed.test.ts\tdata/declared.txt' "$TMP_ROOT/out-declared/edges.tsv"; then
    ok "changed suite: declared reads pass, and .test.mjs/.test.ts suites run under node --test and their reads count"
  else
    fail "changed suite: declared exit $rc, suites [$(cat "$TMP_ROOT/out-declared/suites.tsv" 2>/dev/null)], edges [$(cat "$TMP_ROOT/out-declared/edges.tsv" 2>/dev/null)]"
  fi
  pkg_repo="$TMP_ROOT/pkg-repo"
  git_repo "$pkg_repo"
  mkdir -p "$pkg_repo/pkgs/demo" "$pkg_repo/other" "$pkg_repo/scripts"
  echo 'pkgs/demo' >"$pkg_repo/scripts/outside-node-packages.txt"
  echo 'export const x = 1;' >"$pkg_repo/pkgs/demo/lib.ts"
  echo 'outside' >"$pkg_repo/other/outside.txt"
  printf '%s\n' "import { readFileSync } from 'node:fs';" "import { test } from 'node:test';" \
    "test('inpkg', () => { readFileSync('pkgs/demo/lib.ts', 'utf8'); });" >"$pkg_repo/pkgs/demo/inpkg.test.ts"
  printf '%s\n' "import { readFileSync } from 'node:fs';" "import { test } from 'node:test';" \
    "test('crosspkg', () => { readFileSync('other/outside.txt', 'utf8'); });" >"$pkg_repo/pkgs/demo/crosspkg.test.ts"
  ci_fallback "$pkg_repo"
  git -C "$pkg_repo" add -A && git -C "$pkg_repo" commit -qm base
  rc=0
  (cd "$pkg_repo" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-inpkg" pkgs/demo/inpkg.test.ts) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 && ! -s "$TMP_ROOT/out-inpkg/gaps.tsv" ]]; then
    ok "outside-node-packages: .test.ts reads inside its own package pass without affected-tests edges"
  else
    fail "outside-node-packages inpkg: exit $rc, gaps [$(cat "$TMP_ROOT/out-inpkg/gaps.tsv" 2>/dev/null)]"
  fi
  rc=0
  (cd "$pkg_repo" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-crosspkg" pkgs/demo/crosspkg.test.ts) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 1 ]] && grep -qxF $'pkgs/demo/crosspkg.test.ts\tother/outside.txt\tselects no suite' "$TMP_ROOT/out-crosspkg/gaps.tsv"; then
    ok "outside-node-packages: .test.ts reads outside its package still fail trace --strict"
  else
    fail "outside-node-packages crosspkg: exit $rc, gaps [$(cat "$TMP_ROOT/out-crosspkg/gaps.tsv" 2>/dev/null)]"
  fi
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --budget 1 --out "$TMP_ROOT/out-budget" suites/declared.test.sh) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 1 ]] && grep -qxF -- "- \`suites/declared.test.sh\`" "$TMP_ROOT/out-budget/report.md"; then
    ok "trace --strict: a suite the budget left untraced is named in the report and fails the trace"
  else
    fail "trace --strict: budget exit $rc, report [$(cat "$TMP_ROOT/out-budget/report.md" 2>/dev/null)]"
  fi
  rc=0
  (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --budget 1 --out "$TMP_ROOT/out-budget-lax" suites/declared.test.sh) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    ok "trace: without --strict an untraced suite is reported, not failed (the daily audit's contract)"
  else
    fail "trace: budget without --strict exit $rc, want 0"
  fi
  shards=""
  for k in 0 1; do
    (cd "$t" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
      bash "$AUDIT" trace --strict --shard "$k/2" --out "$TMP_ROOT/out-named-$k" suites/declared.test.sh suites/node.test.mjs) >/dev/null 2>&1 &&
      shards+="$(cut -f1 "$TMP_ROOT/out-named-$k/suites.tsv")|"
  done
  rc=0
  (cd "$t" && bash "$AUDIT" trace --shard 2/3 --out "$TMP_ROOT/out-named-empty" suites/declared.test.sh suites/node.test.mjs) >/dev/null 2>&1 || rc=$?
  if [[ "$shards" == "suites/declared.test.sh|suites/node.test.mjs|" && "$rc" -eq 2 ]]; then
    ok "trace --shard: named suites split across shards, one each, and a shard holding none of them exits 2"
  else
    fail "trace --shard over named suites: shards [$shards], empty-shard exit $rc, want 2"
  fi
  mapfile -t many < <(printf 'suites/many-%03d.test.sh\n' $(seq 1 197))
  : >"$TMP_ROOT/many-legs.tsv"
  for k in $(seq 0 11); do
    (cd "$t" && bash "$AUDIT" trace --budget 1 --shard "$k/12" --out "$TMP_ROOT/out-many-$k" "${many[@]}") >/dev/null 2>&1 &&
      cut -f1 "$TMP_ROOT/out-many-$k/suites.tsv" >>"$TMP_ROOT/many-legs.tsv"
  done
  legs_total=$(wc -l <"$TMP_ROOT/many-legs.tsv")
  legs_unique=$(sort -u "$TMP_ROOT/many-legs.tsv" | wc -l)
  if [[ "$legs_total" -eq 197 && "$legs_unique" -eq 197 ]] &&
    [[ "$(sort -u "$TMP_ROOT/many-legs.tsv")" == "$(printf '%s\n' "${many[@]}")" ]] &&
    [[ "$(wc -l <"$TMP_ROOT/out-many-0/suites.tsv")" -eq 17 && "$(wc -l <"$TMP_ROOT/out-many-11/suites.tsv")" -eq 16 ]]; then
    ok "trace --shard: 197 named suites over 12 legs land each in exactly one leg, 16 or 17 to a leg"
  else
    fail "trace --shard over 197 suites in 12 legs: $legs_total rows, $legs_unique distinct, want 197 of each"
  fi

  lpt="$TMP_ROOT/lpt-repo"
  git_repo "$lpt"
  mkdir -p "$lpt/suites" "$lpt/scripts"
  for sname in heavy med-a med-b small mid u1 u2 u3 u4; do
    printf '%s\n' '#!/usr/bin/env bash' 'true' >"$lpt/suites/$sname.test.sh"
  done
  printf '%s\n' \
    'suites/heavy.test.sh 90' \
    'suites/med-a.test.sh 60' \
    'suites/med-b.test.sh 20' \
    'suites/small.test.sh 5' \
    'suites/mid.test.sh 40' >"$lpt/scripts/suite-seconds.txt"
  ci_fallback "$lpt" suites/heavy.test.sh
  git -C "$lpt" add -A && git -C "$lpt" commit -qm base
  (cd "$lpt" && bash "$AUDIT" trace --budget 1 --shard 0/2 --out "$TMP_ROOT/lpt-0" \
    suites/small.test.sh suites/heavy.test.sh suites/med-a.test.sh suites/med-b.test.sh) >/dev/null 2>&1
  (cd "$lpt" && bash "$AUDIT" trace --budget 1 --shard 1/2 --out "$TMP_ROOT/lpt-1" \
    suites/small.test.sh suites/heavy.test.sh suites/med-a.test.sh suites/med-b.test.sh) >/dev/null 2>&1
  lpt0="$(cut -f1 "$TMP_ROOT/lpt-0/suites.tsv")"
  lpt1="$(cut -f1 "$TMP_ROOT/lpt-1/suites.tsv")"
  if [[ "$lpt0" == "suites/heavy.test.sh" && "$lpt1" == $'suites/med-a.test.sh\nsuites/med-b.test.sh\nsuites/small.test.sh' ]]; then
    ok "trace --shard: LPT packs smaller suites onto the lighter shard instead of alternating by stride"
  else
    fail "trace --shard LPT balance: shard0=[$lpt0] shard1=[$lpt1]"
  fi
  (cd "$lpt" && bash "$AUDIT" trace --budget 1 --shard 0/2 --out "$TMP_ROOT/lpt-unlisted-0" \
    suites/mid.test.sh suites/u1.test.sh suites/u2.test.sh suites/u3.test.sh suites/u4.test.sh) >/dev/null 2>&1
  (cd "$lpt" && bash "$AUDIT" trace --budget 1 --shard 1/2 --out "$TMP_ROOT/lpt-unlisted-1" \
    suites/mid.test.sh suites/u1.test.sh suites/u2.test.sh suites/u3.test.sh suites/u4.test.sh) >/dev/null 2>&1
  ul0="$(cut -f1 "$TMP_ROOT/lpt-unlisted-0/suites.tsv")"
  ul1="$(cut -f1 "$TMP_ROOT/lpt-unlisted-1/suites.tsv")"
  if [[ "$ul0" == $'suites/mid.test.sh\nsuites/u4.test.sh' && "$ul1" == $'suites/u1.test.sh\nsuites/u2.test.sh\nsuites/u3.test.sh' ]]; then
    ok "trace --shard: unlisted suites get positive default weight (15s) and balance across shards"
  else
    fail "trace --shard unlisted weight: shard0=[$ul0] shard1=[$ul1]"
  fi

  mkdir -p "$TMP_ROOT/cutoff-bin"
  cat >"$TMP_ROOT/cutoff-bin/date" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "+%s" ]]; then
  n=0
  [[ -f "$STUB_DATE_STATE" ]] && read -r n <"$STUB_DATE_STATE"
  n=$((n + 1))
  printf '%s\n' "$n" >"$STUB_DATE_STATE"
  if ((n == 1)); then
    echo 1000
  else
    echo "${STUB_DATE_SECOND:?}"
  fi
  exit 0
fi
exec /usr/bin/date "$@"
EOF
  chmod +x "$TMP_ROOT/cutoff-bin/date"
  rm -f "$TMP_ROOT/cutoff-state"
  rc=0
  (cd "$lpt" && PATH="$TMP_ROOT/cutoff-bin:$PATH" STUB_DATE_STATE="$TMP_ROOT/cutoff-state" STUB_DATE_SECOND=1070 \
    SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --budget 100 --out "$TMP_ROOT/cutoff-in" suites/small.test.sh) >/dev/null 2>&1 || rc=$?
  rm -f "$TMP_ROOT/cutoff-state"
  rc_past=0
  (cd "$lpt" && PATH="$TMP_ROOT/cutoff-bin:$PATH" STUB_DATE_STATE="$TMP_ROOT/cutoff-state" STUB_DATE_SECOND=1080 \
    SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --budget 100 --out "$TMP_ROOT/cutoff-past" suites/small.test.sh) >/dev/null 2>&1 || rc_past=$?
  if [[ "$rc" -eq 0 ]] && grep -q $'^suites/small\.test\.sh\t0\t' "$TMP_ROOT/cutoff-in/suites.tsv" &&
    [[ "$rc_past" -eq 1 ]] && grep -q $'^suites/small\.test\.sh\tnot-traced\t' "$TMP_ROOT/cutoff-past/suites.tsv"; then
    ok "trace --budget: tracing cutoff is 4/5 of budget (70/100 traces; 80/100 stops before selector grace)"
  else
    fail "trace --budget 4/5 cutoff: in_rc=$rc in=[$(cat "$TMP_ROOT/cutoff-in/suites.tsv" 2>/dev/null)] past_rc=$rc_past past=[$(cat "$TMP_ROOT/cutoff-past/suites.tsv" 2>/dev/null)]"
  fi

  s="$TMP_ROOT/stale-repo"
  git_repo "$s"
  mkdir -p "$s/suites" "$s/data"
  echo stale >"$s/data/stale.txt"
  printf '%s\n' '#!/usr/bin/env bash' 'git status --porcelain >/dev/null' >"$s/suites/status.test.sh"
  ci_fallback "$s" suites/status.test.sh
  git -C "$s" add -A && git -C "$s" commit -qm base
  find "$s" -path "$s/.git" -prune -o -type f -exec touch -d 2000-01-01 {} +
  rc=0
  (cd "$s" && SELECTION_AUDIT_SELECTOR="$TMP_ROOT/stub-changed.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-stale" suites/status.test.sh) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 ]] && ! grep -qF data/stale.txt "$TMP_ROOT/out-stale/edges.tsv"; then
    ok "trace: a stale index is refreshed first, so git re-hashing tracked files is not counted as the suite's reads"
  else
    fail "trace: stale index exit $rc, edges [$(cat "$TMP_ROOT/out-stale/edges.tsv" 2>/dev/null)]"
  fi
fi

c="$TMP_ROOT/comment-repo"
git_repo "$c"
mkdir -p "$c/suites"
printf '%s\n' '#!/usr/bin/env bash' '# test-scope: data/*' '# Reads the data.' 'cat data/a.txt' >"$c/suites/comment.test.sh"
printf '%s\n' '#!/usr/bin/env bash' '# test-scope: data/*' '# Reads the data.' 'cat data/a.txt' >"$c/suites/scope.test.sh"
printf '%s\n' '#!/usr/bin/env bash' '# Reads the data.' 'cat data/a.txt' >"$c/suites/code.test.sh"
printf '%s\n' '#!/usr/bin/env bash' '# Reads the data.' 'if true; then' >"$c/suites/broken.test.sh"
git -C "$c" add -A && git -C "$c" commit -qm base
comment_base="$(git -C "$c" rev-parse HEAD)"
printf '%s\n' '#!/usr/bin/env bash' '# test-scope: data/*' '' 'cat data/a.txt' >"$c/suites/comment.test.sh"
printf '%s\n' '#!/usr/bin/env bash' '# Reads the data.' 'cat data/a.txt' >"$c/suites/scope.test.sh"
printf '%s\n' '#!/usr/bin/env bash' '# Reads the data.' 'cat data/b.txt' >"$c/suites/code.test.sh"
printf '%s\n' '#!/usr/bin/env bash' 'if true; then' >"$c/suites/broken.test.sh"
git -C "$c" add -A && git -C "$c" commit -qm change
got="$(cd "$c" && bash "$AUDIT" changed --base "$comment_base" 2>"$TMP_ROOT/changed.err")"
want=$'suites/broken.test.sh\nsuites/code.test.sh\nsuites/scope.test.sh'
if [[ "$got" == "$want" ]] && grep -qF '1 suite(s) left out: their change is comment-only' "$TMP_ROOT/changed.err"; then
  ok "changed: a comment-only change is left out and counted; a removed test-scope: line, a code change and an unparsable file stay listed"
else
  fail "changed comment-only: got [$got] want [$want], stderr [$(cat "$TMP_ROOT/changed.err")]"
fi

m="$TMP_ROOT/selected-repo"
git_repo "$m"
mkdir -p "$m/lib" "$m/data" "$m/suites" "$m/scripts"
printf '%s\n' '#!/usr/bin/env bash' 'cat data/known.txt >/dev/null' >"$m/lib/helper.sh"
echo known >"$m/data/known.txt"
echo secret >"$m/data/undeclared.txt"
echo gone >"$m/data/gone.txt"
printf '%s\n' '#!/usr/bin/env bash' 'bash lib/helper.sh' >"$m/suites/app.test.sh"
printf '%s\n' '#!/usr/bin/env bash' 'true' >"$m/suites/deleted-watcher.test.sh"
printf '%s\n' '#!/usr/bin/env bash' '# keep comment' 'true' >"$m/suites/comment.test.sh"
printf '%s\n' '#!/usr/bin/env bash' 'true' >"$m/suites/wrapped.test.sh"
printf '%s\n' 'export const ok = true;' >"$m/suites/wrapped.test.mjs"
printf '%s\n' '#!/usr/bin/env bash' 'true' >"$m/suites/removed.test.sh"
ci_fallback "$m" suites/app.test.sh
cat >"$m/scripts/stub-selector.sh" <<'EOF'
#!/usr/bin/env bash
for arg in "$@"; do
  case "$arg" in
    lib/helper.sh)
      echo suites/app.test.sh
      echo suites/wrapped.test.mjs
      echo suites/removed.test.sh
      echo scripts/selection-audit.test.sh
      ;;
    data/known.txt) echo suites/app.test.sh ;;
    data/gone.txt) echo suites/deleted-watcher.test.sh ;;
    suites/comment.test.sh) echo suites/comment.test.sh ;;
    lib/also-comment.sh) echo suites/comment.test.sh ;;
    lib/boom.sh) exit 3 ;;
  esac
done
exit 0
EOF
git -C "$m" add -A && git -C "$m" commit -qm base
sel_base="$(git -C "$m" rev-parse HEAD)"

printf '%s\n' '#!/usr/bin/env bash' '# updated comment only' 'true' >"$m/suites/comment.test.sh"
git -C "$m" add -A && git -C "$m" commit -qm "comment only"
got="$(cd "$m" && SELECTION_AUDIT_SELECTOR="$m/scripts/stub-selector.sh" bash "$AUDIT" changed --base "$sel_base" --include-selected 2>"$TMP_ROOT/sel-comment.err")"
if [[ -z "$got" ]] && grep -qF '1 suite(s) left out: their change is comment-only' "$TMP_ROOT/sel-comment.err"; then
  ok "changed --include-selected: a comment-only suite diff stays skipped and is not re-selected"
else
  fail "changed --include-selected comment-only: got [$got], stderr [$(cat "$TMP_ROOT/sel-comment.err")]"
fi

echo ok >"$m/lib/also-comment.sh"
git -C "$m" add -A && git -C "$m" commit -qm "also select comment suite"
got="$(cd "$m" && SELECTION_AUDIT_SELECTOR="$m/scripts/stub-selector.sh" bash "$AUDIT" changed --base "$sel_base" --include-selected 2>"$TMP_ROOT/sel-both.err")"
if [[ "$got" == "suites/comment.test.sh" ]] && ! grep -qF 'left out' "$TMP_ROOT/sel-both.err"; then
  ok "changed --include-selected: a comment-only suite also selected by a changed module is included without counting as skipped"
else
  fail "changed --include-selected comment+module: got [$got], stderr [$(cat "$TMP_ROOT/sel-both.err")]"
fi

mod_base="$(git -C "$m" rev-parse HEAD)"
printf '%s\n' '#!/usr/bin/env bash' 'cat data/known.txt data/undeclared.txt >/dev/null' >"$m/lib/helper.sh"
git -C "$m" rm -q suites/removed.test.sh data/gone.txt
git -C "$m" add -A && git -C "$m" commit -qm "helper reads undeclared file"
only_changed="$(cd "$m" && SELECTION_AUDIT_SELECTOR="$m/scripts/stub-selector.sh" bash "$AUDIT" changed --base "$mod_base")"
with_selected="$(cd "$m" && SELECTION_AUDIT_SELECTOR="$m/scripts/stub-selector.sh" bash "$AUDIT" changed --base "$mod_base" --include-selected)"
want_selected=$'suites/app.test.sh\nsuites/deleted-watcher.test.sh\nsuites/wrapped.test.sh'
if [[ -z "$only_changed" && "$with_selected" == "$want_selected" ]]; then
  ok "changed --include-selected: selects unchanged importing suites, normalizes sibling .test.mjs to .test.sh, and drops deleted or untraceable suites"
else
  fail "changed --include-selected module: only_changed=[$only_changed] with_selected=[$with_selected] want=[$want_selected]"
fi

if strace -qq -o /dev/null -e trace=openat true >/dev/null 2>&1; then
  mapfile -t selected_suites <<<"$with_selected"
  rc=0
  (cd "$m" && SELECTION_AUDIT_SELECTOR="$m/scripts/stub-selector.sh" \
    bash "$AUDIT" trace --strict --out "$TMP_ROOT/out-selected" "${selected_suites[@]}") >/dev/null 2>&1 || rc=$?
  sel_gaps="$(cat "$TMP_ROOT/out-selected/gaps.tsv" 2>/dev/null)"
  want_gap=$'suites/app.test.sh\tdata/undeclared.txt\tselects no suite'
  if [[ "$rc" -eq 1 && "$sel_gaps" == "$want_gap" ]]; then
    ok "changed --include-selected + trace --strict: changing an imported module to read an undeclared file fails trace naming that gap"
  else
    fail "changed --include-selected + trace --strict: exit $rc, gaps=[$sel_gaps], want=[$want_gap]"
  fi
fi

boom_base="$(git -C "$m" rev-parse HEAD)"
echo boom >"$m/lib/boom.sh"
git -C "$m" add -A && git -C "$m" commit -qm "selector error"
rc=0
(cd "$m" && SELECTION_AUDIT_SELECTOR="$m/scripts/stub-selector.sh" bash "$AUDIT" changed --base "$boom_base" --include-selected) >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "changed --include-selected: a non-zero selector exit fails with exit 2"
else
  fail "changed --include-selected selector error: exit $rc, want 2"
fi

r="$TMP_ROOT/replay-repo"
git_repo "$r"
mkdir -p "$r/scripts" "$r/suites"
cat >"$r/scripts/affected-tests.sh" <<'EOF'
#!/usr/bin/env bash
# Stub selector: `covered` selects the suite, `odd` is unmapped, anything else selects nothing.
for f in "$@"; do
  case "$f" in
  covered) echo suites/x.test.sh ;;
  odd) echo "UNMAPPED: 1 changed file(s) map to no test suite:" >&2 ;;
  boom) exit 5 ;;
  esac
done
exit 0
EOF
echo 'true' >"$r/suites/x.test.sh"
echo 'true' >"$r/suites/y.test.sh"
ci_fallback "$r" suites/x.test.sh
git -C "$r" add -A && git -C "$r" commit -qm base
good="$(git -C "$r" rev-parse HEAD)"
declare -A sha=()
for f in other covered odd boom; do
  echo "$f" >"$r/$f" && git -C "$r" add -A && git -C "$r" commit -qm "change $f"
  sha[$f]="$(git -C "$r" rev-parse HEAD)"
done

rc=0
out="$(cd "$r" && bash "$AUDIT" replay --suite suites/x.test.sh --good "$good" --bad "${sha[other]}" --out "$TMP_ROOT/rp1" 2>&1)" || rc=$?
if [[ "$rc" -eq 1 && "$out" == *"**Selection miss**"* && "$out" == *"| not selected | change other |"* ]]; then
  ok "replay: no commit selecting the suite is a selection miss, exit 1"
else
  fail "replay miss: exit $rc: $out"
fi

rc=0
out="$(cd "$r" && bash "$AUDIT" replay --suite suites/x.test.sh --good "$good" --bad "${sha[odd]}" --out "$TMP_ROOT/rp2" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 && "$out" == *"Selected by 2 of 3 commit(s)"* && "$out" == *"| selected | change covered |"* &&
  "$out" == *"| selected (unmapped file: the full-corpus fallback runs it) | change odd |"* ]]; then
  ok "replay: a selecting commit and an unmapped fallback that runs the suite both count as selected, exit 0"
else
  fail "replay selected: exit $rc: $out"
fi

rc=0
out="$(cd "$r" && bash "$AUDIT" replay --suite suites/y.test.sh --good "$good" --bad "${sha[odd]}" --out "$TMP_ROOT/rp3" 2>&1)" || rc=$?
if [[ "$rc" -eq 1 && "$out" == *"**Selection miss**"* &&
  "$out" == *"| not selected (unmapped file: the full-corpus fallback does not run it) | change odd |"* ]]; then
  ok "replay: an unmapped fallback that does not run the suite is no selection, exit 1"
else
  fail "replay unmapped outside the fallback: exit $rc: $out"
fi

rc=0
out="$(cd "$r" && bash "$AUDIT" replay --suite suites/y.test.sh --good "${sha[odd]}" --bad "${sha[boom]}" --out "$TMP_ROOT/rp4" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 && "$out" == *"**Inconclusive**: 1 of 1 commit(s)"* && "$out" != *"Selection miss"* &&
  "$out" == *"| error: selector exit 5 | change boom |"* ]]; then
  ok "replay: a selector error is neither a miss nor a selection; the range is inconclusive, exit 0"
else
  fail "replay error: exit $rc: $out"
fi
if [[ -z "$(git -C "$r" worktree list | sed 1d)" ]]; then
  ok "replay: removes its worktree"
else
  fail "replay left a worktree: $(git -C "$r" worktree list)"
fi

stall_base="$(git -C "$r" rev-parse HEAD)"
cat >"$r/scripts/affected-tests.sh" <<'EOF'
#!/usr/bin/env bash
# Stub selector: signals that the replay reached it, then stalls until released.
cd / || exit 1
: >"${REPLAY_STALLED:?}"
for _ in $(seq 1 200); do
  [[ -e "${REPLAY_RELEASE:?}" ]] && break
  sleep 0.05
done
exit 0
EOF
git -C "$r" add -A && git -C "$r" commit -qm "stall the selector"
replay_leak="$TMP_ROOT/replay-leak"
mkdir -p "$replay_leak"
(cd "$r" && TMPDIR="$replay_leak" REPLAY_STALLED="$TMP_ROOT/replay-stalled" REPLAY_RELEASE="$TMP_ROOT/replay-release" \
  exec bash "$AUDIT" replay --suite suites/x.test.sh --good "$stall_base" --bad HEAD --out "$TMP_ROOT/rp-stall") >/dev/null 2>&1 &
replay_pid=$!
for _ in $(seq 1 200); do
  [[ -e "$TMP_ROOT/replay-stalled" ]] && break
  sleep 0.05
done
stalled=no
[[ -e "$TMP_ROOT/replay-stalled" ]] && stalled=yes
kill -TERM "$replay_pid" 2>/dev/null
wait "$replay_pid" 2>/dev/null
: >"$TMP_ROOT/replay-release"
leftover="$(ls -A "$replay_leak")"
if [[ "$stalled" == yes && -z "$leftover" && -z "$(git -C "$r" worktree list | sed 1d)" ]]; then
  ok "replay: terminated mid-replay, it removes its worktree and replay directory"
else
  fail "replay terminated mid-replay left state: stalled=$stalled dir=${leftover:-<none>} worktrees=$(git -C "$r" worktree list | sed 1d)"
fi

# shellcheck disable=SC2016 # workflow text, written literally
printf '%s\n' '          scripts/plan-test-lanes.sh --base "$DIFF_BASE"' >"$r/.github/workflows/pr-require-checks.yml"
cat >"$r/scripts/affected-tests.sh" <<'EOF'
#!/usr/bin/env bash
# Stub selector: `odd2` is unmapped, and --unmapped-corpus adds its corpus, suites/y.test.sh.
[[ "$1" == --unmapped-corpus ]] || exit 9
for f in "$@"; do
  case "$f" in
  odd2)
    echo "UNMAPPED: 1 changed file(s) map to no test suite:" >&2
    echo suites/y.test.sh
    exit 4
    ;;
  esac
done
exit 0
EOF
git -C "$r" add -A && git -C "$r" commit -qm "plan the lanes"
planned_base="$(git -C "$r" rev-parse HEAD)"
echo odd2 >"$r/odd2" && git -C "$r" add -A && git -C "$r" commit -qm "change odd2"
rc=0
out="$(cd "$r" && bash "$AUDIT" replay --suite suites/y.test.sh --good "$planned_base" --bad HEAD --out "$TMP_ROOT/rp5" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 && "$out" == *"| selected | change odd2 |"* ]]; then
  ok "replay: in a planned tree, the unmapped file's language corpus selects its suites"
else
  fail "replay planned corpus: exit $rc: $out"
fi
rc=0
out="$(cd "$r" && bash "$AUDIT" replay --suite suites/x.test.sh --good "$planned_base" --bad HEAD --out "$TMP_ROOT/rp6" 2>&1)" || rc=$?
if [[ "$rc" -eq 1 && "$out" == *"| not selected (unmapped file: its language corpus does not run it) | change odd2 |"* ]]; then
  ok "replay: in a planned tree, a suite outside the unmapped file's corpus is not selected"
else
  fail "replay planned outside the corpus: exit $rc: $out"
fi

mkdir -p "$TMP_ROOT/gh-bin"
cat >"$TMP_ROOT/gh-bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"${GH_CALLS:?}"
case "$*" in
  *"/runs/9 "*) printf '%s\t7\t2026-01-01T00:00:00Z\n' "${GH_BAD:?}" ;;
  *"/workflows/7/runs"*) printf '11\t%s\n12\t%s\n' "${GH_GOOD:?}" "$GH_GOOD" ;;
  *"/runs/9/jobs"*) printf '90\tsuccess\n91\tfailure\n' ;;
  *"/runs/11/jobs"*) printf '110\tsuccess\n' ;;
  *"/runs/12/jobs"*) printf '120\tsuccess\n' ;;
  "run view 9 "*) printf 'FAIL: suites/x.test.sh (exit 1)\nFAIL: suites/y.test.sh (exit 1)\n' ;;
  "run view 11 "*) echo "names no suite" ;;
  "run view 12 "*) printf 'PASS suites/x.test.sh\nPASS suites/y.test.sh\n' ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$TMP_ROOT/gh-bin/gh"
rc=0
out="$(cd "$r" && env -u RUNNER_TEMP PATH="$TMP_ROOT/gh-bin:$PATH" GH_CALLS="$TMP_ROOT/gh-calls" GH_BAD="${sha[covered]}" GH_GOOD="$good" \
  bash "$AUDIT" red-replay --run-id 9 --repo o/r --out "$TMP_ROOT/red" 2>&1)" || rc=$?
# shellcheck disable=SC2016 # false-positive: the backticks are literal Markdown code spans
if [[ "$rc" -eq 1 && "$out" == *"2 failing suite(s) found"* && "$out" == *'### `suites/x.test.sh`'*"Selected by 1 of 2 commit(s)"* &&
  "$out" == *'### `suites/y.test.sh`'*"**Selection miss**"* && ! -e "$TMP_ROOT/red/logs/9.90.log" ]]; then
  ok "red-replay: replays each failing suite since the last green run that names it"
else
  fail "red-replay: exit $rc: $out"
fi
listed="$(grep -c '/jobs?' "$TMP_ROOT/gh-calls")"
if [[ "$listed" -eq 3 ]]; then
  ok "red-replay: lists each run's jobs once, however many suites failed"
else
  fail "red-replay: listed jobs $listed time(s), want 3"
fi

for args in "trace --shard 2/2" "bogus" "replay --suite x"; do
  rc=0
  # shellcheck disable=SC2086 # each case is a word list on purpose
  (cd "$r" && bash "$AUDIT" $args) >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    ok "usage: '$args' exits 2"
  else
    fail "usage: '$args' exit $rc, want 2"
  fi
done

test_harness::report
