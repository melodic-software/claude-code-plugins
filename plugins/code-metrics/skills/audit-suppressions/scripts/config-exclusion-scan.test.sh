#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCANNER="$DIR/config-exclusion-scan.py"
ROOT="$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null || true)"
SCHEMA="$ROOT/docs/contracts/candidate-handoff/candidate-handoff.schema.json"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

CASE_NUM=0
FAILED=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  %s\n' "$1" "$2"
}
assert_eq() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    pass "$name"
  else
    fail "$name" "expected: [$want], actual: [$got]"
  fi
}

REPO="$TMP/repo"
mkdir -p "$REPO/.github" "$REPO/ignored-clone"
g() { git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
g init -q -b main

printf '%s\n' 'ignored-clone/' >"$REPO/.gitignore"
printf '%s\n' \
  'rules:' \
  '  artipacked:' \
  '    # artifact contains only build logs' \
  '    disable: true' \
  '  unpinned-uses:' \
  '    ignore:' \
  '      - ci.yml:10' \
  '      - release.yml:20 # internal reusable workflow' \
  >"$REPO/.github/zizmor.yml"

printf '%s\n' \
  '[lint]' \
  '# legacy line lengths' \
  'ignore = ["E501"]' \
  'exclude = ["generated/**"]' \
  '[lint.per-file-ignores]' \
  '"tests/**" = ["S101"] # asserts are standard in tests' \
  >"$REPO/ruff.toml"

printf '%s\n' \
  'disable=SC2086' \
  '# intentional word splitting' \
  'disable=SC2046' \
  >"$REPO/.shellcheckrc"

printf '%s\n' \
  '{' \
  '  "linter": {' \
  '    "rules": {' \
  '      "noExplicitAny": "off", // interop boundary' \
  '      "noConsole": "off"' \
  '    }' \
  '  }' \
  '}' \
  >"$REPO/biome.jsonc"

printf '%s\n' \
  'disable=SC1091' \
  >"$REPO/ignored-clone/.shellcheckrc"

g add .gitignore .github/zizmor.yml ruff.toml .shellcheckrc biome.jsonc
g commit -q -m init

out="$(python3 "$SCANNER" --repo "$REPO" --json)"
rc=$?
assert_eq "scanner exits 0 on fixture repo" "0" "$rc"

summary="$(printf '%s' "$out" | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for e in doc["exclusions"]:
    rules = ",".join(e["rules"]) or "-"
    target = e["target"] or "-"
    just = "yes" if e["justified"] else "no"
    print("%s:%d %s %s %s %s %s" % (e["file"], e["line"], e["tool"], e["kind"], rules, target, just))
')"

assert_eq "extracts justified and unjustified config exclusions and skips gitignored clone" \
  ".github/zizmor.yml:4 zizmor rule-disable artipacked - yes
.github/zizmor.yml:7 zizmor per-file-ignore unpinned-uses ci.yml:10 no
.github/zizmor.yml:8 zizmor per-file-ignore unpinned-uses release.yml:20 yes
.shellcheckrc:1 shellcheck rule-disable SC2086 - no
.shellcheckrc:3 shellcheck rule-disable SC2046 - yes
biome.jsonc:4 biome rule-disable noExplicitAny - yes
biome.jsonc:5 biome rule-disable noConsole - no
ruff.toml:3 ruff rule-disable E501 - yes
ruff.toml:4 ruff path-exclusion - generated/** no
ruff.toml:6 ruff per-file-ignore S101 tests/** yes" \
  "$summary"

handoff="$TMP/handoff.json"
python3 "$SCANNER" --repo "$REPO" --json --unattended >"$handoff"
rc=$?
assert_eq "--json --unattended exits 0" "0" "$rc"

unjustified_count="$(python3 -c 'import json, sys; print(len(json.load(open(sys.argv[1]))["candidates"]))' "$handoff")"
assert_eq "--json --unattended emits only unjustified entries as candidates" "4" "$unjustified_count"

if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA" ]]; then
  if check-jsonschema --schemafile "$SCHEMA" "$handoff" >/dev/null 2>&1; then
    pass "candidate-handoff/v1 envelope validates against schema"
  else
    fail "candidate-handoff/v1 envelope validates against schema" "$(check-jsonschema --schemafile "$SCHEMA" "$handoff" 2>&1)"
  fi
else
  pass "candidate-handoff/v1 schema check skipped (check-jsonschema absent)"
fi

out_err="$(python3 "$SCANNER" --repo "$TMP/does-not-exist" --json 2>/dev/null)"
rc=$?
assert_eq "missing --repo exits 2 with empty stdout" "2:" "$rc:$out_err"

COMPACT="$TMP/compact-repo"
PRETTY="$TMP/pretty-repo"
mkdir -p "$COMPACT" "$PRETTY"
printf '%s\n' '{"exclude":["generated/**"],"reportMissingImports":"none"}' >"$COMPACT/pyrightconfig.json"
printf '%s\n' \
  '{' \
  '  "exclude": [' \
  '    "generated/**"' \
  '  ],' \
  '  "reportMissingImports": "none"' \
  '}' \
  >"$PRETTY/pyrightconfig.json"
printf '%s\n' '{"ignorePatterns":["dist/**"],"rules":{"no-console":"off","no-alert":[0]}}' >"$COMPACT/.eslintrc.json"
printf '%s\n' '{"files":{"includes":["**","!vendor/**"]},"linter":{"rules":{"suspicious":{"noExplicitAny":{"level":"off"}}}}}' >"$COMPACT/biome.json"

compact_pyright="$(python3 "$SCANNER" --repo "$COMPACT" --json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for e in doc["exclusions"]:
    if e["file"] == "pyrightconfig.json":
        print("%s %s %s %s %s" % (e["tool"], e["kind"], ",".join(e["rules"]) or "-", e["target"] or "-", e["justified"]))
')"
pretty_pyright="$(python3 "$SCANNER" --repo "$PRETTY" --json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for e in doc["exclusions"]:
    print("%s %s %s %s %s" % (e["tool"], e["kind"], ",".join(e["rules"]) or "-", e["target"] or "-", e["justified"]))
')"
assert_eq "compact single-line pyrightconfig.json produces same exclusions as multi-line" "$pretty_pyright" "$compact_pyright"

compact_all="$(python3 "$SCANNER" --repo "$COMPACT" --json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for e in doc["exclusions"]:
    print("%s:%d %s %s %s %s" % (e["file"], e["line"], e["tool"], e["kind"], ",".join(e["rules"]) or "-", e["target"] or "-"))
')"
assert_eq "compact single-line JSONC extracts all exclusions and rule disables with line 1" \
  ".eslintrc.json:1 eslint path-exclusion - dist/**
.eslintrc.json:1 eslint rule-disable no-alert -
.eslintrc.json:1 eslint rule-disable no-console -
biome.json:1 biome path-exclusion - vendor/**
biome.json:1 biome rule-disable noExplicitAny -
pyrightconfig.json:1 pyright path-exclusion - generated/**
pyrightconfig.json:1 pyright rule-disable reportMissingImports -" \
  "$compact_all"

PLUGIN_ROOT="$DIR"
while [[ "$PLUGIN_ROOT" != "/" && ! -f "$PLUGIN_ROOT/.claude-plugin/plugin.json" ]]; do
  PLUGIN_ROOT="$(dirname "$PLUGIN_ROOT")"
done
floor_pair="$(python3 -c '
import ast, pathlib, sys
def floor(p):
    tree = ast.parse(pathlib.Path(p).read_text(encoding="utf-8"))
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for t in node.targets:
                if isinstance(t, ast.Name) and t.id == "MIN_PYTHON":
                    return ast.unparse(node.value)
    return None
print(floor(sys.argv[1]) == floor(sys.argv[2]))
' "$SCANNER" "$PLUGIN_ROOT/scripts/report.py")"
assert_eq "config-exclusion-scan.py has the Python floor of report.py" "True" "$floor_pair"

SYM_OUTSIDE="$TMP/outside-secret.txt"
printf '%s\n' 'OUTSIDE_SECRET_SENTINEL_99123' >"$SYM_OUTSIDE"
SYM_REPO="$TMP/symlink-repo"
mkdir -p "$SYM_REPO"
gsym() { git -C "$SYM_REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gsym init -q -b main
ln -s "$SYM_OUTSIDE" "$SYM_REPO/.gitleaksignore"
gsym add .gitleaksignore
gsym commit -q -m "add symlinked config"

sym_out="$(python3 "$SCANNER" --repo "$SYM_REPO" --json)"
rc=$?
assert_eq "symlinked config scan exits 0" "0" "$rc"
if [[ "$sym_out" == *"OUTSIDE_SECRET_SENTINEL_99123"* ]]; then
  fail "symlinked config target contents never leak into output" "sentinel appeared in output"
else
  pass "symlinked config target contents never leak into output"
fi
sym_gaps="$(printf '%s' "$sym_out" | python3 -c '
import json, sys
doc = json.load(sys.stdin)
print(",".join("%s:%s" % (g["code"], g["surface"]) for g in doc["gaps"]))
print(len(doc["exclusions"]))
')"
assert_eq "symlinked config records symlinked-config gap and emits 0 exclusions" \
  "symlinked-config:.gitleaksignore
0" "$sym_gaps"

INI_REPO="$TMP/ini-repo"
mkdir -p "$INI_REPO"
printf '%s\n' \
  '[options.packages.find]' \
  'exclude = tests' \
  '' \
  '[mypy]' \
  'disable_error_code = attr-defined' \
  '' \
  '[flake8]' \
  '# legacy line length' \
  'extend-ignore = E501' \
  >"$INI_REPO/setup.cfg"
printf '%s\n' \
  '[MESSAGES CONTROL]' \
  'disable =' \
  '    missing-module-docstring,' \
  '    # callback signature fixed by framework' \
  '    unused-argument,' \
  '    broad-except  # boundary handler logs and retries' \
  >"$INI_REPO/.pylintrc"
printf '%s\n' \
  '[flake8]' \
  'extend-ignore =' \
  '    E203,' \
  '    # long URLs in generated docs' \
  '    E501' \
  'per-file-ignores =' \
  '    tests/*: S101, E501' \
  '    # CLI entrypoint prints directly' \
  '    scripts/cli.py: T201' \
  >"$INI_REPO/.flake8"

ini_summary="$(python3 "$SCANNER" --repo "$INI_REPO" --json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for e in doc["exclusions"]:
    rules = ",".join(e["rules"]) or "-"
    target = e["target"] or "-"
    just = "yes" if e["justified"] else "no"
    print("%s:%d %s %s %s %s %s" % (e["file"], e["line"], e["tool"], e["kind"], rules, target, just))
')"
assert_eq "INI section routing in setup.cfg and multi-line continuations in .pylintrc/.flake8 preserve tools and line numbers" \
  ".flake8:3 flake8 rule-disable E203 - no
.flake8:5 flake8 rule-disable E501 - yes
.flake8:7 flake8 per-file-ignore S101,E501 tests/* no
.flake8:9 flake8 per-file-ignore T201 scripts/cli.py yes
.pylintrc:3 pylint rule-disable missing-module-docstring - no
.pylintrc:5 pylint rule-disable unused-argument - yes
.pylintrc:6 pylint rule-disable broad-except - yes
setup.cfg:5 mypy rule-disable attr-defined - no
setup.cfg:9 flake8 rule-disable E501 - yes" \
  "$ini_summary"

LINE_REPO="$TMP/lines"
mkdir -p "$LINE_REPO"
git -C "$LINE_REPO" init -q -b main
printf '%s\n' \
  '[*.cs]' \
  '# generated code' \
  'dotnet_diagnostic.CA1822.severity = none' \
  '' \
  'dotnet_diagnostic.IDE0001.severity = warning' \
  >"$LINE_REPO/.editorconfig"
printf '%s\n' '# vendored' 'vendor/' '' 'dist/ # build output' '   # note' >"$LINE_REPO/.prettierignore"
printf '%s\n' \
  '[tool.ruff.lint]' \
  'ignore = [' \
  '  "E501", # long tables' \
  '  "S101",' \
  ']' \
  '[tool.ruff.lint.extend-per-file-ignores]' \
  '"tests/**" = ["S105"]' \
  >"$LINE_REPO/pyproject.toml"
printf '%s\n' 'exclude = [' '  "gen/[ab]*",' '  "dist/**",' ']' 'extend-exclude = ["[xy]/**",' '  "tmp/**"]' >"$LINE_REPO/ruff.toml"
printf '%s\n' '[default]' 'extend-ignore-re = [' '  "[\"#{] ?color[\"]",' '  "\"shade\"", "",' "  'plain'," ']' >"$LINE_REPO/_typos.toml"
printf '%s\n' 'linters:' '  disable: [errcheck, gosec] # covered by review' '  exclude-dirs: ["third_party"]' '  exclude-files: ["gen_[0-9]{1,2}.go$", plain.go]' >"$LINE_REPO/.golangci.yml"
printf '%s\n' 'AllCops:' '  Exclude: ["db/schema.rb"]' 'Style/Foo:' "  Exclude: ['{vendor,db}/**/*', bin/setup]" >"$LINE_REPO/.rubocop.yml"
line_summary="$(python3 "$SCANNER" --repo "$LINE_REPO" --json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for e in doc["exclusions"]:
    rules = ",".join(e["rules"]) or "-"
    print("%s:%d %s %s %s %s %s" % (e["file"], e["line"], e["tool"], e["kind"], rules, e["target"] or "-", e["reason"] or "-"))
')"
assert_eq "editorconfig severities, ignore files, inline YAML lists and multi-line TOML arrays keep tool, line and reason" \
  ".editorconfig:3 editorconfig rule-disable CA1822 - generated code
.golangci.yml:2 golangci-lint rule-disable errcheck - covered by review
.golangci.yml:2 golangci-lint rule-disable gosec - covered by review
.golangci.yml:3 golangci-lint path-exclusion - third_party -
.golangci.yml:4 golangci-lint path-exclusion - gen_[0-9]{1,2}.go$ -
.golangci.yml:4 golangci-lint path-exclusion - plain.go -
.prettierignore:2 prettier path-exclusion - vendor/ vendored
.prettierignore:4 prettier path-exclusion - dist/ build output
.rubocop.yml:2 rubocop path-exclusion - db/schema.rb -
.rubocop.yml:4 rubocop path-exclusion - bin/setup -
.rubocop.yml:4 rubocop path-exclusion - {vendor,db}/**/* -
_typos.toml:3 typos allowlist - [\\\"#{] ?color[\\\"] -
_typos.toml:4 typos allowlist - \\\"shade\\\" -
_typos.toml:5 typos allowlist - plain -
pyproject.toml:3 ruff rule-disable E501 - long tables
pyproject.toml:4 ruff rule-disable S101 - -
pyproject.toml:7 ruff per-file-ignore S105 tests/** -
ruff.toml:2 ruff path-exclusion - gen/[ab]* -
ruff.toml:3 ruff path-exclusion - dist/** -
ruff.toml:5 ruff path-exclusion - [xy]/** -
ruff.toml:6 ruff path-exclusion - tmp/** -" \
  "$line_summary"

lookup_setting() {
  { env -u NODEFAULTCURRENTDIRECTORYINEXEPATH python3 -c '
import os, runpy, shutil, sys
find, seen = shutil.which, set()
def which(name):
    seen.add(os.environ.get("NODEFAULTCURRENTDIRECTORYINEXEPATH"))
    return find(name)
shutil.which = which
sys.argv = sys.argv[1:]
sys.path.insert(0, os.path.dirname(sys.argv[0]))
try:
    runpy.run_path(sys.argv[0], run_name="__main__")
finally:
    print(seen, file=sys.stderr)
' "$@" >/dev/null; } 2>&1
}
assert_eq "the Windows git lookup skips the working directory" "{'1'}" "$(lookup_setting "$SCANNER" --repo "$REPO" --json)"

on_windows_python() {
  { python3 -c '
import runpy, shutil, subprocess, sys
sys.platform, sys.version_info = "win32", (3, int(sys.argv[1]))
sys.argv = sys.argv[2:]
sys.path.insert(0, sys.argv[0].rpartition("/")[0])
runpy.run_path(sys.argv[0], run_name="__main__")
' "$@" >/dev/null; } 2>&1
  printf '%s' "$?"
}
assert_eq "Python 3.11 on Windows is refused with what to install" \
  "config-exclusion-scan.py needs Python 3.12 or later, not 3.11: install it from https://www.python.org/downloads/ and run the script with it
2" "$(on_windows_python 11 "$SCANNER" --help)"
assert_eq "Python 3.12 on Windows is accepted" "0" "$(on_windows_python 12 "$SCANNER" --help)"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
