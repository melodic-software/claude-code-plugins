#!/usr/bin/env bash
# test-scope: plugins/code-metrics/scripts/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/setup-check.sh"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
: "$SCRIPT_DIR/setup-apply.py"

FAILED=0
CASE_NUM=0
# shellcheck source=plugins/code-metrics/scripts/test-helpers.sh
source "$PLUGIN_ROOT/scripts/test-helpers.sh"
assert_row() {
  if grep -Eq -- "$3" <<<"$2"; then
    pass "$1"
  else
    fail "$1" "matches: $3" "$(printf '%s' "$2" | head -c 600)"
  fi
}

assert_no_row() {
  if grep -q -- "$3" <<<"$2"; then
    fail "$1" "no match: $3" "$(printf '%s' "$2" | head -c 600)"
  else
    pass "$1"
  fi
}
check() { bash "$SCRIPT" --repo-root "$1" --home "$2" "${@:3}"; }

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
home="$WORK/home"
repo="$WORK/repo"
mkdir "$home" "$repo"

out="$(check "$repo" "$home")"
rc=$?
assert_eq "no config exits 0" 0 "$rc"
assert_contains "the userConfig layer is named" "$out" "INFO  layer userConfig"
assert_no_row "no old user-global file, no user-global row" "$out" "layer user-global"
assert_row "the personal layer is the docs file" "$out" "INFO  layer local +absent \($repo/docs/conventions/code-metrics.local.yaml\)"
assert_contains "team layer absent" "$out" "INFO  layer team"
assert_row "bundled default reference" "$out" "reference file_lines +1000 \(layer: bundled default\)"
adapters="$(find "$PLUGIN_ROOT/scripts/collectors" -maxdepth 1 -name '*.py' ! -name 'test_*' ! -name 'adapter_paths.py' | wc -l | tr -d ' ')"
rows="$(printf '%s\n' "$out" | grep -c '  collector ')"
assert_eq "one row per collector adapter" "$adapters" "$rows"
rows_helper="$(printf '%s\n' "$out" | grep -c 'collector adapter_paths' || true)"
assert_eq "no row for the adapter_paths helper" 0 "$rows_helper"
assert_row "the bundled counter measures a fixture" "$out" "PASS  collector line-counter +bundled; measured file_lines on cm-sample.ts"
assert_contains "python row" "$out" "PASS  python"

(cd "$repo" && git init -q -b main && git config user.email t@example.com && git config user.name t)
python3 "$SCRIPT_DIR/setup-apply.py" --dir "$repo" size.file_lines=500 >/dev/null
out="$(check "$repo" "$home")"
assert_row "team layer parses" "$out" "PASS  layer team +$repo/docs/conventions/code-metrics.yaml parses"
assert_row "untracked team file warns" "$out" "WARN  layer team tracked +written but untracked"
assert_row "reference from the team layer" "$out" "reference file_lines +500 \(layer: team\)"
(cd "$repo" && git add docs && git commit -q -m config)
out="$(check "$repo" "$home")"
assert_row "committed team file passes" "$out" "PASS  layer team tracked +committed"
assert_no_row "no lanes key, no lanes row" "$out" "key lanes"

cfg_repo="$WORK/cfg_repo"
mkdir -p "$cfg_repo/config"
git init -q -b main "$cfg_repo"
printf 'size:\n  file_lines: 420\nlanguages:\n  rust:\n    enabled: true\n' >"$cfg_repo/config/code-metrics.yaml"
git -C "$cfg_repo" add config/code-metrics.yaml
git -C "$cfg_repo" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m cfg
printf 'size:\n  file_lines: 333\n' >"$cfg_repo/config/code-metrics.local.yaml"
out="$(check "$cfg_repo" "$home")"
assert_row "config/code-metrics.yaml is read as the team layer" "$out" "PASS  layer team +.*/config/code-metrics\.yaml parses"
assert_row "config/code-metrics.local.yaml resolves through resolve-config.py" "$out" "reference file_lines +333 \(layer: local\)"
assert_contains "unignored config/code-metrics.local.yaml suggests config/**/*.local.*" "$out" "config/**/*.local.*"
rm -f "$cfg_repo/config/code-metrics.local.yaml"
out="$(check "$cfg_repo" "$home")"
assert_row "config/code-metrics.yaml value appears in resolved output" "$out" "reference file_lines +420 \(layer: team\)"

lanes_repo="$WORK/lanes_repo"
mkdir -p "$lanes_repo/docs/conventions"
printf 'lanes:\n  go:\n    enabled: false\n' >"$lanes_repo/docs/conventions/code-metrics.yaml"
out="$(check "$lanes_repo" "$home")"
assert_row "a leftover lanes key warns" "$out" "WARN  key lanes +a config layer sets the retired top-level lanes key"

retired_repo="$WORK/retired_repo"
mkdir -p "$retired_repo/.claude"
printf 'size:\n  file_lines: 420\n' >"$retired_repo/.claude/code-metrics.yaml"
out="$(check "$retired_repo" "$home")"
assert_row "a retired team file alone leaves the team layer absent" "$out" "INFO  layer team +absent"
assert_row "the retired team file location warns" "$out" "WARN  layer team location +.*is not read; .*setup apply moves its keys"
assert_row "the retired team file supplies no reference" "$out" "reference file_lines +1000 \(layer: bundled default\)"
home_repo="$WORK/home_repo"
mkdir -p "$home_repo/.claude"
printf 'size:\n  file_lines: 430\n' >"$home_repo/.claude/code-metrics.yaml"
out="$(check "$home_repo" "$home_repo")"
assert_row "a home-root old user-global file is not read" "$out" "reference file_lines +1000 \(layer: bundled default\)"
assert_no_row "a home-root user-global file is not called retired" "$out" "layer team location"
out="$(CLAUDE_CONFIG_DIR="$WORK/custom-claude" check "$home_repo" "$home_repo")"
assert_no_row "explicit --home still ignores CLAUDE_CONFIG_DIR for retired check" "$out" "layer team location"
out="$(HOME="$home_repo" CLAUDE_CONFIG_DIR="$WORK/custom-claude" bash "$SCRIPT" --repo-root "$home_repo")"
assert_row "default HOME with relocated CLAUDE_CONFIG_DIR flags repo .claude file as retired" "$out" "WARN  layer team location"
out="$(HOME="$home_repo" CLAUDE_CONFIG_DIR="$home_repo/.claude" bash "$SCRIPT" --repo-root "$home_repo")"
assert_no_row "default HOME with matching CLAUDE_CONFIG_DIR does not flag user file as retired" "$out" "layer team location"

(cd "$repo" && git rm -q --cached docs/conventions/code-metrics.yaml && git commit -q -m untrack)
printf 'docs/conventions/code-metrics.yaml\n' >"$repo/.gitignore"
mkdir -p "$repo/.claude"
printf 'size:\n  file_lines: 7\n' >"$repo/.claude/code-metrics.local.yaml"
out="$(check "$repo" "$home")"
rc=$?
assert_eq "ignored team file exits 1" 1 "$rc"
assert_contains "ignored team file fails" "$out" "FAIL  layer team tracked"
assert_row "an old personal file alone is not read" "$out" "reference file_lines +500 \(layer: team\)"
rm -f "$repo/.gitignore" "$repo/.claude/code-metrics.local.yaml"
printf 'size:\n  file_lines: 8\n' >"$repo/docs/conventions/code-metrics.local.yaml"
out="$(check "$repo" "$home")"
assert_row "the new personal file alone is read" "$out" "reference file_lines +8 \(layer: local\)"
assert_contains "the new personal file warns with its gitignore line" "$out" "docs/conventions/**/*.local.*"
rm -f "$repo/docs/conventions/code-metrics.local.yaml"
mkdir -p "$home/.claude"
printf 'complexity:\n  cyclomatic:\n    reference: 11\n' >"$home/.claude/code-metrics.yaml"
out="$(check "$repo" "$home")"
assert_row "an old user-global file alone is not read" "$out" "reference cyclomatic +20 \(layer: bundled default\)"
assert_row "the option unset is named" "$out" "INFO  layer userConfig +unset: the config_file option names no file"
user_file="$home/cfg/code-metrics.yaml"
printf -v tilde_user_file '%s/cfg/code-metrics.yaml' '~'
mkdir -p "$home/cfg"
printf 'complexity:\n  cyclomatic:\n    reference: 13\n' >"$user_file"
out="$(check "$repo" "$home" --user-file "$tilde_user_file")"
assert_row "the option's file supplies the userConfig layer" "$out" "reference cyclomatic +13 \(layer: userConfig\)"
assert_row "the option's file is parse-checked" "$out" "PASS  layer userConfig +$user_file parses"
rm -f "$home/.claude/code-metrics.yaml"
out="$(check "$repo" "$home" --user-file "cfg/code-metrics.yaml")"
assert_row "a relative option is a warning" "$out" "WARN  layer userConfig +the config_file option 'cfg/code-metrics.yaml' is not an absolute path"
assert_row "a relative option supplies no layer" "$out" "reference cyclomatic +20 \(layer: bundled default\)"

printf 'languages:\n  typescript: { enabled: true }\n' >"$user_file"
out="$(check "$repo" "$home" --user-file "$user_file")"
rc=$?
assert_eq "bad layer exits 1" 1 "$rc"
assert_contains "bad layer names the construct" "$out" "FAIL  layer userConfig"
assert_contains "bad layer names the line" "$out" "line 2"
rm -rf "$home/cfg"

fake="$WORK/fake"
mkdir "$fake"
cp -R "$PLUGIN_ROOT/scripts" "$fake/scripts"
stub_counter() {
  printf '%s\n' 'import sys' \
    'if sys.argv[1] == "probe":' '    print("bundled")' \
    'elif sys.argv[1] == "collect":' "    $1" >"$fake/scripts/collectors/line-counter.py"
}
stub_counter 'print("boom", file=sys.stderr); sys.exit(1)'
out="$(CLAUDE_PLUGIN_ROOT="$fake" check "$repo" "$home")"
rc=$?
assert_eq "a probe-only collector exits 1" 1 "$rc"
assert_row "a failed measure is FAIL with its stderr" "$out" "FAIL  collector line-counter +bundled; probe passed but collect typescript file_lines on cm-sample.ts failed \(exit 1\): boom"
stub_counter 'pass'
out="$(CLAUDE_PLUGIN_ROOT="$fake" check "$repo" "$home")"
assert_row "a measure with no rows is FAIL" "$out" "FAIL  collector line-counter +bundled; probe passed but collect typescript file_lines on cm-sample.ts returned no rows"
stub_counter 'print("no config", file=sys.stderr); sys.exit(4)'
out="$(CLAUDE_PLUGIN_ROOT="$fake" check "$repo" "$fake")"
rc=$?
assert_eq "a tool that cannot run here exits 0" 0 "$rc"
assert_row "exit 4 is WARN probe only" "$out" "WARN  collector line-counter +bundled; probe only: no config"

mkdir -p "$repo/node_modules/.bin"
printf '#!/bin/sh\n' >"$repo/node_modules/.bin/projtool"
chmod +x "$repo/node_modules/.bin/projtool"
stub_counter 'import shutil; ok = shutil.which("projtool"); print("{}") if ok else sys.exit(1)'
out="$(cd "$repo" && CLAUDE_PLUGIN_ROOT="$fake" check "$repo" "$home")"
assert_row "a repository-local tool does not run without the opt-in" "$out" "FAIL  collector line-counter"
out="$(cd "$repo" && CODE_METRICS_REPOSITORY_TOOLS=1 CLAUDE_PLUGIN_ROOT="$fake" check "$repo" "$home")"
assert_row "the opt-in lets a repository-local tool resolve from the fixture directory" "$out" "PASS  collector line-counter"

printf '%s\n' 'import sys' \
  'if sys.argv[1] == "probe":' '    sys.exit(1)' \
  'elif sys.argv[1] == "install_hint":' '    print("install the stub tool")' >"$fake/scripts/collectors/line-counter.py"
out="$(CLAUDE_PLUGIN_ROOT="$fake" check "$repo" "$fake")"
rc=$?
assert_eq "a missing collector exits 0" 0 "$rc"
assert_row "a missing probe is an INFO missing row with its hint" "$out" "INFO  collector line-counter +missing; install the stub tool"

eco_repo="$WORK/eco_repo"
mkdir -p "$eco_repo/.claude/ecosystems"
printf 'globs:\n  - "**/*.py"\n' >"$eco_repo/.claude/ecosystems/python.yaml"
printf 'globs:\n  - "**/*.rs"\n' >"$eco_repo/.claude/ecosystems/rust.yaml"
out="$(check "$eco_repo" "$fake")"
rc=$?
assert_eq "an unlisted ecosystem record does not fail the run" 0 "$rc"
assert_row "a listed language's record is honored" "$out" "PASS  ecosystem python.yaml +parses; its globs and enabled key are honored for language detection"
assert_row "an unlisted language's record is not used" "$out" "WARN  ecosystem rust.yaml +parses, but no layer lists language rust under languages, so it is not used for language detection; add a languages.rust entry"
mkdir -p "$eco_repo/docs/conventions"
printf 'languages:\n  rust:\n    enabled: true\n' >"$eco_repo/docs/conventions/code-metrics.yaml"
out="$(check "$eco_repo" "$fake")"
assert_row "a language a layer lists honors its record" "$out" "PASS  ecosystem rust.yaml +parses; its globs and enabled key are honored for language detection"
printf 'globs:\n  - "**/*.zig"\n' >"$eco_repo/.claude/ecosystems/Zig.yaml"
out="$(check "$eco_repo" "$fake")"
assert_row "an invalid language id asks for a rename" "$out" "WARN  ecosystem Zig.yaml +parses, but its file name gives language id Zig, which is not lowercase kebab-case, so no language can read it; rename the file"
assert_no_row "an invalid language id gets no languages entry advice" "$out" "languages.Zig"
rm "$eco_repo/.claude/ecosystems/Zig.yaml"
mkdir -p "$eco_repo/docs/conventions/ecosystems"
printf 'globs:\n  - "**/*.rs"\n' >"$eco_repo/docs/conventions/ecosystems/rust.yaml"
out="$(check "$eco_repo" "$fake")"
assert_row "a record at the convention home is honored" "$out" "PASS  ecosystem rust.yaml +parses; its globs and enabled key are honored for language detection"
assert_row "a legacy record the convention home shadows asks for its removal" "$out" "WARN  ecosystem .claude/ecosystems/rust.yaml +is not read: docs/conventions/ecosystems/rust.yaml takes its place; delete it"
rm -r "$eco_repo/docs/conventions/ecosystems" "$eco_repo/.claude/ecosystems"
org_dir="$WORK/org"
git init -q -b main "$eco_repo"
printf 'fn main() {}\n' >"$eco_repo/main.rs"
printf 'standards_repository: acme/standards\n' >"$eco_repo/docs/conventions/source-control.yaml"
merge_all() {
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m "state"
  git -C "$1" update-ref refs/remotes/origin/main HEAD
}
merge_all "$eco_repo"
out="$(STANDARDS_DIR="$org_dir" check "$eco_repo" "$fake")"
assert_row "organization records that cannot be read are a warning with the fix" "$out" "WARN  ecosystem org records +no organization records: STANDARDS_DIR .*Fix: set it to a clone of acme/standards"
mkdir -p "$org_dir/docs/conventions/ecosystems"
printf 'globs: ["*.rs"]\n' >"$org_dir/docs/conventions/ecosystems/rust.org.yaml"
printf 'globs: ["**"]\n' >"$org_dir/docs/conventions/ecosystems/cross-cutting.org.yaml"
printf 'globs: ["*.go"]\n' >"$org_dir/docs/conventions/ecosystems/go.org.yaml"
git init -q -b main "$org_dir"
merge_all "$org_dir"
out="$(STANDARDS_DIR="$org_dir" check "$eco_repo" "$fake")"
assert_row "an organization record alone is honored for its language" "$out" "PASS  ecosystem rust.org.yaml +parses; its globs and enabled key are honored for language detection"
if grep -qE 'cross-cutting|go\.org' <<<"$out"; then
  fail "an organization record of no listed language, or of no file here, gets no row" "no row" "$(grep -E 'cross-cutting|go\.org' <<<"$out")"
else
  pass "an organization record of no listed language, or of no file here, gets no row"
fi
printf 'globs: ["*.rs"]\nenabled: "no-boolean"\n' >"$org_dir/docs/conventions/ecosystems/rust.org.yaml"
printf 'enabled: true\n' >"$org_dir/docs/conventions/ecosystems/go.org.yaml"
merge_all "$org_dir"
out="$(STANDARDS_DIR="$org_dir" check "$eco_repo" "$fake")"
assert_row "an organization record without globs is a warning with the fix" "$out" "WARN  ecosystem org records +no organization records: .*go\.org\.yaml has no globs"
assert_no_row "and the resolver reads no organization record either" "$out" "no-boolean"

auto_repo="$WORK/auto_repo"
mkdir -p "$auto_repo/docs/conventions/ecosystems"
printf '{"conventions":{"ecosystems":{"python":{"globs":["*.py"]},"rust":{"globs":["*.rs"]},"Zig":{}}}}\n' >"$auto_repo/automation.json"
printf 'globs: {bad\n' >"$auto_repo/docs/conventions/ecosystems/python.yaml"
printf 'enabled: true\n' >"$auto_repo/docs/conventions/ecosystems/python.local.yaml"
out="$(check "$auto_repo" "$fake")"
rc=$?
assert_eq "a shadowed record that does not parse does not fail the run" 0 "$rc"
assert_row "a listed language's automation.json record is honored" "$out" "PASS  ecosystem automation.json#python +parses; its globs and enabled key are honored"
assert_row "an unlisted language's automation.json record is not used" "$out" "WARN  ecosystem automation.json#rust +parses, but no layer lists language rust"
assert_row "an invalid automation.json language id is named" "$out" "WARN  ecosystem automation.json#Zig +parses, but its key gives language id Zig"
assert_row "a YAML record automation.json shadows asks for its removal" "$out" "WARN  ecosystem docs/conventions/ecosystems/python.yaml +is not read: automation.json#conventions.ecosystems.python takes its place; delete it"
assert_row "a personal override over automation.json is still read" "$out" "PASS  ecosystem python.local.yaml +parses; its globs and enabled key are honored"
printf '{bad\n' >"$auto_repo/automation.json"
rm "$auto_repo/docs/conventions/ecosystems/python.yaml"
out="$(check "$auto_repo" "$fake")"
rc=$?
assert_eq "an automation.json that does not parse fails the run" 1 "$rc"
assert_row "an automation.json that does not parse is a FAIL row" "$out" "FAIL  ecosystem automation.json +does not parse, so none of its conventions.ecosystems records is read: Expecting property name"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
