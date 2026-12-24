#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_OPTION_FILE_NAMES
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/setup-check.sh"
APPLY="$SCRIPT_DIR/setup-apply.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/docs-naming/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

new_repo() {
  local template="$TEST_TMPDIR/template" root="$TEST_TMPDIR/case-$CASES-$RANDOM/repo"
  if [[ ! -d "$template" ]]; then
    git init -q "$template"
    bash "$APPLY" --defaults --root "$template" >/dev/null
  fi
  mkdir -p "${root%/repo}/home"
  cp -R "$template" "$root"
  printf '%s' "$root"
}

check() {
  local root="$1"
  shift
  bash "$SUT" --root "$root" --home "${root%/repo}/home" "$@" 2>&1
}

# shellcheck source=plugins/docs-naming/lib/layer-yaml.sh
. "${SCRIPT_DIR%/*/*/*}/lib/layer-yaml.sh"

TEAM_REL="docs/conventions/docs-naming.yaml"

set_key() {
  doc="$(layer_yaml_to_json "$1/$TEAM_REL" | jq -c --arg k "$2" --argjson v "$3" '.file_names[$k] = $v | .file_names')"
  layer_yaml_render "$doc" >"$1/$TEAM_REL"
}

root="$(new_repo)"
out="$(check "$root")"
rc=$?
assert_eq "bundled defaults pass" "0" "$rc"
assert_contains "bundled defaults: the resolve row passes" "$out" "PASS  resolve"
assert_contains "bundled defaults: the tier forms row passes" "$out" "PASS  tier forms"
assert_contains "bundled defaults: the untracked team layer warns" "$out" "WARN  team layer tracked"

root="$(new_repo)"
printf '{oops' >"$root/$TEAM_REL"
out="$(check "$root")"
rc=$?
assert_eq "malformed team layer exits 1" "1" "$rc"
assert_contains "malformed team layer reports the resolve row" "$out" "FAIL  resolve"
assert_contains "malformed team layer names the YAML file" "$out" "$TEAM_REL"

root="$(new_repo)"
set_key "$root" regex '"[unclosed"'
out="$(check "$root")"
rc=$?
assert_eq "uncompilable regex exits 1" "1" "$rc"
assert_contains "uncompilable regex is named" "$out" "FAIL  regex "

root="$(new_repo)"
set_key "$root" regex '"^[a'"'"'z]+$"'
out="$(check "$root")"
assert_contains "a single-quoted regex is refused" "$out" "FAIL  regex quoting"

root="$(new_repo)"
set_key "$root" tiers '[{"name":"a","paths":["x/**"],"forms":"all"},{"name":"a","paths":["y/**"],"forms":"none"}]'
out="$(check "$root")"
rc=$?
assert_eq "duplicate tier names exit 1" "1" "$rc"
assert_contains "duplicate tier names are listed" "$out" "FAIL  tier names"

root="$(new_repo)"
set_key "$root" roots '["docs",{"path":".","extensions":["md"],"exempt_paths":["**/fixtures/**"]}]'
out="$(check "$root")"
assert_contains "a root object passes the shape check" "$out" "PASS  key shape"
set_key "$root" roots '["docs",{"path":".","extensions":["m]d"]}]'
out="$(check "$root")"
assert_contains "a root extension outside letters and digits is refused" "$out" "FAIL  key shape"
for bad in '"../x"' '{"path":"../x"}' '{"path":"/abs"}' '{"path":".","exempt_paths":["docs/../../x"]}'; do
  set_key "$root" roots "[\"docs\",$bad]"
  out="$(check "$root")"
  assert_contains "a root the emitter cannot carry is refused ($bad)" "$out" "must stay inside the repository"
done
root="$(new_repo)"
assert_contains "a non-string root extension is refused" "$(check "$root" --user-config '{"roots":["docs",{"path":".","extensions":[5]}]}')" "FAIL  key shape"
two_errors="$(new_repo)"
set_key "$two_errors" generated '"x"'
for bad in 5 '"x/**"'; do
  set_key "$two_errors" roots "[\"docs\",{\"path\":\".\",\"exempt_paths\":$bad}]"
  out="$(check "$two_errors")"
  assert_contains "exempt_paths of a root that are not a list are named ($bad)" "$out" "FAIL  key shape                   roots must hold strings or {path, extensions, exempt_paths} objects"
  assert_contains "and the keys after it are still checked ($bad)" "$out" "FAIL  key shape                   generated must be an array"
done
assert_contains "a root path with a newline is refused" "$(check "$root" --user-config '{"roots":["docs",{"path":"a\nb"}]}')" "must stay inside the repository"

for bad in '"docs"' 5 true null '{"path":"docs"}'; do
  set_key "$root" roots "$bad"
  out="$(check "$root")"
  assert_eq "roots that are not a list exit 1 ($bad)" "1" "$?"
  assert_contains "roots that are not a list are named ($bad)" "$out" "FAIL  key shape                   roots must be a non-empty array"
  assert_lacks "roots that are not a list never pass the shape check ($bad)" "$out" "PASS  key shape"
done

for layer in docs-naming.yaml docs-naming.local.yaml; do
  root="$(new_repo)"
  printf 'file_names: 5\n' >"$root/docs/conventions/$layer"
  out="$(check "$root")"
  assert_eq "a file_names wrapper in $layer exits 1" "1" "$?"
  assert_contains "a file_names wrapper in $layer is named" "$out" "FAIL  key shape                   $root/docs/conventions/$layer: file_names is not a docs-naming key, so it is ignored"
  assert_lacks "a file_names wrapper in $layer never passes the shape check" "$out" "PASS  key shape"
done
printf 'rule: "lower-kebab"\n' >"$root/docs/conventions/$layer"
assert_contains "removing the wrapper clears that" "$(check "$root")" "PASS  key shape"

for option in '{"file_names":5}' '{"exempt_basename":["A.md"]}'; do
  key="${option#??}"
  key="${key%%\"*}"
  out="$(check "$root" --user-config "$option")"
  assert_eq "an unknown $key in the option exits 1" "1" "$?"
  assert_contains "an unknown $key in the option is named" "$out" "FAIL  key shape                   the file_names option (change it with /plugin configure): $key is not a docs-naming key, so it is ignored"
  assert_lacks "an unknown $key in the option never passes the shape check" "$out" "PASS  key shape"
done
assert_contains "the option may name its schema" "$(check "$root" --user-config '{"$schema":"x","rule":"lower-kebab"}')" "PASS  key shape"

root="$(new_repo)"
set_key "$root" tiers '[{"name":"a","paths":["x/**"],"forms":"sometimes"}]'
out="$(check "$root")"
assert_contains "an unknown tier form is refused" "$out" "FAIL  tier forms"

root="$(new_repo)"
set_key "$root" generated '[{"path":"build/out.json","regenerate":"definitely-not-installed --write"}]'
out="$(check "$root")"
rc=$?
assert_eq "an unresolvable regenerator exits 1" "1" "$rc"
assert_contains "an unresolvable regenerator is named" "$out" "FAIL  generated build/out.json"

root="$(new_repo)"
set_key "$root" generated '[{"path":"build/out.json","regenerate":"cfg build"}]'
assert_contains "a plugin helper function is not a regenerator" "$(check "$root")" "regenerator 'cfg' resolves to nothing"

set_key "$root" generated '[{"path":"build/out.json","regenerate":"row build"}]'
assert_contains "a function of this script is not a regenerator" "$(check "$root")" "regenerator 'row' resolves to nothing"

root="$(new_repo)"
set_key "$root" generated '[{"path":"build/out.json","regenerate":"true"}]'
crlf_jq="$(crlf_jq_dir "$TEST_TMPDIR")" || exit 2
out="$(PATH="$crlf_jq:$PATH" check "$root")"
assert_eq "CRLF jq: a valid configuration has no FAIL row" "" "$(grep '^FAIL' <<<"$out")"
assert_contains "CRLF jq: the regenerator resolves" "$out" "PASS  generated build/out.json"

root="$(new_repo)"
set_key "$root" generated '[{"path":"build/out.json","regenerate":"bash tools/absent.sh"}]'
out="$(check "$root")"
assert_contains "the script behind bash is the thing resolved" "$out" "regenerator 'tools/absent.sh' resolves to nothing"
mkdir -p "$root/tools" && printf '#!/usr/bin/env bash\n' >"$root/tools/absent.sh"
out="$(check "$root")"
assert_contains "an existing script under the root resolves" "$out" "PASS  generated build/out.json"

root="$(new_repo)"
set_key "$root" generated '[{"path":"build/out.json","regenerate":""}]'
assert_contains "an empty regenerator is refused" "$(check "$root")" "no regenerate command"

root="$(new_repo)"
printf '%s\n' "$TEAM_REL" >"$root/.gitignore"
out="$(check "$root")"
rc=$?
assert_eq "a gitignored team layer exits 1" "1" "$rc"
assert_contains "a gitignored team layer is named" "$out" "FAIL  team layer tracked"

root="$(new_repo)"
printf '# nothing of my own yet\n' >"$root/docs/conventions/docs-naming.local.yaml"
out="$(check "$root")"
rc=$?
assert_eq "an un-ignored personal override does not fail the run" "0" "$rc"
assert_contains "an un-ignored personal override warns with the recommended line" "$out" "WARN  personal override ignored"
assert_contains "the recommended line sits beside the personal override" "$out" "docs/conventions/*.local.*"

root="$(new_repo)"
printf 'generated:\n  - path: "x"\n    regenerate: "true"\n' >"$root/docs/conventions/docs-naming.local.yaml"
out="$(check "$root")"
assert_contains "a team-only key declared personally is reported" "$out" "WARN  generated override"

root="$(new_repo)"
set_key "$root" rule '"SCREAMING_SNAKE"'
assert_contains "an unimplemented rule is refused" "$(check "$root")" "FAIL  rule"

root="$(new_repo)"
rm "$root/$TEAM_REL"
mkdir -p "$root/.claude"
printf '{"schema": 1, "file_names": {"rule": "lower-kebab"}}\n' >"$root/.claude/docs-naming.json"
printf '{"schema": 1, "file_names": {"rule": "lower-kebab"}}\n' >"$root/.claude/docs-hygiene.json"
out="$(check "$root")"
rc=$?
assert_eq "an old team file does not fail the run" "0" "$rc"
assert_contains "the team layer is reported absent" "$out" "INFO  layer team"
assert_contains "the old team file is a WARN row" "$out" "WARN  old team file"
assert_contains "the old team file is named, and apply seeds from it" "$out" "$root/.claude/docs-naming.json is no longer read; /docs-naming:setup apply copies its keys into $root/$TEAM_REL, then delete it"
assert_contains "apply seeds from one file only, so the other is a manual copy" "$out" "$root/.claude/docs-hygiene.json is no longer read; copy any key still wanted into $root/$TEAM_REL by hand, then delete it"

root="$(new_repo)"
mkdir -p "$root/.claude"
printf '{"schema": 1, "file_names": {"rule": "lower-kebab"}}\n' >"$root/.claude/docs-hygiene.json"
out="$(check "$root")"
assert_contains "the YAML stays the team layer" "$out" "PASS  layer team"
assert_contains "the retired-name team file is a manual copy" "$out" "$root/.claude/docs-hygiene.json is no longer read; copy any key still wanted into $root/$TEAM_REL by hand, then delete it"

root="$(new_repo)"
mkdir -p "$root/.claude"
printf '{"schema": 1, "file_names": {}}\n' >"$root/.claude/docs-naming.local.json"
printf '{"schema": 1, "file_names": {}}\n' >"$root/.claude/docs-hygiene.local.json"
out="$(check "$root")"
assert_contains "the old personal override file is a WARN row" "$out" "WARN  old personal override file"
assert_contains "the old personal override is named" "$out" "$root/.claude/docs-naming.local.json is no longer read; move its keys to $root/docs/conventions/docs-naming.local.yaml by hand, then delete it"
assert_contains "the retired-name personal override is named" "$out" "$root/.claude/docs-hygiene.local.json is no longer read; move its keys to"

root="$(new_repo)"
assert_eq "no old file: no old-file row" "0" "$(check "$root" | grep -c 'old .* file')"

root="$(new_repo)"
mkdir -p "${root%/repo}/home/.claude"
printf '{"schema": 1, "file_names": {"rule": "lower-kebab"}}\n' >"${root%/repo}/home/.claude/docs-hygiene.json"
out="$(check "$root")"
rc=$?
assert_lacks "a retired user file is ignored with no old-user-file row" "$out" "old user file"
assert_contains "the unset option is an INFO row" "$out" "INFO  layer userConfig"
assert_eq "a retired user file does not fail the run" "0" "$rc"
out="$(check "$root" --user-config '{"rule": "lower-kebab"}')"
assert_contains "a set option passes" "$out" "PASS  layer userConfig"
out="$(check "$root" --user-config '{not json')"
assert_contains "an option that is not one JSON object warns" "$out" "WARN  layer userConfig"
assert_contains "and the run still resolves" "$out" "PASS  resolve"

assert_exits "--help exits 0" 0 bash "$SUT" --help
assert_exits "an unknown argument exits 2" 2 bash "$SUT" --frobnicate

mkdir -p "$TEST_TMPDIR/partial/skills/setup/scripts"
ln -s "${SCRIPT_DIR%/*/*/*}/lib" "${SCRIPT_DIR%/*/*/*}/scripts" "$TEST_TMPDIR/partial/"
cp "$SUT" "$TEST_TMPDIR/partial/skills/setup/scripts/"
out="$(SUT="$TEST_TMPDIR/partial/skills/setup/scripts/setup-check.sh" check "$root")"
assert_eq "a copy without its jq program refuses to run" "2" "$?"
assert_contains "the refusal names the missing program" "$out" "/setup/scripts/shape-errors.jq"
printf 'error("stopped early")\n' >"$TEST_TMPDIR/partial/skills/setup/scripts/shape-errors.jq"
out="$(SUT="$TEST_TMPDIR/partial/skills/setup/scripts/setup-check.sh" check "$root")"
assert_eq "a shape check that jq stops exits 1" "1" "$?"
assert_contains "a shape check that jq stops is a FAIL" "$out" "FAIL  key shape"
assert_contains "the row carries the reason jq gives" "$out" "stopped early"
assert_lacks "a shape check that jq stops never passes" "$out" "PASS  key shape"

printf '\nPASS=%d FAIL=%d\n' "$((CASES - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]] || exit 1
