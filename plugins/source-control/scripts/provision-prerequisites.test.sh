#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STEP="$SCRIPT_DIR/provision-prerequisites.sh"
LISTER="$SCRIPT_DIR/provision-prerequisites.mjs"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

command -v node >/dev/null 2>&1 || skip_suite "node not available"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

fake_bin="$TEST_TMPDIR/fake-npm-bin"
mkdir -p "$fake_bin"
cat >"$fake_bin/npm" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >>"$FAKE_NPM_LOG"
mkdir -p node_modules/fake-pkg && : >node_modules/fake-pkg/package.json
exit "${FAKE_NPM_EXIT:-0}"
EOF
chmod +x "$fake_bin/npm"

tree() {
  local t="$TEST_TMPDIR/$1"
  mkdir -p "$t/.claude/ecosystems" "$t/docs/conventions/ecosystems" "$t/tools"
  printf '{}\n' >"$t/package-lock.json"
  printf '{}\n' >"$t/tools/package-lock.json"
  cat >"$t/docs/conventions/ecosystems/typescript.yaml" <<'EOF'
globs: ["*.ts"]
check-cmd: "npx --no biome check ."
requires:
  check-cmd:
    - name: root toolchain
      probe: "test -d node_modules/fake-pkg"
      install:
        manager: npm
        lockfile: package-lock.json
    - name: tools packages
      probe: "test -d tools/node_modules/fake-pkg"
      hint: "npm ci in tools/"
EOF
  printf '%s' "$t"
}

t=$(tree list-basic)
out=$(node "$LISTER" list "$t" 2>"$TEST_TMPDIR/err-list.txt")
assert_exit "list: exits 0" 0 "$?"
assert_eq "list: one line for the install entry, none for the report-only one" \
  ".	root toolchain	package-lock.json" "$out"

cat >"$t/.claude/ecosystems/node.yaml" <<'EOF'
globs: ["*.mjs"]
gates:
  - name: policy
    cmd: "node tools/policy.mjs"
    requires:
      - name: policy packages
        probe: "test -d tools/node_modules/fake-pkg"
        install:
          manager: npm
          lockfile: tools/package-lock.json
EOF
out=$(node "$LISTER" list "$t" 2>/dev/null)
assert_contains "list: a gate's install entry in a legacy-location record absent from the new home is listed" "$out" "tools	policy packages	tools/package-lock.json"

cat >"$t/.claude/ecosystems/typescript.yaml" <<'EOF'
globs: ["*.ts"]
requires:
  check-cmd:
    - name: legacy shadowed
      probe: "true"
      install:
        manager: npm
        lockfile: tools/package-lock.json
EOF
out=$(node "$LISTER" list "$t" 2>"$TEST_TMPDIR/err-shadow.txt")
assert_not_contains "list: a legacy record with a new-home file of the same name is not read" "$out" "legacy shadowed"
assert_contains "list: the shadowed legacy record is named with the file that wins" "$(cat "$TEST_TMPDIR/err-shadow.txt")" \
  ".claude/ecosystems/typescript.yaml is not read: docs/conventions/ecosystems/typescript.yaml takes its place"

o=$(tree list-org)
printf '{}\n' >"$o/tools/npm-shrinkwrap.json"
records="$o/docs/conventions/ecosystems"
org_file="$TEST_TMPDIR/standards/docs/conventions/ecosystems/typescript.org.yaml"
org_row="typescript	$org_file	acme/standards:docs/conventions/ecosystems/typescript.org.yaml"
mkdir -p "${org_file%/*}"
list_over_org() { node "$LISTER" list "$o" "$org_row"; }
org_record() {
  cat >"$org_file" <<'EOF'
globs: ["*.ts"]
check-cmd: "npx --no biome check ."
requires:
  check-cmd:
    - name: org check packages
      probe: "true"
      install:
        manager: npm
        lockfile: package-lock.json
gates:
  - name: policy
    cmd: "node tools/policy.mjs"
    requires:
      - name: org gate packages
        probe: "true"
        install:
          manager: npm
          lockfile: tools/package-lock.json
EOF
}
org_record
ORG_CHECK=".	org check packages	package-lock.json"
ORG_GATE="tools	org gate packages	tools/package-lock.json"
rm "$records/typescript.yaml"
assert_eq "list: an org record alone is read" "$ORG_CHECK"$'\n'"$ORG_GATE" "$(list_over_org 2>&1)"

printf 'test-cmd: "node --test"\n' >"$records/typescript.yaml"
assert_eq "list: a team file that sets another key keeps every org entry" "$ORG_CHECK"$'\n'"$ORG_GATE" "$(list_over_org 2>&1)"

printf 'check-cmd: "tsc"\nrequires:\n  check-cmd: null\n' >"$records/typescript.yaml"
assert_eq "list: a team file that clears the command's prerequisites drops only that org entry" "$ORG_GATE" "$(list_over_org 2>&1)"

printf 'gates: []\n' >"$records/typescript.yaml"
assert_eq "list: a team gates list replaces the org one" "$ORG_CHECK" "$(list_over_org 2>&1)"

rm "$records/typescript.yaml"
printf 'gates: []\n' >"$records/typescript.local.yaml"
assert_eq "list: a personal file overrides the org entry too" "$ORG_CHECK" "$(list_over_org 2>&1)"
rm "$records/typescript.local.yaml"

printf 'gates: []\n' >"$o/.claude/ecosystems/typescript.yaml"
assert_eq "list: a team file still at the legacy location overrides the org entry" "$ORG_CHECK" "$(list_over_org 2>&1)"
rm "$o/.claude/ecosystems/typescript.yaml"

printf 'gates: {bad\n' >"$records/typescript.yaml"
out=$(list_over_org 2>"$TEST_TMPDIR/err-org.txt")
assert_eq "list: a team file that does not parse overrides nothing" "$ORG_CHECK"$'\n'"$ORG_GATE" "$out"
assert_contains "list: the team file that does not parse is named" "$(cat "$TEST_TMPDIR/err-org.txt")" "docs/conventions/ecosystems/typescript.yaml: not read"

parse_error="$(cat "$TEST_TMPDIR/err-org.txt")"
assert_contains "list: the unparsable team file's message gives the fix" "$parse_error" "Correct the YAML in docs/conventions/ecosystems/typescript.yaml"
assert_contains "list: the unparsable team file's message rules out editing the organization's record" "$parse_error" "an edit to the organization's record does not fix this"

cat >"$org_file" <<'EOF'
globs: ["*.ts"]
requires:
  check-cmd:
    - name: org check packages
      probe: "true"
      install:
        manager: npm
        lockfile: package-lock.json
EOF
printf 'check-cmd: null\nrequires:\n  check-cmd: null\n' >"$records/typescript.yaml"
assert_eq "list: clearing the only declared install does not bring back the root lockfile" "" "$(list_over_org 2>&1)"

rm "$records/typescript.yaml"
org_record
cp "$org_file" "$records/typescript.org.yaml"
assert_eq "list: a copy of the organization's record in the repository is not read" \
  ".	the root lockfile	package-lock.json	undeclared" "$(node "$LISTER" list "$o" 2>&1)"
rm "$records/typescript.org.yaml"

printf 'standards_repository: acme/standards\n' >"$o/docs/conventions/source-control.yaml"
printf 'x\n' >"$o/a.ts"
for merged in "$o" "$TEST_TMPDIR/standards"; do
  git init -q -b main "$merged"
  git -C "$merged" add -A
  git -C "$merged" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m "state"
  git -C "$merged" update-ref refs/remotes/origin/main HEAD
done
rm "$o/tools/npm-shrinkwrap.json"
log="$TEST_TMPDIR/npm-org.log"
STANDARDS_DIR="$TEST_TMPDIR/standards" PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$o" 2>"$TEST_TMPDIR/err-org-step.txt"
assert_exit "step: the organization's install entries succeed" 0 "$?"
assert_eq "step: the organization's install entries are read from the standards checkout" "$o
$o/tools" "$(cut -d'|' -f1 "$log" 2>/dev/null)"
rm -r "$o/node_modules" "$o/tools/node_modules" "$log"
STANDARDS_DIR="$TEST_TMPDIR/none" PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$o" 2>"$TEST_TMPDIR/err-no-org.txt"
assert_exit "step: no checkout of the standards repository fails nothing" 0 "$?"
assert_contains "step: and the missing checkout is named with its fix" "$(cat "$TEST_TMPDIR/err-no-org.txt")" "Fix: set it to a clone of acme/standards"

bad=$(tree list-bad)
cat >"$bad/docs/conventions/ecosystems/typescript.yaml" <<'EOF'
globs: ["*.ts"]
requires:
  check-cmd:
    - name: extra key
      probe: "true"
      install:
        manager: npm
        lockfile: package-lock.json
        command: "npm install"
    - name: other manager
      probe: "true"
      install:
        manager: uv
        lockfile: package-lock.json
    - name: escapes
      probe: "true"
      install:
        manager: npm
        lockfile: ../package-lock.json
    - name: absent lockfile
      probe: "true"
      install:
        manager: npm
        lockfile: missing/package-lock.json
EOF
out=$(node "$LISTER" list "$bad" 2>"$TEST_TMPDIR/err-bad.txt")
assert_exit "list: entries outside the contract still exit 0" 0 "$?"
assert_eq "list: no entry outside the contract is listed" "" "$out"
err=$(cat "$TEST_TMPDIR/err-bad.txt")
assert_contains "list: an unknown install key is named" "$err" "extra key: install holds an unknown key: command"
assert_contains "list: a manager other than npm is named" "$err" "other manager: install.manager must be npm"
assert_contains "list: a lockfile outside the repository is named" "$err" "must be a repo-relative path"
assert_contains "list: a missing lockfile is named" "$err" "missing/package-lock.json does not exist"

node "$LISTER" list >/dev/null 2>&1
assert_exit "list: no repository is a usage error" 2 "$?"

t=$(tree step-ok)
log="$TEST_TMPDIR/npm-ok.log"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$t" 2>"$TEST_TMPDIR/err-ok.txt"
assert_exit "step: a declared install succeeds" 0 "$?"
assert_eq "step: npm ci runs once, in the lockfile's directory, with scripts off" \
  "$t|ci --ignore-scripts --no-audit --no-fund" "$(cat "$log" 2>/dev/null)"
(cd "$t" && test -d node_modules/fake-pkg)
assert_exit "step: the entry's probe now finds the prerequisite" 0 "$?"
assert_file_absent "step: the report-only entry's lockfile is not installed" "$t/tools/node_modules"
assert_not_contains "step: a declared lockfile prints no fallback notice" "$(cat "$TEST_TMPDIR/err-ok.txt")" "no ecosystem record declares"

NOTICE_FIX="declare it under requires.<command>[].install in docs/conventions/ecosystems/<ecosystem>.yaml; this fallback ends at the ecosystem-commands contract's next major version"
t="$TEST_TMPDIR/undeclared"
mkdir -p "$t"
printf '{}\n' >"$t/package-lock.json"
log="$TEST_TMPDIR/npm-undeclared.log"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$t" 2>"$TEST_TMPDIR/err-undeclared.txt"
assert_exit "fallback: an undeclared root lockfile exits 0" 0 "$?"
assert_eq "fallback: an undeclared root lockfile installs once at the root, with scripts off" \
  "$t|ci --ignore-scripts --no-audit --no-fund" "$(cat "$log" 2>/dev/null)"
err=$(cat "$TEST_TMPDIR/err-undeclared.txt")
assert_contains "fallback: the notice names the lockfile" "$err" "package-lock.json is installed though no ecosystem record declares it"
assert_contains "fallback: the notice names the fix and the end" "$err" "$NOTICE_FIX"
assert_eq "fallback: the notice is printed once" "1" "$(grep -c 'no ecosystem record declares' "$TEST_TMPDIR/err-undeclared.txt")"

t="$TEST_TMPDIR/undeclared-shrinkwrap"
mkdir -p "$t"
printf '{}\n' >"$t/package-lock.json"
printf '{}\n' >"$t/npm-shrinkwrap.json"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$TEST_TMPDIR/npm-undeclared-sw.log" bash "$STEP" "$t" 2>"$TEST_TMPDIR/err-undeclared-sw.txt"
assert_contains "fallback: with both root lockfiles the notice names npm-shrinkwrap.json, which npm reads" \
  "$(cat "$TEST_TMPDIR/err-undeclared-sw.txt")" "npm-shrinkwrap.json is installed though no ecosystem record declares it"

t="$TEST_TMPDIR/no-lockfile"
mkdir -p "$t"
log="$TEST_TMPDIR/npm-no-lockfile.log"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$t" 2>/dev/null
assert_exit "step: no record and no root lockfile exits 0" 0 "$?"
assert_file_absent "step: no record and no root lockfile runs no npm" "$log"

t=$(tree other-declared)
cat >"$t/docs/conventions/ecosystems/typescript.yaml" <<'EOF'
globs: ["*.ts"]
requires:
  check-cmd:
    - name: tools packages
      probe: "test -d tools/node_modules/fake-pkg"
      install:
        manager: npm
        lockfile: tools/package-lock.json
EOF
log="$TEST_TMPDIR/npm-other.log"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$t" 2>"$TEST_TMPDIR/err-other.txt"
assert_eq "no fallback: a record declaring another lockfile installs only that one" \
  "$t/tools|ci --ignore-scripts --no-audit --no-fund" "$(cat "$log" 2>/dev/null)"
assert_file_absent "no fallback: the undeclared root lockfile is not installed" "$t/node_modules"
assert_not_contains "no fallback: no notice is printed" "$(cat "$TEST_TMPDIR/err-other.txt")" "no ecosystem record declares"

t=$(tree broken-declared)
cat >"$t/docs/conventions/ecosystems/typescript.yaml" <<'EOF'
globs: ["*.ts"]
requires:
  check-cmd:
    - name: misspelled
      probe: "true"
      install:
        manager: npm
        lockfile: missing/package-lock.json
EOF
log="$TEST_TMPDIR/npm-broken.log"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" "$t" 2>/dev/null
assert_file_absent "no fallback: a declaration that is skipped still turns the fallback off" "$log"

t=$(tree step-fail)
log="$TEST_TMPDIR/npm-fail.log"
PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" FAKE_NPM_EXIT=7 bash "$STEP" "$t" 2>"$TEST_TMPDIR/err-fail.txt"
assert_exit "step: a failed install exits 1" 1 "$?"
err=$(cat "$TEST_TMPDIR/err-fail.txt")
assert_contains "step: the warning names the entry and npm's exit" "$err" "npm ci failed (exit 7); root toolchain (package-lock.json) not provisioned"
assert_contains "step: the warning names the command that installs it" "$err" "run npm ci --ignore-scripts --no-audit --no-fund in $t"
rm -rf "${t:?}/node_modules"
(cd "$t" && test -d node_modules/fake-pkg)
assert_exit "step: after a failed install the probe still reports absent" 1 "$?"

node_only="$TEST_TMPDIR/node-only-bin"
mkdir -p "$node_only"
ln -s "$(node -p process.execPath)" "$node_only/node"
no_npm_path="$node_only"
IFS=: read -r -a path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ -n "$d" && ! -x "$d/npm" ]] && no_npm_path="$no_npm_path:$d"
done
if PATH="$no_npm_path" command -v node >/dev/null 2>&1 && PATH="$no_npm_path" command -v bash >/dev/null 2>&1; then
  t=$(tree step-nonpm)
  PATH="$no_npm_path" "$(command -v bash)" "$STEP" "$t" 2>"$TEST_TMPDIR/err-nonpm.txt"
  assert_exit "step: no npm exits 1" 1 "$?"
  assert_contains "step: no npm names the entry" "$(cat "$TEST_TMPDIR/err-nonpm.txt")" "npm is not on PATH; root toolchain (package-lock.json) not provisioned"
else
  skip_case "npm shares a PATH directory with bash; cannot hide it"
fi

if command -v flock >/dev/null 2>&1 && cp -al --help >/dev/null 2>&1; then
  seeds="$TEST_TMPDIR/seeds"
  log="$TEST_TMPDIR/npm-seed.log"
  one=$(tree seed-one)
  two=$(tree seed-two)
  PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" --seed-root "$seeds" "$one" 2>/dev/null
  PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" --seed-root "$seeds" "$two" 2>"$TEST_TMPDIR/err-seed.txt"
  assert_exit "seed: the second tree succeeds" 0 "$?"
  assert_eq "seed: npm ci ran once for two trees" "1" "$(wc -l <"$log" | tr -d ' ')"
  assert_contains "seed: the install ran with scripts off" "$(cat "$log")" "ci --ignore-scripts --no-audit --no-fund"
  if [[ "$one/node_modules/fake-pkg/package.json" -ef "$two/node_modules/fake-pkg/package.json" ]]; then
    pass "seed: both trees hard-link the same file"
  else
    fail "seed: both trees hard-link the same file" "same inode" "different files"
  fi

  seeds="$TEST_TMPDIR/seeds-shrinkwrap"
  log="$TEST_TMPDIR/npm-shrinkwrap.log"
  one=$(tree shrinkwrap-one)
  two=$(tree shrinkwrap-two)
  printf '{"a":1}\n' >"$one/npm-shrinkwrap.json"
  printf '{"a":2}\n' >"$two/npm-shrinkwrap.json"
  PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" --seed-root "$seeds" "$one" 2>/dev/null
  PATH="$fake_bin:$PATH" FAKE_NPM_LOG="$log" bash "$STEP" --seed-root "$seeds" "$two" 2>/dev/null
  assert_eq "seed: a different npm-shrinkwrap.json builds its own seed" "2" "$(wc -l <"$log" | tr -d ' ')"
else
  skip_case "flock or a hard-linking cp -al is unavailable; the shared seed is not used here"
fi

bash "$STEP" >/dev/null 2>&1
assert_exit "step: no tree is a usage error" 2 "$?"

t=$(tree flag-last)
for flag in --cap --seed-root; do
  timeout 10 bash "$STEP" "$t" "$flag" >/dev/null 2>"$TEST_TMPDIR/err-flag-last.txt"
  assert_exit "step: $flag with no value is a usage error" 2 "$?"
  assert_contains "step: $flag with no value is named" "$(cat "$TEST_TMPDIR/err-flag-last.txt")" "$flag needs a value"
done

t_auto=$(tree auto-ecosystems)
mkdir -p "$t_auto/tools/sub"
printf '{}\n' >"$t_auto/tools/sub/package-lock.json"
cat >"$t_auto/automation.json" <<'JSON'
{
  "conventions": {
    "ecosystems": {
      "typescript": {
        "requires": {
          "check-cmd": [
            {
              "name": "biome",
              "install": { "manager": "npm", "lockfile": "tools/sub/package-lock.json" }
            }
          ]
        }
      }
    }
  }
}
JSON
out="$(node "$LISTER" list "$t_auto" 2>"$TEST_TMPDIR/err-auto.txt")"
assert_exit "list: automation.json#conventions.ecosystems exits 0" 0 "$?"
assert_eq "list: automation.json#conventions.ecosystems install entry is listed" "$(printf 'tools/sub\tbiome\ttools/sub/package-lock.json')" "$out"

org_record
auto_org=$(tree auto-over-org)
rm -r "$auto_org/docs/conventions/ecosystems"
printf '{}\n' >"$auto_org/tools/package-lock.json"
list_auto() {
  printf '{"conventions":{"ecosystems":{"typescript":%s}}}\n' "$1" >"$auto_org/automation.json"
  node "$LISTER" list "$auto_org" "$org_row" 2>&1
}
assert_eq "list: an automation.json record that sets another key keeps every org entry" "$ORG_CHECK"$'\n'"$ORG_GATE" "$(list_auto '{"test-cmd":"node --test"}')"
assert_eq "list: an automation.json null prerequisite drops only that org entry" "$ORG_GATE" "$(list_auto '{"requires":{"check-cmd":null}}')"
assert_eq "list: an automation.json gates list replaces the org one" "$ORG_CHECK" "$(list_auto '{"gates":[]}')"

forged='{"requires":{"check-cmd":[{"name":"a\n../../outside\tb\tpackage-lock.json","install":{"manager":"npm","lockfile":"package-lock.json"}}]},"gates":[]}'
assert_eq "list: a control character in a name forges no plan row" ".	a ../../outside b package-lock.json	package-lock.json" "$(list_auto "$forged")"
assert_contains "list: a control character in a lockfile path is refused" \
  "$(list_auto '{"requires":{"check-cmd":[{"name":"a","install":{"manager":"npm","lockfile":"x\n/package-lock.json"}}]}}')" "install.lockfile holds a control character; skipped"

[[ $FAILED -eq 0 ]] || exit 1
