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
                    return ast.literal_eval(node.value)
    return None
print(floor(sys.argv[1]), floor(sys.argv[2]))
' "$SCANNER" "$PLUGIN_ROOT/scripts/report.py")"
assert_eq "config-exclusion-scan.py matches report.py Python 3.9 floor" "(3, 9) (3, 9)" "$floor_pair"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
